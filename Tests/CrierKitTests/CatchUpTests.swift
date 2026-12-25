import Foundation
import Testing

@testable import CrierKit

// ChangeTests covers the rule that decides whether a story belongs in Catch Up.
struct ChangeTests {
    // title is short, so every outlet that runs it counts as its own report.
    private let title = "Ferry operators end nine day strike"

    // event builds a headline from outlets numbered in a range, all reporting at one time.
    private func event(_ outlets: Range<Int>, hoursAgo: Double = 5, title: String? = nil) -> [Story] {
        outlets.map { outlet in
            Story(
                title: title ?? self.title, link: URL(string: "https://example.com/\(outlet)/\(hoursAgo)")!,
                outlet: "Outlet \(outlet)x", published: noon.addingTimeInterval(-hoursAgo * 3600), sourceID: "feed")
        }
    }

    // gather makes one headline of stories.
    private func gather(_ stories: [Story], interest: Interest = .normal) -> Headline {
        var headline = Headline(
            lead: stories[0], stories: stories, outlets: Coverage.outlets(stories),
            keywords: Coverage.keywords(stories[0].title))
        headline.interest = interest
        return headline
    }

    // shown records a headline as shown three hours ago.
    private func shown(_ headline: Headline, hoursAgo: Double = 3) -> Glimpses {
        var glimpses = Glimpses()
        glimpses.note(headline, at: noon.addingTimeInterval(-hoursAgo * 3600))
        return glimpses
    }

    // change runs the rule under the default alert rules, where six outlets are major.
    private func change(_ headline: Headline, _ glimpses: Glimpses = Glimpses()) -> Change? {
        Change.of(headline, glimpses: glimpses, rules: AlertRules())
    }

    // unchanged leaves out a story already shown as it is.
    @Test func unchanged() {
        let seen = gather(event(0..<8))
        #expect(change(seen, shown(seen)) == nil)
    }

    // floor asks for three outlets, or six for a topic the reader wants less of.
    @Test func floor() {
        #expect(change(gather(event(0..<2))) == nil)
        #expect(change(gather(event(0..<3))) == .new)
        #expect(change(gather(event(0..<5), interest: .less)) == nil)
        #expect(change(gather(event(0..<6), interest: .less)) == .new)
    }

    // turnedMajor brings back a story that crossed the major line, and not one with a single late outlet.
    @Test func turnedMajor() {
        let glimpses = shown(gather(event(0..<4)))
        #expect(change(gather(event(0..<4) + event(4..<5, hoursAgo: 1)), glimpses) == nil)
        #expect(change(gather(event(0..<4) + event(4..<6, hoursAgo: 1)), glimpses) == .major)
    }

    // moved needs new reports from half as many outlets as the reader saw.
    @Test func moved() {
        let glimpses = shown(gather(event(0..<20)))
        #expect(change(gather(event(0..<20) + event(0..<9, hoursAgo: 1)), glimpses) == nil)
        #expect(change(gather(event(0..<20) + event(0..<10, hoursAgo: 1)), glimpses) == .moved(10))
    }

    // reprintsDoNotMove keeps a known wire story from coming back because more outlets ran it.
    @Test func reprintsDoNotMove() {
        let wire = "Ferry operators agree to end nine day strike in northern harbor"
        let first = event(0..<12, title: wire)
        let late = event(12..<24, hoursAgo: 1, title: wire)
        #expect(change(gather(first)) == .new)
        #expect(change(gather(first + late), shown(gather(first))) == nil)
    }

    // peak keeps a story whose count fell with age from turning major twice.
    @Test func peak() {
        var glimpses = shown(gather(event(0..<20)))
        #expect(change(gather(event(0..<7)), glimpses) == nil)
        glimpses.note(gather(event(0..<4)), at: noon.addingTimeInterval(-2 * 3600))
        #expect(glimpses.all.count == 1)
        #expect(change(gather(event(0..<7)), glimpses) == nil)
    }

    // words recognizes a story by its keywords when its links change, but not when every report is newer than the record.
    @Test func words() {
        let glimpses = shown(gather(event(0..<8)))
        #expect(change(gather(event(30..<38, hoursAgo: 6)), glimpses) == nil)
        #expect(change(gather(event(30..<38, hoursAgo: 1)), glimpses) == .new)
        let undated = event(30..<38).map {
            Story(title: $0.title, link: $0.link, outlet: $0.outlet, published: nil, sourceID: "feed")
        }
        #expect(change(gather(undated), glimpses) == nil)
    }

    // sharedLink recognizes a story under a new title by one shared link.
    @Test func sharedLink() {
        let old = event(0..<4)
        let renamed = Story(
            title: "Harbor boats sail again after long walkout", link: URL(string: "https://example.com/z")!,
            outlet: "New", published: noon.addingTimeInterval(-4 * 3600), sourceID: "feed")
        #expect(change(gather([renamed] + old), shown(gather(old))) == nil)
    }

