import Foundation
import Observation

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
            save()
            news.settings = settings
        }
    }

    // news reads the feeds and ranks the headlines.
    let news: News
    // saved holds the stories the reader starred.
    let saved: SavedStories
    // awake reports whether the feeds are being read on the timer, so a second wake does not cancel a read
    // already running.
    @ObservationIgnored private var awake = false
    // defaults stores the settings.
    @ObservationIgnored private let defaults: UserDefaults

    // key is the user defaults key holding the encoded settings.
    private static let key = "settings"

    // init loads the saved settings, or the defaults when none are saved or they fail to decode. Alerts and
    // emergency mode are always off on iPhone.
    init(defaults: UserDefaults = .standard, savedFile: URL? = Desk.savedFile) {
        let loaded = Self.load(defaults)
        self.defaults = defaults
        settings = loaded
        news = News(settings: loaded)
        saved = SavedStories(file: savedFile)
    }

    // load reads the settings from user defaults with alerts and emergency mode turned off.
    static func load(_ defaults: UserDefaults) -> CrierKit.Settings {
        var loaded = CrierKit.Settings()
        if let data = defaults.data(forKey: key),
            let decoded = try? JSONDecoder().decode(CrierKit.Settings.self, from: data)
        {
            loaded = decoded
        }
        loaded.alerts.enabled = false
        loaded.emergency.mode = .off
        return loaded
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
