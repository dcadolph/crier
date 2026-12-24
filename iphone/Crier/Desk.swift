import BackgroundTasks
import Foundation
import Observation
import WidgetKit

import CrierKit

// Desk holds the iPhone app's state: the reader's settings, the news read from them, the saved stories, the past week,
// and the reader's place in Catch Up.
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
    // catchUp holds what is new or bigger since the reader last caught up.
    let catchUp: CatchUp
    // history holds the past week's stories.
    let history: History
    // shelf is the slice of the news on the News tab. Catch Up makes its list when it comes on screen.
    var shelf = Shelf.all {
        didSet {
            guard shelf != oldValue else {
                return
            }
            if oldValue == .catchUp {
                catchUp.hide()
            }
            if shelf == .catchUp {
                catchUp.show(news)
            }
        }
    }
    // query filters the News tab's rows by title, outlet, or topic.
    var query = ""
    // selected is the News tab's open story. Opening one counts as seen in Catch Up.
    var selected: Entry? {
        didSet {
            if let selected, selected != oldValue {
                catchUp.see(selected.headline)
            }
        }
    }

    // returning is the shelf the reader came back to after a long time away, while the app waits for a current read to
    // decide whether to open on Catch Up, or nil when there is nothing to decide.
    @ObservationIgnored private var returning: Shelf?
    // frontKey is the user defaults key holding when the app was last in front.
    private static let frontKey = "lastFront"
    // awake reports whether the feeds are being read on the timer, so a second wake does not cancel a read
    // already running.
    @ObservationIgnored private var awake = false
    // defaults stores the settings, in the App Group so the widget reads them too.
    @ObservationIgnored private let defaults: UserDefaults

    // init loads the saved settings, or the defaults when none are saved or they fail to decode. Alerts and
    // emergency mode are always off on iPhone. The past week and Catch Up keep their files beside the saved stories, or
    // in memory only when savedFile is nil. fetch reads one feed.
    init(
        defaults: UserDefaults = Store.shared(), savedFile: URL? = Desk.savedFile,
        fetch: @escaping Fetch = { try await News.download($0) }
    ) {
        let loaded = Store.settings(defaults)
        self.defaults = defaults
        settings = loaded
        news = News(settings: loaded, fetch: fetch)
        saved = SavedStories(file: savedFile)
        let folder = savedFile?.deletingLastPathComponent()
        catchUp = CatchUp(file: folder?.appending(path: "catchup.json"))
        history = History(file: folder?.appending(path: "history.json"))
        news.onRefresh = { [weak self] headlines, _ in
            self?.refreshed(headlines)
        }
    }

    // refreshed files a read of the feeds in the past week, looks for what is new since the reader caught up, and hands
    // the widget its headlines.
    private func refreshed(_ headlines: [Headline]) {
        if !headlines.isEmpty {
            history.record(headlines, rules: settings.alerts)
        }
        catchUp.refresh(news)
        settle()
        publish()
    }

    // settle opens on Catch Up once the news is current, when something is waiting and the reader has not started on
    // anything else.
    private func settle() {
        guard let start = returning, news.current() else {
            return
        }
        returning = nil
        if news.sound, catchUp.count > 0, shelf == start, selected == nil, query.isEmpty {
            shelf = .catchUp
        }
    }

    // rows returns a shelf's headlines: the past week newest first, or the news's own rows for any other shelf.
    func rows(for shelf: Shelf) -> [StoryRow] {
        guard shelf == .history else {
            return news.rows(for: shelf)
        }
        return news.rows(history.past.map { Entry(headline: $0.headline, tag: nil, major: $0.major) })
    }

    // see counts the story behind a link as seen in Catch Up, as when a tap on the widget opens it.
    func see(link: URL) {
        if let headline = news.headlines.first(where: { $0.stories.contains { $0.link == link } }) {
            catchUp.see(headline)
        }
    }

    // publish hands the widget the top headlines of every shelf it can show, unless the read was not sound, so a
    // failed read never replaces good headlines. WidgetKit does not count a reload asked for while the app is in
    // front against the widget's budget.
    func publish() {
        guard news.sound else {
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
        await history.settle()
    }

    // savedFile is Application Support/Crier/saved.json, which holds the saved stories.
    nonisolated static var savedFile: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Crier/saved.json")
    }

    // wake starts reading the feeds on the settings' interval while the app is in front, and notes a reader who comes
    // back after a long time away.
    func wake(now: Date = .now) {
        guard !awake else {
            return
        }
        awake = true
        if shelf == .catchUp {
            catchUp.show(news, now: now)
        } else if settings.openOnCatchUp,
            CatchUp.returning(last: defaults.object(forKey: Self.frontKey) as? Date, now: now)
        {
            returning = shelf
            settle()
        }
        news.start()
    }

    // sleep stops reading the feeds when the app leaves the front, and remembers when that was. An app iOS starts in the
    // background was never in front, so it leaves the time alone.
    func sleep(now: Date = .now) {
        news.stop()
        guard awake else {
            return
        }
        awake = false
        returning = nil
        catchUp.hide(now: now)
        defaults.set(now, forKey: Self.frontKey)
    }

    // entry returns a headline as an entry, marked major by the outlet count in the settings.
    func entry(_ headline: Headline, tag: String? = nil) -> Entry {
        Entry(headline: headline, tag: tag, major: Alerts.major(headline, rules: settings.alerts))
    }
}
