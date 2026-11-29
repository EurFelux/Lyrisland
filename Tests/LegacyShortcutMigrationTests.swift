import Foundation
import KeyboardShortcuts
@testable import Lyrisland
import Testing

struct LegacyShortcutMigrationTests {
    private typealias Shortcut = KeyboardShortcuts.Shortcut

    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "test-\(UUID().uuidString)")!
    }

    /// Stores `shortcut` the way KeyboardShortcuts does (pinned by `readsLibraryStorageFormat`).
    private func store(_ shortcut: Shortcut, as name: String, in defaults: UserDefaults) throws {
        let json = try #require(String(data: JSONEncoder().encode(shortcut), encoding: .utf8))
        defaults.set(json, forKey: LegacyShortcutMigration.storageKey(for: name))
    }

    /// Defaults every 0.7.3 install has stored.
    private func storeLegacyDefaults(in defaults: UserDefaults) throws {
        try store(Shortcut(.l, modifiers: .command), as: "toggleLyrics", in: defaults)
        try store(Shortcut(.comma, modifiers: .command), as: "openSettings", in: defaults)
        try store(Shortcut(.slash, modifiers: [.command, .shift]), as: "openHelp", in: defaults)
        try store(Shortcut(.q, modifiers: .command), as: "quitApp", in: defaults)
    }

    @Test("Show/Hide Lyrics has no default global shortcut")
    func toggleLyricsHasNoDefault() {
        #expect(KeyboardShortcuts.Name.toggleLyrics.defaultShortcut == nil)
    }

    @Test("Clears the old ⌘L default and the retired Settings, Help and Quit shortcuts")
    func clearsLegacyDefaults() throws {
        let defaults = makeDefaults()
        try storeLegacyDefaults(in: defaults)

        LegacyShortcutMigration.run(defaults: defaults)

        for name in ["toggleLyrics"] + LegacyShortcutMigration.retiredNames {
            #expect(defaults.object(forKey: LegacyShortcutMigration.storageKey(for: name)) == nil, "\(name) was kept")
        }
        #expect(defaults.bool(forKey: LegacyShortcutMigration.completedKey))
    }

    @Test("Keeps a Show/Hide Lyrics shortcut the user chose")
    func keepsCustomToggleShortcut() throws {
        let defaults = makeDefaults()
        let custom = Shortcut(.l, modifiers: [.command, .option, .control])
        try storeLegacyDefaults(in: defaults)
        try store(custom, as: "toggleLyrics", in: defaults)

        LegacyShortcutMigration.run(defaults: defaults)

        #expect(LegacyShortcutMigration.storedShortcut(named: "toggleLyrics", in: defaults) == custom)
    }

    @Test("Runs once, so ⌘L chosen again afterwards is kept")
    func runsOnce() throws {
        let defaults = makeDefaults()
        LegacyShortcutMigration.run(defaults: defaults)
        try store(Shortcut(.l, modifiers: .command), as: "toggleLyrics", in: defaults)

        LegacyShortcutMigration.run(defaults: defaults)

        #expect(LegacyShortcutMigration.storedShortcut(named: "toggleLyrics", in: defaults) == Shortcut(.l, modifiers: .command))
    }

    /// The migration reads KeyboardShortcuts' private storage directly, so this
    /// fails if a package update changes the key or the encoding.
    @Test("Reads shortcuts where and how KeyboardShortcuts stores them")
    @MainActor
    func readsLibraryStorageFormat() {
        let name = KeyboardShortcuts.Name("legacyShortcutMigrationContractTest")
        // An unlikely combination: storing a shortcut also registers it as a global hotkey.
        let shortcut = Shortcut(.f19, modifiers: [.command, .option, .control, .shift])
        defer { KeyboardShortcuts.setShortcut(nil, for: name) }

        KeyboardShortcuts.setShortcut(shortcut, for: name)

        #expect(LegacyShortcutMigration.storedShortcut(named: name.rawValue, in: .standard) == shortcut)
    }
}
