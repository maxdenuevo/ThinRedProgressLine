//
//  LiveActivityService.swift
//  ThinRedLine
//
//  Mirrors the active session as a Live Activity: Lock Screen and Dynamic
//  Island (and, by system default, the watch's Smart Stack). The red line is
//  drawn with `ProgressView(timerInterval:)`, so it advances on its own and
//  only needs updating when the session is re-anchored, paused or ended.
//

import ActivityKit
import Foundation
import os

enum LiveActivitySettings {
    static let enabledKey = "liveActivityEnabled"

    /// On unless the user turned it off in the setup sheet.
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }
}

protocol LiveActivityManaging {
    /// Bring the Live Activity in line with `active` (nil = no session).
    func sync(_ active: ActiveMovie?)
}

/// For tests and previews.
struct NoLiveActivities: LiveActivityManaging {
    func sync(_ active: ActiveMovie?) {}
}

final class LiveActivityService: LiveActivityManaging {
    private typealias MovieActivity = Activity<MovieActivityAttributes>

    private let logger = Logger(subsystem: "com.maxdenuevo.ThinRedLine", category: "LiveActivity")
    /// Syncs run one after another so a quick start → scrub can't race into
    /// two activities.
    private var pending: Task<Void, Never>?

    func sync(_ active: ActiveMovie?) {
        let previous = pending
        pending = Task {
            await previous?.value
            await apply(active)
        }
    }

    private func apply(_ active: ActiveMovie?) async {
        let current = MovieActivity.activities

        guard let active,
              LiveActivitySettings.isEnabled,
              ActivityAuthorizationInfo().areActivitiesEnabled else {
            for activity in current { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }

        let state = MovieActivityAttributes.ContentState(startTime: active.startTime,
                                                         pausedElapsed: active.pausedElapsed)
        let content = ActivityContent(state: state,
                                      staleDate: active.isPaused ? nil : active.autoEndTime)

        // Keep the one for this movie; end anything else (a replaced film).
        var existing: MovieActivity?
        for activity in current {
            if existing == nil, activity.attributes.movieID == active.id {
                existing = activity
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }

        if let existing {
            guard existing.content.state != state else { return }
            await existing.update(content)
        } else {
            let attributes = MovieActivityAttributes(movieID: active.id,
                                                     title: active.title,
                                                     durationInSeconds: active.durationInSeconds)
            do {
                _ = try MovieActivity.request(attributes: attributes, content: content, pushType: nil)
                logger.info("Live Activity started")
            } catch {
                logger.error("Live Activity request failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
