import CryptoKit
import Foundation
import Observation

// Glimpse is the reader's record of one event: what Crier had shown them about it, and when.
struct Glimpse: Codable, Sendable, Equatable {
    // links are short hashes of every story link seen on the event.
    var links: Set<String>
    // keywords recognize the event when its links change.
    var keywords: Set<String>
    // reports is the most separate reports seen on it.
    var reports: Int
    // at is when the reader was shown it.
    var at: Date
}

// Glimpses holds the reader's records, indexed by link.
struct Glimpses: Sendable, Equatable {
    // all are the records.
    private(set) var all: [Glimpse] = []
    // owners maps each link's hash to the records that hold it.
    private var owners: [String: [Int]] = [:]
    // words maps each keyword to the records that have held it, so finding a record by its words reads only a few.
    private var words: [String: [Int]] = [:]

    // memory is how long a record outlives the event's place in the news.
    static let memory: TimeInterval = 72 * 3600
    // most is the most records kept.
    static let most = 2000

    // init indexes the records.
    init(_ all: [Glimpse] = []) {
        self.all = all
        for (place, glimpse) in all.enumerated() {
            for link in glimpse.links {
                owners[link, default: []].append(place)
            }
            for word in glimpse.keywords {
                words[word, default: []].append(place)
            }
        }
    }

    // key is the first 16 hex characters of a link's SHA-256, the same on every launch.
    static func key(_ link: URL) -> String {
        SHA256.hash(data: Data(link.absoluteString.utf8)).prefix(8)
            .map { String($0 >> 4, radix: 16) + String($0 & 15, radix: 16) }.joined()
    }

    // place finds a headline's record: by a shared link first, then by keywords. Keywords alone do not count when every
    // story went out after the record, since that is a new turn, not the story already read.
    private func place(_ headline: Headline, links: Set<String>) -> Int? {
        let wider: (Int, Int) -> Bool = { all[$0].reports < all[$1].reports }
        if let shared = Set(links.flatMap { owners[$0] ?? [] }).max(by: wider) {
            return shared
        }
        return Set(headline.keywords.flatMap { words[$0] ?? [] }).filter { index in
            Coverage.same(all[index].keywords, headline.keywords)
                && headline.stories.contains { ($0.published ?? .distantPast) <= all[index].at }
        }
        .max(by: wider)
    }

    // match returns a headline's record, if the reader has one.
    func match(_ headline: Headline) -> Glimpse? {
        place(headline, links: Set(headline.stories.map { Self.key($0.link) })).map { all[$0] }
    }

    // note records a headline as shown at a time. A record keeps the union of links and the highest count, since counts
    // fall as stories age and an old story must not turn major twice.
    mutating func note(_ headline: Headline, at: Date) {
        let links = Set(headline.stories.map { Self.key($0.link) })
        if let place = place(headline, links: links) {
            for link in links.subtracting(all[place].links) {
                owners[link, default: []].append(place)
            }
            for word in headline.keywords.subtracting(all[place].keywords) {
                words[word, default: []].append(place)
            }
            all[place].links.formUnion(links)
            all[place].keywords = headline.keywords
            all[place].reports = max(all[place].reports, headline.reports)
            all[place].at = max(all[place].at, at)
        } else {
            for link in links {
                owners[link, default: []].append(all.count)
            }
            for word in headline.keywords {
                words[word, default: []].append(all.count)
            }
            all.append(Glimpse(links: links, keywords: headline.keywords, reports: headline.reports, at: at))
        }
    }

    // pruned drops records past memory whose event has left the news, and the oldest past most.
    func pruned(news: [Headline], now: Date) -> Glimpses {
        let live = Set(news.flatMap { $0.stories.map { Self.key($0.link) } })
        let kept = all.filter { now.timeIntervalSince($0.at) < Self.memory || !$0.links.isDisjoint(with: live) }
        return Glimpses(Array(kept.sorted { $0.at > $1.at }.prefix(Self.most)))
    }
}

// Change is why a story belongs in Catch Up.
public enum Change: Sendable, Hashable {
    // new means the reader has not been shown it.
    case new
    // major means it turned major since the reader was shown it.
    case major
    // moved means this many outlets have reported something new on it since.
    case moved(Int)

    // label names the change on a row.
    public var label: String {
        switch self {
        case .new: "New"
        case .major: "Now major"
        case .moved(let outlets): "\(outlets) more outlets"
        }
    }

    // floor is how far a headline must reach to be listed: half of what makes a story major, rounded up and never under
    // two, and twice that for a topic the reader wants less of.
    static func floor(_ headline: Headline, rules: AlertRules) -> Int {
        max(2, (rules.minOutlets + 1) / 2) * headline.interest.majorFactor
    }

