import AppKit
import Combine
import Foundation
import SwiftUI

/// Tracks the overall app readiness state for onboarding and status display.
@MainActor
final class AppState: ObservableObject {
    enum PlayerStatus: Equatable {
        case notInstalled
        case notRunning
        case running
    }

    enum PermissionStatus: Equatable {
        case unknown
        case granted
        case denied
    }

    @Published private(set) var playerStatus: PlayerStatus = .notRunning
    @Published var player: PlayerKind {
        didSet { UserDefaults.standard.set(player.rawValue, forKey: PlayerKind.defaultsKey) }
    }

    @Published private(set) var permissionStatus: PermissionStatus = .unknown
    @Published var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") }
    }

    @Published var dualLineMode: Bool {
        didSet { UserDefaults.standard.set(dualLineMode, forKey: "dualLineMode") }
    }

    @Published var showArtwork: Bool {
        didSet { UserDefaults.standard.set(showArtwork, forKey: "showArtwork") }
    }

    @Published var lyricsAlignment: String {
        didSet { UserDefaults.standard.set(lyricsAlignment, forKey: "lyricsAlignment") }
    }

    @Published var backgroundStyle: BackgroundStyle {
        didSet { UserDefaults.standard.set(backgroundStyle.rawValue, forKey: "backgroundStyle") }
    }

    @Published var rootFontSize: Double {
        didSet { UserDefaults.standard.set(rootFontSize, forKey: "rootFontSize") }
    }

    /// Hex string for the user's custom solid background color (e.g. "#141414").
    @Published var solidColorHex: String {
        didSet { UserDefaults.standard.set(solidColorHex, forKey: "solidColorHex") }
    }

    /// Resolved SwiftUI Color from the stored hex string.
    var solidColor: Color {
        Color(hex: solidColorHex) ?? Color(white: 0.08)
    }

    private var defaultsObserver: AnyCancellable?

    init() {
        hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
        player = PlayerKind.stored()
        dualLineMode = UserDefaults.standard.bool(forKey: "dualLineMode")
        // Default to true for new installs (key absent returns false, so use register)
        UserDefaults.standard.register(defaults: [
            "showArtwork": true,
            "lyricsAlignment": "center",
            "backgroundStyle": "solid",
            "solidColorHex": "#141414",
            "rootFontSize": 16.0,
        ])
        showArtwork = UserDefaults.standard.bool(forKey: "showArtwork")
        lyricsAlignment = UserDefaults.standard.string(forKey: "lyricsAlignment") ?? "center"
        backgroundStyle = BackgroundStyle(rawValue: UserDefaults.standard.string(forKey: "backgroundStyle") ?? "solid") ?? .solid
        solidColorHex = UserDefaults.standard.string(forKey: "solidColorHex") ?? "#141414"
        let storedFontSize = UserDefaults.standard.double(forKey: "rootFontSize")
        rootFontSize = storedFontSize > 0 ? storedFontSize : 16.0

        // Sync changes from @AppStorage (Settings window) back to @Published properties
        defaultsObserver = NotificationCenter.default
            .publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                let newDualLine = UserDefaults.standard.bool(forKey: "dualLineMode")
                let newShowArtwork = UserDefaults.standard.bool(forKey: "showArtwork")
                let newAlignment = UserDefaults.standard.string(forKey: "lyricsAlignment") ?? "center"
                let newBgStyle = BackgroundStyle(rawValue: UserDefaults.standard.string(forKey: "backgroundStyle") ?? "solid") ?? .solid
                if dualLineMode != newDualLine { dualLineMode = newDualLine }
                if showArtwork != newShowArtwork { showArtwork = newShowArtwork }
                if lyricsAlignment != newAlignment { lyricsAlignment = newAlignment }
                if backgroundStyle != newBgStyle { backgroundStyle = newBgStyle }
                let newSolidHex = UserDefaults.standard.string(forKey: "solidColorHex") ?? "#141414"
                if solidColorHex != newSolidHex { solidColorHex = newSolidHex }
                let newPlayer = PlayerKind.stored()
                if player != newPlayer { player = newPlayer }
                let newFontSize = UserDefaults.standard.double(forKey: "rootFontSize")
                let resolvedFontSize = newFontSize > 0 ? newFontSize : 16.0
                if rootFontSize != resolvedFontSize { rootFontSize = resolvedFontSize }
            }
    }

    /// Whether the current background is perceptually light enough to require dark text.
    /// Uses W3C relative luminance with a WCAG-derived crossover threshold (~0.179).
    var isLightBackground: Bool {
        switch backgroundStyle {
        case .solid:
            solidColor.relativeLuminance > 0.179
        case .vibrancy:
            // VisualEffectBackground forces .darkAqua appearance — always dark
            false
        case .albumGradient:
            // ColorExtractor caps brightness at 0.35 — always dark
            false
        case .animatedGradient:
            // Hardcoded brightness 0.13–0.17 — always dark
            false
        }
    }

    /// Base text color adapted to the current background luminance.
    var contentColor: Color {
        isLightBackground ? .black : .white
    }

    var resolvedLyricsAlignment: Alignment {
        switch lyricsAlignment {
        case "center": .center
        case "right": .trailing
        default: .leading
        }
    }

    var resolvedHorizontalAlignment: HorizontalAlignment {
        switch lyricsAlignment {
        case "center": .center
        case "right": .trailing
        default: .leading
        }
    }

    // MARK: - Player Checks

    func isInstalled(_ player: PlayerKind) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.bundleIdentifier) != nil
    }

    func isRunning(_ player: PlayerKind) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleIdentifier).first != nil
    }

    /// Attempt an AppleScript call to test permission. Updates status.
    func checkPermission() {
        let testScript = """
        tell application "System Events"
            return name of first process whose bundle identifier is "\(player.bundleIdentifier)"
        end tell
        """
        guard let script = NSAppleScript(source: testScript) else {
            permissionStatus = .denied
            return
        }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        permissionStatus = (error == nil) ? .granted : .unknown
    }

    /// Refresh all status checks for the chosen player.
    func refresh() {
        if !isInstalled(player) {
            playerStatus = .notInstalled
        } else if isRunning(player) {
            playerStatus = .running
        } else {
            playerStatus = .notRunning
        }
        checkPermission()
    }
}
