import Foundation
import Observation

// Past is the device's record of one event: every report seen on it, including those that have left the feeds.
public struct Past: Sendable, Hashable, Identifiable {
    // headline is the event with every report kept, under the lead it had when it was last in the news.
    public private(set) var headline: Headline
    // major reports whether the event was major at any read, under the alert rules of the time.
    public private(set) var major: Bool
    // seen is when Crier first saw each report whose feed gives no date, by the story's id.
    private(set) var seen: [String: Date]

    // init starts a record from a headline.
    init(_ headline: Headline, major: Bool, now: Date) {
        self.headline = headline
        self.major = major
        seen = [:]
        for story in headline.stories where story.published == nil {
            seen[story.id] = now
        }
        trim()
    }

    // id is the lead story's id.
    public var id: String {
        headline.id
    }

    // time returns when a report went out, or when Crier first saw it.
    func time(_ story: Story) -> Date {
        story.published ?? seen[story.id] ?? .distantPast
    }

    // moved is when the newest report went out.
    public var moved: Date {
        headline.stories.map(time).max() ?? .distantPast
    }

    // add files a headline's new reports in the record and takes on its lead.
    mutating func add(_ other: Headline, major: Bool, now: Date) {
        self.major = self.major || major
        let known = Set(headline.stories.map(\.id))
        let new = other.stories.filter { !known.contains($0.id) }
        guard !new.isEmpty || other.lead != headline.lead else {
            return
        }
        for story in new where story.published == nil {
            seen[story.id] = now
        }
        let rest = (headline.stories + new).filter { $0.id != other.lead.id }
        rebuild([other.lead] + rest)
        trim()
    }

    // trim keeps at most History.maxStories reports: the lead, every outlet's first report, then the newest others.
    private mutating func trim() {
        let stories = headline.stories
        guard stories.count > History.maxStories else {
            return
        }
        var kept: Set<String> = [stories[0].id]
        var outlets = Set<String>()
        for story in stories.sorted(by: { time($0) < time($1) })
        where outlets.insert(Coverage.outletKey(story.outlet)).inserted && kept.count < History.maxStories {
            kept.insert(story.id)
        }
        for story in stories.sorted(by: { time($0) > time($1) }) where kept.count < History.maxStories {
            kept.insert(story.id)
        }
        seen = seen.filter { kept.contains($0.key) }
        rebuild(stories.filter { kept.contains($0.id) })
    }

    // rebuild makes the headline from its reports, lead first.
    private mutating func rebuild(_ stories: [Story]) {
        headline = Headline(
            lead: stories[0], stories: stories, outlets: Coverage.outlets(stories),
            keywords: Coverage.keywords(stories[0].title))
    }
}

// Past is stored as its reports, since everything else about the headline follows from them.
extension Past: Codable {
    // CodingKeys names the stored fields.
    private enum CodingKeys: String, CodingKey {
        case stories, major, seen
    }

    // init reads a record and refuses one with no reports.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let stories = try c.decode([Story].self, forKey: .stories)
        guard let lead = stories.first else {
            throw DecodingError.dataCorruptedError(forKey: .stories, in: c, debugDescription: "no stories")
        }
        headline = Headline(
            lead: lead, stories: stories, outlets: Coverage.outlets(stories), keywords: Coverage.keywords(lead.title))
        major = try c.decode(Bool.self, forKey: .major)
        seen = try c.decodeIfPresent([String: Date].self, forKey: .seen) ?? [:]
    }

    // encode stores the reports, the major mark, and when undated reports were seen.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(headline.stories, forKey: .stories)
        try c.encode(major, forKey: .major)
        try c.encode(seen, forKey: .seen)
    }
}

// Growth is how an event spread: how many outlets carried it at each time one joined.
public struct Growth: Sendable, Hashable {
    // Step is the number of outlets from one time on.
    public struct Step: Sendable, Hashable {
        // at is when the count changed.
        public let at: Date
        // outlets is the count from then on.
        public let outlets: Int
    }

    // steps are the counts, earliest first. Each is higher than the one before.
    public let steps: [Step]
    // major is when enough outlets had reported the event themselves to make it major, or nil when it never was.
    public let major: Date?
    // bar is the outlet count at that moment.
    public let bar: Int?