    // of says why a headline belongs in Catch Up, or returns nil when it does not. An event already shown comes back when
    // it turns major, or when enough outlets file new reports: at least the floor, and at least half of the most the
    // reader has seen on it, so a big story does not return at every look.
    static func of(_ headline: Headline, glimpses: Glimpses, rules: AlertRules) -> Change? {
        let floor = floor(headline, rules: rules)
        guard headline.reach >= floor else {
            return nil
        }
        guard let glimpse = glimpses.match(headline) else {
            return .new
        }
        if Alerts.major(headline, rules: rules),
            glimpse.reports < rules.minOutlets * headline.interest.majorFactor
        {
            return .major
        }
        // A report that went out just before the reader looked may have reached the feed just after, so an hour's grace
        // counts it as new. A late reprint of a story already shown is not.
        let after = glimpse.at.addingTimeInterval(-3600)
        let known = headline.stories.map { story in
            glimpse.links.contains(Glimpses.key(story.link)) || (story.published ?? .distantPast) <= after
        }
        let fresh = Coverage.copies(headline.stories).filter { group in !group.contains { known[$0] } }
            .flatMap { $0.map { headline.stories[$0] } }
        let outlets = Coverage.reports(fresh)
        return outlets >= max(floor, (glimpse.reports + 1) / 2) ? .moved(outlets) : nil
    }
}

// Find is one story in Catch Up, as it stood when the list was made.
public struct Find: Sendable, Hashable, Identifiable {
    // row is the story as the other shelves show it.
    public let row: StoryRow
    // change is why it is listed.
    public let change: Change
    // at is when the feeds it came from were read.
    let at: Date

    // id is the lead story's id.
    public var id: String {
        row.id
    }
}

// CatchUp is the shelf that ends: the stories that are new or bigger since the reader last caught up, held still while
// they read, and a record of what they have been shown.
@MainActor
@Observable
public final class CatchUp {
    // Stage is what the shelf shows.
    public enum Stage: Sendable, Hashable {
        // reading waits for a read recent enough to trust.
        case reading
        // offline means no feed answered.
        case offline
        // unsure means more than half the feeds failed, so the shelf cannot say the reader is caught up.
        case unsure
        // list shows the stories.
        case list
        // nothing means the feeds are read and nothing qualifies.
        case nothing
        // done means the reader pressed Caught Up.
        case done
    }

    // list are the stories to go through, in order. Refreshes never change it.
    public private(set) var list: [Find] = []
    // rest are the stories that qualified past the limit.
    public private(set) var rest: [Find] = []
    // opened holds the ids of the listed stories the reader has been shown.
    public private(set) var opened: Set<String> = []
    // done reports whether the reader has pressed Caught Up on the list.
    public private(set) var done = false
    // finished is when the reader last caught up, as of the news they had, or nil when they never have.
    public private(set) var finished: Date?
    // asOf is when the feeds behind the list were read.
    public private(set) var asOf: Date?
    // more are the stories found since the list was made, or everything waiting while there is no list.
    public private(set) var more: [Find] = []
    // moreRest are the stories in more past the limit.
    private var moreRest: [Find] = []

    // glimpses are the records of what the reader has been shown.
    @ObservationIgnored private(set) var glimpses: Glimpses
    // pool are the followed stories as they stood when the list was made. Caught Up records them all, so a follow never
    // works its way back through old stories.
    @ObservationIgnored private var pool: [(headline: Headline, at: Date)] = []
    // before is what undo puts back.
    @ObservationIgnored private var before: (glimpses: Glimpses, finished: Date?)?
    // showing reports whether the shelf is on screen.
    @ObservationIgnored private var showing = false
    // left is when the shelf was last on screen.
    @ObservationIgnored private var left: Date?
    // journal keeps the records on disk.
    @ObservationIgnored private let journal: Journal<Memory>

    // Memory is what the file holds.
    struct Memory: Codable, Sendable {
        // finished is when the reader last caught up.
        var finished: Date?
        // glimpses are the records.
        var glimpses: [Glimpse]
    }

    // limit is the most general stories listed at once.
    public nonisolated static let limit = 12
    // perFollow is the most stories each follow adds, and followLimit the most they add together.
    nonisolated static let perFollow = 2
    nonisolated static let followLimit = 6
    // patience is how long the shelf keeps an unfinished list after it leaves the screen.
    nonisolated static let patience: TimeInterval = 30 * 60
    // away is how long the reader must be gone before Crier opens on Catch Up.
    nonisolated static let away: TimeInterval = 2 * 3600

    // init reads the records from the file, or keeps them in memory only when it is nil.
    public init(file: URL?) {
        journal = Journal(name: "catch up", file: file)
        let memory = journal.load()
        glimpses = Glimpses(memory?.glimpses ?? [])
        finished = memory?.finished
    }

