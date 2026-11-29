import SwiftUI

@main
struct LyrislandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // LSUIElement app — no main window, only the floating island + menu bar.
        // `App` still requires a scene, so this placeholder stands in for one.
        // AppDelegate owns the real settings and help windows, so the stock
        // Settings… and Help items are replaced with ones that open those.
        //
        // These items, and the replaced Quit item, have no key equivalents on
        // purpose. Their shortcuts are the in-app shortcuts the user sets in
        // Settings → Shortcuts (see `KeyboardShortcuts.Name.activeNames`), and
        // the shortcut recorder rejects any combination the main menu already
        // uses, so with ⌘Q here Quit could never be set back to ⌘Q.
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(String(localized: "menu.settings")) {
                    appDelegate.openSettings()
                }
            }
            CommandGroup(replacing: .appTermination) {
                Button(String(localized: "menu.app_quit")) {
                    NSApp.terminate(nil)
                }
            }
            CommandGroup(replacing: .help) {
                Button(String(localized: "menu.app_help")) {
                    appDelegate.openHelp()
                }
            }
        }
    }
}
