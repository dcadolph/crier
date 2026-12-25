import SwiftUI

// StoryTable lists headlines in sortable, resizable columns: rank with the major dot, a star that saves the story,
// headline, topic or follow, outlet count, lead source, when the story broke, and when it last moved. A click
// chooses a row, and a double click or Return opens it.
public struct StoryTable: View {
    // rows are the headlines in the news's own order.
    let rows: [StoryRow]
    // selection is the chosen row's id.
    @Binding var selection: String?
    // order sorts the rows. Sorting by rank gives the news's own order.
    @Binding var order: [KeyPathComparator<StoryRow>]
    // columns holds the reader's column widths, order, and hidden columns.
    @Binding var columns: TableColumnCustomization<StoryRow>
    // theme colors the table, or nil for the system's own colors.
    let theme: BandTheme?
    // onOpen opens a headline.
    let onOpen: (Entry) -> Void
    // saved reports whether a headline is saved.
    let saved: (Entry) -> Bool
    // onSave saves a headline that is not saved and removes one that is.
    let onSave: (Entry) -> Void

    // init builds a table.
    public init(
        rows: [StoryRow], selection: Binding<String?>, order: Binding<[KeyPathComparator<StoryRow>]>,
        columns: Binding<TableColumnCustomization<StoryRow>>, theme: BandTheme? = nil,
        onOpen: @escaping (Entry) -> Void, saved: @escaping (Entry) -> Bool, onSave: @escaping (Entry) -> Void
    ) {
        self.rows = rows
        _selection = selection
        _order = order
        _columns = columns
        self.theme = theme
        self.onOpen = onOpen
        self.saved = saved
        self.onSave = onSave
    }

    // body draws the table.
    public var body: some View {
        let sorted = rows.sorted(using: order)
        let accent = theme?.accent ?? .red
        Table(sorted, selection: $selection, sortOrder: $order, columnCustomization: $columns) {
            TableColumn("#", value: \.rank) { row in
                HStack(spacing: 4) {
                    Circle()
                        .fill(row.entry.major ? accent : .clear)
                        .frame(width: 6, height: 6)
                    Text("\(row.rank)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .width(min: 36, ideal: 44, max: 60)
            .customizationID("rank")
            TableColumn(Text(Image(systemName: "star"))) { row in
                SaveStar(saved: saved(row.entry)) { onSave(row.entry) }
            }
            .width(min: 22, ideal: 24, max: 30)
            .customizationID("saved")
            TableColumn("Headline", value: \.title) { row in
                Text(row.title)
                    .fontWeight(row.entry.major ? .semibold : .regular)
                    .lineLimit(1)
                    .help(row.title)
            }
            .width(min: 220, ideal: 520)
            .customizationID("headline")
            TableColumn("Topic", value: \.label) { row in
                Text(row.label)
                    .foregroundStyle(row.entry.tag == nil ? .secondary : accent)
            }
            .width(min: 60, ideal: 90, max: 160)
            .customizationID("topic")
            TableColumn("Outlets", value: \.outlets) { row in
                Text("\(row.outlets)")
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .help(Coverage.carried(outlets: row.outlets, reports: row.reports))
            }
            .width(min: 50, ideal: 60, max: 80)
            .customizationID("outlets")
            TableColumn("Source", value: \.source) { row in
                Text(row.source)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }
            .width(min: 80, ideal: 150, max: 240)
            .customizationID("source")
            TableColumn("Broke", value: \.broke) { row in
                Text(Stamp.age(row.broke))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .help(Stamp.full(row.broke))
            }
            .width(min: 50, ideal: 70, max: 110)
            .customizationID("broke")
            TableColumn("Moved", value: \.moved) { row in
                Text(Stamp.age(row.moved))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .help(Stamp.full(row.moved))
            }
            .width(min: 50, ideal: 70, max: 110)
            .customizationID("moved")
        }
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
        .modifier(TableTheme(theme: theme))
    }

    // entry returns the headline for a one-row selection.
    private func entry(_ ids: Set<String>) -> Entry? {
        guard ids.count == 1, let id = ids.first else {
            return nil
        }
        return rows.first { $0.id == id }?.entry
    }
}

// SaveStar is the star that saves a story: filled while it is saved, faint while it is not.
public struct SaveStar: View {
    // saved reports whether the story is saved.
    let saved: Bool
    // onSave saves the story or removes it.
    let onSave: () -> Void

    // init builds a star.
    public init(saved: Bool, onSave: @escaping () -> Void) {
        self.saved = saved
        self.onSave = onSave
    }

    // action names what a click on the star does.
    public nonisolated static func action(saved: Bool) -> String {
        saved ? "Remove from Saved" : "Save Story"
    }

    // body draws the star.
    public var body: some View {
        Button(action: onSave) {
            Image(systemName: saved ? "star.fill" : "star")
                .foregroundStyle(saved ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.tertiary))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Self.action(saved: saved))
        .accessibilityLabel(Self.action(saved: saved))
    }
}

// TableTheme draws a table on a host theme's background in its colors, or leaves the system's colors alone.
struct TableTheme: ViewModifier {
    // theme colors the table, or nil for the system's own colors.
    let theme: BandTheme?

    // body applies the theme.
    func body(content: Content) -> some View {
        if let theme {
            content
                .scrollContentBackground(.hidden)
                .background(theme.background)
                .foregroundStyle(theme.foreground)
                .environment(\.colorScheme, theme.isDark ? .dark : .light)
        } else {
            content
        }
    }
}
