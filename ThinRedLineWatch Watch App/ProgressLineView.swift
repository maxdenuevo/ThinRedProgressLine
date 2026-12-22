//
//  ProgressLineView.swift
//  ThinRedLineWatch
//
//  The entire watch UI: a single horizontal red line on pure black, its width
//  proportional to elapsed/total runtime. A very faint track behind it says
//  "the session is alive" during the first minutes when the line itself is
//  only a pixel wide. The Digital Crown scrubs, silently. Nothing else.
//

import SwiftUI

struct ProgressLineView: View {
    @EnvironmentObject private var session: WatchSessionManager

    /// Seconds the crown has moved the line since the last commit.
    @State private var crownOffset: Double = 0
    @State private var isScrubbing = false
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let movie = session.activeMovie {
                line(for: movie)
                    .focusable()
                    .focused($isFocused)
                    .digitalCrownRotation(
                        detent: $crownOffset,
                        from: -movie.durationInSeconds,
                        through: movie.durationInSeconds,
                        by: 30,
                        sensitivity: .medium,
                        isContinuous: false,
                        isHapticFeedbackEnabled: false,
                        onChange: { _ in isScrubbing = true },
                        onIdle: { commitScrub(movie) }
                    )
                    .onAppear { isFocused = true }
            }
        }
        .environment(\.palette, .sala)
    }

    private func line(for movie: ActiveMovie) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let live = movie.elapsed(at: context.date)
            let elapsed = isScrubbing
                ? min(max(live + crownOffset, 0), movie.durationInSeconds)
                : live
            let progress = movie.durationInSeconds > 0 ? elapsed / movie.durationInSeconds : 0

            ProgressLine(progress: progress, isPaused: movie.isPaused, label: movie.title)
                .frame(maxHeight: .infinity)
        }
    }

    private func commitScrub(_ movie: ActiveMovie) {
        guard isScrubbing else { return }
        let now = Date()
        session.scrub(toElapsed: movie.elapsed(at: now) + crownOffset, now: now)
        crownOffset = 0
        isScrubbing = false
    }
}
