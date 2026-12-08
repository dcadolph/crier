import SwiftUI

import CrierKit

// NewsScreen lists one shelf of the news, picked from a menu: all of it, the major stories, a topic, or a
// follow. A pull reads the feeds again, a swipe saves a story, and a tap shows its coverage.
struct NewsScreen: View {
    // desk holds the app's state.
    let desk: Desk

    // shelf is the slice of the news shown.
    @State private var shelf = Shelf.all
    // query filters the rows by title, outlet, or topic.
    @State private var query = ""
    // selected is the story whose coverage shows beside the list on iPad, or pushed over it on iPhone.
    @State private var selected: Entry?
    // column keeps the list in front on iPhone until a story is picked.
    @State private var column = NavigationSplitViewColumn.sidebar
    // visibility keeps the list beside the story on iPad, held upright too.
    @State private var visibility = NavigationSplitViewVisibility.all

    // body draws the list under the shelf menu, with the picked story beside it on iPad.
    var body: some View {
        NavigationSplitView(columnVisibility: $visibility, preferredCompactColumn: $column) {
            let rows = desk.news.rows(for: shelf).filter { $0.matches(query) }
            List(selection: $selected) {
                Section {
                    ForEach(rows) { row in
                        NavigationLink(value: row.entry) {
                            StoryCell(row: row)
                        }
                        .swipeActions(edge: .leading) {
                            SaveButton(desk: desk, headline: row.entry.headline)
                        }
                        .themedRow()
                    }
                } header: {
                    Updated(desk: desk)
                }
            }
            .listStyle(.plain)
            .themed(desk.settings.theme)
            .overlay {
                if rows.isEmpty {
                    empty
                }
            }
            .navigationTitle(shelf.title)
            .searchable(text: $query, prompt: "Search headlines")
            .refreshable {
                await desk.news.refresh()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    shelfMenu
                }
            }
        } detail: {
            StoryDetail(desk: desk, entry: selected)
        }
    }

    // shelves are the shelves the menu offers: the news, the topics not turned off, and the follows.
    private var shelves: [ShelfGroup] {
        Shelf.groups(settings: desk.settings, warnings: false).compactMap { group in
            let kept = group.shelves.filter { ![.saved, .sources, .emergency].contains($0) }
            return kept.isEmpty ? nil : ShelfGroup(title: group.title, shelves: kept)
        }
    }

    // shelfMenu picks the shelf.
    private var shelfMenu: some View {
        Menu {
            ForEach(shelves) { group in
                Section(group.title) {
                    ForEach(group.shelves) { choice in
                        Button {
                            shelf = choice
                        } label: {
                            Label(choice.title, systemImage: choice.symbol)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("Topics")
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
            }
        }
        .accessibilityLabel("Choose a shelf")
    }

    // empty says why the list has nothing in it.
    @ViewBuilder private var empty: some View {
        if !query.isEmpty {
            ContentUnavailableView.search(text: query)
        } else if desk.news.refreshing || desk.news.updated == nil {
            ProgressView("Reading the feeds")
        } else if shelf == .major {
            ContentUnavailableView(
                "No Major Stories", systemImage: "flame",
                description: Text("A story is major once \(desk.settings.alerts.minOutlets) outlets carry it."))
        } else if desk.news.unreachable {
            ContentUnavailableView(
                "Crier Could Not Reach the News", systemImage: "wifi.slash",
                description: Text(desk.news.failures.values.sorted().first ?? "Pull down to try again."))
        } else {
            ContentUnavailableView(
                "Nothing Here Yet", systemImage: "newspaper",
                description: Text("Pull down to read the feeds again."))
        }
    }
}

// StoryCell draws one headline in a list: its marks, its title, and its lead outlet, outlet count, and time.
struct StoryCell: View {
    // row is the headline shown.
    let row: StoryRow

    // theme is the reader's colors, or nil for the system's own.
    @Environment(\.crierTheme) private var theme

    // body draws the cell.
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if row.entry.major {
                    Text("MAJOR")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(theme?.accent ?? .red)
                }
                Text(row.label.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(row.title)
                .font(.system(.body, design: .serif).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(Self.byline(row))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    // byline names the lead outlet, how many outlets carry the story, and when it last moved.
    static func byline(_ row: StoryRow, now: Date = Date()) -> String {
        var parts = [row.source, row.outlets == 1 ? "1 outlet" : "\(row.outlets) outlets"]
        if row.moved != .distantPast {
            parts.append(Stamp.clock(row.moved, now: now))
        }
        return parts.joined(separator: " · ")
    }
}

// Updated says when the feeds were last read, or that they are being read now.
struct Updated: View {
    // desk holds the app's state.
    let desk: Desk

    // body draws the line.
    var body: some View {
        Group {
            if desk.news.refreshing, desk.news.updated != nil {
                Text("Reading the feeds…")
            } else if let updated = desk.news.updated {
                Text("Updated \(Stamp.clock(updated, now: Date()))")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

// SaveButton saves a headline or removes it from the saved stories.
struct SaveButton: View {
    // desk holds the app's state.
    let desk: Desk
    // headline is the event saved or removed.
    let headline: Headline

    // body draws the button.
    var body: some View {
        let saved = desk.saved.contains(headline)
        Button {
            desk.saved.toggle(headline)
        } label: {
            Label(saved ? "Remove" : "Save", systemImage: saved ? "star.slash" : "star")
        }
        .tint(.yellow)
    }
}
