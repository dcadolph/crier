import Foundation

import CrierKit

// Store keeps the reader's settings in the App Group, where both the app and its widget can read them.
enum Store {
    // group is the App Group the app and the widget share.
    static let group = "group.com.dcadolph.crier"
    // key is the user defaults key holding the encoded settings.
    static let key = "settings"

    // shared returns the App Group's user defaults, or the app's own when the group is missing. On the
    // first run after the update it moves settings saved before the App Group into it.
    static func shared() -> UserDefaults {
        guard let group = UserDefaults(suiteName: group) else {
            return .standard
        }
        if group.data(forKey: key) == nil, let old = UserDefaults.standard.data(forKey: key) {
            group.set(old, forKey: key)
        }
        return group
    }

    // settings reads the settings from defaults, or the defaults when none are saved or they fail to decode.
    // Alerts and emergency mode are always off, since the iPhone app sends no alerts.
    static func settings(_ defaults: UserDefaults) -> CrierKit.Settings {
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

    // save writes the settings to defaults.
    static func save(_ settings: CrierKit.Settings, to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
