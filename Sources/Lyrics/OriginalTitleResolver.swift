import Foundation

/// Finds the names a track goes by in other countries, among them its original one.
///
/// Players report titles and artists localized for the user's region ("Haze Comes — Isekaijoucho"), while lyrics
/// providers mostly index the original ("霞がついてくる — ヰ世界情緒"). A song keeps its iTunes track ID in every
/// storefront that sells it, so looking that ID up abroad returns the original name without guessing at
/// translations. No auth required, but Apple allows only around 20 requests a minute: call this only when needed.
struct OriginalTitleResolver {
    /// A song as one storefront lists it.
    struct Listing: Equatable {
        let trackId: Int
        let title: String
        let artist: String
        let album: String
        let durationMs: Int
    }

    struct Resolution {
        /// The track under its other names, most promising first.
        let aliases: [TrackInfo]
        /// False if a request failed, so that names may be missing.
        let isComplete: Bool
    }

    /// Where to search by the player's title. Japan's search also matches translated titles that the US one misses.
    private static let searchCountries = ["us", "jp"]
    /// Where to look the found songs up. Nothing tells which country a song is from, so all are asked and the
    /// lyrics search decides which name works. The US listing gives no original name for most
    /// songs, but proves that a song found in Japan under its original name is the one the player reports.
    private static let lookupCountries = ["jp", "kr", "tw", "us"]
    private static let maxLookupIds = 10
    /// Every alias costs one search per lyrics provider. Three leaves room for a different title of the closest
    /// match from each of Japan, Korea and Taiwan.
    private static let maxAliases = 3

    /// Looks up the other names of `track`.
    func resolve(_ track: TrackInfo) async -> Resolution {
        guard !track.title.isEmpty, !track.artist.isEmpty else { return Resolution(aliases: [], isComplete: true) }

        let found = await fetchListings(from: Self.searchCountries.map { Self.searchURL(for: track, country: $0) })
        let ids = Self.lookupIds(in: found.listings, for: track)
        guard !ids.isEmpty else {
            logDebug("[itunes] No catalog entry for: \(track.title)")
            return Resolution(aliases: [], isComplete: found.isComplete)
        }

        let localized = await fetchListings(from: Self.lookupCountries.map { Self.lookupURL(ids: ids, country: $0) })
        let aliases = Self.aliases(for: track, in: localized.listings)
        logDebug("[itunes] Other names of \(track.title): \(aliases.map { "\($0.title) — \($0.artist)" })")
        return Resolution(aliases: aliases, isComplete: found.isComplete && localized.isComplete)
    }

    // MARK: - Matching

    /// The IDs of listings as long as `track`, without repeats. Titles are not compared yet, because a storefront
    /// may list the right song only under its original name.
    static func lookupIds(in listings: [Listing], for track: TrackInfo) -> [Int] {
        var seen: Set<Int> = []
        let ids = listings
            .filter { hasSameDuration($0, as: track) && seen.insert($0.trackId).inserted }
            .map(\.trackId)
        return Array(ids.prefix(maxLookupIds))
    }

    /// The other names in `listings` of the songs that some storefront lists under `track`'s own title and artist.
    static func aliases(for track: TrackInfo, in listings: [Listing]) -> [TrackInfo] {
        let sameSongs = Dictionary(grouping: listings.filter { hasSameDuration($0, as: track) }, by: \.trackId)
            .values
            .filter { names in
                // One storefront may translate only the title and another only the artist.
                names.contains { isSameTitle($0.title, track.title) }
                    && names.contains { TrackMatcher.compareArtist(track.artist, $0.artist) != .noMatch }
            }
            // Closest duration first; the ID only makes the order of equally close songs predictable.
            .sorted { durationDistance($0[0], track) < durationDistance($1[0], track) }

        var seen: Set<[String]> = [[track.title.lowercased(), track.artist.lowercased()]]
        let renamed = sameSongs.joined().filter {
            seen.insert([$0.title.lowercased(), $0.artist.lowercased()]).inserted
        }
        // Every different title comes before different spellings of the artist.
        var seenTitles: Set<String> = [track.title.lowercased()]
        var newTitles: [Listing] = []
        var others: [Listing] = []
        for listing in renamed {
            if seenTitles.insert(listing.title.lowercased()).inserted {
                newTitles.append(listing)
            } else {
                others.append(listing)
            }
        }

        return (newTitles + others).prefix(maxAliases).map {
            TrackInfo(id: track.id, title: $0.title, artist: $0.artist, album: $0.album, durationMs: track.durationMs)
        }
    }

