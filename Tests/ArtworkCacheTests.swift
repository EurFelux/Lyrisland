import CoreGraphics
import Foundation
import ImageIO
@testable import Lyrisland
import Testing
import UniformTypeIdentifiers

struct ArtworkCacheTests {
    private func png(width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())

        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }

    /// The type and pixel size of encoded image data.
    private struct EncodedImage {
        let type: String
        let width: Int
        let height: Int
    }

    private func describe(_ data: Data) throws -> EncodedImage {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let type = try #require(CGImageSourceGetType(source)) as String
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        return EncodedImage(type: type, width: width, height: height)
    }

    @Test("Shrinks large artwork to a JPEG of the stored size")
    func shrinksLargeArtwork() throws {
        let compact = try #require(ArtworkCache.compactJPEG(from: png(width: 800, height: 800)))

        let image = try describe(compact)
        #expect(image.type == UTType.jpeg.identifier)
        #expect(image.width == ArtworkCache.maxStoredPixelSize)
        #expect(image.height == ArtworkCache.maxStoredPixelSize)
    }

    @Test("Keeps the aspect ratio of non-square artwork")
    func keepsAspectRatio() throws {
        let compact = try #require(ArtworkCache.compactJPEG(from: png(width: 800, height: 400), maxPixelSize: 400))

        let image = try describe(compact)
        #expect(image.width == 400)
        #expect(image.height == 200)
    }

    @Test("Does not enlarge small artwork")
    func doesNotEnlargeSmallArtwork() throws {
        let compact = try #require(ArtworkCache.compactJPEG(from: png(width: 100, height: 100), maxPixelSize: 400))

        let image = try describe(compact)
        #expect(image.type == UTType.jpeg.identifier)
        #expect(image.width == 100)
        #expect(image.height == 100)
    }

    @Test("Rejects data that is not an image")
    func rejectsNonImageData() {
        #expect(ArtworkCache.compactJPEG(from: Data("NO_ARTWORK".utf8)) == nil)
        #expect(ArtworkCache.compactJPEG(from: Data()) == nil)
    }
}
