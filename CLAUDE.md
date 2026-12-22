# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Product

A discreet movie progress tracker for cinema use. An iPhone app searches TMDB and
starts a movie; the paired Apple Watch shows **only a thin red progress line on
pure black** (raise-to-wake, no notifications, no haptics). The watch line width =
`elapsed / totalRuntime`.

## Status

The app was rebuilt from the README spec after the original local repo was lost.
Both targets exist and build: `ThinRedLine` (iPhone) and `ThinRedLineWatch Watch App`
(watchOS, embedded in the iOS app). Unit tests pass.

## Project layout & the synchronized-folders rule

The Xcode project uses `objectVersion = 77` with **`PBXFileSystemSynchronizedRootGroup`**
("synchronized folders"). **Any `.swift` file placed under `ThinRedLine/` (in any
subfolder) is automatically compiled into the app target — no `project.pbxproj`
editing is needed** to add files. The same applies to `ThinRedLineWatch Watch App/`
for the watch target.

```
ThinRedLine/                 # iPhone app target (auto-synced)
  ThinRedLineApp.swift       # @main; injects MovieSearchViewModel, forces dark mode
  ContentView.swift          # NavigationStack root: search → detail
  Theme.swift                # Color tokens: Palette.foyer / .sala (+trplRed/trplBlack/trplSecondary)
  Secrets.swift              # GITIGNORED — TMDB token (copy of .template)
  Secrets.swift.template     # committed placeholder
  Models/                    # Movie (+CreditScenes), ActiveMovie (+WCKey, SessionPayload, SessionState), TMDBMovie DTOs
  Services/                  # TMDBService, WatchConnectivityService, SessionStore (UserDefaults),
                             # LiveActivityService (ActivityKit)
  LiveActivity/              # MovieActivityAttributes — Live Activity contract (app + widget extension)
  ViewModels/                # MovieSearchViewModel (@MainActor ObservableObject)
  Views/                     # MovieSearchView (+NowPlayingBar), ProgressLine (the line, shared with the watch),
                             # NowPlayingView (+WatchStatusView), CinemaModeView, CinemaSetupView, PosterImage
  Persistence.swift          # leftover Core Data stack — UNUSED (caching deferred)
  ThinRedLine.xcdatamodeld   # leftover Item entity — UNUSED
ThinRedLineWatch Watch App/  # watchOS target (auto-synced; folder name has spaces)
  ThinRedLineWatchApp.swift  # @main watch app
  WatchSessionManager.swift  # WCSession receive side
  ProgressLineView.swift     # watch screen: ProgressLine + Digital Crown scrubbing
  Assets.xcassets            # wizard-generated (app icon slot)
ThinRedLineWidgets/          # widget extension target `ThinRedLineWidgetsExtension` (auto-synced)
  ThinRedLineWidgetsBundle.swift        # @main WidgetBundle — only the Live Activity
  ThinRedLineWidgetsLiveActivity.swift  # Lock Screen + Dynamic Island red line
ThinRedLineTests/            # Swift Testing
ThinRedLineUITests/          # XCTest
```

