import Foundation
@testable import Lyrisland
import Testing

struct PlayerKindTests {
    /// A throwaway defaults domain, so the tests never touch the app's own settings.
    private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let suiteName = "PlayerKindTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try body(defaults)
    }

    @Test("An install from before Apple Music support keeps following Spotify")
    func missingValueMeansSpotify() {
        withDefaults { defaults in
            #expect(PlayerKind.stored(in: defaults) == .spotify)
        }
    }

    @Test("Reads the stored player", arguments: PlayerKind.allCases)
    func readsStoredPlayer(player: PlayerKind) {
        withDefaults { defaults in
            defaults.set(player.rawValue, forKey: PlayerKind.defaultsKey)
            #expect(PlayerKind.stored(in: defaults) == player)
        }
    }

    @Test("Falls back to Spotify for an unknown stored value")
    func unknownValueMeansSpotify() {
        withDefaults { defaults in
            defaults.set("winamp", forKey: PlayerKind.defaultsKey)
            #expect(PlayerKind.stored(in: defaults) == .spotify)
        }
    }

    @Test("Onboarding preselects Spotify only when it is installed")
    func onboardingDefault() {
        #expect(PlayerKind.onboardingDefault(spotifyInstalled: true) == .spotify)
        #expect(PlayerKind.onboardingDefault(spotifyInstalled: false) == .appleMusic)
    }

    @Test("Each player makes a source for itself", arguments: PlayerKind.allCases)
    func makesOwnSource(player: PlayerKind) {
        #expect(player.makeSource().player == player)
    }

    @Test("Players address different apps")
    func distinctApps() {
        #expect(Set(PlayerKind.allCases.map(\.bundleIdentifier)).count == PlayerKind.allCases.count)
        #expect(Set(PlayerKind.allCases.map(\.scriptingName)).count == PlayerKind.allCases.count)
    }
}
