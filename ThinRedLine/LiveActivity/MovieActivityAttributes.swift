//
//  MovieActivityAttributes.swift
//  ThinRedLine
//
//  The Live Activity contract between the app (which starts, updates and ends
//  the activity) and the widget extension (which draws it).
//
//  SHARED FILE: member of both the iPhone app and the `ThinRedLineWidgets`
//  extension. Self-contained on purpose — the extension doesn't see
//  `ActiveMovie`.
//

import ActivityKit
import Foundation

nonisolated struct MovieActivityAttributes: ActivityAttributes {
    /// Changes over the session: re-anchors (scrub/nudge) and pause.
    nonisolated struct ContentState: Codable, Hashable {
        var startTime: Date
        /// Elapsed seconds frozen at pause; nil while playing.
        var pausedElapsed: TimeInterval?
    }

    var movieID: Int
    var title: String
    var durationInSeconds: TimeInterval
}

nonisolated extension MovieActivityAttributes {
    func endTime(for state: ContentState) -> Date {
        state.startTime.addingTimeInterval(durationInSeconds)
    }

    /// Progress in `0...1` at `date`, honoring pause.
    func progress(for state: ContentState, at date: Date = Date()) -> Double {
        guard durationInSeconds > 0 else { return 0 }
        let elapsed = state.pausedElapsed ?? date.timeIntervalSince(state.startTime)
        return min(max(elapsed / durationInSeconds, 0), 1)
    }
}
