import Foundation

// Shelf is one place in a news window's sidebar: a slice of the news, the warnings in force, or feed health.
public enum Shelf: Hashable, Sendable, Identifiable {
    // catchUp holds what is new or bigger since the reader last caught up.
    case catchUp
    // all holds every headline.
    case all
    // major holds the headlines that pass the alert rules' outlet count.
    case major
    // saved holds the headlines the reader saved, newest saved first.
    case saved
    // history holds the stories several outlets carried in the past week.
    case history
    // topic holds the headlines a topic's feeds carry.
    case topic(Topic)
    // follow holds every headline found for one follow, by its name.
    case follow(String)
    // emergency holds the Weather Service warnings and watches in force.
    case emergency
    // sources holds every feed and how its last read went.
    case sources

    // id names the shelf uniquely.
    public var id: String {
        switch self {
        case .catchUp: "catchup"
        case .all: "all"
        case .major: "major"
        case .saved: "saved"
        case .history: "history"
        case .topic(let topic): "topic:\(topic.rawValue)"
        case .follow(let name): "follow:\(name)"
        case .emergency: "emergency"
        case .sources: "sources"
        }
    }

    // title names the shelf in the sidebar and the View menu.
    public var title: String {
        switch self {
        case .catchUp: "Catch Up"
        case .all: "All News"
        case .major: "Major"
        case .saved: "Saved"
        case .history: "Past Week"
        case .topic(let topic): topic.title
        case .follow(let name): name
        case .emergency: "Emergency"
        case .sources: "Sources"
        }
    }

    // symbol is the shelf's SF Symbol.
    public var symbol: String {
        switch self {
        case .catchUp: "checkmark.circle"
        case .all: "newspaper"
        case .major: "flame"
        case .saved: "star.fill"
        case .history: "clock.arrow.circlepath"
        case .topic(let topic): topic.symbol
        case .follow: "star"
        case .emergency: "exclamationmark.triangle.fill"
        case .sources: "dot.radiowaves.up.forward"
        }
    }

    // stories reports whether the shelf lists headlines, as opposed to warnings or feeds.
    public var stories: Bool {
        switch self {
        case .emergency, .sources: false
        default: true
        }
    }

    // searchable reports whether the search field filters the shelf. Catch Up is a short list to finish, not to search.
    public var searchable: Bool {
        stories && self != .catchUp
    }

    // groups lays out the sidebar: the news and the saved stories, each topic not turned off, each follow with a query,
    // the emergency shelf while any warning or watch is in force, and the feeds. catchUp and history add those shelves
    // to the news, for a host whose desk keeps their records.
    public static func groups(
        settings: Settings, warnings: Bool, catchUp: Bool = false, history: Bool = false
    ) -> [ShelfGroup] {
        let news: [Shelf] = (catchUp ? [.catchUp] : []) + [.all, .major, .saved] + (history ? [.history] : [])
        var groups = [ShelfGroup(title: "News", shelves: news)]
        let topics = Topic.choosable.filter { settings.level($0) != .off }
        if !topics.isEmpty {
            groups.append(ShelfGroup(title: "Topics", shelves: topics.map(Shelf.topic)))
        }
        let follows = settings.follows.filter { $0.source != nil }
        if !follows.isEmpty {
            groups.append(ShelfGroup(title: "Following", shelves: follows.map { .follow($0.name) }))
        }
        groups.append(ShelfGroup(title: "Crier", shelves: (warnings ? [.emergency] : []) + [.sources]))
        return groups
    }
}

// ShelfGroup is one titled section of the sidebar.
public struct ShelfGroup: Hashable, Sendable, Identifiable {
    // title heads the section.
    public let title: String
    // shelves are the section's places, in order.
    public let shelves: [Shelf]

    // id is the section's title.
    public var id: String {
        title
    }

    // init builds a section.
    public init(title: String, shelves: [Shelf]) {
        self.title = title
        self.shelves = shelves
    }
}

extension Topic {
    // symbol is the topic's SF Symbol in the sidebar.
    public var symbol: String {
        switch self {
        case .top: "star.circle"
        case .world: "globe"
        case .us: "building.columns"
        case .business: "chart.line.uptrend.xyaxis"
        case .tech: "cpu"
        case .science: "atom"
        case .movies: "film"
        case .music: "music.note"
        case .games: "gamecontroller"
        case .entertainment: "sparkles"
        case .sports: "sportscourt"
        case .follow: "star"
        }
    }

    // short is the topic's name in a narrow table column.
    public var short: String {
        switch self {
        case .top: "Top"
        case .world: "World"
        case .us: "U.S."
        case .business: "Business"
        case .tech: "Tech"
        case .science: "Science"
        case .movies: "Movies"
        case .music: "Music"
        case .games: "Games"
        case .entertainment: "Pop culture"
        case .sports: "Sports"
        case .follow: "Following"
        }
    }
}

// StoryRow is one headline as a story table shows it, with a sortable value for every column.
public struct StoryRow: Sendable, Hashable, Identifiable {
    // entry is the headline with its follow tag and major mark.
    public let entry: Entry
    // rank is the headline's place in the news's own order, from 1.
    public let rank: Int
    // label names the row's topic, or its follow for a followed headline.
    public let label: String
    // outlets is how many outlets carry the headline.
    public let outlets: Int
    // reports is how many of the outlets did their own reporting.
    public let reports: Int
    // source is the lead story's outlet.
    public let source: String
    // broke is when the first story went out, or the distant past when no story says.
    public let broke: Date
    // moved is when the newest story went out, or the distant past when no story says.
    public let moved: Date

    // init builds the row for an entry at a rank, under a topic.
    public init(entry: Entry, rank: Int, topic: Topic) {
        self.entry = entry
        self.rank = rank
        label = entry.tag ?? topic.short
        outlets = entry.headline.outlets.count
        reports = entry.headline.reports
        source = entry.headline.lead.outlet
        broke = entry.headline.first ?? .distantPast
        moved = entry.headline.latest ?? .distantPast
    }

    // id is the headline's id.
    public var id: String {
        entry.id
    }

    // title is the lead story's title.
    public var title: String {
        entry.headline.lead.title
    }

    // major orders major headlines first when sorted from 0.
    public var major: Int {
        entry.major ? 0 : 1
    }

    // byline names the lead outlet, how many outlets carry the story and report it themselves, and when it last moved.
    public func byline(now: Date = Date()) -> String {
        var parts = [source, Coverage.carried(outlets: outlets, reports: reports)]
        if moved != .distantPast {
            parts.append(Stamp.clock(moved, now: now))
        }
        return parts.joined(separator: " · ")
    }

    // matches reports whether every word of a search appears in a story title or an outlet, ignoring case and
    // accents. An empty search matches every row.
    public func matches(_ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else {
            return true
        }
        let haystack = (entry.headline.stories.map(\.title) + entry.headline.outlets + [label])
            .joined(separator: "\n")
        return words.allSatisfy { haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
