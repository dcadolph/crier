import AppIntents
import SwiftUI
import WidgetKit
import os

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

// HeadlinesTimeline shows the headlines the app last read, or reads the feeds itself when those are old and its
// memory allows, and asks for the next page after refreshGap.
struct HeadlinesTimeline: AppIntentTimelineProvider {
    // maxReads is how many feeds the widget reads at once, kept low for the widget's small memory.
    static let maxReads = 3
    // timeout is how long the widget waits for one feed.
    static let timeout: TimeInterval = 10

    // gate is the last page asked for, so every widget waits its turn and only one reads the feeds at a time.
    @MainActor private static var gate: Task<HeadlinePage, Never>?

    // placeholder is the widget before its data loads.
    func placeholder(in context: Context) -> HeadlinePage {
        HeadlinePage.sample
    }

    // snapshot is the widget in the gallery, drawn from sample headlines so it shows at once.
    func snapshot(for configuration: PickShelf, in context: Context) async -> HeadlinePage {
        context.isPreview ? HeadlinePage.sample : await Self.page(configuration.shelf)
    }

    // timeline makes one page and holds it until refreshGap after its headlines were read, and at least soonest.
    func timeline(for configuration: PickShelf, in context: Context) async -> Timeline<HeadlinePage> {
        let page = await Self.page(configuration.shelf)
        let next = max(
            page.date.addingTimeInterval(PageCache.refreshGap), Date.now.addingTimeInterval(PageCache.soonest))
        return Timeline(entries: [page], policy: .after(next))
    }

    // page waits for the pages asked for before it, then makes the shelf's page, so several widgets never read
    // the feeds at once.
    @MainActor
    static func page(_ choice: ShelfChoice) async -> HeadlinePage {
        let previous = gate
        let turn = Task { @MainActor in
            _ = await previous?.value
            return await make(choice)
        }
        gate = turn
        return await turn.value
    }

    // make returns the shelf's page by the plan: the app's headlines while they are current, the app's headlines
    // however old while memory is short, or a full read of the feeds. A read stopped for memory or not sound is
    // thrown away for the app's headlines, so the widget never shows a partial read.
    @MainActor
    static func make(_ choice: ShelfChoice) async -> HeadlinePage {
        let defaults = Store.shared()
        let settings = Store.settings(defaults)
        let title = ShelfChoice.caseDisplayRepresentations[choice].map { String(localized: $0.title) } ?? "News"
        let cache = PageCache.load(defaults)
        let cached = cache.flatMap { cache in
            cache.lines(for: choice.shelf).map {
                HeadlinePage(date: cache.date, title: title, lines: $0, theme: settings.theme)
            }
        }
        let plan = PageCache.plan(
            cache: cached?.date, note: WidgetRead.load(defaults), tight: Memory.tight, now: .now)
        switch plan {
        case .cache:
            if let cached {
                return cached
            }
        case .rest:
            break
        case .read:
            let stopped = OSAllocatedUnfairLock(initialState: false)
            let wait = Self.timeout
            let fetch: Fetch = { url in
                if stopped.withLock({ $0 }) || Memory.tight {
                    stopped.withLock { $0 = true }
                    throw CancellationError()
                }
                return try await News.download(url, timeout: wait)
            }
            let news = News(settings: settings, fetch: fetch, maxReads: maxReads)
            await news.refresh()
            let halted = stopped.withLock { $0 }
            let feeds = news.settings.sources.count
            WidgetRead(date: .now, feeds: feeds, read: max(0, feeds - news.failures.count), stopped: halted)
                .save(to: defaults)
            if !halted, PageCache.sound(news) {
                let fresh = PageCache(news: news)
                fresh.save(to: defaults)
                return HeadlinePage(
                    date: fresh.date, title: title, lines: PageCache.lines(news, shelf: choice.shelf),
                    theme: settings.theme)
            }
        }
        guard var cached else {
            return HeadlinePage(date: .now, title: title, lines: [], failed: true, theme: settings.theme)
        }
        cached.stale = Date.now.timeIntervalSince(cached.date) > PageCache.staleAfter
        return cached
    }
}