    // keys are stable across launches and differ between links.
    @Test func keys() {
        let a = Glimpses.key(URL(string: "https://example.com/a")!)
        #expect(a.count == 16)
        #expect(a == Glimpses.key(URL(string: "https://example.com/a")!))
        #expect(a != Glimpses.key(URL(string: "https://example.com/b")!))
    }

    // pruned drops old records whose event has left the news, and keeps the ones still in it.
    @Test func pruned() {
        let live = gather(event(0..<3))
        var glimpses = shown(live, hoursAgo: 100)
        glimpses.note(headline("Volcano erupts on remote island", outlets: 3), at: noon.addingTimeInterval(-100 * 3600))
        glimpses.note(headline("Senate passes budget tonight", outlets: 3), at: noon)
        #expect(glimpses.all.count == 3)
        let kept = glimpses.pruned(news: [live], now: noon)
        #expect(kept.all.count == 2)
        #expect(kept.match(live) != nil)
        #expect(kept.match(headline("Volcano erupts on remote island", outlets: 3)) == nil)
    }
}

// Wire is a set of canned feeds a test can change between reads.
@MainActor
private final class Wire {
    // titles are the stories every feed carries.
    nonisolated(unsafe) var titles: [String]
    // follow are the stories the follow's search finds.
    nonisolated(unsafe) var follow: [String] = []
    // broken is how many feeds fail.
    nonisolated(unsafe) var broken = 0
    // news reads the feeds.
    private(set) var news: News!

    // feeds are the catalog feeds left on.
    static let feeds = ["npr", "nyt", "cbs", "abc"]

    // init reads four outlets and a follow, with major at four.
    init(_ titles: [String]) {
        self.titles = titles
        var settings = CrierKit.Settings()
        settings.interest = Dictionary(uniqueKeysWithValues: Topic.choosable.map { ($0, Interest.off) })
        settings.interest[.top] = .normal
        settings.disabledSources = Set(Source.catalog.map(\.id)).subtracting(Self.feeds)
        settings.follows = [Follow(name: "Lunar", query: "lunar")]
        settings.alerts.minOutlets = 4
        let hosts = settings.sources.map(\.url)
        news = News(
            settings: settings,
            fetch: { [unowned self] url in
                if let place = hosts.firstIndex(of: url), place < self.broken {
                    throw FeedError.status(503)
                }
                let search = url.absoluteString.contains("search")
                return Self.rss(search ? self.follow : self.titles, host: url.host() ?? "feed")
            })
    }

    // rss builds a feed whose stories went out half an hour ago, each under a link made from its title.
    private nonisolated static func rss(_ titles: [String], host: String) -> Data {
        let date = Date().addingTimeInterval(-1800).formatted(.iso8601)
        let items = titles.map { title in
            "<item><title>\(title)</title><link>https://\(host)/\(title.filter(\.isLetter))</link>"
                + "<pubDate>\(date)</pubDate><source>\(host)</source></item>"
        }
        return Data("<rss><channel>\(items.joined())</channel></rss>".utf8)
    }
}

// CatchUpTests covers the list: what it holds, what counts as seen, and what survives a restart.
@MainActor
struct CatchUpTests {
    // names are unrelated made-up stories.
    static let names = [
        "Ferry strike ends quietly", "Senate passes budget tonight", "Volcano erupts remote island",
        "Chipmaker recalls laptop batteries", "Grocery chains cancel merger",
    ]

