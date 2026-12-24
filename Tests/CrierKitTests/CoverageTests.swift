import Foundation
import Testing

@testable import CrierKit

// RoundupCase is one roundup expectation.
struct RoundupCase: Sendable, CustomTestStringConvertible {
    // title is the headline to check.
    let title: String
    // want reports whether the title should read as a roundup.
    let want: Bool

    // testDescription labels the case in test output.
    var testDescription: String { title }
}

// roundupCases covers sentence breaks, markers, abbreviations, and punctuation single stories use.
let roundupCases: [RoundupCase] = [
    RoundupCase(  // Test 0: Two stories joined by a sentence break.
        title: "Mary Peltola flips Alaska's Senate seat. And, Nvidia won't reinstate Jensen Huang", want: true),
    RoundupCase(  // Test 1: Newsletter marker.
        title: "Morning Bid: Jensen Huang's last hurrah, and a nervy future for Nvidia", want: true),
    RoundupCase(title: "Your Evening Brief: Storms, stocks, and a Senate vote", want: true),  // Test 2: Marker.
    RoundupCase(title: "Mary Peltola flips Alaska seat, giving Democrats a 56-44 edge", want: false),  // Test 3.
    RoundupCase(title: "U.S. Senate passes budget after long night", want: false),  // Test 4: Initials.
    RoundupCase(title: "Gov. Abbott signs flood bill into law", want: false),  // Test 5: Abbreviation.
    RoundupCase(title: "RFK Jr. says agency will work to regain status", want: false),  // Test 6: Jr.
    RoundupCase(  // Test 7: A question then a sentence is one story.
        title: "Why are the 49ers so popular in Mexico? Alfredo Gutiérrez explains", want: false),
    RoundupCase(title: "Rocket lands safely.", want: false),  // Test 8: A closing period.
    RoundupCase(title: "Voyager 1 is now a full light day from Earth", want: false),  // Test 9: Plain.
]

