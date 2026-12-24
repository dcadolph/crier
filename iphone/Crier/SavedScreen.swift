import SwiftUI

import CrierKit

// SavedScreen lists the saved stories, newest saved first. A swipe removes one, and a tap shows its coverage.
struct SavedScreen: View {
    // desk holds the app's state.
    let desk: Desk

    // selected is the story whose coverage shows beside the list on iPad, or pushed over it on iPhone.
    @State private var selected: Entry?
    // column keeps the list in front on iPhone until a story is picked.
    @State private var column = NavigationSplitViewColumn.sidebar
    // visibility keeps the list beside the story on iPad, held upright too.
    @State private var visibility = NavigationSplitViewVisibility.all

    // body draws the list, with the picked story beside it on iPad.
    var body: some View {
        NavigationSplitView(columnVisibility: $visibility, preferredCompactColumn: $column) {
            let entries = desk.saved.stories.map { desk.entry($0.headline) }
            List(desk.news.rows(entries), selection: $selected) { row in
                NavigationLink(value: row.entry) {
                    StoryCell(row: row)
                }
                .themedRow()
                .swipeActions {
                    Button(role: .destructive) {
                        desk.saved.remove(row.entry.headline)
                    } label: {
                        Label("Remove", systemImage: "star.slash")
                    }
                }
            }
            .listStyle(.plain)
            .themed(desk.settings.theme)
            .overlay {
                if entries.isEmpty {
                    ContentUnavailableView(
                        "No Saved Stories", systemImage: "star",
                        description: Text("Swipe right on a story, or tap its star, to keep it here."))
                }
            }
            .navigationTitle("Saved")
            .onChange(of: selected) {
                if let selected {
                    desk.catchUp.see(selected.headline)
                }
            }
        } detail: {
            StoryDetail(desk: desk, entry: selected)
        }
    }
}