    // file returns a records file in a fresh folder that does not exist yet.
    private func file() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "crier-catchup-\(UUID().uuidString)/Crier/catchup.json")
    }

    // titles are the listed stories' titles.
    private func titles(_ finds: [Find]) -> [String] {
        finds.map(\.row.title)
    }

    // firstList lists every story at the floor for a reader who has never caught up.
    @Test func firstList() async {
        let wire = Wire(Self.names)
        let catchUp = CatchUp(file: nil)
        #expect(catchUp.stage(wire.news) == .reading)
        catchUp.show(wire.news)
        #expect(catchUp.stage(wire.news) == .reading)
        await wire.news.refresh()
        catchUp.refresh(wire.news)
        #expect(catchUp.stage(wire.news) == .list)
        #expect(Set(titles(catchUp.list)) == Set(Self.names))
        #expect(catchUp.list.allSatisfy { $0.change == .new && $0.row.entry.major })
        #expect(catchUp.count == 5)
    }

    // holdsStill changes no row when a refresh finds more, and leaves what it found waiting after Caught Up.
    @Test func holdsStill() async {
        let wire = Wire(Array(Self.names.prefix(3)))
        let catchUp = CatchUp(file: nil)
        await wire.news.refresh()
        catchUp.show(wire.news)
        let before = catchUp.list
        wire.titles = Self.names.reversed()
        await wire.news.refresh()
        catchUp.refresh(wire.news)
        #expect(catchUp.list == before)
        #expect(Set(titles(catchUp.more)) == Set(Self.names.suffix(2)))
        catchUp.finish(wire.news)
        #expect(catchUp.stage(wire.news) == .done)
        #expect(Set(titles(catchUp.more)) == Set(Self.names.suffix(2)))
        #expect(catchUp.count == 2)
        catchUp.begin(wire.news)
        #expect(Set(titles(catchUp.list)) == Set(Self.names.suffix(2)))
    }

    // addMore puts the new stories below the last row.
    @Test func addMore() async {
        let wire = Wire(Array(Self.names.prefix(3)))
        let catchUp = CatchUp(file: nil)
        await wire.news.refresh()
        catchUp.show(wire.news)
        let before = titles(catchUp.list)
        wire.titles = Self.names
        await wire.news.refresh()
        catchUp.refresh(wire.news)
        catchUp.addMore(wire.news)
        #expect(Array(titles(catchUp.list).prefix(3)) == before)
        #expect(catchUp.list.count == 5)
        #expect(catchUp.more.isEmpty)
        catchUp.finish(wire.news)
        #expect(catchUp.count == 0)
    }

    // pastTheLimit lists twelve of eighteen, offers the rest, and records all eighteen.
    @Test func pastTheLimit() async {
        let words = [
            "amber", "birch", "cedar", "delta", "ember", "fjord", "grove", "heron", "islet", "jetty", "knoll", "lagoon",
            "marsh", "north", "ocean", "prairie", "quarry", "river",
        ]
        let wire = Wire(words.map { "\($0)one \($0)two \($0)three" })
        let catchUp = CatchUp(file: nil)
        await wire.news.refresh()
        catchUp.show(wire.news)
        #expect(catchUp.list.count == 12)
        #expect(catchUp.rest.count == 6)
        catchUp.finish(wire.news)
        #expect(catchUp.glimpses.all.count == 18)
        catchUp.undo()
        catchUp.showRest()
        #expect(catchUp.list.count == 18)
        #expect(catchUp.rest.isEmpty)
    }

    // undo gives back the exact records from before the press, and the list.
    @Test func undo() async {
        let wire = Wire(Self.names)
        let catchUp = CatchUp(file: nil)
        await wire.news.refresh()
        catchUp.show(wire.news)
        catchUp.see(catchUp.list[1].row.entry.headline)
        let records = catchUp.glimpses
        let list = catchUp.list
        catchUp.finish(wire.news)
        #expect(catchUp.finished == wire.news.updated)
        #expect(catchUp.glimpses != records)
        catchUp.undo()
        #expect(catchUp.glimpses == records)
        #expect(catchUp.finished == nil)
        #expect(catchUp.list == list)
        #expect(catchUp.opened == [list[1].id])
        #expect(catchUp.stage(wire.news) == .list)
    }

    // relaunch keeps opened stories gone and brings the unopened ones back.
    @Test func relaunch() async throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent().deletingLastPathComponent()) }
        let wire = Wire(Self.names)
        let first = CatchUp(file: url)
        await wire.news.refresh()
        first.show(wire.news)
        let opened = first.list[0]
        first.see(opened.row.entry.headline)
        #expect(first.count == 4)
        await first.settle()
        let second = CatchUp(file: url)
        second.show(wire.news)
        #expect(second.list.count == 4)
        #expect(!titles(second.list).contains(opened.row.title))
        second.finish(wire.news)
        await second.settle()
        let third = CatchUp(file: url)
        third.show(wire.news)
        #expect(third.stage(wire.news) == .nothing)
        #expect(try #require(third.finished).timeIntervalSince(wire.news.updated ?? .distantPast) < 0.001)
    }

    // badRead makes no list, offers no Caught Up, and records nothing when more than half the feeds fail.
    @Test func badRead() async {
        let wire = Wire(Self.names)
        let catchUp = CatchUp(file: nil)
        wire.broken = 3
        await wire.news.refresh()
        catchUp.show(wire.news)
        catchUp.refresh(wire.news)
        #expect(catchUp.stage(wire.news) == .unsure)
        catchUp.finish(wire.news)
        #expect(catchUp.glimpses.all.isEmpty)
        #expect(catchUp.finished == nil)
        wire.broken = 5
        await wire.news.refresh()
        catchUp.refresh(wire.news)
        #expect(catchUp.stage(wire.news) == .offline)
        wire.broken = 0
        await wire.news.refresh()
        catchUp.refresh(wire.news)
        #expect(catchUp.stage(wire.news) == .list)
    }

    // staleRead waits for a new read instead of listing hours-old headlines.
    @Test func staleRead() async {
        let wire = Wire(Self.names)
        let catchUp = CatchUp(file: nil)
        await wire.news.refresh()
        let later = Date().addingTimeInterval(3 * 3600)
        catchUp.show(wire.news, now: later)
        #expect(catchUp.stage(wire.news, now: later) == .reading)
        #expect(catchUp.list.isEmpty)
    }

    // comingBack keeps an unfinished list for half an hour off screen and makes a new one after.
    @Test func comingBack() async {
        let wire = Wire(Self.names)
        let catchUp = CatchUp(file: nil)
        await wire.news.refresh()
        let start = Date()
        catchUp.show(wire.news, now: start)
        catchUp.see(catchUp.list[0].row.entry.headline)
        catchUp.hide(now: start)
        catchUp.show(wire.news, now: start.addingTimeInterval(60))
        #expect(catchUp.list.count == 5)
        catchUp.hide(now: start.addingTimeInterval(-40 * 60))
        catchUp.show(wire.news, now: start.addingTimeInterval(60))
        #expect(catchUp.list.count == 4)
    }

    // follows add their two newest stories, skip any already listed, and never work back through older ones.
    @Test func follows() async {
        let wire = Wire(["Lunar probe lands safely today"])
        wire.follow = [
            "Lunar probe lands safely today", "Lunar rover battery fails again", "Lunar base funding approved",
            "Lunar dust damages telescope mirror",
        ]
        let catchUp = CatchUp(file: nil)
        await wire.news.refresh()
        catchUp.show(wire.news)
        #expect(catchUp.list.count == 3)
        #expect(catchUp.list.dropFirst().allSatisfy { $0.row.label == "Lunar" })
        catchUp.see(catchUp.list[1].row.entry.headline)
        await wire.news.refresh()
        catchUp.refresh(wire.news)
        #expect(catchUp.more.isEmpty)
        catchUp.finish(wire.news)
        #expect(catchUp.count == 0)
        wire.follow.insert("Lunar orbit crew returns home", at: 0)
        await wire.news.refresh()
        catchUp.refresh(wire.news)
        #expect(titles(catchUp.more) == ["Lunar orbit crew returns home"])
    }

    // unreadable moves a bad file aside and starts as never caught up.
    @Test func unreadable() async throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent().deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        let catchUp = CatchUp(file: url)
        #expect(catchUp.finished == nil)
        #expect(catchUp.glimpses.all.isEmpty)
        #expect(try Data(contentsOf: url.appendingPathExtension("unreadable")) == Data("not json".utf8))
    }

    // returning opens on Catch Up after two hours away, or on the first visit.
    @Test func returning() {
        #expect(CatchUp.returning(last: nil, now: noon))
        #expect(CatchUp.returning(last: noon.addingTimeInterval(-7200), now: noon))
        #expect(!CatchUp.returning(last: noon.addingTimeInterval(-7100), now: noon))
    }

    // words says each situation.
    @Test func words() {
        let recent = noon.addingTimeInterval(-3600)
        let old = noon.addingTimeInterval(-3 * 24 * 3600)
        #expect(CatchUpWords.header(count: 7, finished: nil, now: noon) == "The biggest stories right now")
        #expect(CatchUpWords.header(count: 1, finished: recent, now: noon).hasPrefix("1 story since "))
        #expect(CatchUpWords.header(count: 7, finished: old, now: noon) == "7 stories from the last 24 hours")
        #expect(CatchUpWords.note(finished: old, now: noon) != nil)
        #expect(CatchUpWords.note(finished: recent, now: noon) == nil)
        #expect(CatchUpWords.nothing(finished: recent, now: noon).hasPrefix("Nothing big since "))
        #expect(CatchUpWords.rest(1) == "1 more was big enough to list.")
        #expect(Change.moved(11).label == "11 more outlets")
    }

    // desk lists Catch Up, dims a chosen story, and counts a story opened on another shelf as seen.
    @Test func desk() async throws {
        let wire = Wire(Self.names)
        await wire.news.refresh()
        let desk = NewsDesk(
            news: wire.news, saved: SavedStories(file: nil), catchUp: CatchUp(file: nil), history: History(file: nil))
        desk.refreshed()
        #expect(desk.count(for: .catchUp) == 5)
        #expect(desk.count(for: .history) == nil)
        desk.selection = desk.rows.first?.id
        #expect(desk.count(for: .catchUp) == 4)
        desk.choose(.catchUp)
        #expect(desk.rows.count == 4)
        desk.query = "nothing matches this"
        #expect(desk.rows.count == 4)
        desk.query = ""
        let row = try #require(desk.rows.first)
        desk.selection = row.id
        #expect(desk.catchUp?.opened == [row.id])
        #expect(desk.rows.count == 4)
        #expect(desk.rows(for: .history).count == 5)
        #expect(desk.past(row.entry)?.headline.outlets.count == 4)
    }
}
