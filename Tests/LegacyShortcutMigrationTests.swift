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

    private func isDisabledMarker(_ name: String, in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: LegacyShortcutMigration.storageKey(for: name)) as? Bool == false
    }

    @Test("Replaces the old global ⌘L for Show/Hide Lyrics with the disabled marker")
    func clearsLegacyToggleDefault() throws {
        let defaults = makeDefaults()
        try store(Shortcut(.l, modifiers: .command), as: "toggleLyrics", in: defaults)

        LegacyShortcutMigration.run(defaults: defaults)

        #expect(LegacyShortcutMigration.storedShortcut(named: "toggleLyrics", in: defaults) == nil)
        #expect(isDisabledMarker("toggleLyrics", in: defaults))
        #expect(defaults.bool(forKey: LegacyShortcutMigration.completedKey))
    }

    @Test("Marks an unset Show/Hide Lyrics as disabled, so an older build can't seed ⌘L")
    func marksUnsetToggleDisabled() {
        let defaults = makeDefaults()

        LegacyShortcutMigration.run(defaults: defaults)

        #expect(isDisabledMarker("toggleLyrics", in: defaults))
    }

    @Test("Keeps a Show/Hide Lyrics shortcut the user chose")
    func keepsCustomToggleShortcut() throws {
        let defaults = makeDefaults()
        let custom = Shortcut(.l, modifiers: [.command, .option, .control])
        try store(custom, as: "toggleLyrics", in: defaults)

        LegacyShortcutMigration.run(defaults: defaults)

        #expect(LegacyShortcutMigration.storedShortcut(named: "toggleLyrics", in: defaults) == custom)
    }

    @Test("Keeps Settings, Help and Quit, which become in-app shortcuts")
    func keepsInAppShortcuts() throws {
        let defaults = makeDefaults()
        let stored: [String: Shortcut] = [
            "openSettings": Shortcut(.comma, modifiers: .command),
            "openHelp": Shortcut(.h, modifiers: [.command, .option]),
            "quitApp": Shortcut(.q, modifiers: .command),
        ]
        for (name, shortcut) in stored {
            try store(shortcut, as: name, in: defaults)
        }

        LegacyShortcutMigration.run(defaults: defaults)

        for (name, shortcut) in stored {
            #expect(LegacyShortcutMigration.storedShortcut(named: name, in: defaults) == shortcut, "\(name) changed")
        }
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

    /// The migration relies on KeyboardShortcuts reading `false` as "no shortcut"
    /// and not seeding a name's default over it.
    @Test("KeyboardShortcuts treats the disabled marker as no shortcut and keeps it")
    @MainActor
    func disabledMarkerBlocksDefault() {
        let rawName = "legacyShortcutMigrationDisabledContractTest"
        let key = LegacyShortcutMigration.storageKey(for: rawName)
        defer { UserDefaults.standard.removeObject(forKey: key) }
        UserDefaults.standard.set(false, forKey: key)

        let name = KeyboardShortcuts.Name(rawName, default: Shortcut(.f19, modifiers: [.command, .option, .control, .shift]))

        #expect(KeyboardShortcuts.getShortcut(for: name) == nil)
        #expect(UserDefaults.standard.object(forKey: key) as? Bool == false)
    }
}
