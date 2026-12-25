#if os(macOS)
    import AppKit
#else
    import UIKit
#endif
import Foundation

// Stamp writes the times and ages shown beside stories.
public enum Stamp {
    // age says how long ago a time was in a few characters, such as "now", "12m", "3h", or "2d", or a dash when the
    // time is unknown.
    public static func age(_ date: Date, now: Date = Date()) -> String {
        guard date != .distantPast else {
            return "–"
        }
        let minutes = Int(max(0, now.timeIntervalSince(date)) / 60)
        switch minutes {
        case ..<1: return "now"
        case ..<60: return "\(minutes)m"
        case ..<(48 * 60): return "\(minutes / 60)h"
        default: return "\(minutes / (24 * 60))d"
        }
    }

    // clock gives a time of day today, or the weekday and time on another day, or a dash when the time is unknown.
    public static func clock(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard date != .distantPast else {
            return "–"
        }
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) {
            return time
        }
        return "\(date.formatted(.dateTime.weekday(.abbreviated))) \(time)"
    }

    // full gives the whole date and time for a tooltip, or nothing when the time is unknown.
    public static func full(_ date: Date) -> String {
        date == .distantPast ? "" : date.formatted(date: .abbreviated, time: .shortened)
    }

    // copy puts a link on the pasteboard.
    @MainActor
    public static func copy(_ link: URL) {
        #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(link.absoluteString, forType: .string)
        #else
            UIPasteboard.general.url = link
        #endif
    }
}