// CoverageTests covers keywords, matching, roundups, grouping, lead choice, and ranking.
struct CoverageTests {
    // keywords drops short and stop words, folds apostrophes and case, and drops a plural s.
    @Test func keywords() {
        #expect(
            Coverage.keywords("Peltola flips Alaska's Senate seat") == ["peltola", "flip", "alaska", "senate", "seat"])
        #expect(Coverage.keywords("The new update on AI") == [])
    }

    // same needs three shared words covering half the shorter set.
    @Test func same() {
        let a: Set = ["senate", "budget", "vote", "passes"]
        #expect(Coverage.same(a, ["senate", "budget", "vote"]))
        #expect(!Coverage.same(a, ["senate", "budget", "night"]))
        let long: Set = ["senate", "budget", "vote", "one", "two", "three", "four", "five"]
        #expect(!Coverage.same(long, ["senate", "budget", "vote", "six", "seven", "eight", "nine", "ten"]))
    }

    // roundup reports digest titles.
    @Test(arguments: roundupCases) func roundup(_ test: RoundupCase) {
        #expect(Coverage.roundup(test.title) == test.want)
    }

    // groupPrefersPlainLead keeps a roundup that ranks first from leading its event.
    @Test func groupPrefersPlainLead() {
        let roundup = story(
            "Peltola flips Alaska Senate seat. And, Nvidia won't reinstate Huang", outlet: "NPR", hoursAgo: 1,
            source: "g", rank: 0)
        let plain = story("Peltola flips Alaska Senate seat for Democrats", outlet: "Post", hoursAgo: 2)
        let headlines = Coverage.group([roundup, plain])
        #expect(headlines.count == 1)
        #expect(headlines[0].lead == plain)
        #expect(headlines[0].stories == [plain, roundup])
        #expect(headlines[0].keywords == Coverage.keywords(plain.title))
    }

    // latestIsNewest dates an event by its newest report, so a story that broke yesterday and is still
    // running reads as fresh.
    @Test func latestIsNewest() {
        let old = story("Leaders open the summit in Seoul", outlet: "Wire", hoursAgo: 30)
        let new = story("Leaders open the summit in Seoul with trade talks", outlet: "Post", hoursAgo: 0.5)
        let headlines = Coverage.group([old, new])
        #expect(headlines.count == 1)
        #expect(headlines[0].first == old.published)
        #expect(headlines[0].latest == new.published)
        #expect(headline("Undated story about the harbor", outlets: 1, hoursAgo: 2).latest != nil)
    }

    // groupKeepsRoundupWhenAlone leads with a roundup when no plain title covers the event.
    @Test func groupKeepsRoundupWhenAlone() {
        let roundup = story("Morning Brief: storms sweep the plains")
        #expect(Coverage.group([roundup]).map(\.lead) == [roundup])
    }

    // groupRanks puts more outlets first, then a better editor rank, then the newest, and counts an outlet
    // once with or without "The".
    @Test func groupRanks() {
        let stories = [
            story("Quiet local council meeting ends early", outlet: "Herald", hoursAgo: 1),
            story("Storm floods coastal towns overnight", outlet: "Guardian", hoursAgo: 2.5),
            story("Storm floods coastal towns, thousands flee", outlet: "The Guardian", hoursAgo: 3),
            story("Storm floods coastal towns as rivers rise", outlet: "BBC", hoursAgo: 2),
            story("Ranked story about markets rally today", outlet: "Google", source: "g", rank: 4),
            story("Fresh story about bridge opening downtown", outlet: "Times", hoursAgo: 0.5),
        ]
        let headlines = Coverage.group(stories)
        #expect(headlines.map(\.outlets.count) == [2, 1, 1, 1])
        #expect(headlines[0].outlets == ["BBC", "Guardian"])
        #expect(headlines[1].lead.title == "Ranked story about markets rally today")
        #expect(headlines[2].lead.title == "Fresh story about bridge opening downtown")
    }

    // outletKeyFoldsNames folds the names one newsroom's feeds give it into one key and keeps others apart.
    @Test func outletKeyFoldsNames() {
        let pairs = [
            ("The Guardian", "Guardian"), ("BBC News", "BBC"), ("PBS News", "PBS"), ("Space.com", "Space"),
            ("ABC News - Breaking News, Latest News and Videos", "ABC News"), (" AP News ", "ap"),
        ]
        for (name, other) in pairs {
            #expect(Coverage.outletKey(name) == Coverage.outletKey(other), "\(name) and \(other)")
        }
        #expect(Coverage.outletKey("NBC News") != Coverage.outletKey("CBS News"))
        #expect(Coverage.outletKey("Newser") == "newser")
    }

    // groupCountsOneNewsroomOnce lists a newsroom once when its own feed and an aggregator name it differently.
    @Test func groupCountsOneNewsroomOnce() {
        let stories = [
            story("Storm floods coastal towns overnight", outlet: "BBC", hoursAgo: 2),
            story("Storm floods coastal towns as rivers rise", outlet: "BBC News", hoursAgo: 2.5),
            story("Storm floods coastal towns, thousands flee", outlet: "PBS News", hoursAgo: 3),
        ]
        let headlines = Coverage.group(stories)
        #expect(headlines.count == 1)
        #expect(headlines[0].outlets.count == 2)
    }
}

// ReportsTests covers telling one story reprinted from separate reports.
struct ReportsTests {
    // wire is a title long enough to be the same story wherever it runs.
    private let wire = "Ferry operators agree to end nine day strike in northern harbor"

    // report builds a story with a summary.
    private func report(_ title: String, _ outlet: String, summary: String? = nil, hoursAgo: Double = 1) -> Story {
        Story(
            title: title, link: URL(string: "https://example.com/\(UUID().uuidString)")!, outlet: outlet,
            published: noon.addingTimeInterval(-hoursAgo * 3600), sourceID: "feed", summary: summary)
    }

    // tenReprints counts ten outlets running one story as one report, so it is not major, and still ranks it above a
    // story with two reports.
    @Test func tenReprints() {
        let stories = (0..<10).map { report(wire, "Paper \($0)") }
        #expect(Coverage.reports(stories) == 1)
        let event = Coverage.group(stories)
        #expect(event.count == 1)
        #expect(event[0].outlets.count == 10)
        #expect(event[0].reports == 1)
        #expect(event[0].reach == 3)
        #expect(!Alerts.major(event[0], rules: AlertRules()))
        let small = [
            report("Council backs harbor bridge plan", "A"), report("Harbor bridge plan wins council vote", "B"),
        ]
        #expect(Coverage.group(small + stories).map(\.outlets.count) == [10, 2])
    }

