import AppKit

// DockSwitch puts Crier in the Dock, the app switcher, and the menu bar's app menus while one of its windows is open,
// and keeps it a menu bar accessory the rest of the time. The Keep in Dock setting holds it in the Dock always.
@MainActor
final class DockSwitch: NSObject {
    // store holds the live settings.
    private let store: SettingsStore

    // init watches every window close, since closing the last Crier window takes Crier out of the Dock.
    init(store: SettingsStore) {
        self.store = store
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
    }

    // policy returns where Crier shows: in the Dock while the reader keeps it there or any window is open, else
    // only in the menu bar.
    static func policy(keepInDock: Bool, windows: Int) -> NSApplication.ActivationPolicy {
        keepInDock || windows > 0 ? .regular : .accessory
    }

    // counts reports whether a window holds Crier in the Dock: a titled window on show or in the Dock minimized.
    // Panels never do, so the ticker, the color picker, and the About panel leave the Dock alone.
    static func counts(_ window: NSWindow) -> Bool {
        !(window is NSPanel) && window.styleMask.contains(.titled) && (window.isVisible || window.isMiniaturized)
    }

    // opening puts Crier in the Dock and brings it to the front, for a window about to show. The switch comes
    // before the activation, so the app menus show at once.
    func opening() {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate()
    }

    // update sets where Crier shows for the windows open now, leaving out one that is closing. Leaving the Dock
    // while in front hides Crier, which brings the next app forward with its menus. The ticker panels never hide.
    func update(closing: NSWindow? = nil) {
        let open = NSApp.windows.filter { $0 !== closing && Self.counts($0) }.count
        let policy = Self.policy(keepInDock: store.settings.keepInDock, windows: open)
        guard NSApp.activationPolicy() != policy else {
            return
        }
        NSApp.setActivationPolicy(policy)
        if policy == .accessory, NSApp.isActive {
            NSApp.hide(nil)
        }
    }

    // windowWillClose updates where Crier shows once the closing window is gone.
    @objc private func windowWillClose(_ notification: Notification) {
        update(closing: notification.object as? NSWindow)
    }
}
