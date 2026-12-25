import Foundation

// Headline is one news event: every story from every feed that reports it.
public struct Headline: Sendable, Hashable, Identifiable {
    // lead is the story whose title and link represent the event: the best ranked or newest story whose title
    // covers this event alone, falling back to the first story when every title is a roundup.
    public let lead: Story
    // stories holds every story about the event, lead first.
    public let stories: [Story]
    // outlets lists the distinct publishers reporting the event, sorted by name.
    public let outlets: [String]
    // keywords are the lead title's significant words, used to recognize the event again later.
    public let keywords: Set<String>
    // reports is how many of the outlets did their own reporting, with every reprint of one story counted once.
    public let reports: Int
    // interest is how much the reader wants the event's topic. News sets it from the feeds that carry the event.
    public internal(set) var interest = Interest.normal

    // init builds an event and counts how many outlets did their own reporting.
    init(lead: Story, stories: [Story], outlets: [String], keywords: Set<String>) {
        self.lead = lead
        self.stories = stories
        self.outlets = outlets
        self.keywords = keywords
        reports = Coverage.reports(stories)
    }

    // id is the lead story's id.
    public var id: String {
        lead.id
    }

    // first is the earliest publish date among the stories, if any has one.
    public var first: Date? {
        stories.compactMap(\.published).min()
    }

    // latest is the newest publish date among the stories, if any has one. It says how fresh the event is.
    public var latest: Date? {
        stories.compactMap(\.published).max()
    }

    // rank is the best editor ranking among the stories, if any feed ranks one.
    public var rank: Int? {
        stories.compactMap(\.rank).min()
    }

    // reach is how far the event has spread, for ranking: every outlet's own report, plus a little for reprints. A wire
    // story carried everywhere still ranks well, though it is one report.
    public var reach: Int {
        reports + max(0, outlets.count - reports) / Coverage.reprintsPerReport
    }

    // summary is the lead story's summary, or the first other story's when the lead's feed gives none.
    public var summary: String? {
        lead.summary ?? stories.lazy.compactMap(\.summary).first
    }
}

// Coverage groups stories about the same event and ranks the events.
public enum Coverage {
    // stopWords are common words that say nothing about which event a headline covers.
    static let stopWords: Set<String> = [
        "the", "and", "for", "with", "from", "into", "over", "after", "about", "than", "this", "that", "what",
        "who", "how", "why", "will", "can", "could", "may", "not", "but", "his", "her", "their", "they", "she",
        "you", "our", "out", "off", "down", "are", "was", "were", "been", "has", "have", "had", "its", "more",
        "new", "amid", "says", "said", "live", "update", "updates", "latest", "news", "video", "watch",
    ]

