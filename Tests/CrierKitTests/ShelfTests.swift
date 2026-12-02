import Foundation
import SwiftUI
import Testing

@testable import CrierKit

// ShelfTests covers the sidebar layout, story rows and search, the time stamps, the coverage order, and feed health.
struct ShelfTests {
    // defaultGroups lists the news and the saved stories, every topic not off, and the feeds. A new install
    // follows nothing, so it has no Following section.
    @Test func defaultGroups() {
        let groups = Shelf.groups(settings: Settings(), warnings: false)
        #expect(groups.map(\.title) == ["News", "Topics", "Crier"])
        #expect(groups[0].shelves == [.all, .major, .saved])
        #expect(groups[1].shelves == Topic.choosable.map(Shelf.topic))
        #expect(groups[2].shelves == [.sources])
    }

    // groupsFollowSettings drops topics turned off and blank follows, and shows the emergency shelf only while a
    // warning is in force.
    @Test func groupsFollowSettings() {
        var settings = Settings()
        settings.interest = Dictionary(uniqueKeysWithValues: Topic.choosable.map { ($0, Interest.off) })
        settings.interest[.tech] = .less
        settings.follows = [Follow(name: "Blank", query: "  "), Follow(name: "Moon", query: "moon")]
        let groups = Shelf.groups(settings: settings, warnings: true)
        #expect(groups.map(\.title) == ["News", "Topics", "Following", "Crier"])
        #expect(groups[1].shelves == [.topic(.tech)])
        #expect(groups[2].shelves == [.follow("Moon")])
        #expect(groups[3].shelves == [.emergency, .sources])
        settings.interest[.tech] = .off
        settings.follows = []
        #expect(Shelf.groups(settings: settings, warnings: false).map(\.title) == ["News", "Crier"])
    }

    // idsAreUnique gives every shelf its own id, and only news shelves list stories.
    @Test func idsAreUnique() {
        let shelves = Shelf.groups(settings: Settings(), warnings: true).flatMap(\.shelves)
        #expect(Set(shelves.map(\.id)).count == shelves.count)
        #expect(shelves.filter { !$0.stories } == [.emergency, .sources])
        #expect(Shelf.saved.title == "Saved")
    }

    // rowColumns fills every column from the entry, with the follow's name in place of the topic.
    @Test func rowColumns() {
        let row = StoryRow(entry: entry("Rocket reaches lunar orbit", outlets: 7), rank: 3, topic: .science)
        #expect(row.rank == 3)
        #expect(row.label == "Science")
        #expect(row.outlets == 7)
        #expect(row.source == "Outlet 0")
        #expect(row.broke == noon.addingTimeInterval(-3600))
        #expect(row.moved == noon.addingTimeInterval(-3600))
        #expect(row.major == 0)
        let followed = StoryRow(entry: entry("49ers win", tag: "49ers"), rank: 1, topic: .follow)
        #expect(followed.label == "49ers")
        #expect(followed.major == 1)
        let undated = Story(
            title: "Undated", link: URL(string: "https://example.com/u")!, outlet: "Wire", published: nil,
            sourceID: "feed")
        let bare = Entry(
            headline: Headline(lead: undated, stories: [undated], outlets: ["Wire"], keywords: []), tag: nil,
            major: false)
        #expect(StoryRow(entry: bare, rank: 1, topic: .top).broke == .distantPast)
    }

    // search matches every word anywhere in a story title, an outlet, or the label, ignoring case and accents.
    @Test func search() {
        let lead = story("Café owners rally downtown", outlet: "Daily Wire")
        let other = story("Coffee shop protest grows", outlet: "City Paper")
        let row = StoryRow(
            entry: Entry(
                headline: Headline(
                    lead: lead, stories: [lead, other], outlets: ["City Paper", "Daily Wire"], keywords: []),
                tag: nil, major: false), rank: 1, topic: .business)
        #expect(row.matches(""))
        #expect(row.matches("   "))
        #expect(row.matches("cafe"))
        #expect(row.matches("RALLY city"))
        #expect(row.matches("protest"))
        #expect(row.matches("business"))
        #expect(!row.matches("cafe tornado"))
    }

    // age gives a short age, and a dash for an unknown time.
    @Test func age() {
        #expect(Stamp.age(.distantPast, now: noon) == "–")
        #expect(Stamp.age(noon.addingTimeInterval(-20), now: noon) == "now")
        #expect(Stamp.age(noon.addingTimeInterval(20), now: noon) == "now")
        #expect(Stamp.age(noon.addingTimeInterval(-12 * 60), now: noon) == "12m")
        #expect(Stamp.age(noon.addingTimeInterval(-3 * 3600), now: noon) == "3h")
        #expect(Stamp.age(noon.addingTimeInterval(-47 * 3600), now: noon) == "47h")
        #expect(Stamp.age(noon.addingTimeInterval(-50 * 3600), now: noon) == "2d")
    }

    // clock gives the time alone today and adds the weekday on another day.
    @Test func clock() {
        #expect(Stamp.clock(.distantPast, now: noon) == "–")
        let today = Stamp.clock(noon.addingTimeInterval(-3600), now: noon, calendar: utcCalendar)
        let earlier = Stamp.clock(noon.addingTimeInterval(-30 * 3600), now: noon, calendar: utcCalendar)
        #expect(!today.contains(" ") || today.hasSuffix("AM") || today.hasSuffix("PM"))
        #expect(earlier.count > today.count)
        #expect(Stamp.full(.distantPast).isEmpty)
    }

    // coverageOrder lists the stories earliest first, with undated ones last in feed order.
    @Test func coverageOrder() {
        let late = story("Late", outlet: "A", hoursAgo: 1)
        let early = story("Early", outlet: "B", hoursAgo: 5)
        let undated = story("Undated", outlet: "C", hoursAgo: nil)
        let alsoUndated = story("Also undated", outlet: "D", hoursAgo: nil)
        #expect(
            CoverageView.ordered([undated, late, alsoUndated, early]).map(\.title)
                == ["Early", "Late", "Undated", "Also undated"])
    }

    // coverageSummary says when the event broke and moved and counts its outlets.
    @Test func coverageSummary() {
        let one = headline("Quiet story", outlets: 1)
        let text = CoverageView.summary(one, now: noon)
        #expect(text.hasPrefix("Broke "))
        #expect(!text.contains("last moved"))
        #expect(text.hasSuffix(", 1 outlet"))
        let first = story("Big story breaks", outlet: "A", hoursAgo: 3)
        let second = story("Big story grows", outlet: "B", hoursAgo: 1)
        let big = Headline(lead: first, stories: [first, second], outlets: ["A", "B"], keywords: [])
        let both = CoverageView.summary(big, now: noon)
        #expect(both.contains(", last moved "))
        #expect(both.hasSuffix(", 2 outlets"))
    }

    // feedHealth lists failed feeds first, then by topic and name, and names follow searches.
    @Test func feedHealth() {
        var settings = Settings()
        settings.follows = [Follow(name: "NASA", query: "NASA")]
        let sources = settings.sources
        let list = FeedHealth.list(sources, failures: ["npr": "The Mac is offline.", "ars": "Timed out."])
        #expect(list.count == sources.count)
        #expect(Set(list.prefix(2).map(\.id)) == ["npr", "ars"])
        #expect(list.dropFirst(2).allSatisfy { $0.failure == nil })
        #expect(list.contains { $0.name == "News search: NASA" && $0.topic == "Following" })
        let rest = list.dropFirst(2).map { [$0.topic, $0.name] }
        #expect(rest == rest.sorted { ($0[0], $0[1]) < ($1[0], $1[1]) })
    }
}
