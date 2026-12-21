import Foundation

/// Reads Music.app (Apple Music) playback state using AppleScript.
///
/// Differs from Spotify in three ways: `duration` is in seconds, not milliseconds; there is no artwork URL, only
/// the image data, read once per track by `fetchArtworkData(forTrackId:)` because it is too large to poll; and
/// `current track` fails while the player is stopped, so the script checks the state first.
struct AppleMusicPlaybackSource: PlaybackSource {
    let player = PlayerKind.appleMusic

    /// Prefixed to Music.app's `persistent ID` so that a track ID can never match a Spotify one in the caches.
    static let trackIdPrefix = "applemusic:"

    private static let script = """
    if application "Music" is running then
        tell application "Music"
            set playerState to player state as string
            if playerState is "stopped" then return "STOPPED"
            set t to current track
            return {persistent ID of t, name of t, artist of t, album of t, duration of t, player position, playerState}
        end tell
    else
        return "NOT_RUNNING"
    end if
    """

    func fetchPlaybackState() async -> PlaybackState? {
        await AppleScriptRunner.run(Self.script, parse: Self.parsePlaybackState)
    }

    func fetchArtworkData(forTrackId trackId: String) async -> Data? {
        guard let script = Self.artworkScript(forTrackId: trackId) else { return nil }
        return await AppleScriptRunner.run(script, parse: Self.parseArtworkData)
    }

    // MARK: - Playback Controls

    func playPause() async {
        await AppleScriptRunner.tell(player, "playpause")
    }

    func nextTrack() async {
        await AppleScriptRunner.tell(player, "next track")
    }

    /// `back track` is what Music.app's own Previous button does: it restarts the track, or goes to the
    /// previous one when already at the start. `previous track` always skips back.
    func previousTrack() async {
        await AppleScriptRunner.tell(player, "back track")
    }

    // MARK: - Parsing

    /// Builds a playback state from the list the script returns, holding typed values for the same reasons as
    /// `SpotifyPlaybackSource.parsePlaybackState(_:)`.
    ///
    /// Returns `nil` for anything other than the playback list, such as the `"STOPPED"` or `"NOT_RUNNING"` text.
    static func parsePlaybackState(_ result: NSAppleEventDescriptor) -> PlaybackState? {
        guard result.descriptorType == typeAEList, result.numberOfItems >= 7,
              let persistentId = result.atIndex(1)?.stringValue, !persistentId.isEmpty
        else { return nil }

        func text(_ index: Int) -> String? {
            result.atIndex(index)?.stringValue
        }

        // A stream has no duration (`missing value`), which reads as 0.
        let durationSeconds = result.atIndex(5)?.doubleValue ?? 0
        let durationMs = Int(exactly: (durationSeconds * 1000).rounded()) ?? 0

        return PlaybackState(
            trackId: trackIdPrefix + persistentId,
            title: text(2) ?? "",
            artist: text(3) ?? "",
            album: text(4) ?? "",
            durationMs: durationMs,
            position: result.atIndex(6)?.doubleValue ?? 0,
            // Fast forwarding and rewinding move the position faster than real time, so they are not
            // interpolated as playing; the next poll corrects the position.
            isPlaying: text(7) == "playing",
            artworkURL: nil
        )
    }

    /// The script that returns the image data of the current track's first artwork, if the current track is
    /// still `trackId`. Returns `nil` for an ID this source did not produce.
    static func artworkScript(forTrackId trackId: String) -> String? {
        guard trackId.hasPrefix(trackIdPrefix) else { return nil }
        let persistentId = trackId.dropFirst(trackIdPrefix.count)
        // The ID is interpolated into the script, so accept only the hexadecimal string Music.app produces.
        guard !persistentId.isEmpty, persistentId.allSatisfy(\.isHexDigit) else { return nil }

        return """
        if application "Music" is running then
            tell application "Music"
                set t to current track
                if persistent ID of t is not "\(persistentId)" then return "TRACK_CHANGED"
                if (count of artworks of t) is 0 then return "NO_ARTWORK"
                return raw data of artwork 1 of t
            end tell
        else
            return "NOT_RUNNING"
        end if
        """
    }

    /// The image bytes from the artwork script's result, or `nil` for one of its text markers.
    /// Whether the bytes decode as an image is left to the artwork cache.
    static func parseArtworkData(_ result: NSAppleEventDescriptor) -> Data? {
        let textTypes: Set<DescType> = [typeUnicodeText, typeUTF8Text, typeChar]
        guard !textTypes.contains(result.descriptorType), result.descriptorType != typeType else { return nil }
        let data = result.data
        return data.isEmpty ? nil : data
    }
}
