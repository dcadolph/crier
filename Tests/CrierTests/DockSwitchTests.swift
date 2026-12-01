import AppKit
import Testing

@testable import Crier

// DockSwitchTests covers when Crier shows in the Dock and which windows hold it there.
@MainActor
struct DockSwitchTests {
    // policy keeps Crier in the Dock while the reader asks or a window is open, and in the menu bar otherwise.
    @Test func policy() {
        #expect(DockSwitch.policy(keepInDock: false, windows: 0) == .accessory)
        #expect(DockSwitch.policy(keepInDock: false, windows: 1) == .regular)
        #expect(DockSwitch.policy(keepInDock: false, windows: 2) == .regular)
        #expect(DockSwitch.policy(keepInDock: true, windows: 0) == .regular)
        #expect(DockSwitch.policy(keepInDock: true, windows: 1) == .regular)
    }

    // window builds an offscreen window of the given style that is never shown.
    private func window(_ style: NSWindow.StyleMask) -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: style, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    // hiddenWindowsDoNotCount leaves out a titled window that is not on show or minimized.
    @Test func hiddenWindowsDoNotCount() {
        #expect(!DockSwitch.counts(window([.titled, .closable])))
    }

    // panelsNeverCount leaves out panels and untitled windows even while they show, as the ticker is both.
    @Test func panelsNeverCount() {
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        panel.orderFrontRegardless()
        #expect(!DockSwitch.counts(panel))
        panel.orderOut(nil)
        let bare = window([.borderless])
        bare.orderFrontRegardless()
        #expect(!DockSwitch.counts(bare))
        bare.orderOut(nil)
    }

    // shownWindowsCount holds Crier in the Dock while a titled window is on show.
    @Test func shownWindowsCount() {
        let shown = window([.titled, .closable])
        shown.orderFrontRegardless()
        #expect(DockSwitch.counts(shown))
        shown.orderOut(nil)
        #expect(!DockSwitch.counts(shown))
    }
}
