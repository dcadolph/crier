import SwiftUI

// FeedHealth is one feed's line in the Sources list: its name, its topic, and how its last read went.
public struct FeedHealth: Sendable, Hashable, Identifiable {
    // id is the feed's id.
    public let id: String
    // name labels the feed.
    public let name: String
    // topic names the feed's topic.
    public let topic: String
    // failure says why the last read failed, or nil when it worked.
    public let failure: String?

    // list returns every feed with its health, failed feeds first, then by topic and name.
    public static func list(_ sources: [Source], failures: [String: String]) -> [FeedHealth] {
        sources.map { source in
            FeedHealth(
                id: source.id, name: source.topic == .follow ? Self.follow(source) : source.name,
                topic: source.topic.short, failure: failures[source.id])
        }
        .sorted { a, b in
            if (a.failure == nil) != (b.failure == nil) {
                return a.failure != nil
            }
            return (a.topic, a.name) < (b.topic, b.name)
        }
    }

    // follow names a follow's search feed after the follow.
    private static func follow(_ source: Source) -> String {
        "News search: " + source.id.replacingOccurrences(of: "follow:", with: "")
    }
}

// FeedHealthList lists every feed Crier reads and how its last read went, failed feeds first.
public struct FeedHealthList: View {
    // feeds are the lines to show.
    let feeds: [FeedHealth]
    // updated is when the news was last read.
    let updated: Date?
    // theme colors the list, or nil for the system's own colors.
    let theme: BandTheme?

    // init builds a list.
    public init(feeds: [FeedHealth], updated: Date?, theme: BandTheme? = nil) {
        self.feeds = feeds
        self.updated = updated
        self.theme = theme
    }

    // body draws a summary line over the table.
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(summary)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            Table(feeds) {
                TableColumn("Feed") { feed in
                    Text(feed.name).lineLimit(1)
                }
                .width(min: 140, ideal: 220)
                TableColumn("Topic") { feed in
                    Text(feed.topic).foregroundStyle(.secondary)
                }
                .width(min: 60, ideal: 100, max: 140)
                TableColumn("Last read") { feed in
                    if let failure = feed.failure {
                        Text(failure)
                            .foregroundStyle(theme?.accent ?? .red)
                            .help(failure)
                    } else {
                        Text("Read").foregroundStyle(.secondary)
                    }
                }
                .width(min: 120, ideal: 420)
            }
            .modifier(TableTheme(theme: theme))
        }
        .background(theme?.background ?? .clear)
    }

    // summary counts the feeds and failures and says when they were read.
    private var summary: String {
        let failed = feeds.filter { $0.failure != nil }.count
        var text = "\(feeds.count) feeds"
        if failed > 0 {
            text += ", \(failed) failed"
        }
        if let updated {
            text += ". Read at \(updated.formatted(date: .omitted, time: .shortened))."
        } else {
            text += ". Not read yet."
        }
        return text
    }
}

// WarningList lists the Weather Service warnings and watches in force for the reader's area, newest first.
public struct WarningList: View {
    // alerts are the warnings and watches in force.
    let alerts: [WeatherAlert]
    // theme colors the list, or nil for the default that matches the color scheme.
    let theme: BandTheme?

    // scheme picks the default theme.
    @Environment(\.colorScheme) private var scheme

    // init builds a list.
    public init(alerts: [WeatherAlert], theme: BandTheme? = nil) {
        self.alerts = alerts
        self.theme = theme
    }

    // body draws one block per alert.
    public var body: some View {
        let theme = theme ?? (scheme == .dark ? .dark : .light)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if alerts.isEmpty {
                    Text("No warnings or watches are in force.")
                        .foregroundStyle(theme.foreground.opacity(0.6))
                }
                ForEach(alerts.sorted { $0.sent > $1.sent }) { alert in
                    block(alert, theme: theme)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.background)
        .foregroundStyle(theme.foreground)
        .environment(\.colorScheme, theme.isDark ? .dark : .light)
    }

    // block draws one alert: its title, area, end, instructions, and a link to the full text.
    private func block(_ alert: WeatherAlert, theme: BandTheme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(alert.event)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.accent)
            Text(alert.area)
                .font(.callout)
                .foregroundStyle(theme.foreground.opacity(0.7))
            if let until = alert.until {
                Text("Until \(until.formatted(date: .omitted, time: .shortened))")
                    .font(.callout)
            }
            if let instruction = alert.instruction {
                Text(instruction)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let link = alert.link {
                Link("Full text from the Weather Service", destination: link)
                    .font(.callout)
            }
        }
    }
}
