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
// itself, which takes more memory than iOS gives a widget.
struct PageCache: Codable {
    // key is the user defaults key holding the encoded cache.
    static let key = "pages"
    // most is the most headlines kept for each shelf, as many as any widget draws.
    static let most = 6
    // shelves are the shelves a widget can show: all the news, the major stories, and each topic but the
    // general top stories.
    static let shelves: [Shelf] = [.all, .major] + Topic.choosable.filter { $0 != .top }.map(Shelf.topic)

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
