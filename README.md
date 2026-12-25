<p align="center">
  <img src="art/banner.png" alt="Crier" width="100%">
</p>

# Crier

https://github.com/user-attachments/assets/5c3e4bff-cc01-4dbb-a4fb-9a95f9ef5ffc

<p align="center"><sub>The video starts muted. Tap the speaker icon for sound. More at <a href="https://douglasadolph.com/crier/">douglasadolph.com/crier</a>.</sub></p>

Crier is a quiet news ticker for the macOS menu bar. Headlines scroll in the bar's empty middle, or in a
thin strip just below it, and a notification arrives only when a story is truly major.

Crier is free. It is a work in progress. An iPhone and iPad version is in testing.

## What it does

- Reads about thirty news feeds across politics, world affairs, economics, technology, science, movies,
  music, video games, pop culture, and sports, plus any RSS or Atom feeds you add.
- Groups the same story from different outlets and ranks stories by how many outlets carry them, weighed
  by how much of each topic you want. Each topic is set to More, Normal, Less, Major only, or Off. Out of
  the box it leans toward world affairs, politics, tech, and science, keeps movies, music, and games in
  the mix lower down, and holds pop culture and sports back until a story is major.
- Catches you up, and then says you're done. The Catch Up shelf lists only what is new or bigger since you
  last looked, about a dozen stories at most, and marks each one New, Now major, or how many more outlets
  have reported it. Opening a story dims it. Press Caught Up at the end and the shelf is clear until something
  big happens. Come back after two hours or more and Crier opens there. When too many feeds fail for it
  to know, it says so instead of telling you that you're caught up.
- Calls a story major when six or more outlets report it themselves, or twelve for a topic set to Less.
  Ten outlets running the same agency story count as one report, and each reprint in a story's coverage
  says whose story it is. Major stories get a red dot, and the newest ones can send a notification, with
  quiet hours, a daily cap, and no repeats.
- Shows how a story grew, from its first outlet to its latest, with a small chart in its coverage and the
  time it turned major. The Past Week shelf keeps every story that three or more outlets carried in the
  last seven days, long after the feeds drop them, and you can search it.
- Keeps the teams and subjects you follow in the ticker.
- Fills the open menu bar with the ticker by default, or sets it at a fixed width at the center, left of
  center, or right of center. It stays clear of the status icons. A filling ticker runs on both sides of
  the notch and of the clock from Fuginaut, with headlines passing behind them. A fixed width ticker steps
  around them.
- Opens a window with a news band on top: the biggest stories as cards that take turns in rotating
  columns, each naming its outlet, how many outlets carry it, and how old it is, with the ticker running
  underneath. Below the band, a sidebar picks Catch Up, all the news, major stories, saved stories, the
  past week, a topic, a follow, the warnings in force, or feed health, and a table lists the stories in
  sortable columns: rank, headline, topic, outlet count, source, when the story broke, and when it last
  moved. Choosing a story shows its coverage underneath: a few sentences from the feed when it gives a
  summary, then every outlet carrying it, each with its own headline and time. Search filters by title and
  outlet, and Command-1 through Command-9 jump to the first shelves.
- Saves stories to read later. Click the star beside a story in the table or in its coverage, or press
  Command-D, and it stays on the Saved shelf until you remove it, long after it leaves the news. Saved
  stories are kept in a file on your Mac, `~/Library/Application Support/Crier/saved.json`, and go
  nowhere else. Beside it, `catchup.json` holds what Catch Up has shown you, and `history.json` the past
  week. Each device keeps its own, so catching up on the Mac does not clear the iPhone.
- Lives in the menu bar, and becomes a full Mac app while its window is open: a Dock icon, a place in
  the app switcher, and its own menus. Closing the window takes it back to the menu bar. Opening Crier
  from Finder, Spotlight, or the Dock opens the window, and starting at login does not. Turn on Keep
  Crier in the Dock in Settings to keep the icon there all the time.

Hover over the ticker to hold it still, both sides at once when it is split. Click a headline to open it.

<p align="center">
  <img src="art/news-band.png" alt="The news band: three major stories as cards above the ticker" width="100%">