    // init works out how an event spread, or returns nil for one with fewer than three outlets or a single time.
    // interest is how much the reader wants the event's topic, which sets how many outlets make it major.
    public init?(_ past: Past, rules: AlertRules, interest: Interest = .normal) {
        let dated = past.headline.stories.map { (at: past.time($0), story: $0) }
            .filter { $0.at != .distantPast }.sorted { $0.at < $1.at }
        var outlets = Set<String>()
        var steps: [Step] = []
        for (at, story) in dated where outlets.insert(Coverage.outletKey(story.outlet)).inserted {
            if steps.last?.at == at {
                steps.removeLast()
            }
            steps.append(Step(at: at, outlets: outlets.count))
        }
        guard steps.count > 1, outlets.count >= History.minOutlets else {
            return nil
        }
        self.steps = steps
        guard past.major else {
            major = nil
            bar = nil
            return
        }
        // The count of separate reports only grows with time, so a search finds the first step that is high enough.
        let need = rules.minOutlets * interest.majorFactor
        var low = 0
        var high = steps.count
        while low < high {
            let middle = (low + high) / 2
            let stories = dated.prefix { $0.at <= steps[middle].at }.map(\.story)
            if Coverage.reports(stories) >= need {
                high = middle
            } else {
                low = middle + 1
            }
        }
        major = low < steps.count ? steps[low].at : nil
        bar = low < steps.count ? steps[low].outlets : nil
    }

    // sentence says how the event spread in words.
    public func sentence(now: Date = Date()) -> String {
        guard let first = steps.first, let last = steps.last else {
            return ""
        }
        let start = first.outlets == 1 ? "1 outlet" : "\(first.outlets) outlets"
        var text = "\(start) at \(Stamp.clock(first.at, now: now)), "
        text += "\(last.outlets) by \(Stamp.clock(last.at, now: now))."
        if let major {
            text += " Major at \(Stamp.clock(major, now: now))."
        }
        return text
    }
}

// History keeps a week of the stories several outlets carried, newest first, in a JSON file on the device.
@MainActor
@Observable
public final class History {
    // past are the recorded events, newest report first.
    public private(set) var past: [Past] = []

    // journal keeps the records on disk.
    @ObservationIgnored private let journal: Journal<[Past]>
    // owners maps every recorded report's id to its record's place in past.
    @ObservationIgnored private var owners: [String: Int] = [:]

    // minOutlets is how many outlets must carry a story before it is kept.
    public nonisolated static let minOutlets = 3
    // span is how long an event is kept after its last report.
    public nonisolated static let span: TimeInterval = 7 * 24 * 3600
    // gap is the longest silence after which a headline with the same words still belongs to an old record.
    nonisolated static let gap: TimeInterval = 48 * 3600
    // maxEvents is the most events kept.
    nonisolated static let maxEvents = 1500
    // maxStories is the most reports kept for one event.
    nonisolated static let maxStories = 80

    // init reads the records from the file, or keeps them in memory only when it is nil.
    public init(file: URL?) {
        journal = Journal(name: "story history", file: file)
        past = journal.load() ?? []
        index()
    }

    // record files the headlines of one read: in the record that shares a report with them, or the one with the same
    // words that moved lately, or a new one when enough outlets carry the story. Then it drops what is too old.
    public func record(_ headlines: [Headline], rules: AlertRules, now: Date = Date()) {
        var records = past
        var taken = Set<Int>()
        for headline in headlines {
            let major = Alerts.major(headline, rules: rules)
            var place = headline.stories.lazy.compactMap { self.owners[$0.id] }.first
            if place == nil {
                guard headline.outlets.count >= Self.minOutlets else {
                    continue
                }
                let first = headline.first ?? now
                place = past.indices.first { index in
                    !taken.contains(index) && Coverage.same(past[index].headline.keywords, headline.keywords)
                        && first.timeIntervalSince(past[index].moved) < Self.gap
                }
            }
            if let place {
                taken.insert(place)
                records[place].add(headline, major: major, now: now)
            } else {
                records.append(Past(headline, major: major, now: now))
            }
        }
        let dated = records.map { (moved: $0.moved, record: $0) }
            .filter { now.timeIntervalSince($0.moved) < Self.span }
            .sorted { $0.moved > $1.moved }
        records = dated.prefix(Self.maxEvents).map(\.record)
        guard records != past else {
            return
        }
        past = records
        index()
        journal.save(past)
    }

    // find returns the record that shares a report with a headline, if one does.
    public func find(_ headline: Headline) -> Past? {
        headline.stories.lazy.compactMap { self.owners[$0.id] }.first.map { past[$0] }
    }

    // settle waits until the records are on disk.
    public func settle() async {
        await journal.settle()
    }

    // index maps every report to its record.
    private func index() {
        owners = [:]
        for (place, record) in past.enumerated() {
            for story in record.headline.stories {
                owners[story.id] = owners[story.id] ?? place
            }
        }
    }
}
