import SwiftUI

import CrierKit

// NewsScreen lists one shelf of the news, picked from a menu: Catch Up, all of it, the major stories, the past week, a
// topic, or a follow. A pull reads the feeds again, a swipe saves a story, and a tap shows its coverage.
struct NewsScreen: View {
    // desk holds the app's state.
    @Bindable var desk: Desk

    // column keeps the list in front on iPhone until a story is picked.
    @State private var column = NavigationSplitViewColumn.sidebar
    // visibility keeps the list beside the story on iPad, held upright too.
    @State private var visibility = NavigationSplitViewVisibility.all

    // body draws the list under the shelf menu, with the picked story beside it on iPad.
    var body: some View {
        NavigationSplitView(columnVisibility: $visibility, preferredCompactColumn: $column) {
            Group {
                if desk.shelf == .catchUp {
                    CatchUpScreen(desk: desk)
                } else {
                    stories
                }
            }
            .navigationTitle(desk.shelf.title)
            .refreshable {
                await desk.news.refresh()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    shelfMenu
                }
            }
        } detail: {
            StoryDetail(desk: desk, entry: desk.selected)
        }
    }

    // stories lists the shelf's headlines that match the search.
    private var stories: some View {
        let rows = desk.rows(for: desk.shelf).filter { $0.matches(desk.query) }
        return List(selection: $desk.selected) {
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
        .searchable(text: $desk.query, prompt: "Search headlines")
    }

    // shelves are the shelves the menu offers: Catch Up, the news, the past week, the topics not turned off, and the follows.
    private var shelves: [ShelfGroup] {
        Shelf.groups(settings: desk.settings, warnings: false, catchUp: true, history: true).compactMap { group in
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
                            desk.shelf = choice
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
        if !desk.query.isEmpty {
            ContentUnavailableView.search(text: desk.query)
        } else if desk.news.refreshing || desk.news.updated == nil {
            ProgressView("Reading the feeds")
        } else if desk.shelf == .major {
            ContentUnavailableView(
                "No Major Stories", systemImage: "flame",
                description: Text(
                    "A story is major once \(desk.settings.alerts.minOutlets) outlets report it themselves."))
        } else if desk.shelf == .history {
            ContentUnavailableView(
                "Nothing Kept Yet", systemImage: "clock.arrow.circlepath",
                description: Text("Crier keeps stories that three or more outlets carry for a week."))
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
    // change is why Catch Up lists the story, which takes the place of the major mark, or nil elsewhere.
    var change: Change?
    // seen dims a story the reader has already opened in Catch Up.
    var seen = false

    // theme is the reader's colors, or nil for the system's own.
    @Environment(\.crierTheme) private var theme
    // contrast keeps seen stories readable when the reader asks for more contrast.
    @Environment(\.colorSchemeContrast) private var contrast
    // size puts the mark on its own line at the largest text sizes.
    @Environment(\.dynamicTypeSize) private var size

    // body draws the cell.
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            let marks =
                size.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
            marks {
                if let mark {
                    Text(mark.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(loud ? AnyShapeStyle(theme?.accent ?? .red) : AnyShapeStyle(.secondary))
                }
                Text(row.label.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(row.title)
                .font(.system(.body, design: .serif).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(row.byline())
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .opacity(seen ? (contrast == .increased ? 0.7 : 0.45) : 1)
    }

    // mark is the word before the topic: why Catch Up lists the story, or that it is major.
    private var mark: String? {
        change?.label ?? (row.entry.major ? "Major" : nil)
    }

    // loud draws the mark in the accent color, for a major story that is not yet seen.
    private var loud: Bool {
        !seen && (change.map { $0 == .major } ?? row.entry.major)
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
