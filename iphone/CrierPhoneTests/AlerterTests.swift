import Foundation
import Testing

@testable import Crier
@testable import CrierKit

// AlerterTests checks that a new install records the stories already major without alerting, and alerts after.
struct AlerterTests {
    // headline builds a one-story headline with the given title words.
    static func headline(_ title: String) -> Headline {
        let story = Story(
            title: title, link: URL(string: "https://example.com/\(title.count)")!, outlet: "Wire", published: nil,
            sourceID: "wire", rank: nil, summary: nil)
        return Headline(lead: story, stories: [story], outlets: ["Wire"], keywords: Coverage.keywords(title))
    }

    // settle posts nothing before the first read and records the due stories.
    @Test func settleRecordsWithoutPostingWhenUnprimed() {
        let now = Date()
        let due = [Self.headline("Volcano erupts near city")]
        let step = Alerter.settle(due: due, sent: [], primed: false, now: now)
        #expect(step.post.isEmpty)
        #expect(step.sent == [Sent(keywords: due[0].keywords, at: now)])
    }

    // settle posts the due stories once primed and records them.
    @Test func settlePostsWhenPrimed() {
        let now = Date()
        let due = [Self.headline("Volcano erupts near city"), Self.headline("Senate passes budget bill")]
        let step = Alerter.settle(due: due, sent: [], primed: true, now: now)
        #expect(step.post.map(\.id) == due.map(\.id))
        #expect(step.sent.count == 2)
    }

    // settle drops records older than the memory window.
    @Test func settlePrunesOldRecords() {
        let now = Date()
        let old = Sent(keywords: ["old"], at: now.addingTimeInterval(-Alerts.memory - 60))
        let step = Alerter.settle(due: [], sent: [old], primed: true, now: now)
        #expect(step.sent.isEmpty)
    }
}
