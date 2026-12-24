import Foundation
import Testing
import os

@testable import Crier
@testable import CrierKit

// DeskTests checks that the iPhone app keeps the reader's settings, never turns on alerts or emergency mode, and
// hands the widget only sound reads.
@MainActor
struct DeskTests {
    // defaults returns an empty user defaults suite for one test.
    static func defaults() -> UserDefaults {
        let name = "crier.tests.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name)!
        suite.removePersistentDomain(forName: name)
        return suite
    }

    // A change to the settings is saved and read back by the next launch.
    @Test func settingsSurviveRelaunch() {
        let store = Self.defaults()
        let desk = Desk(defaults: store, savedFile: nil)
        desk.settings.look = .ink
        desk.settings.alerts.minOutlets = 9
        let next = Desk(defaults: store, savedFile: nil)
        #expect(next.settings.look == .ink)
        #expect(next.settings.alerts.minOutlets == 9)
    }

    // Settings saved with alerts or emergency mode on, as the Mac allows, load with both off.
    @Test func alertsAndEmergencyLoadOff() throws {
        let store = Self.defaults()
        var saved = CrierKit.Settings()
        saved.alerts.enabled = true
        saved.emergency.mode = .local
        store.set(try JSONEncoder().encode(saved), forKey: "settings")
        let desk = Desk(defaults: store, savedFile: nil)
        #expect(!desk.settings.alerts.enabled)
        #expect(desk.settings.emergency.mode == .off)
    }

    // Settings saved before the App Group move are copied into an empty group.
    @Test func migrationMovesOldSettings() {
        let old = Self.defaults()
        let group = Self.defaults()
        var saved = CrierKit.Settings()
        saved.look = .ink
        Store.save(saved, to: old)
        Store.migrate(from: old, to: group)
        #expect(Store.settings(group).look == .ink)
    }

    // Settings already in the group are never replaced by older ones.
    @Test func migrationKeepsGroupSettings() {
        let old = Self.defaults()
        let group = Self.defaults()
        var oldSettings = CrierKit.Settings()
        oldSettings.look = .ink
        Store.save(oldSettings, to: old)
        var groupSettings = CrierKit.Settings()
        groupSettings.look = .paper
        Store.save(groupSettings, to: group)
        Store.migrate(from: old, to: group)
        #expect(Store.settings(group).look == .paper)
    }

    // A read where every feed fails saves no cache, so an offline launch never covers good headlines.
    @Test func failedReadSavesNoCache() async {
        let store = Self.defaults()
        let desk = Desk(defaults: store, savedFile: nil, fetch: { _ in throw URLError(.notConnectedToInternet) })
        await desk.news.refresh()
        #expect(PageCache.load(store) == nil)
    }

    // A failing read after a good one leaves the good cache as it was.
    @Test func failedReadKeepsCache() async throws {
        let store = Self.defaults()
        let offline = OSAllocatedUnfairLock(initialState: false)
        let desk = Desk(
            defaults: store, savedFile: nil,
            fetch: { url in
                if offline.withLock({ $0 }) {
                    throw URLError(.notConnectedToInternet)
                }
                return try await PageCacheTests.fixture(url)
            })
        await desk.news.refresh()
        let good = try #require(PageCache.load(store))
        offline.withLock { $0 = true }
        await desk.news.refresh()
        let after = try #require(PageCache.load(store))
        #expect(after.date == good.date)
    }

    // stories answers every feed with the same two stories, half an hour old, each under the feed's own link.
    static let stories: Fetch = { url in
        let host = url.host() ?? "feed"
        let date = Date().addingTimeInterval(-1800).formatted(.iso8601)
        let items = ["Ferry strike ends quietly", "Volcano erupts remote island"].map { title in
            "<item><title>\(title)</title><link>https://\(host)/\(title.filter(\.isLetter))</link>"
                + "<pubDate>\(date)</pubDate><source>\(host)</source></item>"
        }
        return Data("<rss><channel>\(items.joined())</channel></rss>".utf8)
    }

    // A reader's first visit opens on Catch Up once the feeds are read, and a visit soon after stays where it was.
    @Test func opensOnCatchUp() async {
        let store = Self.defaults()
        let desk = Desk(defaults: store, savedFile: nil, fetch: Self.stories)
        await desk.news.refresh()
        #expect(desk.shelf == .all)
        desk.wake()
        #expect(desk.shelf == .catchUp)
        #expect(desk.catchUp.list.count == 2)
        desk.sleep()
        desk.shelf = .all
        desk.wake()
        #expect(desk.shelf == .all)
        desk.sleep(now: .now.addingTimeInterval(-3 * 3600))
        desk.wake()
        #expect(desk.shelf == .catchUp)
        desk.sleep()
    }

    // With Open on Catch Up off, the app stays on the shelf the reader left.
    @Test func staysPut() async {
        let desk = Desk(defaults: Self.defaults(), savedFile: nil, fetch: Self.stories)
        desk.settings.openOnCatchUp = false
        await desk.news.refresh()
        desk.wake()
        #expect(desk.shelf == .all)
        desk.sleep()
    }

    // A start in the background does not count as a visit, so the next real one still opens on Catch Up.
    @Test func backgroundStartIsNoVisit() async {
        let desk = Desk(defaults: Self.defaults(), savedFile: nil, fetch: Self.stories)
        desk.sleep()
        await desk.backgroundRefresh()
        desk.wake()
        #expect(desk.shelf == .catchUp)
        desk.sleep()
    }

    // Opening a story on any shelf, or from the widget, takes it out of Catch Up, and the past week keeps it.
    @Test func openedStoriesAreSeen() async throws {
        let desk = Desk(defaults: Self.defaults(), savedFile: nil, fetch: Self.stories)
        await desk.news.refresh()
        #expect(desk.catchUp.count == 2)
        let rows = desk.rows(for: .all)
        desk.selected = try #require(rows.first).entry
        #expect(desk.catchUp.count == 1)
        desk.see(link: try #require(rows.last).entry.headline.lead.link)
        #expect(desk.catchUp.count == 0)
        #expect(desk.rows(for: .history).count == 2)
    }

    // A background refresh reads the feeds and saves a cache with headlines for the widget.
    @Test func backgroundRefreshSavesCache() async throws {
        let store = Self.defaults()
        let desk = Desk(defaults: store, savedFile: nil, fetch: PageCacheTests.fixture)
        await desk.backgroundRefresh()
        let cache = try #require(PageCache.load(store))
        #expect(!(cache.lines(for: .all) ?? []).isEmpty)
    }
}
