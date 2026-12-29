import Combine
import Foundation

/// Manages lyric fetching with concurrent best-score selection and caching.
@MainActor
final class LyricsManager: ObservableObject {
    @Published private(set) var currentLyrics: SyncedLyrics?
    @Published private(set) var isLoading = false
    @Published var userOffset: TimeInterval = 0 // ± seconds, applied on top of globalOffset

    /// The track currently loaded (or being loaded), kept for provider switching.
    private(set) var currentTrack: TrackInfo?

    /// Adjust user offset by a delta (e.g. +0.5 or -0.5 seconds).
    func adjustOffset(by delta: TimeInterval) {
        userOffset += delta
        // Rebuild current lyrics with updated offset
        if let lyrics = currentLyrics {
            currentLyrics = SyncedLyrics(
                lines: lyrics.lines,
                source: lyrics.source,
                globalOffset: lyrics.globalOffset + delta
            )
        }
    }

    func resetOffset() {
        if let lyrics = currentLyrics {
            currentLyrics = SyncedLyrics(
                lines: lyrics.lines,
                source: lyrics.source,
                globalOffset: lyrics.globalOffset - userOffset
            )
        }
        userOffset = 0
    }

    /// User-configured provider order and enable/disable state.
    @Published var providerSettings: ProviderSettings

    /// All available providers. Array order breaks score ties in `bestResult`; settings only enable or disable.
    private let allProviders: [LyricsProvider] = [
        LRCLibProvider(),
        MusixmatchProvider(),
        NeteaseProvider(),
        QQMusicProvider(),
        KuGouProvider(),
    ]

    private let titleResolver = OriginalTitleResolver()

    /// Enabled providers in registry order. All are fetched concurrently; the order only breaks score ties.
    private var enabledProviders: [LyricsProvider] {
        let enabledIds = Set(providerSettings.entries.filter(\.isEnabled).map(\.id))
        return allProviders.filter { enabledIds.contains($0.name) }
    }

    init(cache: Cache<String, SyncedLyrics> = Cache(
        memoryCountLimit: 200,
        namespace: "Lyrics",
        diskLimitBytes: 50 * 1024 * 1024,
        serializer: CodableCacheSerializer<SyncedLyrics>()
    )) {
        self.cache = cache
        providerSettings = ProviderSettings.load()
    }

    func updateProviderSettings(_ settings: ProviderSettings) {
        providerSettings = settings
    }

    /// Two-tier cache (memory + disk) keyed by track ID.
    private let cache: Cache<String, SyncedLyrics>

    /// Loads the lyrics of `track`, dropping the result if another track (or none, after `clear()`) has
    /// become current by the time a fetch finishes.
    func loadLyrics(for track: TrackInfo) async {
        currentTrack = track
        // Clear stale lyrics immediately so the UI never shows the previous track's lyrics
        currentLyrics = nil
        // A load still running for the previous track no longer owns the loading flag.
        isLoading = false

        // Check cache (memory -> disk)
        let cached = await cache.get(track.id)
        guard isCurrent(track) else { return }
        if let cached {
            logDebug("Lyrics cache hit for: \(track.title) — \(track.artist)")
            currentLyrics = cached
            return
        }

        logInfo("Loading lyrics for: \(track.title) — \(track.artist)")
        isLoading = true
        defer { if isCurrent(track) { isLoading = false } }

        /// Lyrics that appear during the search were picked by the user, and must not be replaced
        func isStillNeeded() -> Bool {
            isCurrent(track) && currentLyrics == nil
        }
        var otherNames: OriginalTitleResolver.Resolution?

        // If user has a per-track override, try that provider first
        var outcome = SearchOutcome(best: nil, isFinal: true)
        if let overrideProvider = TrackLyricsOverride.preferredProvider(for: track.id),
           let provider = allProviders.first(where: { $0.name == overrideProvider }) {
            outcome = await searchUnderAnyName(for: track, from: [provider], otherNames: &otherNames)
            guard isStillNeeded() else { return }
        }
        // Fetch from all enabled providers concurrently; pick the best score
        if outcome.best == nil {
            outcome = await searchUnderAnyName(for: track, from: enabledProviders, otherNames: &otherNames)
            guard isStillNeeded() else { return }
        }

        if let best = outcome.best {
            logInfo("Best lyrics via \(best.provider) (score \(String(format: "%.1f", best.score))) for: \(track.title)")
            currentLyrics = best.lyrics
            if outcome.isFinal { await cache.set(best.lyrics, forKey: track.id) }
        } else {
            logWarning("No lyrics found for: \(track.title) — \(track.artist)")
        }
    }

    private struct SearchOutcome {
        let best: LyricsSearchResult?
        /// False if `best` is weak and looking up the track's other names failed, so a later search may do better.
        let isFinal: Bool
    }

    /// The best result under the player's title or, if that one is unreliable, under the track's other names:
    /// the player may have reported a translated title that the providers don't know.
    ///
    /// `otherNames` keeps the names once looked up, so that another search for the same track can reuse them.
    private func searchUnderAnyName(
        for track: TrackInfo,
        from providers: [LyricsProvider],
        otherNames: inout OriginalTitleResolver.Resolution?
    ) async -> SearchOutcome {
        let best = await bestResult(for: [track], from: providers)
        guard Self.shouldTryAliases(after: best), isCurrent(track) else { return SearchOutcome(best: best, isFinal: true) }

        let resolution: OriginalTitleResolver.Resolution
        if let otherNames {
            resolution = otherNames
        } else {
            resolution = await titleResolver.resolve(track)
            otherNames = resolution
        }
        guard !resolution.aliases.isEmpty, isCurrent(track),
              let aliasBest = await bestResult(
                  for: resolution.aliases, from: providers, graceAfterReliable: .seconds(1)
              ),
              aliasBest.score > (best?.score ?? 0)
        else { return SearchOutcome(best: best, isFinal: resolution.isComplete) }

        logInfo("Found under another name: \(aliasBest.matchInfo) for: \(track.title)")
        return SearchOutcome(
            best: aliasBest, isFinal: resolution.isComplete || !Self.shouldTryAliases(after: aliasBest)
        )
    }