    // returning reports whether the reader has been away long enough to open on Catch Up.
    public nonisolated static func returning(last: Date?, now: Date = Date()) -> Bool {
        last.map { now.timeIntervalSince($0) >= away } ?? true
    }

    // count is how many stories are left to look at, for the shelf's badge.
    public var count: Int {
        (done ? 0 : list.filter { !opened.contains($0.id) }.count) + more.count
    }

    // stage says what the shelf shows for the news as it stands.
    public func stage(_ news: News, now: Date = Date()) -> Stage {
        if done {
            return .done
        }
        if !list.isEmpty {
            return .list
        }
        guard news.current(now: now) else {
            return .reading
        }
        if news.lastReadCount > 0, news.failures.count == news.lastReadCount {
            return .offline
        }
        if news.failures.count * 2 > news.lastReadCount {
            return .unsure
        }
        return .nothing
    }

    // show puts the shelf on screen. It makes a new list unless one is still in progress, and it waits for a current read
    // to do so.
    public func show(_ news: News, now: Date = Date()) {
        let fresh = showing || left.map { now.timeIntervalSince($0) <= Self.patience } ?? false
        showing = true
        if list.isEmpty || done || !fresh {
            clear()
            begin(news, now: now)
        }
    }

    // hide takes the shelf off screen.
    public func hide(now: Date = Date()) {
        if showing {
            showing = false
            left = now
        }
    }

    // refresh looks for new stories after a read of the feeds. A list on screen stays as it is, and what is new waits
    // in more. A read that is not sound changes nothing.
    public func refresh(_ news: News, now: Date = Date()) {
        guard news.sound else {
            return
        }
        if showing, list.isEmpty, !done {
            begin(news, now: now)
        } else {
            look(news)
        }
    }

    // begin makes a new list from a sound, current read.
    public func begin(_ news: News, now: Date = Date()) {
        guard news.sound, news.current(now: now), let updated = news.updated else {
            return
        }
        clear()
        let found = find(news, at: updated)
        list = Array(found.general.prefix(Self.limit)) + found.follows
        rest = Array(found.general.dropFirst(Self.limit))
        pool = news.followed.values.flatMap { $0 }.map { ($0, updated) }
        asOf = updated
    }

    // addMore adds the stories found since the list was made below its last row.
    public func addMore(_ news: News) {
        guard let updated = news.updated else {
            return
        }
        list += more
        rest += moreRest
        more = []
        moreRest = []
        pool += news.followed.values.flatMap { $0 }.map { ($0, updated) }
        asOf = updated
    }

    // showRest lists the stories past the limit too.
    public func showRest() {
        list += rest
        rest = []
    }

    // see records a story the reader opened, on this shelf or any other, and dims its row.
    public func see(_ headline: Headline, now: Date = Date()) {
        glimpses.note(headline, at: now)
        let links = Set(headline.stories.map(\.id))
        let same: (Find) -> Bool = { find in
            find.row.entry.headline.stories.contains { links.contains($0.id) }
        }
        opened.formUnion(list.filter(same).map(\.id))
        more.removeAll(where: same)
        moreRest.removeAll(where: same)
        save()
    }

    // finish records everything the list was made from, and says the reader is caught up. What came in since the list was
    // made stays waiting.
    public func finish(_ news: News, now: Date = Date()) {
        guard !list.isEmpty, !done else {
            return
        }
        before = (glimpses, finished)
        for find in list + rest {
            glimpses.note(find.row.entry.headline, at: find.at)
        }
        for (headline, at) in pool {
            glimpses.note(headline, at: at)
        }
        glimpses = glimpses.pruned(news: news.headlines + news.followed.values.flatMap { $0 }, now: now)
        finished = asOf ?? now
        done = true
        save()
        if news.sound {
            look(news)
        }
    }

    // undo takes back the last Caught Up and shows its list again.
    public func undo() {
        guard done, let before else {
            return
        }
        glimpses = before.glimpses
        finished = before.finished
        self.before = nil
        done = false
        save()
    }

    // settle waits until the records are on disk.
    public func settle() async {
        await journal.settle()
    }

    // clear drops the list.
    private func clear() {
        list = []
        rest = []
        opened = []
        done = false
        before = nil
        asOf = nil
        more = []
        moreRest = []
        pool = []
    }

