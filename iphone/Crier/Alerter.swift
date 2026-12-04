import Foundation
import UIKit
import UserNotifications

import CrierKit

// Alerter posts a notification for each major story the alert rules let through, and opens the story when the
// notification is tapped.
@MainActor
final class Alerter: NSObject, UNUserNotificationCenterDelegate {
    // sent records the alerts already posted, so an event never alerts twice.
    private(set) var sent: [Sent]
    // primed reports whether the first read ever has happened. Stories already major on that read are recorded
    // without an alert, so a new install does not open with a burst of old news.
    private(set) var primed: Bool

    // defaults stores the sent records and the primed flag.
    private let defaults: UserDefaults
    // center posts the notifications.
    private let center = UNUserNotificationCenter.current()

    // sentKey is the user defaults key holding the sent records.
    private static let sentKey = "sent"
    // primedKey is the user defaults key holding the primed flag.
    private static let primedKey = "primed"
    // linkKey is the notification payload key holding the story's link.
    nonisolated private static let linkKey = "link"

    // init loads the sent records and takes the notification center's taps.
    init(defaults: UserDefaults) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.sentKey),
            let saved = try? JSONDecoder().decode([Sent].self, from: data)
        {
            sent = saved
        } else {
            sent = []
        }
        primed = defaults.bool(forKey: Self.primedKey)
        super.init()
        center.delegate = self
    }

    // authorize asks for permission to post alerts.
    func authorize() {
        center.requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error {
                NSLog("crier: notification permission failed: %@", error.localizedDescription)
            }
        }
    }

    // handle posts the headlines that are due and records them.
    func handle(_ headlines: [Headline], rules: AlertRules) {
        let now = Date()
        let due = Alerts.due(headlines, rules: rules, sent: sent, now: now)
        let step = Self.settle(due: due, sent: sent, primed: primed, now: now)
        for headline in step.post {
            post(headline)
        }
        sent = step.sent
        primed = true
        defaults.set(true, forKey: Self.primedKey)
        if let data = try? JSONEncoder().encode(sent) {
            defaults.set(data, forKey: Self.sentKey)
        }
    }

    // settle returns the headlines to post and the sent records after this read. Before the first read ever,
    // nothing is posted and the due headlines are only recorded.
    nonisolated static func settle(due: [Headline], sent: [Sent], primed: Bool, now: Date) -> (
        post: [Headline], sent: [Sent]
    ) {
        let recorded = Alerts.prune(sent + due.map { Sent(keywords: $0.keywords, at: now) }, now: now)
        return (primed ? due : [], recorded)
    }

    // post sends one notification for a headline.
    private func post(_ headline: Headline) {
        let content = UNMutableNotificationContent()
        content.title = headline.lead.title
        content.body = "\(headline.lead.outlet) and \(headline.outlets.count - 1) more outlets are reporting this."
        content.sound = .default
        content.userInfo = [Self.linkKey: headline.lead.link.absoluteString]
        let request = UNNotificationRequest(identifier: headline.id, content: content, trigger: nil)
        center.add(request) { error in
            if let error {
                NSLog("crier: notification failed: %@", error.localizedDescription)
            }
        }
    }

    // userNotificationCenter shows alerts even while Crier is in front.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    // userNotificationCenter opens the story when its notification is tapped.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        guard let text = info[Self.linkKey] as? String, let url = URL(string: text) else {
            return
        }
        await MainActor.run {
            UIApplication.shared.open(url)
        }
    }
}
