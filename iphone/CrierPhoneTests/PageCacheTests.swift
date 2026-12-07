import Foundation
import Testing

@testable import Crier
@testable import CrierKit

// PageCacheTests checks that the headlines the app hands the widget come back as they were saved.
@MainActor
struct PageCacheTests {
    // A cache saved from a read of the feeds loads with every widget shelf and the same top headlines, in order.
    @Test func roundTrip() async throws {
        var settings = CrierKit.Settings()
        settings.interest = Dictionary(uniqueKeysWithValues: Topic.choosable.map { ($0, Interest.off) })
        settings.interest[.top] = .normal
        let fetch: Fetch = { url in
            let host = url.host() ?? "feed"
            let items = ["Senate passes budget bill", "Rocket reaches lunar orbit", "Storm floods coast"]
                .enumerated().map { index, title in
                    "<item><title>\(title)</title><link>https://example.com/\(host)/\(index)</link>"
                        + "<source>\(host)</source></item>"
                }
            return Data("<rss><channel>\(items.joined())</channel></rss>".utf8)
        }
        let news = News(settings: settings, fetch: fetch)
        await news.refresh()
        let store = DeskTests.defaults()
        let saved = PageCache(news: news)
        saved.save(to: store)
        let loaded = try #require(PageCache.load(store))
        #expect(Set(loaded.pages.keys) == Set(PageCache.shelves.map(\.id)))
        let lines = try #require(loaded.lines(for: .all))
        #expect(!lines.isEmpty)
        #expect(lines.count <= PageCache.most)
        #expect(lines.map(\.title) == news.rows(for: .all).prefix(PageCache.most).map(\.title))
    }

    // Nothing saved loads as no cache.
    @Test func emptyLoadsNothing() {
        #expect(PageCache.load(DeskTests.defaults()) == nil)
    }
}
