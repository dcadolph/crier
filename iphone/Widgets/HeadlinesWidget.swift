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

// HeadlinesTimeline shows the headlines the app last read, or reads the feeds itself when those are old, and
// asks for the next page after refreshGap.
struct HeadlinesTimeline: AppIntentTimelineProvider {
    // refreshGap is how long a page stays up before the widget reads again. iOS may wait longer.
    static let refreshGap: TimeInterval = 30 * 60
    // soonest is the shortest wait before the next page, so an old page never asks again at once.
    static let soonest: TimeInterval = 15 * 60
    // maxReads is how many feeds the widget reads at once, kept low for the widget's small memory.
    static let maxReads = 3

    // placeholder is the widget before its data loads.
    func placeholder(in context: Context) -> HeadlinePage {
        HeadlinePage.sample
    }

    // snapshot is the widget in the gallery, drawn from sample headlines so it shows at once.
    func snapshot(for configuration: PickShelf, in context: Context) async -> HeadlinePage {
        context.isPreview ? HeadlinePage.sample : await Self.page(configuration.shelf)
    }

    // timeline makes one page and holds it until refreshGap after its headlines were read.
    func timeline(for configuration: PickShelf, in context: Context) async -> Timeline<HeadlinePage> {
        let page = await Self.page(configuration.shelf)
        let next = max(page.date.addingTimeInterval(Self.refreshGap), Date.now.addingTimeInterval(Self.soonest))
        return Timeline(entries: [page], policy: .after(next))
    }

    // page returns the shelf's headlines the app last read when they are younger than refreshGap. Otherwise it
    // reads the feeds, and when that gets nothing it falls back to the app's older headlines.
    @MainActor
    static func page(_ choice: ShelfChoice) async -> HeadlinePage {
        let defaults = Store.shared()
        let settings = Store.settings(defaults)
        let title = ShelfChoice.caseDisplayRepresentations[choice].map { String(localized: $0.title) } ?? "News"
        let cache = PageCache.load(defaults)
        let cached = cache.flatMap { cache in
            cache.lines(for: choice.shelf).map {
                HeadlinePage(date: cache.date, title: title, lines: $0, theme: settings.theme)
            }
        }
        if let cached, Date.now.timeIntervalSince(cached.date) < refreshGap {
            return cached
        }
        let news = News(settings: settings, maxReads: maxReads)
        await news.refresh()
        if news.headlines.isEmpty, let cached, !cached.lines.isEmpty {
            return cached
        }
        if !news.headlines.isEmpty {
            PageCache(news: news).save(to: defaults)
        }
        return HeadlinePage(
            date: .now, title: title, lines: PageCache.lines(news, shelf: choice.shelf),
            failed: news.headlines.isEmpty, theme: settings.theme)
    }
}
