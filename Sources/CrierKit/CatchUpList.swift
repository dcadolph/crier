#if os(macOS)
    import Accessibility
    import SwiftUI

    // CatchUpList is the Catch Up shelf on the Mac: what the list covers, the stories in one fixed order, and a last row
    // that ends it. Choosing a row dims it in place, since its coverage shows underneath.
    public struct CatchUpList: View {
        // news holds the headlines and how their last read went.
        let news: News
        // catchUp holds the list and what the reader has seen.
        let catchUp: CatchUp
        // selection is the chosen row's id.
        @Binding var selection: String?
        // theme colors the list, or nil for the system's own colors.
        let theme: BandTheme?
        // onOpen opens a headline.
        let onOpen: (Entry) -> Void
        // saved reports whether a headline is saved.
        let saved: (Entry) -> Bool
        // onSave saves a headline that is not saved and removes one that is.
        let onSave: (Entry) -> Void
        // onShelf shows another shelf.
        let onShelf: (Shelf) -> Void

        // contrast keeps seen rows readable when the reader asks for more contrast.
        @Environment(\.colorSchemeContrast) private var contrast

        // init builds a list.
        public init(
            news: News, catchUp: CatchUp, selection: Binding<String?>, theme: BandTheme? = nil,
            onOpen: @escaping (Entry) -> Void, saved: @escaping (Entry) -> Bool, onSave: @escaping (Entry) -> Void,
            onShelf: @escaping (Shelf) -> Void
        ) {
            self.news = news
            self.catchUp = catchUp
            _selection = selection
            self.theme = theme
            self.onOpen = onOpen
            self.saved = saved
            self.onSave = onSave
            self.onShelf = onShelf
        }

        // body draws the list, or what stands in its place.
        public var body: some View {
            Group {
                switch catchUp.stage(news) {
                case .list: stories
                case .done: done
                case .nothing: nothing
                case .reading: ProgressView("Reading the feeds")
                case .offline: offline
                case .unsure: unsure
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(TableTheme(theme: theme))
        }

        // stories draws the header over the rows and the end row.
        private var stories: some View {
            VStack(spacing: 0) {
                header
                Divider()
                List(selection: $selection) {
                    ForEach(catchUp.list) { find in
                        row(find)
                    }
                    end
                        .selectionDisabled()
                        .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .contextMenu(forSelectionType: String.self) { ids in
                    if let entry = entry(ids) {
                        Button("Open in Browser") { onOpen(entry) }
                        Button("Copy Link") { Stamp.copy(entry.headline.lead.link) }
                        Divider()
                        Button(SaveStar.action(saved: saved(entry))) { onSave(entry) }
                    }
                } primaryAction: { ids in
                    if let entry = entry(ids) {
                        onOpen(entry)
                    }
                }
            }
        }

        // entry returns the headline for a one-row selection.
        private func entry(_ ids: Set<String>) -> Entry? {
            guard ids.count == 1, let id = ids.first else {
                return nil
            }
            return catchUp.list.first { $0.id == id }?.row.entry
        }

        // header says what the list covers and offers what has come in since it was made.
        private var header: some View {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(CatchUpWords.header(count: catchUp.list.count, finished: catchUp.finished))
                        .fontWeight(.medium)
                    if let note = CatchUpWords.note(finished: catchUp.finished) {
                        Text(note)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if !catchUp.more.isEmpty {
                    Button(CatchUpWords.more(catchUp.more.count, "more", since: catchUp.asOf)) {
                        catchUp.addMore(news)
                    }
                    .help("Add them below the last story.")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
        }

        // row draws one story: why it is listed, or that it is major on a first visit, its topic, its title, and its
        // byline. A seen row dims, except the chosen one, which would be hard to read on the selection's color.
        private func row(_ find: Find) -> some View {
            let entry = find.row.entry
            let seen = catchUp.opened.contains(find.id)
            let first = catchUp.finished == nil
            let mark = first ? (entry.major ? "Major" : nil) : find.change.label
            let loud = !seen && (first || find.change == .major)
            let dim = seen && find.id != selection
            return HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        if let mark {
                            Text(mark.uppercased())
                                .fontWeight(.bold)
                                .foregroundStyle(
                                    loud ? AnyShapeStyle(theme?.accent ?? .red) : AnyShapeStyle(.secondary))
                        }
                        Text(find.row.label.uppercased())
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    Text(find.row.title)
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(find.row.byline())
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(dim ? (contrast == .increased ? 0.7 : 0.45) : 1)
                SaveStar(saved: saved(entry)) { onSave(entry) }
            }
            .padding(.vertical, 5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(CatchUpWords.spoken(find, seen: seen, first: first))
            .accessibilityAction(named: SaveStar.action(saved: saved(entry))) { onSave(entry) }
        }

        // end is the last row: how many more qualified, or that there are no more, and the button that finishes.
        private var end: some View {
            VStack(spacing: 10) {
                if catchUp.rest.isEmpty {
                    HStack(spacing: 4) {
                        Text("That's everything big. The rest is in")
                            .foregroundStyle(.secondary)
                        Button("All News") { onShelf(.all) }
                            .buttonStyle(.link)
                    }
                } else {
                    HStack(spacing: 8) {
                        Text(CatchUpWords.rest(catchUp.rest.count))
                            .foregroundStyle(.secondary)
                        Button("Show Them") { catchUp.showRest() }
                    }
                }
                Button("Caught Up", action: finish)
                    .buttonStyle(.borderedProminent)
                    .help("Mark everything listed as seen. Shift-Command-K does the same.")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }

        // finish marks the list as seen and says so aloud for VoiceOver.
        private func finish() {
            selection = nil
            catchUp.finish(news)
            AccessibilityNotification.Announcement("You're caught up.").post()
        }

        // done says the reader is caught up, offers what has come in since, and can take the press back.
        private var done: some View {
            ContentUnavailableView {
                Label("You're caught up.", systemImage: "checkmark.circle")
            } description: {
                Text(CatchUpWords.asOf(catchUp.finished))
            } actions: {
                if !catchUp.more.isEmpty {
                    Button(CatchUpWords.more(catchUp.more.count, "new", since: catchUp.finished)) {
                        catchUp.begin(news)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button("Show Them Again") { catchUp.undo() }
                Button("All News") { onShelf(.all) }
                    .buttonStyle(.link)
            }
        }

        // nothing says that no story qualifies.
        private var nothing: some View {
            ContentUnavailableView {
                Label(CatchUpWords.nothing(finished: catchUp.finished), systemImage: "checkmark.circle")
            } description: {
                Text("Smaller stories are in All News.")
            } actions: {
                Button("All News") { onShelf(.all) }
                    .buttonStyle(.link)
            }
        }

        // unsure says too many feeds failed to know what is new.
        private var unsure: some View {
            ContentUnavailableView {
                Label("Crier can't tell yet.", systemImage: "questionmark.circle")
            } description: {
                Text(CatchUpWords.unsure(failed: news.failures.count, of: news.lastReadCount))
            } actions: {
                retry
                Button("Show Feeds") { onShelf(.sources) }
            }
        }

        // offline says no feed answered, and why.
        private var offline: some View {
            ContentUnavailableView {
                Label("Crier can't reach the news.", systemImage: "wifi.slash")
            } description: {
                Text(news.failures.values.sorted().first ?? "")
            } actions: {
                retry
            }
        }

        // retry reads the feeds again.
        private var retry: some View {
            Button("Try Again") {
                Task { await news.refresh() }
            }
            .disabled(news.refreshing)
        }
    }
#endif
