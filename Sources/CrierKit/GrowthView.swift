import SwiftUI

// GrowthView shows how a story spread: a small step chart of its outlets over time, with a dashed line where it turned
// major, over a sentence that says the same.
public struct GrowthView: View {
    // growth is the counts drawn.
    let growth: Growth
    // accent draws the line.
    let accent: Color

    // height is the chart's height.
    static let height: CGFloat = 44
    // width is the most the chart takes, so a wide window does not stretch it flat.
    static let width: CGFloat = 520

    // init builds a view.
    public init(growth: Growth, accent: Color) {
        self.growth = growth
        self.accent = accent
    }

    // body draws the chart over the sentence.
    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                GrowthShape(growth: growth, closed: true)
                    .fill(accent.opacity(0.14))
                if growth.bar != nil {
                    BarLine(growth: growth)
                        .stroke(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                GrowthShape(growth: growth, closed: false)
                    .stroke(accent, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
            .frame(maxWidth: Self.width)
            .frame(height: Self.height)
            Text(growth.sentence())
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("How it grew. \(growth.sentence())")
    }
}

// GrowthShape draws the outlet count as steps, from the first report at the left edge to just past the last.
struct GrowthShape: Shape {
    // growth is the counts drawn.
    let growth: Growth
    // closed runs the line down to the bottom edge, for a fill.
    let closed: Bool

    // tail is the share of the width kept after the last step, so its height shows.
    nonisolated static let tail = 0.06

    // y returns how far up a rectangle a count sits, leaving room for the line at the top.
    nonisolated static func y(_ outlets: Int, of growth: Growth, in rect: CGRect) -> CGFloat {
        let most = max(1, growth.steps.last?.outlets ?? 1)
        return rect.maxY - (rect.height - 2) * CGFloat(outlets) / CGFloat(most)
    }

    // path draws the steps.
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = growth.steps.first, let last = growth.steps.last else {
            return path
        }
        let span = max(1, last.at.timeIntervalSince(first.at))
        let width = rect.width * (1 - Self.tail)
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: Self.y(first.outlets, of: growth, in: rect)))
        var level = first.outlets
        for step in growth.steps.dropFirst() {
            let x = rect.minX + width * step.at.timeIntervalSince(first.at) / span
            path.addLine(to: CGPoint(x: x, y: Self.y(level, of: growth, in: rect)))
            path.addLine(to: CGPoint(x: x, y: Self.y(step.outlets, of: growth, in: rect)))
            level = step.outlets
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: Self.y(level, of: growth, in: rect)))
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

// BarLine draws a level line at the count where a story turned major.
struct BarLine: Shape {
    // growth holds the count.
    let growth: Growth

    // path draws the line.
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        if let bar = growth.bar {
            let y = GrowthShape.y(bar, of: growth, in: rect)
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