    // keywords returns a title's significant words: lowercased, three letters or longer, without stop words,
    // and with a plural "s" dropped from longer words so "flips" matches "flip".
    public static func keywords(_ title: String) -> Set<String> {
        let folded = title.lowercased().replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
        var words = Set<String>()
        for part in folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            var word = String(part)
            guard word.count >= 3, !stopWords.contains(word) else {
                continue
            }
            if word.count > 4, word.hasSuffix("s") {
                word.removeLast()
            }
            words.insert(word)
        }
        return words
    }

    // same reports whether two keyword sets describe one event: at least three shared words, covering at
    // least half of the shorter set.
    public static func same(_ a: Set<String>, _ b: Set<String>) -> Bool {
        let shared = a.intersection(b).count
        let shorter = min(a.count, b.count)
        return shared >= 3 && shorter > 0 && Double(shared) / Double(shorter) >= 0.5
    }

    // roundupMarkers are phrases that mark a newsletter or digest title rather than a single story.
    static let roundupMarkers = [
        "morning brief", "morning bid", "evening brief", "daily brief", "newsletter", "roundup", "round-up",
        "what to know today", "the week in", "the day in", "headlines today", "top stories",
    ]

    // abbreviations end with a period inside a single-story title, so a period after one is no sentence break.
    static let abbreviations: Set<String> = [
        "mr", "mrs", "ms", "dr", "st", "jr", "sr", "gov", "sen", "rep", "gen", "lt", "col", "maj", "capt", "adm",
        "sgt", "prof", "rev", "mt", "ft", "inc", "corp",
        "ltd", "co", "vs", "no", "jan", "feb", "mar", "apr", "aug", "sept", "sep", "oct", "nov", "dec", "est",
    ]

    // roundup reports whether a title reads as a digest of several stories: it carries a newsletter marker, or
    // a period ends a sentence and another begins inside it, as in "Peltola flips Alaska's seat. And, Nvidia
    // won't reinstate Huang". Question and exclamation marks do not count, since single-story titles use them.
    public static func roundup(_ title: String) -> Bool {
        let folded = title.lowercased()
        if roundupMarkers.contains(where: { folded.contains($0) }) {
            return true
        }
        let words = title.split(separator: " ")
        for (index, word) in words.enumerated() where index < words.count - 1 && word.hasSuffix(".") {
            let stem = word.dropLast().trimmingCharacters(in: .punctuationCharacters)
            guard stem.count >= 2, !stem.contains("."), !abbreviations.contains(stem.lowercased()) else {
                continue
            }
            if stem.count <= 2, stem == stem.uppercased() {
                continue
            }
            if let next = words[index + 1].first(where: \.isLetter), next.isUppercase {
                return true
            }
        }
        return false
    }

    // outletKey folds an outlet name so one newsroom counts once under the names its feeds give it: "The Guardian"
    // and "Guardian", "BBC News" and "BBC", "Space.com" and "Space", and "ABC News - Breaking News, Latest News and
    // Videos" and "ABC News".
    static func outletKey(_ outlet: String) -> String {
        var key = outlet.lowercased().trimmingCharacters(in: .whitespaces)
        if let tagline = key.range(of: " - ") {
            key = String(key[..<tagline.lowerBound])
        }
        if key.hasPrefix("the ") {
            key.removeFirst(4)
        }
        if key.hasSuffix(".com") {
            key.removeLast(4)
        }
        if key.hasSuffix(" news") {
            key.removeLast(5)
        }
        return key.trimmingCharacters(in: .whitespaces)
    }

    // outlets lists the distinct publishers of the stories, sorted by name, each under the first name its feeds
    // give it.
    static func outlets(_ stories: [Story]) -> [String] {
        var names: [String: String] = [:]
        for story in stories {
            names[outletKey(story.outlet)] = names[outletKey(story.outlet)] ?? story.outlet
        }
        return names.values.sorted()
    }

    // minWording is how many words two titles must share to be one story reprinted. Shorter titles match by chance,
    // as when every newsroom writes the same few words about a death.
    static let minWording = 8
    // minSummary is how many opening words two summaries must share to be one story reprinted.
    static let minSummary = 12
    // reprintsPerReport is how many reprints rank an event as high as one more outlet's own report.
    static let reprintsPerReport = 4
    // agencies maps the names news agencies go by, folded by outletKey, to the name shown.
    static let agencies = [
        "ap": "Associated Press", "associated press": "Associated Press", "reuters": "Reuters", "afp": "AFP",
        "agence france-presse": "AFP", "upi": "UPI", "united press international": "UPI",
    ]

    // wording returns a text's words in order, lowercased and without punctuation.
    static func wording(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "")
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    // agency names the news agency behind a story: the outlet itself, or the one a dateline such as "WASHINGTON (AP)"
    // credits at the start of the summary. It is nil for an outlet's own story.
    static func agency(_ story: Story) -> String? {
        if let name = agencies[outletKey(story.outlet)] {
            return name
        }
        guard let summary = story.summary,
            let mark = summary.prefix(80).range(of: "\\((AP|Reuters|REUTERS|AFP|UPI)\\)", options: .regularExpression)
        else {
            return nil
        }
        return agencies[summary[mark].dropFirst().dropLast().lowercased()]
    }

    // copies groups the positions of the stories that are one story reprinted, in order of each group's first story. Two
    // stories are the same when an agency they both credit wrote them, when one long title starts with all the words
    // of the other, or when their summaries open with the same words. Anything less certain stays apart, since
    // merging separate reports would hide major news.
    static func copies(_ stories: [Story]) -> [[Int]] {
        guard stories.count > 1 else {
            return stories.indices.map { [$0] }
        }
        let titles = stories.map { wording($0.title) }
        let summaries = stories.map { Array(wording($0.summary ?? "").prefix(minSummary)) }
        let credits = stories.map(agency)
        var home = Array(stories.indices)
        for b in stories.indices {
            for a in 0..<b where home[a] != home[b] {
                let shorter = min(titles[a].count, titles[b].count)
                let sameTitle = shorter >= minWording && titles[a].prefix(shorter) == titles[b].prefix(shorter)
                let sameSummary = summaries[a].count == minSummary && summaries[a] == summaries[b]
                let sameAgency = credits[a] != nil && credits[a] == credits[b]
                if sameTitle || sameSummary || sameAgency {
                    let (kept, moved) = (min(home[a], home[b]), max(home[a], home[b]))
                    home = home.map { $0 == moved ? kept : $0 }
                }
            }
        }
        return Dictionary(grouping: stories.indices, by: { home[$0] }).values.map { $0.sorted() }
            .sorted { $0[0] < $1[0] }
    }

    // reports counts the outlets that did their own reporting. An outlet with a story no other outlet ran counts as
    // one. A reprinted story counts as one more only when none of its outlets already counted, so ten outlets
    // running one agency story are one report.
    public static func reports(_ stories: [Story]) -> Int {
        let keys = stories.map { outletKey($0.outlet) }
        let groups = copies(stories).map { Set($0.map { keys[$0] }) }
        let own = Set(groups.filter { $0.count == 1 }.flatMap { $0 })
        let shared = groups.filter { $0.count > 1 && $0.isDisjoint(with: own) }.count
        return min(own.count + shared, Set(keys).count)
    }

    // credits says whose story each reprint is, by the reprint's id: the agency that wrote it, or the outlet that ran
    // it first. Stories that are an outlet's own have no entry.
    public static func credits(_ stories: [Story]) -> [String: String] {
        var credits: [String: String] = [:]
        for group in copies(stories) {
            let run = group.map { stories[$0] }
            if let agency = run.lazy.compactMap(agency).first {
                for story in run where agencies[outletKey(story.outlet)] == nil {
                    credits[story.id] = "\(agency) story"
                }
                continue
            }
            guard
                let first = run.min(by: {
                    ($0.published ?? .distantFuture) < ($1.published ?? .distantFuture)
                })
            else {
                continue
            }
            for story in run where outletKey(story.outlet) != outletKey(first.outlet) {
                credits[story.id] = "Same story as \(first.outlet)"
            }
        }
        return credits
    }

    // carried says how many outlets carry an event, and how many did their own reporting when some only reprint it.
    public static func carried(outlets: Int, reports: Int) -> String {
        let text = outlets == 1 ? "1 outlet" : "\(outlets) outlets"
        guard reports < outlets else {
            return text
        }
        return text + (reports == 1 ? ", 1 report" : ", \(reports) reports")
    }

    // group gathers stories into headlines and returns them most important first: wider reach first, then more
    // outlets, then a better editor ranking, then the newest.
    public static func group(_ stories: [Story]) -> [Headline] {
        let ordered = stories.sorted { a, b in
            switch (a.rank, b.rank) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return (a.published ?? .distantPast) > (b.published ?? .distantPast)
            }
        }
        var groups: [(keywords: [Set<String>], stories: [Story])] = []
        var seenLinks = Set<String>()
        for story in ordered where seenLinks.insert(story.id).inserted {
            let words = keywords(story.title)
            if let index = groups.firstIndex(where: { group in group.keywords.contains { same($0, words) } }) {
                groups[index].keywords.append(words)
                groups[index].stories.append(story)
            } else {
                groups.append((keywords: [words], stories: [story]))
            }
        }
        let headlines = groups.map { group in
            let lead = group.stories.firstIndex { !roundup($0.title) } ?? 0
            var stories = group.stories
            stories.insert(stories.remove(at: lead), at: 0)
            return Headline(
                lead: stories[0], stories: stories, outlets: outlets(stories), keywords: group.keywords[lead]
            )
        }
        return headlines.sorted { a, b in
            if a.reach != b.reach {
                return a.reach > b.reach
            }
            if a.outlets.count != b.outlets.count {
                return a.outlets.count > b.outlets.count
            }
            switch (a.rank, b.rank) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return (a.first ?? .distantPast) > (b.first ?? .distantPast)
            }
        }
    }
}
