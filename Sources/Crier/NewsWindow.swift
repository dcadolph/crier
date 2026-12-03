import AppKit
import SwiftUI

import CrierKit

// NewsWindow is Crier's own window: the news band on top, the sidebar of shelves on the left, and the chosen
// shelf on the right, which for news is the story table over the chosen story's coverage. It answers the menus'
// window actions while it is in front, as the window's delegate.
@MainActor
final class NewsWindow: NSObject, NSWindowDelegate, NSMenuItemValidation, WindowActions {
    // window is created on first open and reused.
    private var window: NSWindow?
    // store holds the live settings.
    private let store: SettingsStore
    // news holds the headlines.
    private let news: News
    // siren holds the warnings in force.
    private let siren: Siren
    // dock puts Crier in the Dock while the window is open.
    private let dock: DockSwitch
    // desk holds the window's shelf, search, chosen story, and table layout.
    let desk: NewsDesk

    // columnsKey is the user defaults key holding the story table's column layout.
    private static let columnsKey = "storyColumns"

    // savedFile is Application Support/Crier/saved.json in the reader's Library, which holds the saved stories.
    static var savedFile: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appending(path: "Crier/saved.json")
    }

    // init remembers what the window shows and puts back the table's column layout.
    init(store: SettingsStore, news: News, siren: Siren, dock: DockSwitch) {
        self.store = store
        self.news = news
        self.siren = siren
        self.dock = dock
        desk = NewsDesk(news: news, saved: SavedStories(file: Self.savedFile))
        if let data = UserDefaults.standard.data(forKey: Self.columnsKey),
            let columns = try? JSONDecoder().decode(TableColumnCustomization<StoryRow>.self, from: data)
        {
            desk.columns = columns
        }
        super.init()
    }

    // show opens the window and brings it to the front.
    func show() {
        if window == nil {
            let view = NewsWindowView(
                store: store, news: news, siren: siren, desk: desk, saveColumns: Self.saveColumns)
            let host = NSHostingController(rootView: view)
            host.sizingOptions = []
            let window = NSWindow(contentViewController: host)
            window.title = "Crier"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.contentMinSize = NSSize(width: 900, height: 600)
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 1240, height: 860))
            window.center()
            window.setFrameAutosaveName("CrierNews")
            window.delegate = self
            self.window = window
        }
        dock.opening()
        window?.makeKeyAndOrderFront(nil)
    }

    // saveColumns remembers the story table's column layout.
    private static func saveColumns(_ columns: TableColumnCustomization<StoryRow>) {
        if let data = try? JSONEncoder().encode(columns) {
            UserDefaults.standard.set(data, forKey: columnsKey)
        }
    }

    // shelves are every shelf the sidebar shows now.
    private var shelves: [Shelf] {
        Shelf.groups(settings: store.settings, warnings: !(siren.warnings + siren.notices).isEmpty)
            .flatMap(\.shelves)
    }

    // openInBrowser opens the chosen story in the browser.
    @objc func openInBrowser(_ sender: Any?) {
        if let entry = desk.chosen {
            NSWorkspace.shared.open(entry.headline.lead.link)
        }
    }

    // copyLink copies the chosen story's link.
    @objc func copyLink(_ sender: Any?) {
        if let entry = desk.chosen {
            Stamp.copy(entry.headline.lead.link)
        }
    }

    // saveStory saves the chosen story, or removes it from the saved stories when it is saved.
    @objc func saveStory(_ sender: Any?) {
        if let entry = desk.chosen {
            desk.toggleSaved(entry)
        }
    }

    // findStory shows a news shelf when a warning or feed shelf is up, then puts the cursor in the search field.
    @objc func findStory(_ sender: Any?) {
        if !desk.shelf.stories {
            desk.choose(.all)
        }
        desk.search()
    }

    // chooseShelf shows the shelf the menu item names.
    @objc func chooseShelf(_ sender: Any?) {
        let id = (sender as? NSMenuItem)?.representedObject as? String
        if let shelf = shelves.first(where: { $0.id == id }) {
            desk.choose(shelf)
        }
    }

    // toggleSidebar shows or hides the sidebar.
    @objc func toggleSidebar(_ sender: Any?) {
        desk.toggleSidebar()
    }

    // validateMenuItem dims the story actions while no story is chosen, checks the shelf on show, and names the
    // save and sidebar items for what they will do.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(openInBrowser(_:)), #selector(copyLink(_:)):
            return desk.chosen != nil
        case #selector(saveStory(_:)):
            menuItem.title = SaveStar.action(saved: desk.chosen.map(desk.isSaved) ?? false)
            return desk.chosen != nil
        case #selector(chooseShelf(_:)):
            menuItem.state = menuItem.representedObject as? String == desk.shelf.id ? .on : .off
            return true
        case #selector(toggleSidebar(_:)):
            menuItem.title = desk.sidebar == .detailOnly ? "Show Sidebar" : "Hide Sidebar"
            return true
        default:
            return true
        }
    }
}

