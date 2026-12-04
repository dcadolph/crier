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
    // theme is the reader's colors from the app, or nil for the system's own.
    var theme: BandTheme?

    // Line is one headline as the widget draws it.
    struct Line: Identifiable {
        // id is the headline's id.
        let id: String
        // title is the lead story's title.
        let title: String
        // outlet is the lead story's outlet.
        let outlet: String
        // outlets is how many outlets carry the headline.
        let outlets: Int
        // major reports whether the headline passes the alert rules.
        let major: Bool
        // link opens the lead story.
        let link: URL
    }
}

extension HeadlinePage {
    // sample is made-up headlines for the gallery and the placeholder, as long as real ones run.
    static var sample: HeadlinePage {
        let link = URL(string: "https://douglasadolph.com/crier/")!
        let lines: [(String, String, Int, Bool)] = [
            ("Labor market slams on brakes as jobs fell by 6,000 in November; unemployment at 4.6%", "CNBC", 7, true),
            ("Five dead at Russian nuclear arms research site after blast, officials say", "Reuters", 5, false),
            ("Elizabeth Warren blasts Jensen Huang over chip sales to China", "CBS News", 5, false),
            (
                "Democrats will reach largest House majority since 1990 after flipping Minnesota seat", "The Guardian",
                5, false
            ),
            ("France and Britain row with Russia over Macron-Burnham call", "Euronews", 4, false),
            ("Rover finds layered rock in an old lake bed on Mars", "Space.com", 3, false),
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
            Text(page.lines.first?.title ?? "No headlines")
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
                Text(page.date, style: .time)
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
                ForEach(page.lines.prefix(count)) { line in
                    Link(destination: line.link) {
                        row(line)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
