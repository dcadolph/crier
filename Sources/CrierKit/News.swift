import Foundation
import Observation

// Entry is one item in the ticker.
public struct Entry: Sendable, Hashable, Identifiable {
    // headline is the event shown.
    public let headline: Headline
    // tag names the follow the headline came from, or nil for general news.
    public let tag: String?
    // major reports whether the event passes the alert rules' outlet count.
    public let major: Bool

    // id is the headline's id.
    public var id: String {
        headline.id
    }

    // init builds an entry.
    public init(headline: Headline, tag: String?, major: Bool) {
        self.headline = headline
        self.tag = tag
        self.major = major
    }
}

// Fetch reads the body of a web address.
public typealias Fetch = @Sendable (URL) async throws -> Data

// News reads the feeds on a timer and keeps the ranked headlines and the ticker entries current.
@MainActor
@Observable
public final class News {
    // headlines are every event from the topic feeds, ranked by outlet count weighed by the reader's interest,
    // with major only topics held back until a story is major.
    public private(set) var headlines: [Headline] = []
    // held are the headlines a Major only topic keeps out of the ticker until they are major, best first. The
    // news window still lists them under that topic, so choosing it never shows an empty list for no reason.
    public private(set) var held: [Headline] = []
    // entries are the ticker's items: the top general headlines with each follow's newest stories mixed in.
    public private(set) var entries: [Entry] = []
    // listed are the ticker's entries followed by every other headline, for a full list of the news.
    public var listed: [Entry] {
        let shown = Set(entries.map(\.id))
        let rules = settings.alerts
        return entries
            + headlines.filter { !shown.contains($0.id) }.map {
                Entry(headline: $0, tag: nil, major: Alerts.major($0, rules: rules))
            }
    }

    // followed holds every headline found for each follow, newest first, by the follow's name. The ticker takes
    // only the first few of each.
    public private(set) var followed: [String: [Headline]] = [:]

    // updated is when the last refresh finished.
    public private(set) var updated: Date?
    // failures maps a feed id to why its last read failed, in plain words.
    public private(set) var failures: [String: String] = [:]
    // lastReadCount is how many feeds the last refresh tried to read.
    @ObservationIgnored public private(set) var lastReadCount = 0
    // unreachable reports whether the last refresh read every feed and every read failed, leaving nothing to show.
    public var unreachable: Bool {
        updated != nil && headlines.isEmpty && held.isEmpty && lastReadCount > 0 && failures.count == lastReadCount
    }
    // sound reports whether the last refresh is good enough to rely on: it found headlines and at most half the feeds
    // failed.
    public var sound: Bool {
        !headlines.isEmpty && failures.count * 2 <= settings.sources.count
    }
    // refreshing reports whether a refresh is running.
    public private(set) var refreshing = false

    // settings are the reader's choices. Changing them takes effect on the next refresh.
    public var settings: Settings
    // onRefresh runs after every refresh with the new headlines. first is true for the first refresh after
    // launch, so callers can skip alerts for stories that were already out.
    @ObservationIgnored public var onRefresh: ((_ headlines: [Headline], _ first: Bool) -> Void)?

    // fetch reads one feed.
    @ObservationIgnored private let fetch: Fetch
    // maxReads is how many feeds are read at once. Each read holds its whole feed in memory until it is
    // parsed, so the cap bounds memory, which matters most in a widget extension.
    @ObservationIgnored private let maxReads: Int
    // cache keeps each feed's last good stories, so one failed read never empties the ticker.
    @ObservationIgnored private var cache: [String: [Story]] = [:]
    // loop is the timer task.
    @ObservationIgnored private var loop: Task<Void, Never>?
    // refreshed counts finished refreshes.
    @ObservationIgnored private var refreshed = 0
    // feeds maps each feed read in the last rebuild by its id, to tell which topics carry a headline.
    @ObservationIgnored private var feeds: [String: Source] = [:]

    // maxEntries is how many general headlines the ticker carries.
    public static let maxEntries = 24
    // perFollow is how many stories each follow adds to the ticker.
    public static let perFollow = 2
    // freshness is how old a story may be and stay in the ticker.
    public nonisolated static let freshness: TimeInterval = 24 * 3600

    // init builds the model. fetch defaults to a plain HTTPS read, and maxReads caps the feeds read at once.
    public init(
        settings: Settings = Settings(), fetch: @escaping Fetch = { try await News.download($0) }, maxReads: Int = 6
    ) {
        self.settings = settings
        self.fetch = fetch
        self.maxReads = max(1, maxReads)
    }