    private func isCurrent(_ track: TrackInfo) -> Bool {
        currentTrack?.id == track.id
    }

    // MARK: - Concurrent Best-Score Selection

    /// Whether the best result under the player's own title is missing or too weak to settle for.
    nonisolated static func shouldTryAliases(after best: LyricsSearchResult?) -> Bool {
        guard let best else { return true }
        return best.confidence < .perfect
    }

    /// Search all given providers for every one of `tracks` concurrently and return the single best-scoring result.
    /// Each result is scored against the track it was searched by.
    ///
    /// With `graceAfterReliable`, the slower searches get only that long once a reliable result is in. Searching by
    /// several names can make Musixmatch rate limit the app, and its retries take about 10 seconds.
    private func bestResult(
        for tracks: [TrackInfo],
        from providers: [LyricsProvider],
        graceAfterReliable: Duration? = nil
    ) async -> LyricsSearchResult? {
        enum Event {
            case finished(LyricsSearchResult?)
            case graceOver
        }

        let providerOrder = Dictionary(uniqueKeysWithValues: providers.enumerated().map { ($0.element.name, $0.offset) })
        return await withTaskGroup(of: Event.self) { group in
            for track in tracks {
                for provider in providers {
                    group.addTask { await .finished(Self.topResult(for: track, from: provider)) }
                }
            }

            var best: LyricsSearchResult?
            var pending = tracks.count * providers.count
            var isGraceRunning = false
            while pending > 0, let event = await group.next() {
                guard case let .finished(result) = event else { break }
                pending -= 1
                if let result, Self.shouldReplaceBest(result, current: best, providerOrder: providerOrder) {
                    best = result
                }
                if let graceAfterReliable, !isGraceRunning, !Self.shouldTryAliases(after: best) {
                    isGraceRunning = true
                    group.addTask {
                        try? await Task.sleep(for: graceAfterReliable)
                        return .graceOver
                    }
                }
            }
            group.cancelAll()
            return best
        }
    }

    nonisolated static func topResult(for track: TrackInfo, from provider: LyricsProvider) async -> LyricsSearchResult? {
        do {
            return try await provider.searchLyrics(for: track, limit: 1).first
        } catch {
            if !Task.isCancelled {
                logWarning("Provider \(provider.name) failed for \(track.title): \(error.localizedDescription)")
            }
            return nil
        }
    }

    nonisolated static func shouldReplaceBest(
        _ candidate: LyricsSearchResult,
        current: LyricsSearchResult?,
        providerOrder: [String: Int]
    ) -> Bool {
        guard let current else { return true }
        if candidate.score != current.score {
            return candidate.score > current.score
        }
        return (providerOrder[candidate.provider] ?? .max) < (providerOrder[current.provider] ?? .max)
    }

    // MARK: - Lyrics Picker

    /// Kick off parallel searches across all providers. Returns ProviderResult objects
    /// whose `status` updates reactively as results arrive.
    /// Intentionally queries all providers (including disabled ones) to maximise the
    /// chance of finding the correct lyrics for the user, and searches by the track's other names too.
    func fetchFromAllProviders(for track: TrackInfo) -> [ProviderResult] {
        let results = allProviders.map { provider in
            ProviderResult(id: provider.name, displayName: ProviderSettings.displayName(for: provider.name))
        }
        let aliases = Task { [titleResolver] in await titleResolver.resolve(track).aliases }
        for (provider, result) in zip(allProviders, results) {
            Task {
                var found: [LyricsSearchResult] = []
                var failure: Error?
                /// Shows what is found so far, without waiting for the other names
                @MainActor func search(_ name: TrackInfo) async {
                    do {
                        found += try await provider.searchLyrics(for: name, limit: 5)
                        if !found.isEmpty { result.status = .found(Self.mergedResults(found, limit: 5)) }
                    } catch {
                        failure = error
                    }
                }

                await search(track)
                for alias in await aliases.value {
                    await search(alias)
                }
                if found.isEmpty {
                    result.status = failure.map { .error($0.localizedDescription) } ?? .notFound
                }
            }
        }
        return results
    }

    /// The best `limit` of one provider's results from several searches, without lyrics found more than once.
    nonisolated static func mergedResults(_ results: [LyricsSearchResult], limit: Int) -> [LyricsSearchResult] {
        var seen: Set<[LyricLine]> = []
        let unique = results.sorted { $0.score > $1.score }.filter { seen.insert($0.lyrics.lines).inserted }
        return Array(unique.prefix(limit))
    }

    /// Apply user-selected lyrics: update current display, cache, and per-track override.
    func applySelectedLyrics(_ lyrics: SyncedLyrics, fromProvider provider: String) async {
        guard let track = currentTrack else { return }
        currentLyrics = lyrics
        await cache.set(lyrics, forKey: track.id)
        TrackLyricsOverride.setPreferredProvider(provider, for: track.id)
        logInfo("User selected lyrics from \(provider) for: \(track.title)")
    }

    /// Forgets the current track and its lyrics, as when the user switches to another player.
    func clear() {
        currentTrack = nil
        currentLyrics = nil
        isLoading = false
        resetOffset()
    }

    func clearCache() async {
        await cache.removeAll()
    }
}
