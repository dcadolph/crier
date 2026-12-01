import Foundation
import Testing

@testable import CrierKit

// SavedTests covers saving and removing stories, matching a headline whose lead changed, and the saved file.
@MainActor
struct SavedTests {
    // file returns a saved stories file in a fresh folder that does not exist yet.
    private func file() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "crier-saved-\(UUID().uuidString)/Crier/saved.json")
    }

    // saveAndRemove keeps the newest saved first, ignores a second save, and removes by any shared story.
    @Test func saveAndRemove() {
        let saved = SavedStories(file: nil)
        let rocket = headline("Rocket reaches lunar orbit", outlets: 3)
        let budget = headline("Senate passes budget", outlets: 1)
        saved.save(rocket, now: noon)
        saved.save(budget, now: noon.addingTimeInterval(60))
        saved.save(rocket, now: noon.addingTimeInterval(120))
        #expect(saved.stories.map(\.id) == [budget.id, rocket.id])
        #expect(saved.stories[1].saved == noon)
        #expect(saved.stories[1].headline.outlets == rocket.outlets)
        #expect(saved.contains(rocket))
        let moved = Headline(
            lead: rocket.stories[2], stories: [rocket.stories[2], story("Rocket news", outlet: "New")],
            outlets: [], keywords: [])
        #expect(saved.contains(moved))
        saved.toggle(moved)
        #expect(!saved.contains(rocket))
        #expect(saved.stories.map(\.id) == [budget.id])
        saved.toggle(rocket, now: noon)
        #expect(saved.stories.map(\.id) == [rocket.id, budget.id])
        saved.remove(headline("Never saved", outlets: 1))
        #expect(saved.stories.count == 2)
        #expect(saved.failure == nil)
    }

    // persists writes every change and reads it back, summaries and all, creating the folder on first save.
    @Test func persists() throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent().deletingLastPathComponent()) }
        let lead = Story(
            title: "Dam holds", link: URL(string: "https://example.com/dam")!, outlet: "Wire", published: noon,
            sourceID: "feed", rank: 2, summary: "Engineers said the dam held.")
        let dam = Headline(lead: lead, stories: [lead], outlets: ["Wire"], keywords: [])
        let first = SavedStories(file: url)
        #expect(first.stories.isEmpty)
        #expect(first.failure == nil)
        first.save(dam, now: noon)
        first.save(headline("Rocket reaches lunar orbit", outlets: 2), now: noon)
        let second = SavedStories(file: url)
        #expect(second.stories == first.stories)
        #expect(second.stories[1].stories[0].summary == "Engineers said the dam held.")
        #expect(second.contains(dam))
        second.remove(dam)
        #expect(SavedStories(file: url).stories.count == 1)
    }

    // unreadable moves a bad file aside, starts empty, and saves to a fresh file without touching the bad one.
    @Test func unreadable() throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent().deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        let saved = SavedStories(file: url)
        #expect(saved.stories.isEmpty)
        #expect(saved.failure?.contains("unreadable") == true)
        let aside = url.appendingPathExtension("unreadable")
        #expect(try Data(contentsOf: aside) == Data("not json".utf8))
        saved.save(headline("Senate passes budget", outlets: 1), now: noon)
        #expect(saved.failure == nil)
        #expect(SavedStories(file: url).stories.count == 1)
        #expect(try Data(contentsOf: aside) == Data("not json".utf8))
    }

    // unwritable records why a save could not be written and keeps the story in memory.
    @Test func unwritable() throws {
        let url = file()
        let root = url.deletingLastPathComponent().deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data().write(to: url.deletingLastPathComponent())
        let saved = SavedStories(file: url)
        saved.save(headline("Senate passes budget", outlets: 1), now: noon)
        #expect(saved.stories.count == 1)
        #expect(saved.failure?.contains("not written") == true)
    }
}