// NewsWindowView lays out the band over the sidebar and the chosen shelf.
struct NewsWindowView: View {
    // store holds the live settings.
    let store: SettingsStore
    // news holds the headlines.
    let news: News
    // siren holds the warnings in force.
    let siren: Siren
    // desk holds the shelf, search, chosen story, and table layout.
    @Bindable var desk: NewsDesk
    // saveColumns remembers the story table's column layout.
    let saveColumns: (TableColumnCustomization<StoryRow>) -> Void

    // searching holds the cursor in the search field.
    @FocusState private var searching: Bool

    // bell is the app's bell cutout, drawn beside the band's wordmark.
    private static let bell = Bundle.main.image(forResource: "bell").map { Image(nsImage: $0) }

    // body draws the band over the split view.
    var body: some View {
        VStack(spacing: 0) {
            NewsBand(
                entries: news.entries, theme: store.drawn.theme, mark: Self.bell,
                rotation: .seconds(store.settings.rotationSeconds), speed: store.settings.speed
            )
            .padding(12)
            Divider()
            NavigationSplitView(columnVisibility: $desk.sidebar) {
                ShelfSidebar(
                    groups: Shelf.groups(settings: store.settings, warnings: !warnings.isEmpty),
                    selection: Binding(get: { desk.shelf }, set: { desk.choose($0) }), counts: count
                )
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 300)
            } detail: {
                shelf
            }
        }
        // The window draws its selection and sidebar icons in Crier's own gold, not the Mac's accent color.
        .tint(BandTheme.gold)
        .onChange(of: desk.searches) {
            searching = true
        }
        .onChange(of: desk.columns) {
            saveColumns(desk.columns)
        }
    }

    // warnings are the warnings and watches in force.
    private var warnings: [WeatherAlert] {
        siren.warnings + siren.notices
    }

    // shelf draws the chosen shelf: warnings, feed health, or the story table over the coverage pane.
    @ViewBuilder
    private var shelf: some View {
        let theme = store.drawn.theme
        switch desk.shelf {
        case .emergency:
            WarningList(alerts: warnings, theme: theme)
        case .sources:
            FeedHealthList(
                feeds: FeedHealth.list(store.settings.sources, failures: news.failures), updated: news.updated,
                theme: theme)
        default:
            VSplitView {
                VStack(spacing: 0) {
                    searchBar
                    if case .topic(let topic) = desk.shelf, store.settings.level(topic) == .majorOnly {
                        Text(
                            "\(topic.title) is set to Major only, so these stay out of the ticker until one is major. "
                                + "Change it in Settings under Sources."
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                    }
                    StoryTable(
                        rows: desk.rows, selection: $desk.selection, order: $desk.order, columns: $desk.columns,
                        theme: theme, onOpen: { NSWorkspace.shared.open($0.headline.lead.link) },
                        saved: desk.isSaved, onSave: desk.toggleSaved)
                }
                .frame(minHeight: 200, idealHeight: 340)
                coverage(theme)
                    .frame(minHeight: 160, idealHeight: 280)
            }
        }
    }

    // searchBar holds the search field and how many stories the shelf shows.
    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search titles and outlets", text: $desk.query)
                .textFieldStyle(.plain)
                .focused($searching)
                .onExitCommand { desk.query = "" }
            if !desk.query.isEmpty {
                Button {
                    desk.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Clear the search.")
            }
            Text(storyCount)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    // storyCount says how many stories the table shows.
    private var storyCount: String {
        let count = desk.rows.count
        return count == 1 ? "1 story" : "\(count) stories"
    }

    // coverage draws the chosen story's coverage, or a note asking for a choice.
    @ViewBuilder
    private func coverage(_ theme: BandTheme?) -> some View {
        if let entry = desk.chosen {
            CoverageView(
                entry: entry, theme: theme, saved: desk.isSaved(entry), onSave: { desk.toggleSaved(entry) })
        } else {
            Text("Choose a story to see every outlet carrying it.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // count gives a shelf's sidebar badge: its stories, the warnings in force, or the failed feeds.
    private func count(_ shelf: Shelf) -> Int? {
        switch shelf {
        case .emergency: warnings.count
        case .sources: news.failures.count
        default: desk.rows(for: shelf).count
        }
    }
}
