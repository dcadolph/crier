import Observation
import SwiftUI

// NewsDesk holds what a news window shows: the shelf chosen in the sidebar, the search, the chosen story, and how
// the story table is sorted and laid out.
@MainActor
@Observable
public final class NewsDesk {
    // shelf is the sidebar's choice.
    public var shelf = Shelf.all
    // query filters the story table by title and outlet.
    public var query = ""
    // selection is the chosen story's id.
    public var selection: String?
    // order sorts the story table. It starts in the news's own order.
    public var order = [KeyPathComparator(\StoryRow.rank)]
    // columns holds the story table's column widths, order, and hidden columns.
    public var columns = TableColumnCustomization<StoryRow>()
    // sidebar shows or hides the sidebar.
    public var sidebar = NavigationSplitViewVisibility.all
    // searches counts requests to put the cursor in the search field, so a view can follow them.
    public private(set) var searches = 0

    // news holds the headlines.
    public let news: News

    // init builds a desk over the news.
    public init(news: News) {
        self.news = news
    }

    // rows are the chosen shelf's headlines that match the search, in the news's own order.
    public var rows: [StoryRow] {
        news.rows(for: shelf).filter { $0.matches(query) }
    }

    // chosen is the chosen story while it is still on the shelf, whether or not the search shows it.
    public var chosen: Entry? {
        guard let selection else {
            return nil
        }
        return news.rows(for: shelf).first { $0.id == selection }?.entry
    }

    // choose shows a shelf and clears the chosen story when the new shelf does not hold it.
    public func choose(_ shelf: Shelf) {
        self.shelf = shelf
        if chosen == nil {
            selection = nil
        }
    }

    // search asks the window to put the cursor in the search field.
    public func search() {
        searches += 1
    }

    // toggleSidebar shows the sidebar when it is hidden and hides it when it shows.
    public func toggleSidebar() {
        sidebar = sidebar == .detailOnly ? .all : .detailOnly
    }
}

// ShelfSidebar lists a news window's shelves in titled sections, each with how many stories it holds.
public struct ShelfSidebar: View {
    // groups are the sidebar's sections.
    let groups: [ShelfGroup]
    // counts gives a shelf's badge, or nil for none.
    let counts: (Shelf) -> Int?
    // selection is the chosen shelf.
    @Binding var selection: Shelf

    // init builds a sidebar.
    public init(groups: [ShelfGroup], selection: Binding<Shelf>, counts: @escaping (Shelf) -> Int?) {
        self.groups = groups
        _selection = selection
        self.counts = counts
    }

    // body draws the sections.
    public var body: some View {
        List(selection: Binding<Shelf?>(get: { selection }, set: { if let shelf = $0 { selection = shelf } })) {
            ForEach(groups) { group in
                Section(group.title) {
                    ForEach(group.shelves) { shelf in
                        Label(shelf.title, systemImage: shelf.symbol)
                            .foregroundStyle(shelf == .emergency ? Color.red : Color.primary)
                            .badge(counts(shelf) ?? 0)
                            .tag(shelf)
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }
}