</p>

<p align="center">
  <img src="art/split-ticker.png" alt="The ticker in the menu bar, running on both sides of a clock" width="100%">
</p>

## Install

Crier needs macOS 14 or later, and it is coming soon to the Mac App Store. With Homebrew:

```sh
brew install --cask dcadolph/tap/crier
```

Or download `crier_macos_universal.dmg` from the
[latest release](https://github.com/dcadolph/crier/releases/latest), open it, and drag Crier to
Applications. Releases are signed with a Developer ID and notarized by Apple.

## iPhone and iPad

The iPhone and iPad app is in testing and not yet in the App Store. It runs on the same engine as the Mac
app, with three tabs: News, Saved, and Settings. News lists every story ranked by how many outlets carry it.
Pick Catch Up, All News, Major, Past Week, a topic, or a follow from the menu at the top, search, pull down
to read the feeds again, and swipe right to save a story. In Catch Up, swipe left to mark one seen. Tap a
story to see how it grew and each outlet's own headline for it. Settings holds your colors, how much of each
topic you want, the teams and subjects you follow, alert rules, and the feeds.

A Headlines widget shows the top stories of any shelf on the Home Screen in three sizes, and the top story
on the Lock Screen. It follows the app's settings: your topics, your colors, and the outlet count that makes
a story major, which a dot in your accent color marks.

The iPhone app sends no alerts. iOS does not let an app read the news often enough to alert on time, and a
late alert is worse than none, so major story alerts stay on the Mac. Emergency mode is Mac only too, since an
iPhone already receives government emergency alerts.

## Verify a download

Each release carries `SHA256SUMS` with a keyless cosign signature and a build provenance attestation.

```sh
cosign verify-blob SHA256SUMS --signature SHA256SUMS.sig --certificate SHA256SUMS.pem \
  --certificate-identity-regexp '^https://github.com/dcadolph/crier/\.github/workflows/release\.yml@refs/tags/v' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
shasum -a 256 -c SHA256SUMS --ignore-missing
gh attestation verify crier_macos_universal.dmg --repo dcadolph/crier
```

## Build from source

```sh
make run
```

`make app` builds `Crier.app` in `.build`, and `make run` builds it and opens it.

The iPhone and iPad app lives in `iphone`, with its Xcode project generated by
[XcodeGen](https://github.com/yonaskolb/XcodeGen). `make iphone` builds it for the simulator, and
`make iphone-test` runs its tests. `make iphone-appstore` archives a signed build and exports the package for
App Store Connect, using the two iOS App Store profiles from the developer site.

## Settings

Open Settings from the bell in the menu bar, or from the Crier menu while the window is open. The
ticker's place, position, width, speed, and color, how much of each topic you want and which single
feeds to read, the colors of the news window, followed teams, your own feeds, and alert rules all apply
right away. Hover over any control to see what it changes. A feed that fails to load names the reason
under its name.

With Accessibility permission, Crier reads where the frontmost app's menus end, so a ticker that fills
the bar never covers them. Without it, Crier keeps a fixed amount of room for the menus, which you can
change in Settings. The Mac App Store copy runs in Apple's sandbox, which does not allow reading other
apps' menus, so it always uses that fixed room.

### Theme colors

A theme switcher can draw Crier in a theme's colors by posting the distributed notification
`com.dcadolph.crier.themeColor` with a string object of five words: the ticker's text color or `auto`
for the menu bar's own, a backing color for a pill behind the ticker or `none`, then the news window's
background, text, and accent. Each color is `#RRGGBB`. An empty string clears the theme, and Crier
ignores anything it cannot read. Your own settings stay as you set them, so clearing the theme puts
them back.

```sh
# Cyan headlines on a black pill, with a dark news window.
swift -e 'import Foundation; DistributedNotificationCenter.default().postNotificationName(.init("com.dcadolph.crier.themeColor"), object: "#5FE0F5 #000000 #030912 #E6F4F8 #30748C", userInfo: nil, deliverImmediately: true)'
```

## Emergency mode

Crier can watch for National Weather Service warnings where you are. It starts off, so Crier never asks
for your location until you turn it on in Settings. Once on, it checks every two minutes for the place you
set, either a US ZIP code or, with no ZIP code, this Mac's location.

- A warning the Weather Service sends to phones, such as a tornado warning or a flash flood warning with a
  considerable threat, turns the ticker red, flashes it briefly, plays a sound you pick up to five times, and
  posts a notification. A click on the red line, or on the warning in the bell menu, acknowledges it and stops
  the sound. Until then the bell menu asks for that click. The red line stays until the warning ends or is
  canceled.
- Other watches and warnings, such as a flood watch or a winter storm warning, show as a quiet orange line
  with no sound.
- A setting widens what sounds to severe thunderstorm and flood warnings, or narrows it to tornado and
  civil emergencies only.
- Child abduction (AMBER) alerts are on by default and have their own switch, as on a phone.

Limits worth knowing:

- It covers the United States only, since it reads the National Weather Service.
- It is not a primary warning system. It checks only while the Mac is awake and online, and some alerts
  your phone gets, such as evacuation orders sent straight from local officials, never reach the Weather
  Service feed.
- A ZIP code is checked at its center, so a narrow warning that covers your home but not that point can
  be missed.
- A muted Mac plays no sound.

Privacy: to ask for warnings, Crier sends your approximate location, rounded to about a city block, to
the National Weather Service. A typed ZIP code goes to Apple's geocoder to find that place. Nothing else
leaves the Mac for emergency mode, and emergency mode off sends nothing.

## CrierKit

The news engine and its SwiftUI views live in the `CrierKit` library, so another app can show the same
ticker and news band. CrierKit needs macOS 14 or iOS 17. The news engine, the story table, and the coverage
view work on both, and the ticker and news band are Mac only. Add this package as a dependency and use `News`, `TickerView`, `NewsBand`, and
`HeadlineList`. The cards, their rotation, the progress line, and the ticker all come from CrierKit. A
host app hands in its own colors, and the band takes them on.

A step-by-step guide with a 50 second video is at
[douglasadolph.com/crier/kit](https://douglasadolph.com/crier/kit/).

The window's parts are in CrierKit too. `NewsDesk` holds a window's shelf, search, chosen story, saved stories,
and table layout. `SavedStories` keeps the saved stories in a JSON file the host names, or in memory when it
names none. `CatchUp` and `History` do the same for the Catch Up and Past Week shelves. Both are optional: pass
them to `NewsDesk`, call its `refreshed()` after every read, and ask `Shelf.groups` for the shelves.
`CatchUpList` draws the first on the Mac. `ShelfSidebar`, `StoryTable`, and `CoverageView` draw the sidebar, the
story table, and one story's coverage, and `FeedHealthList` and `WarningList` draw feed health and the warnings
in force. Each takes the same host theme as the band.

![CrierKit's news band inside two made-up apps, a dark deploy dashboard and a light notes app, each in its own colors](docs/crierkit.png)

The picture shows the real band inside two made-up apps, with invented outlets and headlines. To redraw it after
the band changes, run `swift run --package-path docs/showcase Showcase docs/crierkit.png`.

```swift
import CrierKit
import SwiftUI

struct Headlines: View {
    @State private var news = News()

    var body: some View {
        NewsBand(
            entries: news.entries,
            theme: BandTheme(background: .black, foreground: .white, accent: .orange, tile: .black, bell: BandTheme.gold),
            rotation: .seconds(30)
        )
        .onAppear { news.start() }
        .onDisappear { news.stop() }
    }
}
```

## Development

```sh
make build    # debug build
make test     # offline tests
make lint     # swift-format, strict
make format   # format in place
make kit-ios  # build CrierKit for iOS
```

`make sandbox` builds the Mac App Store flavor under the store's sandbox so it can run locally.
`make test-store` runs the tests against that flavor. `make appstore PROFILE=<profile> STORE_BUILD=<n>`
builds the signed installer package for upload, where the profile is the Mac App Store Connect
provisioning profile for `com.dcadolph.crier` and the build number rises with every upload.

## License

MIT. See [LICENSE](LICENSE).
