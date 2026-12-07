import Foundation
import Testing

@testable import Crier
@testable import CrierKit

// PageCacheTests checks that the headlines the app hands the widget come back as they were saved.
@MainActor
struct PageCacheTests {
    // fixture answers every feed with the same three stories, credited to the feed's host.
    static let fixture: Fetch = { url in
        let host = url.host() ?? "feed"
        let items = ["Senate passes budget bill", "Rocket reaches lunar orbit", "Storm floods coast"]
            .enumerated().map { index, title in
                "<item><title>\(title)</title><link>https://example.com/\(host)/\(index)</link>"
                    + "<source>\(host)</source></item>"
            }
        return Data("<rss><channel>\(items.joined())</channel></rss>".utf8)
    }

    // A cache saved from a read of the feeds loads with every widget shelf and the same top headlines, in order.
    @Test func roundTrip() async throws {
        var settings = CrierKit.Settings()
        settings.interest = Dictionary(uniqueKeysWithValues: Topic.choosable.map { ($0, Interest.off) })
        settings.interest[.top] = .normal
        let news = News(settings: settings, fetch: Self.fixture)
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

    // A read is sound with up to half its feeds failed, and not with one more or with no headlines.
    @Test func soundAtHalfFailed() async {
        let settings = CrierKit.Settings()
        let urls = settings.sources.map(\.url)
        #expect(urls.count >= 2)
        let read: (Int) async -> News = { failing in
            let broken = Set(urls.prefix(failing))
            let news = News(
                settings: settings,
                fetch: { url in
                    if broken.contains(url) {
                        throw URLError(.notConnectedToInternet)
                    }
                    return try await Self.fixture(url)
                })
            await news.refresh()
            return news
        }
        let half = await read(urls.count / 2)
        #expect(half.failures.count * 2 <= urls.count)
        #expect(PageCache.sound(half))
        let over = await read(urls.count / 2 + 1)
        #expect(over.failures.count * 2 > urls.count)
        #expect(!PageCache.sound(over))
        let empty = News(settings: settings, fetch: { _ in Data("<rss><channel></channel></rss>".utf8) })
        await empty.refresh()
        #expect(empty.failures.isEmpty)
        #expect(!PageCache.sound(empty))
    }

    // The widget shows a cache younger than refreshGap, even with memory tight.
    @Test func planShowsFreshCache() {
        let now = Date.now
        let fresh = now.addingTimeInterval(-PageCache.refreshGap + 60)
        #expect(PageCache.plan(cache: fresh, note: nil, tight: false, now: now) == .cache)
        #expect(PageCache.plan(cache: fresh, note: nil, tight: true, now: now) == .cache)
    }

    // The widget reads when the cache is old or missing and nothing holds it back.
    @Test func planReadsOldCache() {
        let now = Date.now
        let old = now.addingTimeInterval(-PageCache.refreshGap - 60)
        let read = WidgetRead(date: now.addingTimeInterval(-60), feeds: 31, read: 31, stopped: false)
        #expect(PageCache.plan(cache: old, note: nil, tight: false, now: now) == .read)
        #expect(PageCache.plan(cache: nil, note: nil, tight: false, now: now) == .read)
        #expect(PageCache.plan(cache: old, note: read, tight: false, now: now) == .read)
    }

    // The widget rests on an old cache while its memory is tight.
    @Test func planRestsWhenTight() {
        let now = Date.now
        let old = now.addingTimeInterval(-PageCache.refreshGap - 60)
        #expect(PageCache.plan(cache: old, note: nil, tight: true, now: now) == .rest)
        #expect(PageCache.plan(cache: nil, note: nil, tight: true, now: now) == .rest)
    }

    // The widget rests within memoryRest of a read it stopped for memory, and reads again after.
    @Test func planRestsAfterStop() {
        let now = Date.now
        let old = now.addingTimeInterval(-PageCache.refreshGap - 60)
        let inside = WidgetRead(
            date: now.addingTimeInterval(-PageCache.memoryRest + 60), feeds: 31, read: 14, stopped: true)
        let outside = WidgetRead(
            date: now.addingTimeInterval(-PageCache.memoryRest - 60), feeds: 31, read: 14, stopped: true)
        #expect(PageCache.plan(cache: old, note: inside, tight: false, now: now) == .rest)
        #expect(PageCache.plan(cache: old, note: outside, tight: false, now: now) == .read)
    }
}
