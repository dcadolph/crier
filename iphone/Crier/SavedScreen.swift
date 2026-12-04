import SwiftUI

import CrierKit

// SavedScreen lists the saved stories, newest saved first. A swipe removes one, and a tap shows its coverage.
struct SavedScreen: View {
    // desk holds the app's state.
    let desk: Desk

    // body draws the list.
    var body: some View {
        NavigationStack {
            let entries = desk.saved.stories.map { desk.entry($0.headline) }
            List(desk.news.rows(entries)) { row in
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
            .navigationDestination(for: Entry.self) { entry in
                StoryScreen(desk: desk, entry: entry)
            }
        }
    }
}
