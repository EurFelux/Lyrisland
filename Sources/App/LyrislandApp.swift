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
        // These key equivalents (and the stock ⌘Q) only fire while Lyrisland is
        // the active app, i.e. while one of its windows is in front. They must
        // never be global hotkeys, which would take them from every other app.
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(String(localized: "menu.settings")) {
                    appDelegate.openSettings()
                }
                .keyboardShortcut(",")
            }
            CommandGroup(replacing: .help) {
                Button(String(localized: "menu.app_help")) {
                    appDelegate.openHelp()
                }
                .keyboardShortcut("?")
            }
        }
    }
}
