import Foundation

/// The music app Lyrisland follows. The user picks one in onboarding or in Settings → General.
enum PlayerKind: String, CaseIterable, Identifiable {
    case spotify
    case appleMusic

    /// The `UserDefaults` key that stores the chosen player's raw value.
    static let defaultsKey = "playerKind"

    var id: String {
        rawValue
    }

    /// The product name shown in the UI. Brand names are not translated.
    var displayName: String {
        switch self {
        case .spotify: "Spotify"
        case .appleMusic: "Apple Music"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .spotify: "com.spotify.client"
        case .appleMusic: "com.apple.Music"
        }
    }

    /// The name AppleScript addresses the app by, as in `tell application "Music"`.
    var scriptingName: String {
        switch self {
        case .spotify: "Spotify"
        case .appleMusic: "Music"
        }
    }

    func makeSource() -> any PlaybackSource {
        switch self {
        case .spotify: SpotifyPlaybackSource()
        case .appleMusic: AppleMusicPlaybackSource()
        }
    }

    /// The player stored under `defaultsKey`.
    ///
    /// Installs from before Apple Music support have no stored player and always followed Spotify,
    /// so a missing or unknown value means Spotify.
    static func stored(in defaults: UserDefaults = .standard) -> PlayerKind {
        defaults.string(forKey: defaultsKey).flatMap(PlayerKind.init(rawValue:)) ?? .spotify
    }

    /// The player onboarding preselects for a new user: Spotify if it is installed, otherwise Apple Music,
    /// which ships with macOS.
    static func onboardingDefault(spotifyInstalled: Bool) -> PlayerKind {
        spotifyInstalled ? .spotify : .appleMusic
    }
}
