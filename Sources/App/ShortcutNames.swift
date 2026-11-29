import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    // MARK: Global — work from any app

    /// Has no default: a global hotkey takes its combination away from every
    /// other app, so the user picks one that nothing else on their system uses.
    ///
    /// Existing installs still have one: 0.4.0 through 0.7.3 shipped ⌘L as the
    /// default, KeyboardShortcuts stored it in user defaults when the name was
    /// first created, and only the stored value is read. So those installs keep
    /// ⌘L, or whatever they changed it to, until Reset All to Defaults clears it.
    static let toggleLyrics = Self("toggleLyrics")

    // MARK: In-app — only while Lyrisland is the active app

    static let openSettings = Self("openSettings", default: .init(.comma, modifiers: .command))
    static let openHelp = Self("openHelp", default: .init(.slash, modifiers: [.command, .shift]))
    static let quitApp = Self("quitApp", default: .init(.q, modifiers: .command))

    static let globalNames: [Self] = [.toggleLyrics]
    static let inAppNames: [Self] = [.openSettings, .openHelp, .quitApp]
    static let allCases: [Self] = globalNames + inAppNames

    /// The names whose hotkeys should be registered right now.
    ///
    /// KeyboardShortcuts only offers global hotkeys, so in-app shortcuts are
    /// hotkeys that are registered only while Lyrisland is the active app.
    /// Registered any longer, they would take ⌘, ⌘Q and the like away from the
    /// app the user is in. While the status item menu is open nothing is
    /// registered and the menu's own key equivalents take over.
    static func activeNames(appIsActive: Bool, menuIsOpen: Bool) -> [Self] {
        if menuIsOpen { return [] }
        return appIsActive ? allCases : globalNames
    }
}