`ActiveMovie.swift`, `Theme.swift` and `Views/ProgressLine.swift` are the **files shared
between the app and the watch**. `ActiveMovie.swift` holds the
Watch Connectivity payload (`ActiveMovie`), the wire format (`SessionPayload`), the
merge rules (`SessionState`) and `WCKey`. Everything in it is `nonisolated` because
both app targets default to main-actor isolation and these types are used from
WCSession delegate callbacks and the test target. Watch-target membership
is wired via a `PBXFileSystemSynchronizedBuildFileExceptionSet` on the `ThinRedLine`
group in `project.pbxproj` — don't remove it. Likewise
`LiveActivity/MovieActivityAttributes.swift` and `Theme.swift` are shared with the widget
extension through a second exception set on the same group (the attributes file is
self-contained and `nonisolated`; the extension doesn't see `ActiveMovie`).

## Architecture (MVVM + Watch Connectivity)

- **Models** (`Models/`): `Movie` is the app/UI model (`runtime`, `year`,
  `durationInSeconds`, `runtimeText`, `subtitle`, conforms to `PosterURLProvider`,
  Codable so it can be persisted). `TMDBMovie` / `TMDBMovieList` are the wire DTOs
  (snake_case decoded via `keyDecodingStrategy = .convertFromSnakeCase`).
  `ActiveMovie` is the tiny watch payload (`id`, `title`, duration, `startTime`,
  `updatedAt`, optional `pausedElapsed`) with the progress math (`progress(at:)`,
  `elapsed(at:)`, `hasEnded(at:)`, clamped), re-anchoring (`reanchored(toElapsed:)`,
  `nudged(by:)` — a paused movie stays paused at the new spot), pause
  (`paused(now:)`, `resumed(now:)`) and auto-end (`shouldAutoEnd(at:)`, grace = 5 min
  after runtime; never while paused). New fields must stay Optional so older payloads
  and persisted state still decode. `SessionState`
  holds `active` + `endedAt` and `merge(_:)` applies an incoming `SessionPayload`
  only if it is newer — the same struct is persisted and merged on both devices.
- **TMDBService** (`MovieProviding`): async/await `URLSession` client. Endpoints:
  - `GET /search/movie?query=` — search
  - `GET /movie/now_playing` — README's "In Theatres"
  - `GET /movie/{id}?append_to_response=keywords` — details, the only source of
    `runtime` (in minutes); keywords `duringcreditsstinger` / `aftercreditsstinger`
    become `Movie.creditScenes` (matched by name; TMDB has no timestamps)
  - Base `https://api.themoviedb.org/3`; auth `Authorization: Bearer <token>`;
    poster base `https://image.tmdb.org/t/p/<size>` (e.g. `w342`, `w500`).
- **MovieSearchViewModel** (`@MainActor`): debounced search (300ms, stale results
  kept while the next query is in flight), now-playing load, detail fetch
  (`loadDetails`, `setManualRuntime` when TMDB has no runtime), and session control
  (`startMovie(_:startedMinutesAgo:)`, `scrub`, `nudge(by:)`, `togglePause`,
  `endSession`, `autoEndIfNeeded`). Pause is iPhone-only; the watch line just freezes. Persists `SessionRecord` (state + movie) through `SessionStoring`
  on every change and restores it in `init`. Mirrors `WatchConnectivityService.status`
  as `watchStatus` for the UI. Holds the `NavigationPath`. Inject a mock
  `MovieProviding` / `InMemorySessionStore` / `NoLiveActivities` to test.
- **Live Activity**: every `state` change calls `LiveActivityService.sync(state.active)`
  (start / update / end, serialized). Lock Screen + Dynamic Island draw the line with
  `ProgressView(timerInterval:)`, so no updates are needed while playing. Toggle:
  `@AppStorage("liveActivityEnabled")` (default on) in `CinemaSetupView`; it also shows
  in the watch's Smart Stack. `INFOPLIST_KEY_NSSupportsLiveActivities = YES` on the app.
- **Cinema mode** (`CinemaModeView`): full-screen red-on-black on the phone, screen
  brightness to 0 and restored on exit/background. Apps can't set the system white
  point or color filters; `CinemaSetupView` explains the Accessibility Shortcut.
- **Watch Connectivity**: both sides use **`updateApplicationContext`** (not
  `transferUserInfo`/`sendMessage`): latest-state-wins, survives relaunch via
  `receivedApplicationContext`, and collapses rapid scrubber updates. The context is
  `SessionPayload.context` (`[WCKey.activeMovie: Data]` or `[WCKey.endedAt: Date]`).
  Each side keeps a persisted `SessionState`, merges what it receives with
  `merge(_:)`, and sends its own changes back — so a Digital Crown scrub on the watch
  reaches the phone and vice versa. Both sides auto-end on a timer and re-check on
  `scenePhase == .active`. The iPhone service also reports `DeliveryStatus`
  (paired / app installed / reachable) so `WatchStatusView` can confirm delivery. A payload
  sent before the session activates is kept and sent on activation; a failed send stays
  visible until a later one succeeds. Tests inject a fake `WatchSession`.

## Watch target (done)

Target `ThinRedLineWatch Watch App`, bundle id
`com.maxdenuevo.ThinRedLine.watchkitapp`, embedded in the iOS app,
`WATCHOS_DEPLOYMENT_TARGET = 26.5`. Building the watch scheme also builds the
companion iOS app.

## Build & test

No simulators may be installed and the iOS platform component may be missing in a
given environment — in that case `xcodebuild` cannot resolve a destination and the
build can only be done on a properly configured Mac. When the toolchain is complete:

```bash
# Build iPhone
xcodebuild build -project ThinRedLine.xcodeproj -scheme ThinRedLine \
  -destination 'platform=iOS Simulator,name=iPhone 17'

# Build watch (also builds the companion iOS app)
xcodebuild build -project ThinRedLine.xcodeproj -scheme "ThinRedLineWatch Watch App" \
  -destination 'platform=watchOS Simulator,name=Apple Watch Series 11 (46mm)'

# Test (Swift Testing for unit, XCTest for UI)
xcodebuild test -project ThinRedLine.xcodeproj -scheme ThinRedLine \
  -destination 'platform=iOS Simulator,name=iPhone 17'

# Single unit test
xcodebuild test -project ThinRedLine.xcodeproj -scheme ThinRedLine \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:ThinRedLineTests/ActiveMovieProgressTests/progressIsHalfwayAtMidpoint

# Syntax-only sanity check without a full toolchain:
xcrun swiftc -parse <file>.swift
```

- **Unit tests** use **Swift Testing** (`import Testing`, `struct` suites, `@Test`,
  `#expect(...)`). **UI tests** use **XCTest** (`XCTestCase`, `XCUIApplication`).
  Match the existing file's framework when adding tests.
- Toolchain: Swift 5.0, `IPHONEOS_DEPLOYMENT_TARGET = 26.2`, bundle id
  `com.maxdenuevo.ThinRedLine`.

## Secrets

The TMDB token is read from `Secrets.swift` (gitignored), shaped per
`Secrets.swift.template`: `enum Secrets { static let tmdbBearerToken = "..." }`.
Use the TMDB **API Read Access Token** (the long JWT), sent as a Bearer header —
never the v3 API key, and never hardcode a token in tracked files. `TMDBService`
throws `TMDBError.missingToken` while the placeholder value is unchanged.

## Design

- Colors (`Theme.swift`): background black `#000000`, accent red `#FF3B30`
  (`Color.trplRed`), text white, secondary gray `#8E8E93`. `Palette` comes in two lightings,
  read from `@Environment(\.palette)`: `.foyer` (default, neutral) and `.sala` (red on black,
  set by the watch and `CinemaModeView`). Don't redefine colors in a target.
- The line is always `ProgressLine`: 2 pt, straight ends, darker red (`linePaused`) while
  paused. The widget is the exception, since only `ProgressView(timerInterval:)` self-advances.
- App title uses Times New Roman; everything else system fonts. App forces dark mode.
- **Keep the watch UI extremely minimal — it is just the red line.** Resist adding
  text, chrome, haptics, or notifications to the watch. The only additions are a
  very faint track (hidden in always-on / reduced luminance) so a just-started
  session is distinguishable from nothing, and silent Digital Crown scrubbing
  (`isHapticFeedbackEnabled: false`).
- The iPhone shows a one-time `CinemaSetupView` checklist (Return to Clock, Theater
  Mode = tap to wake, open the watch app first); it is re-openable from the toolbar.

## Conventions

- Views `*View.swift`, view models `*ViewModel.swift`, services `*Service.swift`.
- PascalCase types, camelCase members. Target iOS 17+/watchOS 10+ SwiftUI APIs.
- `os.Logger` for diagnostics (subsystem `com.maxdenuevo.ThinRedLine`).

## Deferred (not yet built)

Core Data offline caching of recent/now-playing movies (the leftover `Persistence.swift`
+ `Item` model is the template scaffold for this) and app icon/launch assets. Crown
scrub sensitivity on the watch has only been reasoned about, not tuned on hardware.
