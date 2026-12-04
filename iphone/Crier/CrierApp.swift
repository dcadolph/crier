import SwiftUI

import CrierKit

// CrierApp is the iPhone and iPad app: the news, the saved stories, and the settings, one tab each.
@main
struct CrierApp: App {
    // desk holds the app's state.
    @State private var desk = Desk()
    // phase says whether the app is in front, to read the feeds only while it is.
    @Environment(\.scenePhase) private var phase

    // body lays out the tabs and starts and stops reading as the app comes and goes.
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
                UIApplication.shared.open(url)
            }
        }
        .onChange(of: phase, initial: true) { _, phase in
            switch phase {
            case .active:
                desk.wake()
            case .background:
                desk.sleep()
            default:
                break
            }
        }
        .backgroundTask(.appRefresh(Desk.refreshID)) {
            await desk.backgroundRefresh()
        }
    }
}
