import Foundation
import Testing

@testable import Crier
@testable import CrierKit

// DeskTests checks that the iPhone app keeps the reader's settings and never turns on alerts or emergency mode.
@MainActor
struct DeskTests {
    // defaults returns an empty user defaults suite for one test.
    static func defaults() -> UserDefaults {
        let name = "crier.tests.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name)!
        suite.removePersistentDomain(forName: name)
        return suite
    }

    // A change to the settings is saved and read back by the next launch.
    @Test func settingsSurviveRelaunch() {
        let store = Self.defaults()
        let desk = Desk(defaults: store, savedFile: nil)
        desk.settings.look = .ink
        desk.settings.alerts.minOutlets = 9
        let next = Desk(defaults: store, savedFile: nil)
        #expect(next.settings.look == .ink)
        #expect(next.settings.alerts.minOutlets == 9)
    }

    // Settings saved with alerts or emergency mode on, as the Mac allows, load with both off.
    @Test func alertsAndEmergencyLoadOff() throws {
        let store = Self.defaults()
        var saved = CrierKit.Settings()
        saved.alerts.enabled = true
        saved.emergency.mode = .local
        store.set(try JSONEncoder().encode(saved), forKey: "settings")
        let desk = Desk(defaults: store, savedFile: nil)
        #expect(!desk.settings.alerts.enabled)
        #expect(desk.settings.emergency.mode == .off)
    }

    // Settings saved before the App Group move are copied into an empty group.
    @Test func migrationMovesOldSettings() {
        let old = Self.defaults()
        let group = Self.defaults()
        var saved = CrierKit.Settings()
        saved.look = .ink
        Store.save(saved, to: old)
        Store.migrate(from: old, to: group)
        #expect(Store.settings(group).look == .ink)
    }

    // Settings already in the group are never replaced by older ones.
    @Test func migrationKeepsGroupSettings() {
        let old = Self.defaults()
        let group = Self.defaults()
        var oldSettings = CrierKit.Settings()
        oldSettings.look = .ink
        Store.save(oldSettings, to: old)
        var groupSettings = CrierKit.Settings()
        groupSettings.look = .paper
        Store.save(groupSettings, to: group)
        Store.migrate(from: old, to: group)
        #expect(Store.settings(group).look == .paper)
    }
}
