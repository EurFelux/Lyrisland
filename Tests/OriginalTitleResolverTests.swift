import Foundation
@testable import Lyrisland
import Testing

struct OriginalTitleResolverTests {
    private typealias Listing = OriginalTitleResolver.Listing

    private func track(_ title: String, _ artist: String, durationMs: Int) -> TrackInfo {
        TrackInfo(id: "applemusic:1", title: title, artist: artist, album: "Album", durationMs: durationMs)
    }

    private func listing(_ id: Int, _ title: String, _ artist: String, _ durationMs: Int) -> Listing {
        Listing(trackId: id, title: title, artist: artist, album: "創生", durationMs: durationMs)
    }

    @Test("a translated title resolves to the original, keeping the track's ID and duration")
    func resolvesOriginalTitle() throws {
        let aliases = OriginalTitleResolver.aliases(for: track("Haze Comes", "Isekaijoucho", durationMs: 210_600), in: [
            listing(1, "霞がついてくる", "ヰ世界情緒", 210_587),
            listing(1, "霞がついてくる", "Isekaijoucho", 210_587),
            listing(1, "Haze Comes", "Isekaijoucho", 210_587),
        ])

        let first = try #require(aliases.first)
        #expect(aliases.map(\.artist) == ["ヰ世界情緒", "Isekaijoucho"])
        #expect(first.title == "霞がついてくる")
        #expect(first.album == "創生")
        #expect(first.id == "applemusic:1")
        #expect(first.durationMs == 210_600)
    }

    @Test("a song that no storefront lists under the player's names is not an alias")
    func ignoresOtherSongs() {
        let aliases = OriginalTitleResolver.aliases(for: track("Sunny Day", "Jay Chou", durationMs: 269_747), in: [
            listing(1, "雨天", "孫燕姿", 269_000),
            listing(1, "Rainy Day", "Stefanie Sun", 269_000),
            // The right title by another artist
            listing(2, "晴れの日", "別人", 269_500),
            listing(2, "Sunny Day", "Someone Else", 269_500),
        ])
        #expect(aliases.isEmpty)
    }

    @Test("another version of the song with a different length is not an alias")
    func ignoresOtherVersions() {
        let aliases = OriginalTitleResolver.aliases(for: track("Haze Comes", "Isekaijoucho", durationMs: 210_587), in: [
            listing(2, "霞がついてくる (Live)", "ヰ世界情緒", 224_296),
            listing(2, "Haze Comes (Live)", "Isekaijoucho", 224_296),
        ])
        #expect(aliases.isEmpty)
    }

    @Test("equally long versions do not match or take the place of the original title")
    func ignoresEquallyLongVersions() {
        let aliases = OriginalTitleResolver.aliases(for: track("Spring Day", "BTS", durationMs: 274_097), in: [
            listing(2, "Spring Day (Japanese ver.)", "BTS", 274_160),
            listing(3, "Spring Day (EDM Remix)", "BTS", 274_097),
            listing(4, "Late Spring Day", "BTS", 274_097),
            listing(1, "봄날", "방탄소년단", 274_097),
            listing(1, "Spring Day", "BTS", 274_097),
        ])
        #expect(aliases.map(\.title) == ["봄날"])
    }

    @Test("the song closest in length comes first")
    func prefersClosestDuration() {
        let aliases = OriginalTitleResolver.aliases(for: track("Song", "Singer", durationMs: 200_000), in: [
            listing(1, "遠い曲", "Singer", 203_000),
            listing(1, "Song", "Singer", 203_000),
            listing(2, "近い曲", "Singer", 200_100),
            listing(2, "Song", "Singer", 200_100),
        ])
        #expect(aliases.map(\.title) == ["近い曲", "遠い曲"])
    }