    // look finds what has come in that neither the list nor the followed stories behind it hold.
    private func look(_ news: News) {
        guard let updated = news.updated else {
            return
        }
        let held = done ? [] : (list + rest).map(\.row.entry.headline)
        let links = Set(held.flatMap { $0.stories.map(\.id) })
        let pooled = Set(pool.flatMap { $0.headline.stories.map(\.id) })
        let known: (Find) -> Bool = { find in
            let headline = find.row.entry.headline
            return headline.stories.contains { links.contains($0.id) }
                || held.contains { Coverage.same($0.keywords, headline.keywords) }
        }
        let found = find(news, at: updated)
        let general = found.general.filter { !known($0) }
        let follows = found.follows.filter { find in
            !known(find) && !find.row.entry.headline.stories.contains { pooled.contains($0.id) }
        }
        more = Array(general.prefix(Self.limit)) + follows
        moreRest = Array(general.dropFirst(Self.limit))
    }

    // find returns the stories that qualify now: the general ones in the news's own order, then each follow's newest
    // that the reader has no record of and that are not already listed.
    private func find(_ news: News, at: Date) -> (general: [Find], follows: [Find]) {
        let rules = news.settings.alerts
        let make: (Entry, Change) -> Find = { entry, change in
            Find(row: news.rows([entry])[0], change: change, at: at)
        }
        let general = news.headlines.compactMap { headline in
            Change.of(headline, glimpses: glimpses, rules: rules).map { change in
                make(Entry(headline: headline, tag: nil, major: Alerts.major(headline, rules: rules)), change)
            }
        }
        var shown = general.map(\.row.entry.headline.keywords)
        var follows: [Find] = []
        for follow in news.settings.follows {
            var added = 0
            for headline in news.followed[follow.name] ?? [] {
                guard added < Self.perFollow, follows.count < Self.followLimit else {
                    break
                }
                guard !shown.contains(where: { Coverage.same($0, headline.keywords) }),
                    glimpses.match(headline) == nil
                else {
                    continue
                }
                shown.append(headline.keywords)
                follows.append(make(Entry(headline: headline, tag: follow.name, major: false), .new))
                added += 1
            }
        }
        return (general, follows)
    }

    // save writes the records.
    private func save() {
        journal.save(Memory(finished: finished, glimpses: glimpses.all))
    }
}

// CatchUpWords are the lines the shelf says, so the Mac and the iPhone say the same thing.
public enum CatchUpWords {
    // stories counts stories in words.
    public static func stories(_ count: Int) -> String {
        count == 1 ? "1 story" : "\(count) stories"
    }

    // header says what the list covers.
    public static func header(count: Int, finished: Date?, now: Date = Date()) -> String {
        guard let finished else {
            return "The biggest stories right now"
        }
        guard now.timeIntervalSince(finished) < News.freshness else {
            return "\(stories(count)) from the last 24 hours"
        }
        return "\(stories(count)) since \(Stamp.clock(finished, now: now))"
    }

    // note adds that older stories are missing when the reader was away longer than Crier looks back, or returns nil.
    public static func note(finished: Date?, now: Date = Date()) -> String? {
        guard let finished, now.timeIntervalSince(finished) >= News.freshness else {
            return nil
        }
        return "Crier looks back one day, so older stories aren't here."
    }

    // more offers the stories found since a list was made, such as "3 more since 9:42 AM".
    public static func more(_ count: Int, _ word: String, since: Date?, now: Date = Date()) -> String {
        guard let since else {
            return "\(count) \(word)"
        }
        return "\(count) \(word) since \(Stamp.clock(since, now: now))"
    }

    // asOf says how recent the news was when the reader caught up.
    public static func asOf(_ finished: Date?, now: Date = Date()) -> String {
        finished.map { "As of \(Stamp.clock($0, now: now)). The rest is in All News." } ?? "The rest is in All News."
    }

    // rest says how many stories qualified past the limit.
    public static func rest(_ count: Int) -> String {
        count == 1 ? "1 more was big enough to list." : "\(count) more were big enough to list."
    }

    // nothing says that no story qualifies.
    public static func nothing(finished: Date?, now: Date = Date()) -> String {
        guard let finished else {
            return "Nothing big right now"
        }
        guard now.timeIntervalSince(finished) < News.freshness else {
            return "Nothing big in the last 24 hours"
        }
        return "Nothing big since \(Stamp.clock(finished, now: now))"
    }

    // unsure says how many feeds failed.
    public static func unsure(failed: Int, of total: Int) -> String {
        "\(failed) of \(total) feeds didn't answer."
    }

    // spoken is what VoiceOver reads for a row.
    public static func spoken(_ find: Find, seen: Bool, first: Bool, now: Date = Date()) -> String {
        let row = find.row
        var parts = first ? [] : [find.change.label]
        parts += [row.title, row.byline(now: now).replacingOccurrences(of: " · ", with: ", ")]
        if seen {
            parts.append("Seen")
        }
        return parts.joined(separator: ". ") + "."
    }
}
