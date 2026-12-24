import SwiftUI

import CrierKit

// SettingsScreen holds the reader's choices: how much of each topic, what to follow, what counts as major, and which
// feeds to read.
struct SettingsScreen: View {
    // desk holds the app's state.
    @Bindable var desk: Desk

    // adding shows the sheet that adds a follow.
    @State private var adding = false

    // body draws the form.
    var body: some View {
        NavigationStack {
            Form {
                colors
                topics
                follows
                major
                Section {
                    NavigationLink("Feeds") {
                        SourcesScreen(desk: desk)
                    }
                    Link("Crier on the web", destination: URL(string: "https://douglasadolph.com/crier/")!)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Version \(Self.version)")
                        if let note = WidgetRead.load(Store.shared()) {
                            Text(Self.widgetLine(note))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $adding) {
                AddFollow { follow in
                    desk.settings.follows.append(follow)
                }
            }
        }
    }

    // version is the app's version and build.
    static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    // widgetLine says how the widget's last read of the feeds went.
    static func widgetLine(_ note: WidgetRead) -> String {
        let time = note.date.formatted(date: .omitted, time: .shortened)
        if note.stopped {
            return "Widget stopped at \(note.read) of \(note.feeds) feeds to stay inside its memory, at \(time)."
        }
        if note.read < note.feeds {
            return "Widget read \(note.read) of \(note.feeds) feeds at \(time)."
        }
        return "Widget read all \(note.feeds) feeds at \(time)."
    }

    // colors picks the colors of the news lists and story pages.
    private var colors: some View {
        Section {
            Picker("Colors", selection: $desk.settings.look) {
                ForEach(Look.allCases, id: \.self) { look in
                    Text(look.title).tag(look)
                }
            }
            ColorSample(theme: desk.settings.theme)
            if desk.settings.look == .custom {
                ColorPicker("Background", selection: color(\.background), supportsOpacity: false)
                ColorPicker("Text", selection: color(\.text), supportsOpacity: false)
                ColorPicker("Major stories", selection: color(\.accent), supportsOpacity: false)
            }
        } header: {
            Text("Colors")
        } footer: {
            Text("Match follows light and dark mode. Ink and Paper stay fixed. My colors uses your own.")
        }
    }

    // color binds one of the reader's own colors.
    private func color(_ path: WritableKeyPath<CustomLook, StoredColor>) -> Binding<Color> {
        Binding(
            get: { desk.settings.customLook[keyPath: path].color },
            set: { desk.settings.customLook[keyPath: path] = StoredColor($0) })
    }

    // topics sets how much of each topic the reader wants.
    private var topics: some View {
        Section {
            ForEach(Topic.choosable, id: \.self) { topic in
                Picker(selection: level(topic)) {
                    ForEach(Interest.allCases, id: \.self) { level in
                        Text(level.title).tag(level)
                    }
                } label: {
                    Label(topic.title, systemImage: topic.symbol)
                }
            }
        } header: {
            Text("Topics")
        } footer: {
            Text("Major only keeps a topic out of the list until a story is major. Off stops reading its feeds.")
        }
    }

    // level binds one topic's interest.
    private func level(_ topic: Topic) -> Binding<Interest> {
        Binding(
            get: { desk.settings.level(topic) },
            set: { desk.settings.interest[topic] = $0 })
    }

    // follows lists the teams and subjects followed, with a way to add and remove them.
    private var follows: some View {
        Section {
            ForEach(desk.settings.follows) { follow in
                VStack(alignment: .leading, spacing: 2) {
                    Text(follow.name)
                    Text(follow.query)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .onDelete { desk.settings.follows.remove(atOffsets: $0) }
            Button("Add a Follow", systemImage: "plus") {
                adding = true
            }
        } header: {
            Text("Following")
        } footer: {
            Text("A follow searches Google News for its words and lists what it finds under its name.")
        }
    }

    // major sets how many outlets make a story major, which marks it in red and puts it on the Major shelf, and whether
    // the app opens on Catch Up.
    private var major: some View {
        Section {
            Stepper(value: $desk.settings.alerts.minOutlets, in: 2...20) {
                LabeledContent("Major at", value: "\(desk.settings.alerts.minOutlets) outlets")
            }
            Toggle("Open on Catch Up", isOn: $desk.settings.openOnCatchUp)
        } header: {
            Text("Major Stories")
        } footer: {
            Text(
                "A story is major when that many outlets report it themselves. Reprints of the same story count once. "
                    + "After two hours away, Crier opens on what is new or bigger since you last caught up.\n\n"
                    + "Crier on iPhone sends no alerts, since iOS does not let it check the news often enough to alert on "
                    + "time. Crier on the Mac alerts on major stories.")
        }
    }
}

// AddFollow asks for a follow's name and search words.
struct AddFollow: View {
    // onAdd takes the new follow.
    let onAdd: (Follow) -> Void

    // name is the label shown before the follow's headlines.
    @State private var name = ""
    // query is the Google News search.
    @State private var query = ""
    // dismiss closes the sheet.
    @Environment(\.dismiss) private var dismiss

    // body draws the form.
    var body: some View {
        NavigationStack {
            Form {
                TextField("Name, like Austin FC", text: $name)
                TextField("Search words, like \"Austin FC\"", text: $query)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
            .navigationTitle("Add a Follow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onAdd(Follow(name: Self.trim(name), query: Self.trim(query)))
                        dismiss()
                    }
                    .disabled(Self.trim(name).isEmpty || Self.trim(query).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    // trim drops the spaces around a field's text.
    static func trim(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces)
    }
}

// SourcesScreen lists every feed Crier reads, how its last read went, and a switch for each catalog feed.
struct SourcesScreen: View {
    // desk holds the app's state.
    @Bindable var desk: Desk

    // body draws the list, grouped by topic.
    var body: some View {
        List {
            ForEach(Topic.allCases, id: \.self) { topic in
                let feeds = Source.catalog.filter { $0.topic == topic }
                if !feeds.isEmpty {
                    Section(topic.title) {
                        ForEach(feeds) { feed in
                            Toggle(isOn: reading(feed)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(feed.name)
                                    if let failure = desk.news.failures[feed.id] {
                                        Text(failure)
                                            .font(.caption)
                                            .foregroundStyle(.red)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Feeds")
    }

    // reading binds whether a catalog feed is read.
    private func reading(_ feed: Source) -> Binding<Bool> {
        Binding(
            get: { !desk.settings.disabledSources.contains(feed.id) },
            set: { on in
                if on {
                    desk.settings.disabledSources.remove(feed.id)
                } else {
                    desk.settings.disabledSources.insert(feed.id)
                }
            })
    }
}

// ColorSample shows a story drawn in the chosen colors.
struct ColorSample: View {
    // theme is the colors shown, or nil for the system's own.
    let theme: BandTheme?

    // scheme picks the default colors when no theme is chosen.
    @Environment(\.colorScheme) private var scheme

    // body draws the sample.
    var body: some View {
        let theme = theme ?? (scheme == .dark ? .dark : .light)
        VStack(alignment: .leading, spacing: 3) {
            Text("MAJOR")
                .font(.caption2.weight(.bold))
                .foregroundStyle(theme.accent)
            Text("Rover finds layered rock in an old lake bed")
                .font(.system(.body, design: .serif).weight(.semibold))
            Text("Space.com · 9 outlets")
                .font(.footnote)
                .foregroundStyle(theme.foreground.opacity(0.6))
        }
        .foregroundStyle(theme.foreground)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(theme.background, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sample story in the chosen colors")
    }
}