    // ownReporting counts six outlets with six wordings as six, even beside reprints.
    @Test func ownReporting() {
        let own = [
            "Ferry strike ends as operators agree to deal", "Nine day ferry strike is over",
            "Operators end ferry strike in northern harbor", "Ferry strike ends after nine days",
            "Harbor ferry strike over, operators say", "Deal ends nine day ferry strike",
        ].enumerated().map { report($1, "Own \($0)") }
        #expect(Coverage.reports(own) == 6)
        let mixed = own + (0..<10).map { report(wire, "Paper \($0)") }
        #expect(Coverage.reports(mixed) == 7)
        #expect(Alerts.major(headline(mixed), rules: AlertRules()))
    }

    // reprintAndOwn counts an outlet once when it runs the wire story and files its own.
    @Test func reprintAndOwn() {
        var stories = (0..<10).map { report(wire, "Paper \($0)") }
        stories += (0..<4).map { report("Paper \($0) reporters on what the strike cost", "Paper \($0)") }
        #expect(Coverage.reports(stories) == 4)
    }

    // shortTitles keeps short titles apart, since newsrooms often write the same few words on their own.
    @Test func shortTitles() {
        let stories = (0..<6).map { report("Former president dies at 100", "Paper \($0)") }
        #expect(Coverage.reports(stories) == 6)
    }

    // trailingCredit matches a title to the same one with an outlet's name after it, and ignores case and marks.
    @Test func trailingCredit() {
        let stories = [report(wire, "A"), report(wire.uppercased() + " | Paper B", "Paper B")]
        #expect(Coverage.reports(stories) == 1)
        let other = report("Ferry operators agree to end nine day strike in southern harbor", "C")
        #expect(Coverage.reports(stories + [other]) == 2)
    }

    // agencyCredit joins stories an agency wrote under different titles, and keeps two agencies apart.
    @Test func agencyCredit() {
        let stories = [
            report("Strike ends", "AP News"),
            report("Ferries sail again", "Post", summary: "OSLO (AP) — Ferries sailed again on Monday."),
            report("Harbor reopens", "Times", summary: "OSLO (Reuters) - The harbor reopened."),
            report("Boats are back", "The Associated Press"),
        ]
        #expect(Coverage.reports(stories) == 2)
        let credits = Coverage.credits(stories)
        #expect(credits[stories[0].id] == nil)
        #expect(credits[stories[1].id] == "Associated Press story")
        #expect(credits[stories[2].id] == "Reuters story")
        #expect(credits[stories[3].id] == nil)
    }

    // sameSummary joins stories whose summaries open alike under different titles.
    @Test func sameSummary() {
        let text = "Ferry operators in the northern harbor agreed on Monday to end a nine day strike"
        let stories = [
            report("Strike ends", "A", summary: text + "."),
            report("Ferries sail", "B", summary: text + ", they said."),
            report("Harbor reopens", "C", summary: "Short."), report("Boats return", "D", summary: "Short."),
        ]
        #expect(Coverage.reports(stories) == 3)
    }

    // credits names the outlet that ran a reprinted story first.
    @Test func credits() {
        let stories = [
            report(wire, "Late", hoursAgo: 1), report(wire, "First", hoursAgo: 3),
            report("Ferry strike ends", "Own", hoursAgo: 2),
        ]
        let credits = Coverage.credits(stories)
        #expect(credits == [stories[0].id: "Same story as First"])
    }

    // carried shows the reports only when some outlets reprint.
    @Test func carried() {
        #expect(Coverage.carried(outlets: 1, reports: 1) == "1 outlet")
        #expect(Coverage.carried(outlets: 6, reports: 6) == "6 outlets")
        #expect(Coverage.carried(outlets: 10, reports: 3) == "10 outlets, 3 reports")
        #expect(Coverage.carried(outlets: 10, reports: 1) == "10 outlets, 1 report")
    }

    // headline gathers stories into one event.
    private func headline(_ stories: [Story]) -> Headline {
        Headline(
            lead: stories[0], stories: stories, outlets: Coverage.outlets(stories),
            keywords: Coverage.keywords(stories[0].title))
    }
}
