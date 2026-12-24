import SwiftUI

// CoverageView shows one event's coverage: the lead title, its summary, when it broke and last moved, how many
// outlets carry it, how it grew, and every outlet's story with its own headline and time, earliest first. A click on a
// story opens it, and a star beside the title saves the event when the host passes onSave.
public struct CoverageView: View {
    // entry is the event shown.
    let entry: Entry
    // theme colors the pane, or nil for the default that matches the color scheme.
    let theme: BandTheme?
    // onOpen opens a story. When nil, the story's link opens in the browser.
    let onOpen: ((Story) -> Void)?
    // saved reports whether the event is saved.
    let saved: Bool
    // onSave saves the event or removes it. When nil, there is no star.
    let onSave: (() -> Void)?
    // past is the event's record, which draws its growth and adds the reports that have left the feeds, or nil for none.
    let past: Past?
    // rules say how many outlets make an event major, for the growth.
    let rules: AlertRules

    // scheme picks the default theme.
    @Environment(\.colorScheme) private var scheme
    // openURL opens links when there is no onOpen.
    @Environment(\.openURL) private var openURL

    // outletWidth is the width of the outlet column.
    static let outletWidth: CGFloat = 170

    // init builds a coverage pane.
    public init(
        entry: Entry, theme: BandTheme? = nil, onOpen: ((Story) -> Void)? = nil, saved: Bool = false,
        onSave: (() -> Void)? = nil, past: Past? = nil, rules: AlertRules = AlertRules()
    ) {
        self.entry = entry
        self.theme = theme
        self.onOpen = onOpen
        self.saved = saved
        self.onSave = onSave
        self.past = past
        self.rules = rules
    }

    // stories returns every report known on an event: the ones in the news, then the ones only its record still holds.
    public nonisolated static func stories(_ headline: Headline, past: Past?) -> [Story] {
        let current = Set(headline.stories.map(\.id))
        return headline.stories + (past?.headline.stories ?? []).filter { !current.contains($0.id) }
    }

    // ordered returns the stories earliest first, with undated stories after the dated ones in feed order.
    public nonisolated static func ordered(_ stories: [Story]) -> [Story] {
        stories.enumerated().sorted { a, b in
            switch (a.element.published, b.element.published) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.offset < b.offset
            }
        }
        .map(\.element)
    }

    // summary says when the event broke and last moved and how many outlets carry it.
    public nonisolated static func summary(_ headline: Headline, now: Date = Date()) -> String {
        var parts: [String] = []
        if let first = headline.first {
            parts.append("Broke \(Stamp.clock(first, now: now))")
        }
        if let latest = headline.latest, latest != headline.first {
            parts.append("last moved \(Stamp.clock(latest, now: now))")
        }
        parts.append(Coverage.carried(outlets: headline.outlets.count, reports: headline.reports))
        return parts.joined(separator: ", ")
    }

    // body draws the header over the stories.
    public var body: some View {
        let theme = theme ?? (scheme == .dark ? .dark : .light)
        let stories = Self.stories(entry.headline, past: past)
        let credits = Coverage.credits(stories)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(theme)
                    .padding(.bottom, 12)
                ForEach(Self.ordered(stories)) { story in
                    Divider().overlay(theme.foreground.opacity(0.08))
                    row(story, credit: credits[story.id], theme: theme)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.background)
        .foregroundStyle(theme.foreground)
        .environment(\.colorScheme, theme.isDark ? .dark : .light)
    }

    // header draws the marks, the lead title with the star, the story's summary, and when it broke and moved.
    private func header(_ theme: BandTheme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if entry.major {
                    Text("MAJOR")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(theme.accent)
                }
                if let tag = entry.tag {
                    Text(tag.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(theme.foreground.opacity(0.6))
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(entry.headline.lead.title)
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let onSave {
                    SaveStar(saved: saved, onSave: onSave)
                        .font(.title3)
                }
            }
            if let summary = entry.headline.summary {
                Text(summary)
                    .font(.system(size: 14, design: .serif))
                    .foregroundStyle(theme.foreground.opacity(0.85))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(Self.summary(entry.headline))
                .font(.callout)
                .foregroundStyle(theme.foreground.opacity(0.6))
            if let growth = past.flatMap({ Growth($0, rules: rules, interest: entry.headline.interest) }) {
                GrowthView(growth: growth, accent: theme.accent)
                    .padding(.top, 6)
            }
        }
    }

    // row draws one story: its outlet, its own headline over whose story it is when it is a reprint, and its time.
    private func row(_ story: Story, credit: String?, theme: BandTheme) -> some View {
        Button {
            if let onOpen {
                onOpen(story)
            } else {
                openURL(story.link)
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(story.outlet)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .frame(width: Self.outletWidth, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(story.title)
                        .fixedSize(horizontal: false, vertical: true)
                    if let credit {
                        Text(credit)
                            .font(.caption)
                            .foregroundStyle(theme.foreground.opacity(0.6))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(Stamp.clock(story.published ?? .distantPast))
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(theme.foreground.opacity(0.6))
            }
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(story.link.absoluteString)
    }
}
