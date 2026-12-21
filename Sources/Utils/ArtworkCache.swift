import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Two-tier LRU artwork cache: memory (NSCache) + disk (~/Library/Caches/<bundle>/Artwork/).
/// Keyed by track ID so the same image is never fetched twice.
/// Disk entries are evicted by least-recent access time when the size cap is exceeded.
actor ArtworkCache {
    static let shared = ArtworkCache()

    /// L0: decoded NSImage kept in memory to avoid re-decoding on every hit.
    private let imageCache = NSCache<NSString, NSImage>()
    /// L1 + L2: raw Data in memory + disk via generic Cache.
    private let dataCache: Cache<String, Data>
    private let session: URLSession

    private init() {
        imageCache.countLimit = 50
        dataCache = Cache(
            memoryCountLimit: 50,
            namespace: "Artwork",
            diskLimitBytes: 100 * 1024 * 1024,
            serializer: DataCacheSerializer()
        )

        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        session = URLSession(configuration: config)
    }

    /// Synchronous memory-cache lookup (NSCache is thread-safe).
    /// Returns nil if the image is not in memory — does not check disk or network.
    nonisolated func cachedImage(for trackId: String) -> NSImage? {
        imageCache.object(forKey: trackId as NSString)
    }

    /// Returns a cached image or fetches from the network, caching the result.
    /// Concurrent calls for the same track ID are coalesced into a single fetch.
    ///
    /// With no `url`, only the caches are checked: a player that reports no artwork URL has its image
    /// cached by `prefetchImage(for:fetch:)` before the track is published.
    func image(for trackId: String, url: URL?) async -> NSImage? {
        let nsKey = trackId as NSString

        // L0: decoded image in memory — zero decode cost
        if let cached = imageCache.object(forKey: nsKey) {
            return cached
        }

        guard let url else {
            guard let data = await dataCache.get(trackId), let image = NSImage(data: data) else { return nil }
            imageCache.setObject(image, forKey: nsKey)
            return image
        }

        // L1/L2: raw data from memory or disk, then fetch if needed
        let session = session
        let data = await dataCache.value(forKey: trackId) { [session] in
            guard let (data, _) = try? await session.data(from: url),
                  NSImage(data: data) != nil
            else {
                logWarning("Artwork fetch failed for track: \(trackId)")
                return nil
            }
            return data
        }
        guard let data, let image = NSImage(data: data) else { return nil }
        imageCache.setObject(image, forKey: nsKey)
        return image
    }

    /// Caches the image data `fetch` returns, for a player that supplies the image itself rather than a URL.
    /// Does not call `fetch` when an image for `trackId` is already cached in memory or on disk.
    ///
    /// The image is stored as `compactJPEG(from:)` makes it: Music.app supplies the original file, which can be
    /// a PNG of over 1 MB.
    func prefetchImage(for trackId: String, fetch: @Sendable () async -> Data?) async {
        let nsKey = trackId as NSString
        guard imageCache.object(forKey: nsKey) == nil, await dataCache.get(trackId) == nil,
              let data = await fetch()
        else { return }
        guard let compact = Self.compactJPEG(from: data), let image = NSImage(data: compact) else {
            logWarning("Artwork is not a readable image, for track: \(trackId)")
            return
        }
        imageCache.setObject(image, forKey: nsKey)
        await dataCache.set(compact, forKey: trackId)
    }

    /// The longest side, in pixels, of artwork stored by `prefetchImage(for:fetch:)`: the largest artwork view
    /// (200 pt in the full island) on a Retina screen.
    static let maxStoredPixelSize = 400

    /// Re-encodes image data as a JPEG at most `maxPixelSize` pixels on its longest side; a smaller image keeps
    /// its size. Returns `nil` if the data is not a readable image.
    static func compactJPEG(from data: Data, maxPixelSize: Int = maxStoredPixelSize) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        let jpegOptions: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(destination, image, jpegOptions as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
