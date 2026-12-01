import AppKit

import CrierKit

// StoryActions names what the main window does with the story it has chosen. A window that has a story chosen
// answers them, and the menu items stay dimmed until one does.
@MainActor
@objc protocol StoryActions {
    // openInBrowser opens the chosen story in the browser.
    func openInBrowser(_ sender: Any?)
    // copyLink copies the chosen story's link.
    func copyLink(_ sender: Any?)
}

// MainMenu builds the menus Crier shows in the menu bar while it is in the Dock: Crier, File, Edit, View, Window,
// and Help. The menus stay installed while Crier is only in the menu bar, so editing keys keep working in its
// windows there too.
@MainActor
final class MainMenu: NSObject, NSMenuItemValidation {
    // store holds the live settings.
    private let store: SettingsStore
    // news holds the headlines.
    private let news: News
    // openNews opens Crier's window.
    private let openNews: () -> Void
    // openSettings opens the settings window.
    private let openSettings: () -> Void

    // helpPage is the page Crier Help opens.
    static let helpPage = URL(string: "https://github.com/dcadolph/crier#readme")!

    // init remembers what the menus act on.
    init(store: SettingsStore, news: News, openNews: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.store = store
        self.news = news
        self.openNews = openNews
        self.openSettings = openSettings
    }

    // install makes the menus the app's main menu.
    func install() {
        let services = NSMenu(title: "Services")
        let window = windowMenu()
        let help = helpMenu()
        let bar = NSMenu()
        for menu in [appMenu(services: services), fileMenu(), editMenu(), viewMenu(), window, help] {
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            bar.addItem(item)
        }
        NSApp.mainMenu = bar
        NSApp.servicesMenu = services
        NSApp.windowsMenu = window
        NSApp.helpMenu = help
    }

    // appMenu holds About, Settings, Services, hiding, and Quit.
    private func appMenu(services: NSMenu) -> NSMenu {
        let menu = NSMenu(title: "Crier")
        menu.addItem(item("About Crier", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), target: NSApp))
        menu.addItem(.separator())
        menu.addItem(own("Settings…", #selector(settingsChosen), key: ","))
        menu.addItem(.separator())
        let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        servicesItem.submenu = services
        menu.addItem(servicesItem)
        menu.addItem(.separator())
        menu.addItem(item("Hide Crier", #selector(NSApplication.hide(_:)), key: "h", target: NSApp))
        menu.addItem(
            item(
                "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), key: "h",
                modifiers: [.command, .option], target: NSApp))
        menu.addItem(item("Show All", #selector(NSApplication.unhideAllApplications(_:)), target: NSApp))
        menu.addItem(.separator())
        menu.addItem(item("Quit Crier", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
        return menu
    }

    // fileMenu holds Refresh, the chosen story's actions, and Close.
    private func fileMenu() -> NSMenu {
        let menu = NSMenu(title: "File")
        menu.addItem(own("Refresh Now", #selector(refreshChosen), key: "r"))
        menu.addItem(.separator())
        menu.addItem(item("Open in Browser", #selector(StoryActions.openInBrowser(_:)), key: "o", target: nil))
        menu.addItem(
            item(
                "Copy Link", #selector(StoryActions.copyLink(_:)), key: "c", modifiers: [.command, .shift],
                target: nil))
        menu.addItem(.separator())
        menu.addItem(item("Close", #selector(NSWindow.performClose(_:)), key: "w", target: nil))
        return menu
    }

    // editMenu holds the standard editing commands and Find, which the window's text fields answer.
    private func editMenu() -> NSMenu {
        let menu = NSMenu(title: "Edit")
        menu.addItem(item("Undo", Selector(("undo:")), key: "z", target: nil))
        menu.addItem(item("Redo", Selector(("redo:")), key: "z", modifiers: [.command, .shift], target: nil))
        menu.addItem(.separator())
        menu.addItem(item("Cut", #selector(NSText.cut(_:)), key: "x", target: nil))
        menu.addItem(item("Copy", #selector(NSText.copy(_:)), key: "c", target: nil))
        menu.addItem(item("Paste", #selector(NSText.paste(_:)), key: "v", target: nil))
        menu.addItem(item("Select All", #selector(NSText.selectAll(_:)), key: "a", target: nil))
        menu.addItem(.separator())
        let find = item("Find…", #selector(NSResponder.performTextFinderAction(_:)), key: "f", target: nil)
        find.tag = NSTextFinder.Action.showFindInterface.rawValue
        menu.addItem(find)
        return menu
    }

    // viewMenu holds the ticker switch, the sidebar, and full screen.
    private func viewMenu() -> NSMenu {
        let menu = NSMenu(title: "View")
        menu.addItem(own("Show Ticker", #selector(tickerChosen), key: "t"))
        menu.addItem(
            item(
                "Show Sidebar", #selector(NSSplitViewController.toggleSidebar(_:)), key: "s",
                modifiers: [.command, .control], target: nil))
        menu.addItem(.separator())
        menu.addItem(
            item(
                "Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), key: "f",
                modifiers: [.command, .control], target: nil))
        return menu
    }

    // windowMenu holds the standard window commands and a way back to Crier's window. AppKit lists the open
    // windows below them.
    private func windowMenu() -> NSMenu {
        let menu = NSMenu(title: "Window")
        menu.addItem(item("Minimize", #selector(NSWindow.performMiniaturize(_:)), key: "m", target: nil))
        menu.addItem(item("Zoom", #selector(NSWindow.performZoom(_:)), target: nil))
        menu.addItem(.separator())
        menu.addItem(own("Crier", #selector(newsChosen), key: "0"))
        menu.addItem(.separator())
        menu.addItem(item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)), target: NSApp))
        return menu
    }

    // helpMenu opens the README, which explains every setting.
    private func helpMenu() -> NSMenu {
        let menu = NSMenu(title: "Help")
        menu.addItem(own("Crier Help", #selector(helpChosen), key: "?"))
        return menu
    }

    // item builds a menu item aimed at target. A nil target sends it down the responder chain to the window in
    // front.
    private func item(
        _ title: String, _ action: Selector, key: String = "", modifiers: NSEvent.ModifierFlags = .command,
        target: AnyObject?
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        return item
    }

    // own builds a menu item that the menu itself answers.
    private func own(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        item(title, action, key: key, target: self)
    }

    // validateMenuItem dims Refresh while the news is being read and checks Show Ticker while the ticker shows.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(refreshChosen):
            return !news.refreshing
        case #selector(tickerChosen):
            menuItem.state = store.settings.tickerOn ? .on : .off
            return true
        default:
            return true
        }
    }

    // settingsChosen opens the settings window.
    @objc private func settingsChosen() {
        openSettings()
    }

    // refreshChosen reads the feeds at once.
    @objc private func refreshChosen() {
        Task {
            await news.refresh()
        }
    }

    // tickerChosen shows or hides the ticker.
    @objc private func tickerChosen() {
        store.settings.tickerOn.toggle()
    }

    // newsChosen opens Crier's window.
    @objc private func newsChosen() {
        openNews()
    }

    // helpChosen opens the README in the browser.
    @objc private func helpChosen() {
        NSWorkspace.shared.open(Self.helpPage)
    }
}
