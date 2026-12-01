import Foundation
import SwiftUI
import Testing

@testable import CrierKit

// NewsDeskTests reads canned feeds and checks the shelves, the topics, the follows, and the desk's search and
// choice.
@MainActor
struct NewsDeskTests {
    // rss builds a feed document from titles, each published an hour before now.
    private nonisolated static func rss(_ titles: [String], outlet: String) -> Data {
        let date = Date().addingTimeInterval(-3600).formatted(.iso8601)
        let items = titles.enumerated().map { index, title in
            "<item><title>\(title)</title><link>https://example.com/\(outlet)/\(index)</link>"
                + "<pubDate>\(date)</pubDate><source>\(outlet)</source></item>"
        }
        return Data("<rss><channel>\(items.joined())</channel></rss>".utf8)
    }

    // news reads one top feed, one tech feed, and a follow search, with major at two outlets.
    private func news() async -> News {
        var settings = Settings()
        settings.interest = Dictionary(uniqueKeysWithValues: Topic.choosable.map { ($0, Interest.off) })
        settings.interest[.top] = .normal
        settings.interest[.tech] = .normal
        settings.disabledSources = Set(Source.catalog.map(\.id).filter { $0 != "npr" && $0 != "ars" })
        settings.follows = [Follow(name: "49ers", query: "\"San Francisco 49ers\"")]
        settings.alerts.minOutlets = 2
        let fetch: Fetch = { url in
            let text = url.absoluteString
            if text.contains("npr") {
                return Self.rss(
                    ["Chip maker unveils faster laptop processor", "Senate passes sweeping budget bill"],
                    outlet: "npr")
            }
            if text.contains("arstechnica") {
                return Self.rss(["Chip maker unveils faster laptop processor line"], outlet: "ars")
            }
            return Self.rss(
                [
                    "49ers beat Seahawks in overtime", "49ers sign veteran kicker", "49ers star returns to practice",
                ], outlet: "fan")
        }
        let news = News(settings: settings, fetch: fetch)
        await news.refresh()
        return news
    }

    // shelves split the news by topic and major, and a topic holds every headline its feeds carry.
    @Test func shelves() async {
        let news = await news()
        let all = news.rows(for: .all)
        #expect(all.map(\.rank) == Array(1...all.count))
        let chip = all.first { $0.title.hasPrefix("Chip maker") }
        #expect(chip?.outlets == 2)
        #expect(chip?.label == "Tech")
        #expect(chip?.entry.major == true)
        #expect(news.rows(for: .major).map(\.title) == [chip?.title])
        #expect(news.rows(for: .topic(.tech)).map(\.title) == [chip?.title])
        #expect(Set(news.rows(for: .topic(.top)).map(\.title)).isSuperset(of: [chip?.title ?? ""]))
        #expect(news.rows(for: .topic(.top)).contains { $0.title == "Senate passes sweeping budget bill" })
        #expect(news.rows(for: .topic(.science)).isEmpty)
        #expect(news.rows(for: .sources).isEmpty)
        #expect(news.rows(for: .emergency).isEmpty)
        if let chip {
            #expect(news.topics(chip.entry.headline) == [.top, .tech])
            #expect(news.topic(chip.entry.headline) == .tech)
        }
    }

    // follows keep every headline found, though the ticker takes only a few.
    @Test func follows() async {
        let news = await news()
        #expect(news.followed["49ers"]?.count == 3)
        #expect(news.entries.filter { $0.tag == "49ers" }.count == News.perFollow)
        let rows = news.rows(for: .follow("49ers"))
        #expect(rows.count == 3)
        #expect(rows.allSatisfy { $0.label == "49ers" && !$0.entry.major })
        #expect(news.rows(for: .follow("Giants")).isEmpty)
    }

    // desk filters by the search, keeps a choice the new shelf holds, drops one it does not, and toggles the
    // sidebar.
    @Test func desk() async {
        let desk = NewsDesk(news: await news(), saved: SavedStories(file: nil))
        let total = desk.rows.count
        desk.query = "budget"
        #expect(desk.rows.map(\.title) == ["Senate passes sweeping budget bill"])
        desk.query = ""
        #expect(desk.rows.count == total)
        let chip = desk.rows.first { $0.title.hasPrefix("Chip maker") }
        desk.selection = chip?.id
        #expect(desk.chosen?.id == chip?.id)
        desk.choose(.topic(.tech))
        #expect(desk.selection == chip?.id)
        desk.choose(.follow("49ers"))
        #expect(desk.selection == nil)
        #expect(desk.chosen == nil)
        let searches = desk.searches
        desk.search()
        #expect(desk.searches == searches + 1)
        #expect(desk.sidebar == .all)
        desk.toggleSidebar()
        #expect(desk.sidebar == .detailOnly)
        desk.toggleSidebar()
        #expect(desk.sidebar == .all)
    }

    // savedShelf lists saved stories newest saved first, keeps them when the news drops them, keeps a chosen
    // saved story, and empties when every story is removed.
    @Test func savedShelf() async throws {
        let news = await news()
        let desk = NewsDesk(news: news, saved: SavedStories(file: nil))
        #expect(desk.rows(for: .saved).isEmpty)
        #expect(news.rows(for: .saved).isEmpty)
        let all = desk.rows(for: .all)
        let chip = try #require(all.first { $0.title.hasPrefix("Chip maker") })
        let budget = try #require(all.first { $0.title.hasPrefix("Senate") })
        desk.toggleSaved(chip.entry)
        desk.toggleSaved(budget.entry)
        #expect(desk.isSaved(chip.entry))
        let saved = desk.rows(for: .saved)
        #expect(saved.map(\.title) == [budget.title, chip.title])
        #expect(saved.map(\.rank) == [1, 2])
        #expect(saved[1].outlets == 2)
        #expect(saved[1].entry.major)
        #expect(saved[1].label == "Tech")
        desk.choose(.all)
        desk.selection = chip.id
        desk.choose(.saved)
        #expect(desk.chosen?.id == chip.id)
        desk.query = "budget"
        #expect(desk.rows.map(\.title) == [budget.title])
        news.settings.disabledSources = Set(Source.catalog.map(\.id))
        news.settings.follows = []
        await news.refresh()
        #expect(news.rows(for: .all).isEmpty)
        #expect(desk.rows(for: .saved).count == 2)
        desk.toggleSaved(chip.entry)
        desk.toggleSaved(budget.entry)
        #expect(desk.rows(for: .saved).isEmpty)
        #expect(desk.chosen == nil)
    }
}
