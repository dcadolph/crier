import SwiftUI
import WidgetKit

import CrierKit

// HeadlinePage is what the widget shows at one time: the shelf's top headlines.
struct HeadlinePage: TimelineEntry {
    // date is when the page was read.
    let date: Date
    // title names the shelf.
    let title: String
    // lines are the headlines, best first.
    let lines: [Line]
    // failed reports that no feed could be read.
    var failed = false
    // stale reports that the headlines are older than PageCache.staleAfter, from the app's last read.
    var stale = false
    // theme is the reader's colors from the app, or nil for the system's own.
    var theme: BandTheme?

    // Line is one headline as the widget draws it.
    typealias Line = PageLine
}

extension HeadlinePage {
    // sample is invented headlines naming no real people or outlets, for the gallery and the placeholder.
    static var sample: HeadlinePage {
        let link = URL(string: "https://douglasadolph.com/crier/")!
        let lines: [(String, String, Int, Bool)] = [
            ("Central bank holds rates steady as hiring slows", "Business Desk", 7, true),
            ("Lawmakers reach late deal to keep the government open", "Politics Desk", 6, false),
            ("Ceasefire talks resume after a week of heavy fighting", "World Desk", 5, false),
            ("New phone chip promises a full day more battery life", "Tech Desk", 5, false),
            ("Rover finds layered rock in an old lake bed", "Space Desk", 4, false),
            ("Study links deep sleep to sharper memory in older adults", "Science Desk", 3, false),
        ]
        return HeadlinePage(
            date: .now, title: "All News",
            lines: lines.enumerated().map { index, line in
                Line(id: "\(index)", title: line.0, outlet: line.1, outlets: line.2, major: line.3, link: link)
            })
    }
}

// HeadlinesView draws one page in whichever family the widget is in.
struct HeadlinesView: View {
    // page is the headlines to draw.
    let page: HeadlinePage
    // fixed draws a given family in place of the one the widget is in, for rendering outside a widget.
    var fixed: WidgetFamily?

    // current is the size and place the widget is in.
    @Environment(\.widgetFamily) private var current

    // family is the family drawn.
    private var family: WidgetFamily {
        fixed ?? current
    }

    // accent marks the shelf's name and major stories: the reader's accent, or red.
    private var accent: Color {
        page.theme?.accent ?? .red
    }

    // body picks the layout for the family and paints it in the reader's colors on the Home Screen.
    var body: some View {
        if let theme = page.theme, !family.isAccessory {
            layout
                .foregroundStyle(theme.foreground)
                .environment(\.colorScheme, theme.isDark ? .dark : .light)
        } else {
            layout
        }
    }

    // layout picks the layout for the family.
    @ViewBuilder private var layout: some View {
        switch family {
        case .accessoryInline:
            Text(page.lines.first?.title ?? "No headlines").widgetURL(page.lines.first?.link)
        case .accessoryRectangular:
            rectangular
        default:
            list
        }
    }

    // count is how many headlines the family has room for.
    private var count: Int {
        switch family {
        case .systemSmall: 2
        case .systemMedium: 3
        default: 6
        }
    }

    // asksToOpen reports whether the last row gives way to asking the reader to open the app, which the medium
    // and large widgets do when the headlines are stale.
    private var asksToOpen: Bool {
        page.stale && family != .systemSmall
    }

    // titleFont is the headline type for the family.
    private var titleFont: Font {
        .system(family == .systemSmall ? .caption : .footnote, design: .serif).weight(.semibold)
    }

    // titleLines is how many lines a headline may take before it is cut short.
    private var titleLines: Int {
        family == .systemSmall ? 3 : 2
    }

    // rectangular draws the top headline on the Lock Screen.
    @ViewBuilder private var rectangular: some View {
        if let line = page.lines.first {
            VStack(alignment: .leading, spacing: 1) {
                Text(line.major ? "MAJOR · \(line.outlets) outlets" : "\(line.outlets) outlets")
                    .font(.caption2.weight(.semibold))
                Text(line.title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(line.link)
        } else {
            Text("No headlines")
        }
    }

    // list draws the shelf's name over its top headlines, each a link to its story.
    private var list: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 7) {
            HStack {
                Text(page.title.uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(accent)
                Spacer()
                Group {
                    if page.stale {
                        Text(page.date, format: .dateTime.weekday(.abbreviated).hour().minute())
                    } else {
                        Text(page.date, style: .time)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            if page.lines.isEmpty {
                Spacer()
                Text(page.failed ? "Crier could not read the feeds. It tries again soon." : "Nothing here yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(page.lines.prefix(asksToOpen ? count - 1 : count)) { line in
                    Link(destination: line.link) {
                        row(line)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .multilineTextAlignment(.leading)
                    }
                }
                if asksToOpen {
                    Text("Open Crier to update")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Small widgets ignore per-row links, so a tap opens the top story.
        .widgetURL(family == .systemSmall ? page.lines.first?.link : nil)
    }

    // row draws one headline: a red mark when major, its title, and on the large widget its outlet and count.
    private func row(_ line: HeadlinePage.Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
                .fill(line.major ? accent : Color.secondary.opacity(0.4))
                .frame(width: 5, height: 5)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            VStack(alignment: .leading, spacing: 1) {
                Text(line.title)
                    .font(titleFont)
                    .lineLimit(titleLines)
                    .fixedSize(horizontal: false, vertical: true)
                if family == .systemLarge || family == .systemExtraLarge {
                    Text("\(line.outlet) · \(line.outlets) outlets")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

extension WidgetFamily {
    // isAccessory reports whether the family sits on the Lock Screen, where the system picks the colors.
    var isAccessory: Bool {
        switch self {
        case .accessoryInline, .accessoryRectangular, .accessoryCircular: true
        default: false
        }
    }
}
