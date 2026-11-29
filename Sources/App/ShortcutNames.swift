import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Global hotkey that shows or hides the island from any app.
    ///
    /// It has no default: a global hotkey takes its combination away from every
    /// other app, so the user picks one that nothing else on their system uses.
    /// Settings, Help and Quit are not global hotkeys at all; they are fixed menu
    /// key equivalents that only work while Lyrisland is the active app or its
    /// menu bar menu is open.
    static let toggleLyrics = Self("toggleLyrics")
}
