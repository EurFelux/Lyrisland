import Foundation

/// A snapshot of the player's state, read by one poll.
struct PlaybackState {
    /// Unique across players, since it keys the lyrics and artwork caches.
    let trackId: String
    let title: String
    let artist: String
    let album: String
    let durationMs: Int
    let position: TimeInterval // seconds
    let isPlaying: Bool
    /// The cover image's URL, for players that report one. Others provide the image through
    /// `PlaybackSource.fetchArtworkData(forTrackId:)`.
    let artworkURL: String?

    /// The metadata lyrics providers search by.
    var track: TrackInfo {
        TrackInfo(id: trackId, title: title, artist: artist, album: album, durationMs: durationMs)
    }
}

/// A music app Lyrisland reads playback from and sends playback commands to.
protocol PlaybackSource: Sendable {
    var player: PlayerKind { get }

    /// The current state, or `nil` when the app is not running or has no current track.
    func fetchPlaybackState() async -> PlaybackState?

    /// The cover image of the track `trackId`, if it is still the current track, for players that
    /// report no artwork URL. Returns `nil` for players that do.
    func fetchArtworkData(forTrackId trackId: String) async -> Data?

    func playPause() async
    func nextTrack() async
    func previousTrack() async
}
