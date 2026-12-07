import Foundation

import CrierKit

// PageLine is one headline as the widget draws it.
struct PageLine: Identifiable, Codable, Hashable {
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

// PageCache holds the top headlines of every shelf a widget can show, as of one read of the feeds. The app
// writes it to the App Group after each read, so the widget can show the news without reading every feed
// itself, which takes much of the memory iOS gives a widget.
struct PageCache: Codable {
    // key is the user defaults key holding the encoded cache.
    static let key = "pages"
    // most is the most headlines kept for each shelf, as many as any widget draws.
    static let most = 6
    // shelves are the shelves a widget can show: all the news, the major stories, and each topic but the
    // general top stories.
    static let shelves: [Shelf] = [.all, .major] + Topic.choosable.filter { $0 != .top }.map(Shelf.topic)
    // refreshGap is how long a cache stays current before the widget reads the feeds or the app reads them in
    // the background. iOS may wait longer.
    static let refreshGap: TimeInterval = 3600
    // soonest is the shortest wait before the widget's next page, so an old page never asks again at once.
    static let soonest: TimeInterval = 1800
    // staleAfter is how old a cache may be before the widget marks it as old.
    static let staleAfter: TimeInterval = 3 * 3600
    // memoryRest is how long the widget waits after it stopped a read to stay inside its memory before it
    // tries again.
    static let memoryRest: TimeInterval = 6 * 3600

    // date is when the feeds were read.
    let date: Date
    // pages maps each shelf's id to its top headlines, best first.
    let pages: [String: [PageLine]]

    // init takes the top headlines of every widget shelf from the news.
    @MainActor
    init(news: News, date: Date = .now) {
        self.date = date
        pages = Dictionary(uniqueKeysWithValues: Self.shelves.map { ($0.id, Self.lines(news, shelf: $0)) })
    }

    // lines returns a shelf's top headlines, or nil when the cache does not hold the shelf.
    func lines(for shelf: Shelf) -> [PageLine]? {
        pages[shelf.id]
    }

    // lines returns a shelf's top headlines from the news, best first.
    @MainActor
    static func lines(_ news: News, shelf: Shelf) -> [PageLine] {
        news.rows(for: shelf).prefix(most).map { row in
            PageLine(
                id: row.id, title: row.title, outlet: row.source, outlets: row.outlets, major: row.entry.major,
                link: row.entry.headline.lead.link)
        }
    }

    // sound reports whether a read is good enough to replace the cache: it found headlines and at most half
    // the feeds failed, so an offline read never covers good headlines with empty ones.
    @MainActor
    static func sound(_ news: News) -> Bool {
        !news.headlines.isEmpty && news.failures.count * 2 <= news.settings.sources.count
    }

    // plan picks what the widget does for a page: show the cache while it is younger than refreshGap, rest on
    // the cache while memory is tight or within memoryRest of a read stopped for memory, and read otherwise.
    static func plan(cache: Date?, note: WidgetRead?, tight: Bool, now: Date) -> WidgetPlan {
        if let cache, now.timeIntervalSince(cache) < refreshGap {
            return .cache
        }
        if tight {
            return .rest
        }
        if let note, note.stopped, now.timeIntervalSince(note.date) < memoryRest {
            return .rest
        }
        return .read
    }

    // load reads the cache from defaults, or nil when none is saved or it fails to decode.
    static func load(_ defaults: UserDefaults) -> PageCache? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(PageCache.self, from: $0) }
    }

    // save writes the cache to defaults.
    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.key)
        }
    }
}

// WidgetPlan is what the widget does for a page.
enum WidgetPlan {
    // cache shows the cached headlines, which are current.
    case cache
    // read reads every feed.
    case read
    // rest shows the cached headlines, however old, without reading.
    case rest
}

// WidgetRead notes the widget's last read of the feeds, so the app can show how it went.
struct WidgetRead: Codable {
    // key is the user defaults key holding the encoded note.
    static let key = "widgetRead"

    // date is when the read finished.
    let date: Date
    // feeds is how many feeds the read meant to read.
    let feeds: Int
    // read is how many feeds were read without failing.
    let read: Int
    // stopped reports whether the widget stopped the read to stay inside its memory.
    let stopped: Bool

    // load reads the note from defaults, or nil when none is saved or it fails to decode.
    static func load(_ defaults: UserDefaults) -> WidgetRead? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetRead.self, from: $0) }
    }

    // save writes the note to defaults.
    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
