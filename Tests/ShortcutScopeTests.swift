import KeyboardShortcuts
@testable import Lyrisland
import Testing

struct ShortcutScopeTests {
    private typealias Name = KeyboardShortcuts.Name

    @Test("Show/Hide Lyrics is the only global shortcut, and it has no default")
    func globalShortcuts() {
        #expect(Name.globalNames == [.toggleLyrics])
        #expect(Name.toggleLyrics.defaultShortcut == nil)
    }

    @Test("Settings, Help and Quit keep the defaults earlier versions stored")
    func inAppDefaults() {
        #expect(Name.inAppNames == [.openSettings, .openHelp, .quitApp])
        #expect(Name.openSettings.defaultShortcut == .init(.comma, modifiers: .command))
        #expect(Name.openHelp.defaultShortcut == .init(.slash, modifiers: [.command, .shift]))
        #expect(Name.quitApp.defaultShortcut == .init(.q, modifiers: .command))
    }

    @Test("Only global shortcuts are registered while another app is in front")
    func inactiveApp() {
        #expect(Name.activeNames(appIsActive: false, menuIsOpen: false) == Name.globalNames)
    }

    @Test("Every shortcut is registered while Lyrisland is in front")
    func activeApp() {
        #expect(Set(Name.activeNames(appIsActive: true, menuIsOpen: false)) == Set(Name.allCases))
    }

    @Test("Nothing is registered while the status item menu is open")
    func menuOpen() {
        #expect(Name.activeNames(appIsActive: true, menuIsOpen: true).isEmpty)
        #expect(Name.activeNames(appIsActive: false, menuIsOpen: true).isEmpty)
    }
}
