import Foundation
import KeyboardShortcuts

/// Clears the global ⌘L that Lyrisland 0.7.3 and earlier stored for Show/Hide Lyrics.
///
/// Those versions shipped ⌘L as the default global hotkey, which took it away
/// from every other app (it focuses the address bar in browsers).
/// KeyboardShortcuts writes a name's default into user defaults the first time
/// the name is created, so every existing install has ⌘L stored, and removing
/// the default in code alone would never reach those users.
///
/// Settings, Help and Quit need no migration: their stored combinations are kept
/// and simply become in-app shortcuts.
///
/// Instead of deleting the entry, the migration stores KeyboardShortcuts' own
/// "disabled" marker (`false`), which reads as no shortcut. An older build
/// launched afterwards then finds an entry and does not seed ⌘L again.
///
/// The migration runs once. A user who sets ⌘L again afterwards keeps it.
enum LegacyShortcutMigration {
    static let completedKey = "legacyToggleLyricsDefaultCleared"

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

        // Absent or already disabled reads as nil, and gets the marker too, so
        // an older build can't seed ⌘L into an install that never stored it.
        let toggleName = KeyboardShortcuts.Name.toggleLyrics.rawValue
        let stored = storedShortcut(named: toggleName, in: defaults)
        if stored == nil || stored == legacyToggleLyricsDefault {
            defaults.set(false, forKey: storageKey(for: toggleName))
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