    // current reports whether the last refresh is as recent as the timer allows, with a minute to spare. After a sleep it
    // is not, though the old headlines are still here.
    public func current(now: Date = Date()) -> Bool {
        guard let updated else {
            return false
        }
        return now.timeIntervalSince(updated) <= (max(1, settings.refreshMinutes) + 1) * 60
    }

    // start refreshes now and then on the settings' interval until stop.
    public func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                let minutes = self?.settings.refreshMinutes ?? 5
                try? await Task.sleep(for: .seconds(max(1, minutes) * 60))
            }
        }
    }

    // stop ends the timer.
    public func stop() {
        loop?.cancel()
        loop = nil
    }

    // refresh reads every feed, at most maxReads at a time, then rebuilds the headlines and entries.
    public func refresh() async {
        guard !refreshing else {
            return
        }
        refreshing = true
        defer { refreshing = false }
        let sources = settings.sources
        let fetch = fetch
        let window = maxReads
        let results = await withTaskGroup(of: (Source, Result<[Story], Error>).self) { group in
            var waiting = sources[...]
            let read: @Sendable (Source) async -> (Source, Result<[Story], Error>) = { source in
                do {
                    return (source, .success(try FeedParser.parse(try await fetch(source.url), source: source)))
                } catch {
                    return (source, .failure(error))
                }
            }
            for source in waiting.prefix(window) {
                group.addTask { await read(source) }
            }
            waiting = waiting.dropFirst(window)
            var all: [(Source, Result<[Story], Error>)] = []
            for await result in group {
                all.append(result)
                if let source = waiting.first {
                    waiting = waiting.dropFirst()
                    group.addTask { await read(source) }
                }
            }
            return all
        }
        var failed: [String: String] = [:]
        for (source, result) in results {
            switch result {
            case .success(let stories):
                cache[source.id] = stories
            case .failure(let error):
                failed[source.id] = Self.reason(error)
            }
        }
        let ids = Set(sources.map(\.id))
        cache = cache.filter { ids.contains($0.key) }
        failures = failed
        lastReadCount = sources.count
        rebuild(sources: sources, now: Date())
        updated = Date()
        refreshed += 1
        onRefresh?(headlines, refreshed == 1)
    }

    // rebuild ranks the cached stories into headlines and lays out the ticker entries.
    func rebuild(sources: [Source], now: Date) {
        let byID = Dictionary(sources.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        feeds = byID
        let fresh: (Story) -> Bool = { story in
            guard let published = story.published else {
                return true
            }
            return now.timeIntervalSince(published) < Self.freshness
        }
        var general: [Story] = []
        var followed: [String: [Story]] = [:]
        for (id, stories) in cache {
            guard let source = byID[id] else {
                continue
            }
            let kept = stories.filter(fresh)
            if source.topic == .follow {
                followed[id] = kept
            } else {
                general += kept
            }
        }
        let rules = settings.alerts
        let weighed = Coverage.group(general).enumerated().map { index, headline in
            var headline = headline
            headline.interest = interest(headline, sources: byID)
            return (index: index, headline: headline)
        }
        let ranked = weighed.sorted { a, b in
            let x = Self.score(a.headline)
            let y = Self.score(b.headline)
            return x != y ? x > y : a.index < b.index
        }
        .map(\.headline)
        let waits: (Headline) -> Bool = { $0.interest == .majorOnly && !Alerts.major($0, rules: rules) }
        headlines = ranked.filter { !waits($0) }
        held = ranked.filter(waits)
        var items = headlines.prefix(Self.maxEntries).map {
            Entry(headline: $0, tag: nil, major: Alerts.major($0, rules: rules))
        }
        var shown = Set(items.map(\.headline.keywords))
        var slot = 3
        var found: [String: [Headline]] = [:]
        for follow in settings.follows {
            guard let source = follow.source else {
                continue
            }
            let stories = (followed[source.id] ?? []).filter { follow.matches($0.title) }.sorted {
                ($0.published ?? .distantPast) > ($1.published ?? .distantPast)
            }
            let grouped = Coverage.group(stories).sorted {
                ($0.latest ?? .distantPast) > ($1.latest ?? .distantPast)
            }
            found[follow.name] = grouped
            var added = 0
            for headline in grouped where added < Self.perFollow {
                if shown.contains(where: { Coverage.same($0, headline.keywords) }) {
                    continue
                }
                shown.insert(headline.keywords)
                items.insert(Entry(headline: headline, tag: follow.name, major: false), at: min(slot, items.count))
                slot += 4
                added += 1
            }
        }
        entries = items
        self.followed = found
    }

    // topics returns every topic whose feeds carry a headline.
    public func topics(_ headline: Headline) -> Set<Topic> {
        Set(headline.stories.compactMap { feeds[$0.sourceID]?.topic })
    }

    // topic returns the topic a headline belongs to: the one held by most of its stories, the earlier topic on a
    // tie, leaving out the general top story feeds unless they are all that carry it.
    public func topic(_ headline: Headline) -> Topic {
        var counts: [Topic: Int] = [:]
        for story in headline.stories {
            if let topic = feeds[story.sourceID]?.topic, topic != .top {
                counts[topic, default: 0] += 1
            }
        }
        let most = counts.max { a, b in a.value != b.value ? a.value < b.value : a.key > b.key }
        return most?.key ?? .top
    }

    // rows returns a shelf's headlines as story table rows in the news's own order. Shelves that hold warnings or
    // feeds have none, and neither do Catch Up, the saved shelf, and the past week, whose rows come from the desk.
    public func rows(for shelf: Shelf) -> [StoryRow] {
        let picked: [Entry]
        switch shelf {
        case .all:
            picked = listed
        case .major:
            picked = listed.filter(\.major)
        case .topic(let topic):
            let waiting = settings.level(topic) == .majorOnly ? held.filter { topics($0).contains(topic) } : []
            picked =
                listed.filter { topics($0.headline).contains(topic) }
                + waiting.map { Entry(headline: $0, tag: nil, major: false) }
        case .follow(let name):
            picked = (followed[name] ?? []).map { Entry(headline: $0, tag: name, major: false) }
        case .catchUp, .saved, .history, .emergency, .sources:
            picked = []
        }
        return rows(picked)
    }

    // rows numbers entries as story table rows, in order, under their topics.
    public func rows(_ entries: [Entry]) -> [StoryRow] {
        entries.enumerated().map { index, entry in
            StoryRow(entry: entry, rank: index + 1, topic: topic(entry.headline))
        }
    }

    // interest returns how much the reader wants a headline: the interest held by most of its stories, the
    // lower one on a tie, leaving out the general top story feeds unless they are all that carry it.
    func interest(_ headline: Headline, sources: [String: Source]) -> Interest {
        var counts: [Interest: Int] = [:]
        for story in headline.stories {
            if let topic = sources[story.sourceID]?.topic, topic != .top {
                counts[settings.level(topic), default: 0] += 1
            }
        }
        let most = counts.max { a, b in a.value != b.value ? a.value < b.value : a.key > b.key }
        return most?.key ?? settings.level(.top)
    }

    // score ranks a headline: its reach weighed by the reader's interest in its topic.
    static func score(_ headline: Headline) -> Double {
        Double(headline.reach) * headline.interest.weight
    }

    // reason says in plain words why a feed could not be read.
    public nonisolated static func reason(_ error: Error) -> String {
        switch error {
        case FeedError.status(let code):
            return "The server answered with status \(code) instead of the feed."
        case FeedError.malformed:
            return "The address answered, but not with an RSS or Atom feed."
        case let error as URLError:
            switch error.code {
            case .appTransportSecurityRequiresSecureConnection:
                #if os(macOS)
                    return "The feed sends Crier to a plain http address, which macOS blocks. Use its https address."
                #else
                    return
                        "The feed sends Crier to a plain http address, which the system blocks. Use its https address."
                #endif
            case .timedOut:
                return "The feed took longer than 20 seconds to answer."
            case .notConnectedToInternet, .networkConnectionLost:
                #if os(macOS)
                    return "The Mac is offline."
                #else
                    return "This device is offline."
                #endif
            case .cannotFindHost, .dnsLookupFailed:
                return "The feed's server could not be found."
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate:
                return "The feed's secure connection failed."
            default:
                return error.localizedDescription
            }
        default:
            return error.localizedDescription
        }
    }

    // session reads every feed. It keeps no cache, cookies, or credentials, so a read leaves nothing on disk,
    // and one session serves every read, since a session per read takes more memory.
    private nonisolated static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration)
    }()

    // download reads a web address with a short timeout and a plain user agent, and refuses any status
    // other than 200.
    public nonisolated static func download(_ url: URL, timeout: TimeInterval = 20) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        #if os(macOS)
            request.setValue("Crier/1.0 (macOS news ticker)", forHTTPHeaderField: "User-Agent")
        #else
            request.setValue("Crier/1.0 (iOS news reader)", forHTTPHeaderField: "User-Agent")
        #endif
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw FeedError.status(http.statusCode)
        }
        return data
    }
}
