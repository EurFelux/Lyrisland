import Foundation
@testable import Lyrisland
import Testing

/// Like `SpotifyPlaybackSourceTests`, these build the script's result by hand instead of running `NSAppleScript`.
struct AppleMusicPlaybackSourceTests {
    /// AppleScript's `missing value`: a type descriptor holding `'msng'`.
    private static let missingValue = NSAppleEventDescriptor(typeCode: 0x6D73_6E67)

    private static func text(_ value: String) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(string: value)
    }

    /// Builds the list the playback script returns, with typed values in the script's field order.
    /// Music.app returns `duration` and `player position` as reals, in seconds.
    private func playbackList(
        persistentId: NSAppleEventDescriptor = text("0A1B2C3D4E5F6789"),
        title: NSAppleEventDescriptor = text("Song"),
        artist: NSAppleEventDescriptor = text("Artist"),
        album: NSAppleEventDescriptor = text("Album"),
        duration: NSAppleEventDescriptor = NSAppleEventDescriptor(double: 213.5),
        position: NSAppleEventDescriptor = NSAppleEventDescriptor(double: 42.25),
        state: String = "playing"
    ) -> NSAppleEventDescriptor {
        let items = [persistentId, title, artist, album, duration, position, Self.text(state)]
        let list = NSAppleEventDescriptor.list()
        for item in items {
            list.insert(item, at: list.numberOfItems + 1)
        }
        return list
    }

    // MARK: - Playback State

    @Test("Reads every field from the playback list")
    func readsFields() throws {
        let state = try #require(AppleMusicPlaybackSource.parsePlaybackState(playbackList()))
        #expect(state.title == "Song")
        #expect(state.artist == "Artist")
        #expect(state.album == "Album")
        #expect(state.position == 42.25)
        #expect(state.isPlaying)
        #expect(state.artworkURL == nil)
    }

    @Test("Prefixes the persistent ID so it cannot collide with a Spotify track ID")
    func prefixesTrackId() throws {
        let state = try #require(AppleMusicPlaybackSource.parsePlaybackState(playbackList()))
        #expect(state.trackId == "applemusic:0A1B2C3D4E5F6789")
    }

    @Test("Converts the duration from seconds to milliseconds")
    func durationInMilliseconds() throws {
        let state = try #require(AppleMusicPlaybackSource.parsePlaybackState(playbackList()))
        #expect(state.durationMs == 213_500)
    }

    @Test("Reads a stream's missing duration as 0")
    func streamWithoutDuration() throws {
        let state = try #require(AppleMusicPlaybackSource.parsePlaybackState(playbackList(duration: Self.missingValue)))
        #expect(state.durationMs == 0)
    }

    @Test("Reports paused, fast forwarding and rewinding as not playing", arguments: ["paused", "fast forwarding", "rewinding"])
    func notPlaying(state: String) throws {
        let parsed = try #require(AppleMusicPlaybackSource.parsePlaybackState(playbackList(state: state)))
        #expect(!parsed.isPlaying)
    }

    @Test("Reads missing names as empty text")
    func missingNames() throws {
        let list = playbackList(title: Self.missingValue, artist: Self.missingValue, album: Self.missingValue)
        let state = try #require(AppleMusicPlaybackSource.parsePlaybackState(list))
        #expect(state.title == "")
        #expect(state.artist == "")
        #expect(state.album == "")
    }

    @Test("Returns nil for a missing or empty persistent ID")
    func missingPersistentId() {
        #expect(AppleMusicPlaybackSource.parsePlaybackState(playbackList(persistentId: Self.missingValue)) == nil)
        #expect(AppleMusicPlaybackSource.parsePlaybackState(playbackList(persistentId: Self.text(""))) == nil)
    }

    @Test("Returns nil for the stopped and not-running text", arguments: ["STOPPED", "NOT_RUNNING"])
    func markerText(marker: String) {
        #expect(AppleMusicPlaybackSource.parsePlaybackState(Self.text(marker)) == nil)
    }

    @Test("Returns nil for a list that is missing fields")
    func tooShort() {
        let list = NSAppleEventDescriptor.list()
        list.insert(Self.text("0A1B2C3D4E5F6789"), at: 1)
        #expect(AppleMusicPlaybackSource.parsePlaybackState(list) == nil)
    }

    // MARK: - Artwork

    @Test("Builds the artwork script around the persistent ID")
    func artworkScript() throws {
        let script = try #require(AppleMusicPlaybackSource.artworkScript(forTrackId: "applemusic:0A1B2C3D4E5F6789"))
        #expect(script.contains("persistent ID of t is not \"0A1B2C3D4E5F6789\""))
        #expect(!script.contains("applemusic:"))
    }

    @Test(
        "Builds no artwork script for an ID this source did not produce",
        arguments: ["spotify:track:1", "applemusic:", "applemusic:12\" & quit & \"", "0A1B2C3D4E5F6789"]
    )
    func noArtworkScript(trackId: String) {
        #expect(AppleMusicPlaybackSource.artworkScript(forTrackId: trackId) == nil)
    }

    @Test("Reads the image bytes from raw artwork data")
    func artworkData() throws {
        let bytes = Data([0xFF, 0xD8, 0xFF, 0xE0])
        let jpeg = try #require(NSAppleEventDescriptor(descriptorType: 0x4A50_4547, data: bytes)) // 'JPEG'
        #expect(AppleMusicPlaybackSource.parseArtworkData(jpeg) == bytes)
    }

    @Test("Returns no artwork data for the script's text markers", arguments: ["TRACK_CHANGED", "NO_ARTWORK", "NOT_RUNNING"])
    func artworkMarker(marker: String) {
        #expect(AppleMusicPlaybackSource.parseArtworkData(Self.text(marker)) == nil)
    }

    @Test("Returns no artwork data for a missing value")
    func artworkMissingValue() {
        #expect(AppleMusicPlaybackSource.parseArtworkData(Self.missingValue) == nil)
    }
}
