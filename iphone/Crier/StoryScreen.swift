import SwiftUI

import CrierKit

// StoryScreen shows one event's coverage: its marks, the lead title, the summary, when it broke and moved, how
// it grew, and every outlet's story, earliest first. A tap on a story opens it.
struct StoryScreen: View {
    // desk holds the app's state.
    let desk: Desk
    // entry is the event shown.
    let entry: Entry

    // openURL opens a story's link.
    @Environment(\.openURL) private var openURL

    // body draws the header over the stories.
    var body: some View {
        let past = desk.history.find(entry.headline)
        let stories = CoverageView.stories(entry.headline, past: past)
        let credits = Coverage.credits(stories)
        List {
            Section {
                header
                    .themedRow()
            }
            if let growth = past.flatMap({
                Growth($0, rules: desk.settings.alerts, interest: entry.headline.interest)
            }) {
                Section("How it grew") {
                    GrowthView(growth: growth, accent: desk.settings.theme?.accent ?? .red)
                        .padding(.vertical, 4)
                        .themedRow()
                }
            }
            Section("Coverage") {
                ForEach(CoverageView.ordered(stories)) { story in
                    Button {
                        openURL(story.link)
                    } label: {
                        row(story, credit: credits[story.id])
                    }
                    .tint(.primary)
                    .themedRow()
                }
            }
        }
        .themed(desk.settings.theme)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: entry.headline.lead.link)
                let saved = desk.saved.contains(entry.headline)
                Button {
                    desk.saved.toggle(entry.headline)
                } label: {
                    Label(saved ? "Remove from Saved" : "Save", systemImage: saved ? "star.fill" : "star")
                }
                .tint(.yellow)
            }
        }
    }

    // header draws the marks, the lead title, the summary, and when the event broke and moved.
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if entry.major {
                    Text("MAJOR")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(desk.settings.theme?.accent ?? .red)
                }
                if let tag = entry.tag {
                    Text(tag.uppercased())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }
            Text(entry.headline.lead.title)
                .font(.system(.title2, design: .serif).weight(.semibold))
                .textSelection(.enabled)
            if let summary = entry.headline.summary {
                Text(summary)
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Text(CoverageView.summary(entry.headline))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    // row draws one outlet's story: the outlet and time over its own headline, and whose story it is when it is a
    // reprint.
    private func row(_ story: Story, credit: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(story.outlet)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let published = story.published {
                    Text(Stamp.clock(published, now: Date()))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(story.title)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            if let credit {
                Text(credit)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

// StoryDetail fills the story column: the picked story's coverage, or a note to pick one when nothing is picked.
struct StoryDetail: View {
    // desk holds the app's state.
    let desk: Desk
    // entry is the picked story, or nil before one is picked.
    let entry: Entry?

    // body draws the story, or the note.
    var body: some View {
        if let entry {
            StoryScreen(desk: desk, entry: entry)
                .id(entry)
        } else {
            ContentUnavailableView(
                "No Story Selected", systemImage: "newspaper",
                description: Text("Pick a story to see every outlet's coverage.")
            )
            .themed(desk.settings.theme)
        }
    }
}
