import AppKit
import KeyboardShortcuts

/// Wires the app's shortcuts to their actions and keeps exactly the hotkeys
/// that `KeyboardShortcuts.Name.activeNames` allows registered as Lyrisland
/// becomes active, resigns active, or opens its status item menu.
@MainActor
final class ShortcutRegistrar: NSObject {
    /// Set while the status item menu is open. See `activeNames`.
    var isMenuOpen = false {
        didSet { updateRegisteredShortcuts() }
    }

    init(actions: [KeyboardShortcuts.Name: () -> Void]) {
        super.init()

        for (name, action) in actions {
            let isInApp = KeyboardShortcuts.Name.inAppNames.contains(name)
            KeyboardShortcuts.onKeyUp(for: name) {
                // An in-app shortcut that shares its combination with a global
                // one stays registered while another app is in front, through
                // the global hotkey, and would fire along with it.
                if isInApp, !NSApp.isActive { return }
                action()
            }
        }

        for notification in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(updateRegisteredShortcuts),
                name: notification,
                object: nil
            )
        }
        updateRegisteredShortcuts()
    }

    @objc private func updateRegisteredShortcuts() {
        let active = KeyboardShortcuts.Name.activeNames(appIsActive: NSApp.isActive, menuIsOpen: isMenuOpen)
        // Disable before enabling: names with the same combination share one
        // hotkey, so disabling an inactive name also drops an active name that
        // shares it, and enabling afterwards brings that one back.
        KeyboardShortcuts.disable(KeyboardShortcuts.Name.allCases.filter { !active.contains($0) })
        KeyboardShortcuts.enable(active)
    }
}
