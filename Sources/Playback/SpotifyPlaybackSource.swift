import Foundation

/// Reads Spotify playback state using AppleScript (low-latency, no auth needed).
struct SpotifyPlaybackSource: PlaybackSource {
    let player = PlayerKind.spotify

    private static let script = """
    if application "Spotify" is running then
        tell application "Spotify"
            set trackId to id of current track
            set trackName to name of current track
            set trackArtist to artist of current track
            set trackAlbum to album of current track
            set trackDuration to duration of current track
            set playerPos to player position
            set playerState to player state as string
            set artURL to artwork url of current track
            return {trackId, trackName, trackArtist, trackAlbum, trackDuration, playerPos, playerState, artURL}
        end tell
    else
        return "NOT_RUNNING"
    end if
    """

    func fetchPlaybackState() async -> PlaybackState? {
        await AppleScriptRunner.run(Self.script, parse: Self.parsePlaybackState)
    }

    /// Spotify reports an artwork URL in its playback state instead.
    func fetchArtworkData(forTrackId _: String) async -> Data? {
        nil
    }

    // MARK: - Playback Controls

    func playPause() async {
        await AppleScriptRunner.tell(player, "playpause")
    }

    func nextTrack() async {
        await AppleScriptRunner.tell(player, "next track")
    }

    func previousTrack() async {
        await AppleScriptRunner.tell(player, "previous track")
    }

    /// Builds a playback state from the list the script returns.
    ///
    /// The script returns typed values instead of one joined string. `as string` formats numbers for the user's
    /// region: a comma decimal separator (`288,351`), native digits such as Arabic-Indic numerals, or a localized
    /// exponent marker on long tracks. A separator inside a title would also split the fields wrongly.
    ///
    /// Returns `nil` for anything other than the playback list, such as the `"NOT_RUNNING"` text.
    static func parsePlaybackState(_ result: NSAppleEventDescriptor) -> PlaybackState? {
        guard result.descriptorType == typeAEList, result.numberOfItems >= 7,
              let trackId = result.atIndex(1)?.stringValue
        else { return nil }

        func text(_ index: Int) -> String? {
            result.atIndex(index)?.stringValue
        }

        // `doubleValue` reads both AppleScript integers and reals; `int32Value` would truncate a real.
        let durationMs = (result.atIndex(5)?.doubleValue).flatMap { Int(exactly: $0.rounded()) } ?? 0

        return PlaybackState(
            trackId: trackId,
            title: text(2) ?? "",
            artist: text(3) ?? "",
            album: text(4) ?? "",
            durationMs: durationMs,
            position: result.atIndex(6)?.doubleValue ?? 0,
            isPlaying: text(7) == "playing",
            artworkURL: text(8)
        )
    }
}
