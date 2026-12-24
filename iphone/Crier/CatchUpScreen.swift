import Accessibility
import SwiftUI

import CrierKit

// CatchUpScreen is the Catch Up shelf: what the list covers, the stories in one fixed order, and a last row that ends
// it. Opening a story dims its row in place, and so does a swipe left.
struct CatchUpScreen: View {
    // desk holds the app's state.
    @Bindable var desk: Desk

    // body draws the list, or what stands in its place.
    var body: some View {
        let stage = desk.catchUp.stage(desk.news)
        List(selection: $desk.selected) {
            if stage == .list {
                Section {
                    ForEach(desk.catchUp.list) { find in
                        row(find)
                    }
                    end
                        .listRowSeparator(.hidden)
                        .themedRow()
                } header: {
                    header
                }
            }
        }
        .listStyle(.plain)
        .themed(desk.settings.theme)
        .overlay {
            switch stage {
            case .list: EmptyView()
            case .done: done
            case .nothing: nothing
            case .reading: ProgressView("Reading the feeds")
            case .offline: offline
            case .unsure: unsure
            }
        }
    }

    // row draws one story with a swipe right to save it and a swipe left to mark it seen.
    private func row(_ find: Find) -> some View {
        let headline = find.row.entry.headline
        let seen = desk.catchUp.opened.contains(find.id)
        let first = desk.catchUp.finished == nil
        return NavigationLink(value: find.row.entry) {
            StoryCell(row: find.row, change: first ? nil : find.change, seen: seen)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(CatchUpWords.spoken(find, seen: seen, first: first))
        .swipeActions(edge: .leading) {
            SaveButton(desk: desk, headline: headline)
        }
        .swipeActions(edge: .trailing) {
            if !seen {
                Button {
                    desk.catchUp.see(headline)
                } label: {
                    Label("Seen", systemImage: "checkmark")
                }
                .tint(.gray)
            }
        }
        .themedRow()
    }

    // header says what the list covers and offers what has come in since it was made.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(CatchUpWords.header(count: desk.catchUp.list.count, finished: desk.catchUp.finished))
            if let note = CatchUpWords.note(finished: desk.catchUp.finished) {
                Text(note)
            }
            if !desk.catchUp.more.isEmpty {
                Button(CatchUpWords.more(desk.catchUp.more.count, "more", since: desk.catchUp.asOf)) {
                    desk.catchUp.addMore(desk.news)
                }
                .font(.footnote.weight(.semibold))
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .textCase(nil)
    }

    // end is the last row: how many more qualified, or that there are no more, and the button that finishes.
    private var end: some View {
        VStack(spacing: 12) {
            if desk.catchUp.rest.isEmpty {
                Text("That's everything big. The rest is in All News.")
                    .foregroundStyle(.secondary)
                Button("All News") { desk.shelf = .all }
                    .buttonStyle(.borderless)
            } else {
                Text(CatchUpWords.rest(desk.catchUp.rest.count))
                    .foregroundStyle(.secondary)
                Button("Show Them") { desk.catchUp.showRest() }
                    .buttonStyle(.borderless)
            }
            Button {
                desk.selected = nil
                desk.catchUp.finish(desk.news)
                AccessibilityNotification.Announcement("You're caught up.").post()
            } label: {
                Text("Caught Up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    // done says the reader is caught up, offers what has come in since, and can take the press back.
    private var done: some View {
        ContentUnavailableView {
            Label("You're caught up.", systemImage: "checkmark.circle")
        } description: {
            Text(CatchUpWords.asOf(desk.catchUp.finished))
        } actions: {
            if !desk.catchUp.more.isEmpty {
                Button(CatchUpWords.more(desk.catchUp.more.count, "new", since: desk.catchUp.finished)) {
                    desk.catchUp.begin(desk.news)
                }
                .buttonStyle(.borderedProminent)
            }
            Button("Show Them Again") { desk.catchUp.undo() }
        }
    }

    // nothing says that no story qualifies.
    private var nothing: some View {
        ContentUnavailableView {
            Label(CatchUpWords.nothing(finished: desk.catchUp.finished), systemImage: "checkmark.circle")
        } description: {
            Text("Smaller stories are in All News.")
        } actions: {
            Button("All News") { desk.shelf = .all }
        }
    }

    // unsure says too many feeds failed to know what is new.
    private var unsure: some View {
        ContentUnavailableView {
            Label("Crier can't tell yet.", systemImage: "questionmark.circle")
        } description: {
            Text(CatchUpWords.unsure(failed: desk.news.failures.count, of: desk.news.lastReadCount))
        } actions: {
            retry
        }
    }

    // offline says no feed answered, and why.
    private var offline: some View {
        ContentUnavailableView {
            Label("Crier can't reach the news.", systemImage: "wifi.slash")
        } description: {
            Text(desk.news.failures.values.sorted().first ?? "")
        } actions: {
            retry
        }
    }

    // retry reads the feeds again.
    private var retry: some View {
        Button("Try Again") {
            Task { await desk.news.refresh() }
        }
        .disabled(desk.news.refreshing)
    }
}
