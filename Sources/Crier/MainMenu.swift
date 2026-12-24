import AppKit

import CrierKit

// WindowActions names what Crier's window does from the menus. The window answers them while it is in front, and
// the menu items stay dimmed while it is not.
@MainActor
@objc protocol WindowActions {
    // openInBrowser opens the chosen story in the browser.
    func openInBrowser(_ sender: Any?)
    // copyLink copies the chosen story's link.
    func copyLink(_ sender: Any?)
    // saveStory saves the chosen story, or removes it from the saved stories when it is saved.
    func saveStory(_ sender: Any?)
    // finishCatchUp marks everything in Catch Up as seen.
    func finishCatchUp(_ sender: Any?)
    // findStory puts the cursor in the search field.
    func findStory(_ sender: Any?)
    // chooseShelf shows the shelf whose id the menu item carries.
    func chooseShelf(_ sender: Any?)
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
    // view is the View menu, rebuilt when the shelves change.
    private let view = NSMenu(title: "View")

    // helpPage is the page Crier Help opens.
    static let helpPage = URL(string: "https://github.com/dcadolph/crier#readme")!

    // init remembers what the menus act on.
    init(store: SettingsStore, news: News, openNews: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.store = store
        self.news = news
        self.openNews = openNews
        self.openSettings = openSettings
    }

    // install makes the menus the app's main menu. Crier's windows never take tabs, so AppKit adds no tab items to
    // the View menu.
    func install() {
        NSWindow.allowsAutomaticWindowTabbing = false
        let services = NSMenu(title: "Services")
        let window = windowMenu()
        let help = helpMenu()
        let bar = NSMenu()
        refreshShelves()
        for menu in [appMenu(services: services), fileMenu(), editMenu(), view, window, help] {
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

    // fileMenu holds Refresh, the chosen story's actions, Caught Up, and Close. The window names Save Story for what it will
    // do.
    private func fileMenu() -> NSMenu {
        let menu = NSMenu(title: "File")
        menu.addItem(own("Refresh Now", #selector(refreshChosen), key: "r"))
        menu.addItem(.separator())
        menu.addItem(item("Open in Browser", #selector(WindowActions.openInBrowser(_:)), key: "o", target: nil))
        menu.addItem(
            item(
                "Copy Link", #selector(WindowActions.copyLink(_:)), key: "c", modifiers: [.command, .shift],
                target: nil))
        menu.addItem(item("Save Story", #selector(WindowActions.saveStory(_:)), key: "d", target: nil))
        menu.addItem(
            item(
                "Caught Up", #selector(WindowActions.finishCatchUp(_:)), key: "k", modifiers: [.command, .shift],
                target: nil))
        menu.addItem(.separator())
        menu.addItem(item("Close", #selector(NSWindow.performClose(_:)), key: "w", target: nil))
        return menu
    }

    // editMenu holds the standard editing commands and Find, which puts the cursor in the window's search field.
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
        menu.addItem(item("Find…", #selector(WindowActions.findStory(_:)), key: "f", target: nil))
        return menu
    }

    // refreshShelves rebuilds the View menu: the ticker switch, the sidebar, a shortcut to every news shelf the
    // sidebar shows, Command-1 through Command-9 for the first nine, and full screen. Settings changes call it, since
    // topics turned off and follows leave the sidebar.
    func refreshShelves() {
        let menu = view
        menu.removeAllItems()
        menu.addItem(own("Show Ticker", #selector(tickerChosen), key: "t"))
        menu.addItem(
            item(
                "Show Sidebar", #selector(NSSplitViewController.toggleSidebar(_:)), key: "s",
                modifiers: [.command, .control], target: nil))
        menu.addItem(.separator())
        let shelves = Shelf.groups(settings: store.settings, warnings: false, catchUp: true, history: true)
            .flatMap(\.shelves).filter(\.stories)
        for (index, shelf) in shelves.enumerated() {
            let key = index < 9 ? "\(index + 1)" : ""
            let shortcut = item(shelf.title, #selector(WindowActions.chooseShelf(_:)), key: key, target: nil)
            shortcut.representedObject = shelf.id
            menu.addItem(shortcut)
        }
        menu.addItem(.separator())
        menu.addItem(
            item(
                "Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), key: "f",
                modifiers: [.command, .control], target: nil))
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
