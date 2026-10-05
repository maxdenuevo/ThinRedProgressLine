# Thin Red Progress Line

A discreet movie progress tracker for cinema use. The app is titled **Thin Red Line** on the device. Pair your iPhone with Apple Watch to display a minimal, glanceable progress line during films.

## Features

- **iPhone App**: Browse "In Theatres" movies, search TMDB, and start tracking
- **Apple Watch**: Display only a thin red progress line on pure black background
- **Time Scrubbing**: Started late? Pick an offset before starting, nudge or scrub on the
  phone, or turn the Digital Crown on the watch. Both devices keep the latest change
- **Survives the film**: The session is persisted on both devices and ends itself a few
  minutes after the runtime
- **Silent Operation**: No notifications, no haptics — designed for cinema use
- **Raise-to-Wake**: Glance at your watch to see progress without disturbing others

## Screenshots

| iPhone - Movie Selection | iPhone - Now Playing | Apple Watch |
|:---:|:---:|:---:|
| Search and select movies | Active movie with scrubber | Just the red line |

## Requirements

- iOS 26.2+ (project deployment target)
- watchOS 10.0+
- Xcode 26+
- TMDB API key

## Installation

1. Clone the repository:
   ```bash
   git clone https://github.com/maxdenuevo/ThinRedProgressLine/
   cd ThinRedLine
   ```

2. Set up your TMDB API key:
   ```bash
   cp ThinRedLine/Secrets.swift.template ThinRedLine/Secrets.swift
   ```
   Then edit `Secrets.swift` and add your TMDB bearer token.

3. Open the project in Xcode:
   ```bash
   open ThinRedLine.xcodeproj
   ```

4. Select your development team in the project settings and build.

## Getting a TMDB API Key

1. Create an account at [themoviedb.org](https://www.themoviedb.org/)
2. Go to Settings → API → Create → Developer
3. Copy your API Read Access Token (Bearer token)
4. Paste it in `Secrets.swift`

## Usage

1. Open the iPhone app and browse "In Theatres" or search for a movie
2. Select a movie to see its runtime (enter it by hand if TMDB has none)
3. Pick how long ago the film started (now, 1, 5, 10 or 15 minutes) and tap "Start Movie"
4. Check the line under the scrubber reads "Sent to watch", then put the phone away
5. Your Apple Watch shows a thin red progress line; turn the Digital Crown to adjust it
6. Nudge or scrub on the iPhone if you prefer; both devices stay in sync
7. The session clears itself a few minutes after the runtime ends, or tap "End Session"

## Watch setup for the cinema

The line only shows if the watch app is the one in front when you raise your wrist.
The app shows this checklist on first launch and behind the watch icon in the toolbar:

- **Open Thin Red Line on the watch** before the film starts.
- **Return to Clock**: on the watch, Settings › General › Return to Clock › Thin Red Line ›
  Custom › After 1 hour. The default returns to the watch face after two minutes.
- **Theater Mode** turns off raise-to-wake. Tap the screen to see the line. Use a Focus
  to silence notifications instead, or in addition.
- If the watch face does come back, open the app from the Dock. The session is persisted
  on both devices, so the line resumes where it was.

## Architecture

The app follows MVVM architecture with clear separation:

- **Models**: `Movie`, `ActiveMovie`, `TMDBMovie` with shared `PosterURLProvider` protocol
- **Views**: SwiftUI views including reusable `PosterImage` component
- **ViewModels**: `MovieSearchViewModel` handles business logic and state
- **Services**: `TMDBService` for API calls, `WatchConnectivityService` (iPhone) and
  `WatchSessionManager` (watch) for Watch Connectivity, `SessionStore` for persistence
- **Shared**: `ActiveMovie` (the payload), `SessionPayload` (wire format) and `SessionState`
  (merge rules: the most recent change wins, whichever device made it) live in one file
  compiled into both targets

## Tech Stack

- Swift 5 & SwiftUI
- Watch Connectivity framework
- TMDB REST API
- os.Logger for diagnostics

## Design

- **Color Palette**: Pure black (#000000), Red accent (#FF3B30), White (#FFFFFF)
- **Typography**: Times New Roman for title, system fonts elsewhere
- **Watch Interface**: Minimal — just a red progress line on black

## License

MIT License - see LICENSE file for details.

## Acknowledgments

- Movie data provided by [The Movie Database (TMDB)](https://www.themoviedb.org/)
- This product uses the TMDB API but is not endorsed or certified by TMDB.
