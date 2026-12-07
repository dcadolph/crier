import BackgroundTasks
import Foundation
import Observation
import WidgetKit

import CrierKit

// Desk holds the iPhone app's state: the reader's settings, the news read from them, and the saved stories.
// The iPhone app sends no alerts, since iOS does not let an app read the news often enough to alert on time.
@MainActor
@Observable
final class Desk {
    // settings are the reader's choices. Every change is saved and handed to the news at once.
    var settings: CrierKit.Settings {
        didSet {
            guard settings != oldValue else {
                return
            }
            Store.save(settings, to: defaults)
            news.settings = settings
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // refreshTask names the background task that reads the feeds to keep the widget current.
    static let refreshTask = "com.dcadolph.crier.refresh"

    // news reads the feeds and ranks the headlines.
    let news: News
    // saved holds the stories the reader starred.
    let saved: SavedStories
    // awake reports whether the feeds are being read on the timer, so a second wake does not cancel a read
    // already running.
    @ObservationIgnored private var awake = false
    // defaults stores the settings, in the App Group so the widget reads them too.
    @ObservationIgnored private let defaults: UserDefaults

    // init loads the saved settings, or the defaults when none are saved or they fail to decode. Alerts and
    // emergency mode are always off on iPhone. fetch reads one feed.
    init(
        defaults: UserDefaults = Store.shared(), savedFile: URL? = Desk.savedFile,
        fetch: @escaping Fetch = { try await News.download($0) }
    ) {
        let loaded = Store.settings(defaults)
        self.defaults = defaults
        settings = loaded
        news = News(settings: loaded, fetch: fetch)
        saved = SavedStories(file: savedFile)
        news.onRefresh = { [weak self] _, _ in
            self?.publish()
        }
    }

    // publish hands the widget the top headlines of every shelf it can show, unless the read was not sound, so a
    // failed read never replaces good headlines. WidgetKit does not count a reload asked for while the app is in
    // front against the widget's budget.
    func publish() {
        guard PageCache.sound(news) else {
            return
        }
        PageCache(news: news).save(to: defaults)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // schedule asks iOS to wake the app in the background after refreshGap to read the feeds for the widget.
    // iOS picks the actual time, and may never wake it.
    func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
        request.earliestBeginDate = Date(timeIntervalSinceNow: PageCache.refreshGap)
        try? BGTaskScheduler.shared.submit(request)
    }

    // backgroundRefresh reads the feeds while iOS has woken the app in the background, after asking for the
    // next wake. A sound read is published to the widget.
    func backgroundRefresh() async {
        schedule()
        await news.refresh()
    }

    // savedFile is Application Support/Crier/saved.json, which holds the saved stories.
    nonisolated static var savedFile: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Crier/saved.json")
    }

    // wake starts reading the feeds on the settings' interval while the app is in front.
    func wake() {
        guard !awake else {
            return
        }
        awake = true
        news.start()
    }

    // sleep stops reading the feeds when the app leaves the front.
    func sleep() {
        awake = false
        news.stop()
    }

    // entry returns a headline as an entry, marked major by the outlet count in the settings.
    func entry(_ headline: Headline, tag: String? = nil) -> Entry {
        Entry(headline: headline, tag: tag, major: Alerts.major(headline, rules: settings.alerts))
    }
}
