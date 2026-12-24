import Foundation
import Testing

@testable import CrierKit

// HistoryTests covers what the past week keeps, how it adds up across reads, and how a story's growth reads.
@MainActor
struct HistoryTests {
    // report builds one outlet's story on the ferry strike.
    private func report(_ outlet: Int, hoursAgo: Double?, title: String = "Ferry strike ends quietly") -> Story {
        Story(
            title: title, link: URL(string: "https://example.com/\(outlet)")!, outlet: "Outlet \(outlet)x",
            published: hoursAgo.map { noon.addingTimeInterval(-$0 * 3600) }, sourceID: "feed")
    }

    // gather makes one headline of stories.
    private func gather(_ stories: [Story]) -> Headline {
        Headline(
            lead: stories[0], stories: stories, outlets: Coverage.outlets(stories),
            keywords: Coverage.keywords(stories[0].title))
    }

    // keepsBigStories keeps a story at three outlets and leaves out one at two.
    @Test func keepsBigStories() {
        let history = History(file: nil)
        history.record(
            [headline("Ferry strike ends quietly", outlets: 3), headline("Council paints park bench", outlets: 2)],
            rules: AlertRules(), now: noon)
        #expect(history.past.map(\.headline.lead.title) == ["Ferry strike ends quietly"])
    }

    // addsUp joins reads by a shared link and by words, keeps reports the feeds dropped, and keeps the major mark.
    @Test func addsUp() {
        let history = History(file: nil)
        history.record([gather((0..<6).map { report($0, hoursAgo: 30) })], rules: AlertRules(), now: noon)
        #expect(history.past[0].major)
        history.record([gather([report(9, hoursAgo: 2), report(5, hoursAgo: 30)])], rules: AlertRules(), now: noon)
        #expect(history.past.count == 1)
        #expect(history.past[0].headline.outlets.count == 7)
        #expect(history.past[0].headline.lead == report(9, hoursAgo: 2))
        #expect(history.past[0].major)
        history.record([gather((20..<23).map { report($0, hoursAgo: 1) })], rules: AlertRules(), now: noon)
        #expect(history.past.count == 1)
        #expect(history.past[0].headline.outlets.count == 10)
        #expect(history.find(gather([report(0, hoursAgo: 30)]))?.id == history.past[0].id)
        #expect(history.find(headline("Never seen story anywhere", outlets: 3)) == nil)
    }

    // newTurn starts another record for the same words after two quiet days.
    @Test func newTurn() {
        let history = History(file: nil)
        history.record([gather((0..<3).map { report($0, hoursAgo: 60) })], rules: AlertRules(), now: noon)
        history.record([gather((20..<23).map { report($0, hoursAgo: 1) })], rules: AlertRules(), now: noon)
        #expect(history.past.count == 2)
        #expect(history.past[0].moved > history.past[1].moved)
    }

    // forgets drops a story seven days after its last report.
    @Test func forgets() {
        let history = History(file: nil)
        history.record([gather((0..<3).map { report($0, hoursAgo: 1) })], rules: AlertRules(), now: noon)
        history.record([], rules: AlertRules(), now: noon.addingTimeInterval(6 * 24 * 3600))
        #expect(history.past.count == 1)
        history.record([], rules: AlertRules(), now: noon.addingTimeInterval(7 * 24 * 3600))
        #expect(history.past.isEmpty)
    }

    // trims keeps the lead and every outlet's first report when an event passes the limit.
    @Test func trims() {
        let many = (0..<200).map { index in
            Story(
                title: "Ferry strike ends quietly", link: URL(string: "https://example.com/\(index)")!,
                outlet: "Outlet \(index % 10)x", published: noon.addingTimeInterval(Double(index) * 60 - 20000),
                sourceID: "feed")
        }
        let history = History(file: nil)
        let stories = [many[150]] + many.filter { $0 != many[150] }
        history.record([gather(stories)], rules: AlertRules(), now: noon)
        let kept = history.past[0].headline
        #expect(kept.stories.count == History.maxStories)
        #expect(kept.lead == many[150])
        #expect(Set(kept.stories).isSuperset(of: many.prefix(10)))
        #expect(kept.stories.contains(many[199]))
    }

    // persists writes the records and reads the same ones back.
    @Test func persists() async {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "crier-history-\(UUID().uuidString)/Crier/history.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent().deletingLastPathComponent()) }
        let first = History(file: url)
        first.record(
            [gather((0..<6).map { report($0, hoursAgo: 3) } + [report(8, hoursAgo: nil)])], rules: AlertRules(),
            now: noon)
        await first.settle()
        let second = History(file: url)
        #expect(second.past == first.past)
        #expect(second.past[0].major)
        #expect(second.past[0].seen.count == 1)
    }

    // growth counts each outlet from its first report and finds when the story turned major.
    @Test func growth() throws {
        let stories =
            [report(0, hoursAgo: 8)] + (1..<4).map { report($0, hoursAgo: 6) }
            + (4..<7).map { report($0, hoursAgo: 4) } + (7..<12).map { report($0, hoursAgo: 1) }
        let past = Past(gather(stories), major: true, now: noon)
        let growth = try #require(Growth(past, rules: AlertRules()))
        #expect(growth.steps.map(\.outlets) == [1, 4, 7, 12])
        #expect(growth.major == noon.addingTimeInterval(-4 * 3600))
        #expect(growth.bar == 7)
        let text = growth.sentence(now: noon)
        #expect(text.hasPrefix("1 outlet at "))
        #expect(text.contains(", 12 by "))
        #expect(text.contains(" Major at "))
        let quiet = Past(gather(stories), major: false, now: noon)
        #expect(Growth(quiet, rules: AlertRules())?.major == nil)
    }

    // noGrowth draws nothing for a story with two outlets or a single time, and times an undated report from when it was
    // seen.
    @Test func noGrowth() {
        let two = Past(gather([report(0, hoursAgo: 3), report(1, hoursAgo: 1)]), major: false, now: noon)
        #expect(Growth(two, rules: AlertRules()) == nil)
        let once = Past(gather((0..<4).map { report($0, hoursAgo: 2) }), major: false, now: noon)
        #expect(Growth(once, rules: AlertRules()) == nil)
        let undated = Past(
            gather([report(0, hoursAgo: 2), report(1, hoursAgo: 2), report(2, hoursAgo: nil)]), major: false, now: noon)
        #expect(Growth(undated, rules: AlertRules())?.steps.last?.at == noon)
    }
}
