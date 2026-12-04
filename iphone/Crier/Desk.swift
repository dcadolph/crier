import BackgroundTasks
import Foundation
import Observation

import CrierKit

// Desk holds the iPhone app's state: the reader's settings, the news read from them, the saved stories, and
// the alerts.
@MainActor
@Observable
final class Desk {
    // settings are the reader's choices. Every change is saved and handed to the news at once.
    var settings: CrierKit.Settings {
        didSet {
            guard settings != oldValue else {
                return
            }
            save()
            news.settings = settings
            if settings.alerts.enabled, !oldValue.alerts.enabled {
                alerter.authorize()
            }
        }
    }

    // news reads the feeds and ranks the headlines.
    let news: News
    // saved holds the stories the reader starred.
    let saved: SavedStories
    // alerter posts the major story alerts.
    let alerter: Alerter
    // asked reports whether this launch has asked for permission to alert. The ask waits for the first read, so
    // the reader sees the news before being asked.
    @ObservationIgnored private var asked = false
    // awake reports whether the feeds are being read on the timer, so a second wake does not cancel a read
    // already running.
    @ObservationIgnored private var awake = false
    // defaults stores the settings.
    @ObservationIgnored private let defaults: UserDefaults

    // key is the user defaults key holding the encoded settings.
    private static let key = "settings"
    // refreshID names the background refresh task, as Info.plist permits it.
    nonisolated static let refreshID = "com.dcadolph.crier.refresh"
    // refreshGap is the soonest the next background refresh may run.
    nonisolated static let refreshGap: TimeInterval = 15 * 60

    // init loads the saved settings, or the defaults when none are saved or they fail to decode.
    init(defaults: UserDefaults = .standard, savedFile: URL? = Desk.savedFile) {
        var loaded = CrierKit.Settings()
        if let data = defaults.data(forKey: Self.key),
            let decoded = try? JSONDecoder().decode(CrierKit.Settings.self, from: data)
        {
            loaded = decoded
        }
        loaded.emergency.mode = .off
        self.defaults = defaults
        settings = loaded
        news = News(settings: loaded)
        saved = SavedStories(file: savedFile)
        alerter = Alerter(defaults: defaults)
        news.onRefresh = { [weak self] headlines, _ in
            guard let self else {
                return
            }
            if self.settings.alerts.enabled, !self.asked, !headlines.isEmpty {
                self.asked = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(3))
                    self.alerter.authorize()
                }
            }
            self.alerter.handle(headlines, rules: self.settings.alerts)
        }
    }

    // savedFile is Application Support/Crier/saved.json, which holds the saved stories.
    nonisolated static var savedFile: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Crier/saved.json")
    }

    // save writes the settings to user defaults.
    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.key)
        }
    }

    // wake starts reading the feeds on the settings' interval while the app is in front.
    func wake() {
        guard !awake else {
            return
        }
        awake = true
        news.start()
    }

    // sleep stops the timer and asks iOS for a background refresh.
    func sleep() {
        awake = false
        news.stop()
        Self.schedule()
    }

    // backgroundRefresh reads the feeds once while the app is in the background, which posts any alerts due,
    // and asks for the next one.
    func backgroundRefresh() async {
        Self.schedule()
        await news.refresh()
    }

    // schedule asks iOS to run a background refresh no sooner than refreshGap from now. iOS picks the time.
    nonisolated static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: refreshID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: refreshGap)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            NSLog("crier: background refresh not scheduled: %@", error.localizedDescription)
        }
    }

    // entry returns a headline as an entry, marked major by the alert rules.
    func entry(_ headline: Headline, tag: String? = nil) -> Entry {
        Entry(headline: headline, tag: tag, major: Alerts.major(headline, rules: settings.alerts))
    }
}
