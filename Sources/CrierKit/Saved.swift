import Foundation
import Observation

// SavedStory is a headline the reader kept, as it stood when saved, so it outlives the feeds and the freshness
// window.
public struct SavedStory: Codable, Sendable, Hashable, Identifiable {
    // stories holds every story about the event when it was saved, lead first. It is never empty.
    public let stories: [Story]
    // saved is when the reader saved it.
    public let saved: Date

    // init snapshots a headline, or returns nil for one with no stories.
    init?(stories: [Story], saved: Date) {
        guard !stories.isEmpty else {
            return nil
        }
        self.stories = stories
        self.saved = saved
    }

    // id is the lead story's id when saved.
    public var id: String {
        stories[0].id
    }

    // headline rebuilds the saved event.
    public var headline: Headline {
        Headline(
            lead: stories[0], stories: stories, outlets: Coverage.outlets(stories),
            keywords: Coverage.keywords(stories[0].title))
    }
}

// SavedStories holds the stories the reader saved, newest first, and keeps them in a JSON file. A saved headline
// stays saved while any of its stories is still in the news, even after another story becomes its lead.
@MainActor
@Observable
public final class SavedStories {
    // stories are the saved headlines, newest saved first.
    public private(set) var stories: [SavedStory] = []
    // failure says why the file could not be read or written, or nil when the last read or write worked.
    public private(set) var failure: String?

    // file holds the saved stories, or nil to keep them in memory only.
    @ObservationIgnored private let file: URL?
    // owners maps every saved story's link to the id of the saved headline that holds it.
    @ObservationIgnored private var owners: [String: String] = [:]

    // init reads the saved stories from the file. A missing file means none are saved. A file that cannot be read
    // is moved aside with ".unreadable" added to its name, so the next save cannot overwrite it.
    public init(file: URL?) {
        self.file = file
        guard let file, FileManager.default.fileExists(atPath: file.path) else {
            return
        }
        do {
            let decoded = try JSONDecoder().decode([SavedStory].self, from: Data(contentsOf: file))
            stories = decoded.filter { !$0.stories.isEmpty }
            index()
        } catch {
            fail("saved stories unreadable: \(error.localizedDescription)")
            let aside = file.appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: aside)
            do {
                try FileManager.default.moveItem(at: file, to: aside)
            } catch {
                fail("saved stories unreadable and not moved aside: \(error.localizedDescription)")
            }
        }
    }

    // contains reports whether a headline, or any story in it, is saved.
    public func contains(_ headline: Headline) -> Bool {
        headline.stories.contains { owners[$0.id] != nil }
    }

    // toggle saves a headline that is not saved and removes one that is.
    public func toggle(_ headline: Headline, now: Date = Date()) {
        if contains(headline) {
            remove(headline)
        } else {
            save(headline, now: now)
        }
    }

    // save keeps a headline as it stands now, ahead of the others. A headline already saved stays as it was.
    public func save(_ headline: Headline, now: Date = Date()) {
        guard !contains(headline), let snapshot = SavedStory(stories: headline.stories, saved: now) else {
            return
        }
        stories.insert(snapshot, at: 0)
        changed()
    }

    // remove drops every saved headline that shares a story with the headline.
    public func remove(_ headline: Headline) {
        let ids = Set(headline.stories.compactMap { owners[$0.id] })
        guard !ids.isEmpty else {
            return
        }
        stories.removeAll { ids.contains($0.id) }
        changed()
    }

    // changed indexes the stories again and writes them to the file.
    private func changed() {
        index()
        guard let file else {
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(stories).write(to: file, options: .atomic)
            failure = nil
        } catch {
            fail("saved stories not written: \(error.localizedDescription)")
        }
    }

    // index maps every saved story's link to its saved headline.
    private func index() {
        owners = [:]
        for saved in stories {
            for story in saved.stories {
                owners[story.id] = owners[story.id] ?? saved.id
            }
        }
    }

    // fail records and logs why the file could not be read or written.
    private func fail(_ reason: String) {
        failure = reason
        NSLog("crier: %@", reason)
    }
}
