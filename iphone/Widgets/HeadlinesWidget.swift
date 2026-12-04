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
                .containerBackground(for: .widget) {
                    if let theme = page.theme {
                        theme.background
                    } else {
                        Color(uiColor: .systemBackground)
                    }
                }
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

// HeadlinesTimeline reads the feeds for each page and asks for the next one after refreshGap.
struct HeadlinesTimeline: AppIntentTimelineProvider {
    // refreshGap is how long a page stays up before the widget reads again. iOS may wait longer.
    static let refreshGap: TimeInterval = 30 * 60
    // most is the most headlines any family draws.
    static let most = 6

    // placeholder is the widget before its data loads.
    func placeholder(in context: Context) -> HeadlinePage {
        HeadlinePage.sample
    }

    // snapshot is the widget in the gallery, drawn from sample headlines so it shows at once.
    func snapshot(for configuration: PickShelf, in context: Context) async -> HeadlinePage {
        context.isPreview ? HeadlinePage.sample : await Self.read(configuration.shelf)
    }

    // timeline reads the feeds once and holds the page until refreshGap passes.
    func timeline(for configuration: PickShelf, in context: Context) async -> Timeline<HeadlinePage> {
        let page = await Self.read(configuration.shelf)
        return Timeline(entries: [page], policy: .after(page.date.addingTimeInterval(Self.refreshGap)))
    }

    // read reads every feed with the reader's settings from the app and returns the shelf's top headlines.
    @MainActor
    static func read(_ choice: ShelfChoice) async -> HeadlinePage {
        let settings = Store.settings(Store.shared())
        let news = News(settings: settings)
        await news.refresh()
        let lines = news.rows(for: choice.shelf).prefix(most).map { row in
            HeadlinePage.Line(
                id: row.id, title: row.title, outlet: row.source, outlets: row.outlets, major: row.entry.major,
                link: row.entry.headline.lead.link)
        }
        let title = ShelfChoice.caseDisplayRepresentations[choice].map { String(localized: $0.title) } ?? "News"
        return HeadlinePage(
            date: .now, title: title, lines: Array(lines), failed: news.headlines.isEmpty, theme: settings.theme)
    }
}