    private static func durationDistance(_ listing: Listing, _ track: TrackInfo) -> (Int, Int) {
        (abs(listing.durationMs - track.durationMs), listing.trackId)
    }

    /// Words that tell versions of a song apart. Versions may be equally long but differ in lyrics or timing.
    private static let versionWords: Set<String> = [
        "remix", "mix", "live", "instrumental", "karaoke", "vocal", "acoustic", "piano", "cover", "demo", "edit",
        "version", "english", "japanese", "korean", "chinese", "mandarin", "cantonese",
    ]
    private static let versionAbbreviations = ["ver": "version", "inst": "instrumental"]

    /// Whether both titles name the same version of a song, whatever their punctuation and featured artists.
    /// Stricter than `TrackMatcher.compareName`, which ignores bracketed text and accepts one title inside another.
    static func isSameTitle(_ a: String, _ b: String) -> Bool {
        mainWords(a) == mainWords(b) && versionMarkers(a) == versionMarkers(b)
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "['’]", with: "", options: .regularExpression)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    /// The words before any bracket or " - " suffix, or all of them if there are none before.
    private static func mainWords(_ title: String) -> [String] {
        let main = words(title.replacingOccurrences(
            of: #"\s*[(\[（【].*|\s+-\s.*"#, with: "", options: .regularExpression
        ))
        return main.isEmpty ? words(title) : main
    }

    private static func versionMarkers(_ title: String) -> Set<String> {
        Set(words(title).map { versionAbbreviations[$0] ?? $0 }).intersection(versionWords)
    }

    /// Always true when the player reports no duration.
    private static func hasSameDuration(_ listing: Listing, as track: TrackInfo) -> Bool {
        track.durationMs == 0 || TrackMatcher.compareDuration(track.durationMs, listing.durationMs) != .noMatch
    }

    // MARK: - iTunes Search API

    private static func searchURL(for track: TrackInfo, country: String) -> URL? {
        url(path: "search", query: [
            "term": "\(track.title) \(track.artist)", "country": country, "entity": "song", "limit": "10",
        ])
    }

    private static func lookupURL(ids: [Int], country: String) -> URL? {
        url(path: "lookup", query: ["id": ids.map(String.init).joined(separator: ","), "country": country])
    }

    private static func url(path: String, query: [String: String]) -> URL? {
        guard var components = URLComponents(string: "https://itunes.apple.com/\(path)") else { return nil }
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        // `URLComponents` leaves "+" alone, but the server reads it as a space.
        let encodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components.percentEncodedQuery = encodedQuery
        return components.url
    }

    /// Fetches all `urls` concurrently and joins their listings in the order of `urls`. `isComplete` is false if
    /// any request failed.
    private func fetchListings(from urls: [URL?]) async -> (listings: [Listing], isComplete: Bool) {
        await withTaskGroup(of: (Int, [Listing]?).self) { group in
            for (index, url) in urls.enumerated() {
                guard let url else { continue }
                group.addTask {
                    do {
                        let request = URLRequest(url: url, timeoutInterval: 5)
                        let (data, response) = try await URLSession.shared.data(for: request)
                        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                        guard status == 200 else {
                            logWarning("[itunes] Request failed with status \(status)")
                            return (index, nil)
                        }
                        return try (index, Self.parse(data))
                    } catch {
                        logWarning("[itunes] Request failed: \(error.localizedDescription)")
                        return (index, nil)
                    }
                }
            }
            var byIndex: [Int: [Listing]] = [:]
            for await (index, listings) in group {
                byIndex[index] = listings
            }
            return (urls.indices.flatMap { byIndex[$0] ?? [] }, byIndex.count == urls.count)
        }
    }

    private struct Response: Decodable {
        let results: [Item]
    }

    private struct Item: Decodable {
        let trackId: Int?
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let trackTimeMillis: Int?
    }

    /// Reads the songs of a search or lookup response, skipping entries that lack a field needed for matching.
    static func parse(_ data: Data) throws -> [Listing] {
        try JSONDecoder().decode(Response.self, from: data).results.compactMap { item in
            guard let trackId = item.trackId, let title = item.trackName,
                  let artist = item.artistName, let durationMs = item.trackTimeMillis
            else { return nil }
            return Listing(
                trackId: trackId, title: title, artist: artist, album: item.collectionName ?? "", durationMs: durationMs
            )
        }
    }
}
