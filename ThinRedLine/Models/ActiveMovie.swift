//
//  ActiveMovie.swift
//  ThinRedLine
//
//  The minimal session payload shared between iPhone and Apple Watch over Watch
//  Connectivity, plus the merge rules both sides use so that "latest update
//  wins" no matter which device made it. Keep this small and dependency-free —
//  it is the single source of truth the watch needs to draw the red line.
//
//  SHARED FILE: this file is a member of BOTH the iPhone (`ThinRedLine`) and
//  the watchOS (`ThinRedLineWatch`) targets.
//

import Foundation

/// Keys used in the Watch Connectivity application context. Shared contract
/// between the iPhone and watch sides — lives here so both targets see it.
nonisolated enum WCKey {
    static let activeMovie = "activeMovie"
    static let endedAt = "endedAt"
}

nonisolated struct ActiveMovie: Codable, Equatable {
    let id: Int
    let title: String
    let durationInSeconds: TimeInterval
    /// When playback is considered to have started. Re-anchored on every scrub.
    var startTime: Date
    /// When this value was last changed, on whichever device changed it. Used
    /// to decide which side's copy is authoritative.
    var updatedAt: Date
    /// Elapsed seconds frozen at the moment of pausing; nil while playing.
    /// Optional so payloads and persisted state from older builds still decode.
    var pausedElapsed: TimeInterval?

    /// How long after the runtime ends before the session clears itself.
    static let autoEndGrace: TimeInterval = 5 * 60

    init(id: Int,
         title: String,
         durationInSeconds: TimeInterval,
         startTime: Date,
         updatedAt: Date = Date(),
         pausedElapsed: TimeInterval? = nil) {
        self.id = id
        self.title = title
        self.durationInSeconds = durationInSeconds
        self.startTime = startTime
        self.updatedAt = updatedAt
        self.pausedElapsed = pausedElapsed
    }

    var isPaused: Bool { pausedElapsed != nil }

    // MARK: - Progress math

    /// Elapsed time at `date`, clamped to `0...durationInSeconds`.
    func elapsed(at date: Date) -> TimeInterval {
        let raw = pausedElapsed ?? date.timeIntervalSince(startTime)
        return min(max(raw, 0), durationInSeconds)
    }

    /// Progress in `0...1` at `date`. Returns 0 for a non-positive duration.
    func progress(at date: Date) -> Double {
        guard durationInSeconds > 0 else { return 0 }
        return elapsed(at: date) / durationInSeconds
    }

    /// True once `date` is at or past the end of the runtime.
    func hasEnded(at date: Date) -> Bool {
        !isPaused && durationInSeconds > 0 && date.timeIntervalSince(startTime) >= durationInSeconds
    }

    /// When the runtime ends.
    var endTime: Date { startTime.addingTimeInterval(durationInSeconds) }

    /// When the session should clear itself if nobody ended it.
    var autoEndTime: Date { endTime.addingTimeInterval(Self.autoEndGrace) }

    func shouldAutoEnd(at date: Date) -> Bool {
        !isPaused && durationInSeconds > 0 && date >= autoEndTime
    }

    // MARK: - Adjustments

    /// A copy whose start time is moved so that `elapsed` seconds have played
    /// at `now`. `elapsed` is clamped to the runtime.
    func reanchored(toElapsed elapsed: TimeInterval, now: Date = Date()) -> ActiveMovie {
        let clamped = min(max(elapsed, 0), durationInSeconds)
        var copy = self
        copy.startTime = now.addingTimeInterval(-clamped)
        if isPaused { copy.pausedElapsed = clamped }  // stays paused at the new spot
        copy.updatedAt = now
        return copy
    }

    /// A copy frozen at its elapsed time at `now`. No-op if already paused.
    func paused(now: Date = Date()) -> ActiveMovie {
        guard !isPaused else { return self }
        var copy = self
        copy.pausedElapsed = elapsed(at: now)
        copy.updatedAt = now
        return copy
    }

    /// A copy that resumes playing from where it was paused. No-op if playing.
    func resumed(now: Date = Date()) -> ActiveMovie {
        guard let pausedElapsed else { return self }
        var copy = self
        copy.startTime = now.addingTimeInterval(-pausedElapsed)
        copy.pausedElapsed = nil
        copy.updatedAt = now
        return copy
    }

    /// A copy nudged by `delta` seconds of elapsed time (positive = further in).
    func nudged(by delta: TimeInterval, now: Date = Date()) -> ActiveMovie {
        reanchored(toElapsed: elapsed(at: now) + delta, now: now)
    }

    func isNewer(than other: ActiveMovie?) -> Bool {
        guard let other else { return true }
        return updatedAt > other.updatedAt
    }
}

// MARK: - Wire payload

/// What travels over `updateApplicationContext` in either direction.
nonisolated enum SessionPayload: Equatable {
    case active(ActiveMovie)
    case ended(at: Date)

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()

    /// Property-list-safe dictionary for `WCSession.updateApplicationContext`.
    var context: [String: Any] {
        switch self {
        case .active(let movie):
            guard let data = try? Self.encoder.encode(movie) else { return [:] }
            return [WCKey.activeMovie: data]
        case .ended(let at):
            return [WCKey.endedAt: at]
        }
    }

    init?(context: [String: Any]) {
        if let data = context[WCKey.activeMovie] as? Data,
           let movie = try? Self.decoder.decode(ActiveMovie.self, from: data) {
            self = .active(movie)
        } else if let at = context[WCKey.endedAt] as? Date {
            self = .ended(at: at)
        } else {
            return nil
        }
    }
}

// MARK: - Merge rules

/// The session as one device knows it. Both devices keep one of these,
/// persist it, and merge incoming payloads with `merge(_:)` so the most recent
/// change wins regardless of which side made it.
nonisolated struct SessionState: Codable, Equatable {
    var active: ActiveMovie? = nil
    var endedAt: Date? = nil

    /// The payload that would bring another device up to date with this state.
    var payload: SessionPayload? {
        if let active { return .active(active) }
        if let endedAt { return .ended(at: endedAt) }
        return nil
    }

    mutating func start(_ movie: ActiveMovie) {
        active = movie
        endedAt = nil
    }

    mutating func end(at now: Date = Date()) {
        active = nil
        endedAt = now
    }

    /// Clears the session once the runtime plus grace period has passed.
    /// Returns true if it did.
    @discardableResult
    mutating func autoEndIfNeeded(at now: Date = Date()) -> Bool {
        guard let active, active.shouldAutoEnd(at: now) else { return false }
        end(at: now)
        return true
    }

    /// Applies an incoming payload, keeping whichever side is newer.
    /// Returns true if the state changed.
    @discardableResult
    mutating func merge(_ payload: SessionPayload) -> Bool {
        switch payload {
        case .active(let incoming):
            if let endedAt, endedAt >= incoming.updatedAt { return false }
            guard incoming.isNewer(than: active) else { return false }
            active = incoming
            return true
        case .ended(let at):
            if let active, at <= active.updatedAt { return false }
            let changed = active != nil || (endedAt ?? .distantPast) < at
            active = nil
            endedAt = max(endedAt ?? .distantPast, at)
            return changed
        }
    }
}
