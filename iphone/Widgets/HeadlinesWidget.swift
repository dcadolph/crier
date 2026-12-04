import AppIntents
import SwiftUI
import WidgetKit

import CrierKit

// CrierWidgets holds the widgets the app offers.
@main
struct CrierWidgets: WidgetBundle {
    // body lists the widgets.
    var body: some Widget {
        HeadlinesWidget()
    }
}

// HeadlinesWidget shows the top headlines of one shelf on the Home Screen and the Lock Screen.
struct HeadlinesWidget: Widget {
    // body sets up the widget in every family it draws.
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Headlines", intent: PickShelf.self, provider: HeadlinesTimeline()) { page in
            HeadlinesView(page: page)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Headlines")
        .description("The top stories, ranked by how many outlets carry them.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

// ShelfChoice is a shelf a widget can show.
enum ShelfChoice: String, AppEnum {
    case all, major, world, us, business, tech, science, movies, music, games, entertainment, sports

    // typeDisplayRepresentation names the choice in the widget's settings.
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Shelf"

    // caseDisplayRepresentations names each shelf.
    static let caseDisplayRepresentations: [ShelfChoice: DisplayRepresentation] = [
        .all: "All News", .major: "Major", .world: "World affairs", .us: "U.S. and politics",
        .business: "Economy and business", .tech: "Tech and software", .science: "Science and space",
        .movies: "Movies and TV", .music: "Music", .games: "Video games", .entertainment: "Pop culture",
        .sports: "Sports",
    ]

    // shelf is the news shelf the choice reads.
    var shelf: Shelf {
        switch self {
        case .all: .all
        case .major: .major
        default: Topic(rawValue: rawValue).map(Shelf.topic) ?? .all
        }
    }
}

// PickShelf is the widget's setting: which shelf it shows.
struct PickShelf: WidgetConfigurationIntent {
    // title names the setting.
    static let title: LocalizedStringResource = "Pick a Shelf"
    // description explains the setting.
    static let description = IntentDescription("Choose which stories the widget shows.")

    // shelf is the shelf shown.
    @Parameter(title: "Shelf", default: .all)
    var shelf: ShelfChoice
}

// HeadlinePage is what the widget shows at one time: the shelf's top headlines.
struct HeadlinePage: TimelineEntry {
    // date is when the page was read.
    let date: Date
    // title names the shelf.
    let title: String
    // lines are the headlines, best first.
    let lines: [Line]
    // failed reports that no feed could be read.
    var failed = false

    // Line is one headline as the widget draws it.
    struct Line: Identifiable {
        // id is the headline's id.
        let id: String
        // title is the lead story's title.
        let title: String
        // outlet is the lead story's outlet.
        let outlet: String
        // outlets is how many outlets carry the headline.
        let outlets: Int
        // major reports whether the headline passes the alert rules.
        let major: Bool
        // link opens the lead story.
        let link: URL
    }
}

// HeadlinesTimeline reads the feeds for each page and asks for the next one after refreshGap.
struct HeadlinesTimeline: AppIntentTimelineProvider {
    // refreshGap is how long a page stays up before the widget reads again. iOS may wait longer.
    static let refreshGap: TimeInterval = 30 * 60
    // most is the most headlines any family draws.
    static let most = 6

    // placeholder is the widget before its data loads.
    func placeholder(in context: Context) -> HeadlinePage {
        Self.sample
    }

    // snapshot is the widget in the gallery, drawn from sample headlines so it shows at once.
    func snapshot(for configuration: PickShelf, in context: Context) async -> HeadlinePage {
        context.isPreview ? Self.sample : await Self.read(configuration.shelf)
    }

    // timeline reads the feeds once and holds the page until refreshGap passes.
    func timeline(for configuration: PickShelf, in context: Context) async -> Timeline<HeadlinePage> {
        let page = await Self.read(configuration.shelf)
        return Timeline(entries: [page], policy: .after(page.date.addingTimeInterval(Self.refreshGap)))
    }

    // read reads every feed and returns the shelf's top headlines.
    @MainActor
    static func read(_ choice: ShelfChoice) async -> HeadlinePage {
        let news = News(settings: CrierKit.Settings())
        await news.refresh()
        let lines = news.rows(for: choice.shelf).prefix(most).map { row in
            HeadlinePage.Line(
                id: row.id, title: row.title, outlet: row.source, outlets: row.outlets, major: row.entry.major,
                link: row.entry.headline.lead.link)
        }
        let title = ShelfChoice.caseDisplayRepresentations[choice].map { String(localized: $0.title) } ?? "News"
        return HeadlinePage(date: .now, title: title, lines: Array(lines), failed: news.headlines.isEmpty)
    }

    // sample is made-up headlines for the gallery and the placeholder.
    static var sample: HeadlinePage {
        let link = URL(string: "https://douglasadolph.com/crier/")!
        return HeadlinePage(
            date: .now, title: "All News",
            lines: [
                .init(
                    id: "a", title: "Rover finds layered rock in old lake bed", outlet: "Wire", outlets: 9, major: true,
                    link: link),
                .init(
                    id: "b", title: "Central bank holds rates steady", outlet: "Ledger", outlets: 7, major: true,
                    link: link),
                .init(
                    id: "c", title: "Studio sets date for long-awaited sequel", outlet: "Reel", outlets: 4,
                    major: false, link: link),
                .init(
                    id: "d", title: "Storm brings heavy snow to the mountains", outlet: "Gazette", outlets: 3,
                    major: false, link: link),
                .init(
                    id: "e", title: "New phone chip promises longer battery life", outlet: "Byte", outlets: 3,
                    major: false, link: link),
                .init(
                    id: "f", title: "Club signs striker on a three-year deal", outlet: "Pitch", outlets: 2,
                    major: false, link: link),
            ])
    }
}

// HeadlinesView draws one page in whichever family the widget is in.
struct HeadlinesView: View {
    // page is the headlines to draw.
    let page: HeadlinePage
    // family is the size and place the widget is in.
    @Environment(\.widgetFamily) private var family

    // body picks the layout for the family.
    var body: some View {
        switch family {
        case .accessoryInline:
            Text(page.lines.first?.title ?? "No headlines")
        case .accessoryRectangular:
            rectangular
        default:
            list
        }
    }

    // count is how many headlines the family has room for.
    private var count: Int {
        switch family {
        case .systemSmall: 2
        case .systemMedium: 3
        default: HeadlinesTimeline.most
        }
    }

    // rectangular draws the top headline on the Lock Screen.
    @ViewBuilder private var rectangular: some View {
        if let line = page.lines.first {
            VStack(alignment: .leading, spacing: 1) {
                Text(line.major ? "MAJOR · \(line.outlets) outlets" : "\(line.outlets) outlets")
                    .font(.caption2.weight(.semibold))
                Text(line.title)
                    .font(.headline)
                    .lineLimit(2)
            }
            .widgetURL(line.link)
        } else {
            Text("No headlines")
        }
    }

    // list draws the shelf's name over its top headlines, each a link to its story.
    private var list: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            HStack {
                Text(page.title.uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.red)
                Spacer()
                Text(page.date, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if page.lines.isEmpty {
                Spacer()
                Text(page.failed ? "Crier could not read the feeds. It tries again soon." : "Nothing here yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(page.lines.prefix(count)) { line in
                    Link(destination: line.link) {
                        row(line)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    // row draws one headline: a red mark when major, its title, and its outlet and outlet count.
    private func row(_ line: HeadlinePage.Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
                .fill(line.major ? Color.red : Color.secondary.opacity(0.4))
                .frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 1) {
                Text(line.title)
                    .font(.system(family == .systemSmall ? .caption : .subheadline, design: .serif).weight(.semibold))
                    .lineLimit(2)
                if family != .systemSmall {
                    Text("\(line.outlet) · \(line.outlets) outlets")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
