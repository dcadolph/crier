import SwiftUI

import CrierKit

// CrierApp is the iPhone and iPad app: the news, the saved stories, and the settings, one tab each.
@main
struct CrierApp: App {
    // desk holds the app's state.
    @State private var desk = Desk()
    // phase says whether the app is in front, to read the feeds on the timer only while it is.
    @Environment(\.scenePhase) private var phase

    // body lays out the tabs, starts and stops reading as the app comes and goes, and reads the feeds when iOS
    // wakes the app in the background to keep the widget current.
    var body: some Scene {
        WindowGroup {
            TabView {
                NewsScreen(desk: desk)
                    .tabItem { Label("News", systemImage: "newspaper") }
                SavedScreen(desk: desk)
                    .tabItem { Label("Saved", systemImage: "star") }
                SettingsScreen(desk: desk)
                    .tabItem { Label("Settings", systemImage: "gearshape") }
            }
            .tint(desk.settings.theme?.accent ?? .red)
            .onOpenURL { url in
                desk.see(link: url)
                UIApplication.shared.open(url)
            }
        }
        .backgroundTask(.appRefresh(Desk.refreshTask)) { [desk] in
            await desk.backgroundRefresh()
        }
        .onChange(of: phase, initial: true) { _, phase in
            switch phase {
            case .active:
                desk.wake()
            case .background:
                desk.sleep()
                desk.schedule()
            default:
                break
            }
        }
    }
}
