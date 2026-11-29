import Foundation
import KeyboardShortcuts

/// Clears the global hotkeys stored by Lyrisland 0.7.3 and earlier.
///
/// Those versions shipped ⌘L (Show/Hide Lyrics), ⌘, (Settings), ⇧⌘/ (Help) and
/// ⌘Q (Quit) as default global hotkeys, which took those shortcuts away from
/// every other app. KeyboardShortcuts writes a name's default into user defaults
/// the first time the name is created, so every existing install has them stored
/// and changing the defaults in code alone would never reach those users.
///
/// The migration runs once. A user who sets ⌘L again afterwards keeps it.
enum LegacyShortcutMigration {
    static let completedKey = "legacyGlobalShortcutsMigrated"

    /// Names whose commands are now fixed menu key equivalents instead of hotkeys.
    static let retiredNames = ["openSettings", "openHelp", "quitApp"]

    /// The old default of `.toggleLyrics`. Any other stored combination was
    /// chosen by the user and is kept.
    static let legacyToggleLyricsDefault = KeyboardShortcuts.Shortcut(.l, modifiers: .command)

    /// KeyboardShortcuts keys each name as this prefix plus the name. The
    /// package keeps the prefix private, so `LegacyShortcutMigrationTests` pins it.
    private static let storagePrefix = "KeyboardShortcuts_"

    /// Must run before anything registers a handler for `.toggleLyrics`, so the
    /// old hotkey is never registered with the system.
    static func run(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: completedKey) else { return }

        for name in retiredNames {
            defaults.removeObject(forKey: storageKey(for: name))
        }

        let toggleName = KeyboardShortcuts.Name.toggleLyrics.rawValue
        if storedShortcut(named: toggleName, in: defaults) == legacyToggleLyricsDefault {
            defaults.removeObject(forKey: storageKey(for: toggleName))
        }

        defaults.set(true, forKey: completedKey)
    }

    /// Reads a shortcut in the format KeyboardShortcuts stores it: the shortcut's
    /// JSON encoding as a string.
    static func storedShortcut(named name: String, in defaults: UserDefaults) -> KeyboardShortcuts.Shortcut? {
        guard let data = defaults.string(forKey: storageKey(for: name))?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(KeyboardShortcuts.Shortcut.self, from: data)
    }

    static func storageKey(for name: String) -> String {
        storagePrefix + name
    }
}
