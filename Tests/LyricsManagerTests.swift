import Foundation
@testable import Lyrisland
import Testing

struct LyricsManagerTests {
    private let registryOrder = ["lrclib": 0, "qqmusic": 4]

    private func result(
        provider: String,
        score: Double,
        text: String = "",
        confidence: TrackMatcher.Confidence = .perfect
    ) -> LyricsSearchResult {
        LyricsSearchResult(
            provider: provider,
            lyrics: SyncedLyrics(lines: [LyricLine(id: 0, time: 0, text: text, translation: nil)], source: provider, globalOffset: 0),
            matchInfo: "track",
            score: score,
            confidence: confidence
        )
    }

    @Test("equal scores follow registry order regardless of arrival order")
    func equalScoresFollowRegistryOrder() {
        let lrclib = result(provider: "lrclib", score: 30)
        let qqmusic = result(provider: "qqmusic", score: 30)

        #expect(LyricsManager.shouldReplaceBest(lrclib, current: qqmusic, providerOrder: registryOrder))
        #expect(!LyricsManager.shouldReplaceBest(qqmusic, current: lrclib, providerOrder: registryOrder))
    }

    @Test("a higher score wins over registry order")
    func higherScoreWins() {
        let lrclib = result(provider: "lrclib", score: 25)
        let qqmusic = result(provider: "qqmusic", score: 30)

        #expect(LyricsManager.shouldReplaceBest(qqmusic, current: lrclib, providerOrder: registryOrder))
        #expect(!LyricsManager.shouldReplaceBest(lrclib, current: qqmusic, providerOrder: registryOrder))
    }

    @Test("other names are tried only when the first search found nothing reliable")
    func triesAliasesForWeakResults() {
        #expect(LyricsManager.shouldTryAliases(after: nil))
        #expect(LyricsManager.shouldTryAliases(after: result(provider: "netease", score: 8.8, confidence: .low)))
        #expect(!LyricsManager.shouldTryAliases(after: result(provider: "lrclib", score: 28)))
    }

    @Test("merged results keep the best score of repeated lyrics, best first")
    func mergesResults() {
        let merged = LyricsManager.mergedResults([
            result(provider: "lrclib", score: 9, text: "a"),
            result(provider: "lrclib", score: 12, text: "b"),
            result(provider: "lrclib", score: 30, text: "a"),
            result(provider: "lrclib", score: 5, text: "c"),
        ], limit: 2)
        #expect(merged.map(\.score) == [30, 12])
    }
}