    @Test("titles match across punctuation, suffix styles and featured artists, but not across versions", arguments: [
        ("Sirius's Heart", "Sirius’s heart", true),
        ("Song - Live", "Song (Live)", true),
        ("Song (feat. A)", "Song", true),
        ("Song (Japanese Ver.)", "Song (Japanese Version)", true),
        ("(INTRO)", "[Intro]", true),
        ("Song", "Song (Live)", false),
        ("Song", "Song - Instrumental", false),
        ("Racing into the Night", "Into the Night", false),
        ("霞がついてくる", "食虫植物", false),
    ])
    func sameTitle(a: String, b: String, expected: Bool) {
        #expect(OriginalTitleResolver.isSameTitle(a, b) == expected)
    }

    @Test("title and artist may be confirmed by different storefronts")
    func confirmsAcrossStorefronts() {
        let aliases = OriginalTitleResolver.aliases(for: track("バグ", "Kairiki Bear", durationMs: 180_000), in: [
            listing(1, "バグ", "かいりきベア", 180_000),
            listing(1, "Bug", "Kairiki Bear", 180_000),
        ])
        #expect(aliases.contains { $0.title == "バグ" && $0.artist == "かいりきベア" })
    }

    @Test("a different title comes before a different artist spelling")
    func prefersNewTitles() {
        let aliases = OriginalTitleResolver.aliases(for: track("Spring Day", "BTS", durationMs: 274_097), in: [
            listing(1, "Spring Day", "防彈少年團", 274_097),
            listing(1, "봄날", "방탄소년단", 274_097),
            listing(1, "Spring Day", "BTS", 274_097),
        ])
        #expect(aliases.map(\.title) == ["봄날", "Spring Day"])
    }

    @Test("translations made for other countries do not crowd out the original title")
    func keepsEveryTitle() {
        let aliases = OriginalTitleResolver.aliases(for: track("Sunny Day", "Jay Chou", durationMs: 269_747), in: [
            listing(1, "サニー・デイ", "ジェイ・チョウ", 269_747),
            listing(1, "サニー・デイ", "Jay Chou", 269_747),
            listing(1, "써니 데이", "주걸륜", 269_747),
            listing(1, "晴天", "周杰倫", 269_747),
            listing(1, "Sunny Day", "Jay Chou", 269_747),
        ])
        #expect(aliases.map(\.title) == ["サニー・デイ", "써니 데이", "晴天"])
    }

    @Test("a track already under its only name has no aliases")
    func noAliasesForSameName() {
        let aliases = OriginalTitleResolver.aliases(for: track("Shape of You", "Ed Sheeran", durationMs: 233_713), in: [
            listing(1, "Shape Of You", "Ed Sheeran", 233_713),
        ])
        #expect(aliases.isEmpty)
    }

    @Test("lookup IDs are unique and limited to songs of the same length")
    func lookupIds() {
        let listings = [
            listing(1, "晴天", "Jay Chou", 269_747),
            listing(2, "晴天 (Live)", "Jay Chou", 249_760),
            listing(1, "晴天", "Jay Chou", 269_747),
        ]
        #expect(OriginalTitleResolver.lookupIds(in: listings, for: track("Sunny Day", "Jay Chou", durationMs: 269_747)) == [1])
        #expect(OriginalTitleResolver.lookupIds(in: listings, for: track("Sunny Day", "Jay Chou", durationMs: 0)) == [1, 2])
    }

    @Test("parsing skips entries without the fields needed for matching")
    func parsesResponse() throws {
        let json = """
        {"resultCount": 2, "results": [
            {"trackId": 1, "trackName": "不可解", "artistName": "花譜", "collectionName": "観測", "trackTimeMillis": 280206},
            {"collectionId": 2, "artistName": "花譜", "collectionName": "観測"}
        ]}
        """
        #expect(try OriginalTitleResolver.parse(Data(json.utf8)) == [
            Listing(trackId: 1, title: "不可解", artist: "花譜", album: "観測", durationMs: 280_206),
        ])
    }
}
