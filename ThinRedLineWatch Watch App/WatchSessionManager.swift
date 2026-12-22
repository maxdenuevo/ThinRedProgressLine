//
//  WatchSessionManager.swift
//  ThinRedLineWatch
//
//  watchOS-side session state. Receives the session from the iPhone via the
//  application context, persists it so a background kill mid-film doesn't lose
//  the line, applies crown scrubs locally and sends them back so both devices
//  agree, and clears itself a few minutes after the runtime ends.
//

import Combine
import Foundation
import WatchConnectivity
import os

final class WatchSessionManager: NSObject, ObservableObject {
    @Published private(set) var state = SessionState() {
        didSet {
            persist()
            scheduleAutoEnd()
        }
    }

    var activeMovie: ActiveMovie? { state.active }

    private let logger = Logger(subsystem: "com.maxdenuevo.ThinRedLine.watchkitapp",
                                category: "WatchSession")
    private let defaults = UserDefaults.standard
    private let storageKey = "sessionState"
    private var autoEndTask: Task<Void, Never>?

    override init() {
        super.init()
        restore()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Local changes

    /// Re-anchor so `elapsed` seconds have played, and tell the phone.
    @MainActor
    func scrub(toElapsed elapsed: TimeInterval, now: Date = Date()) {
        guard let active = state.active else { return }
        state.active = active.reanchored(toElapsed: elapsed, now: now)
        send()
    }

    /// Clears the session once the runtime and grace period have passed.
    /// Called on a timer and whenever the app returns to the foreground.
    @MainActor
    func autoEndIfNeeded(now: Date = Date()) {
        if state.autoEndIfNeeded(at: now) {
            logger.info("Session auto-ended")
        }
    }

    // MARK: - Private

    @MainActor
    private func apply(_ payload: SessionPayload) {
        if state.merge(payload) {
            logger.info("Applied session update from phone")
        }
    }

    private func send() {
        guard let payload = state.payload,
              WCSession.default.activationState == .activated else { return }
        do {
            try WCSession.default.updateApplicationContext(payload.context)
        } catch {
            logger.error("updateApplicationContext failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func restore() {
        guard let data = defaults.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode(SessionState.self, from: data) else { return }
        state = saved
        state.autoEndIfNeeded()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func scheduleAutoEnd() {
        autoEndTask?.cancel()
        guard let active = state.active, !active.isPaused else { return }
        let delay = max(active.autoEndTime.timeIntervalSinceNow, 0)
        autoEndTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.autoEndIfNeeded()
        }
    }
}

extension WatchSessionManager: WCSessionDelegate {
    func session(_ session: WCSession,
                 activationDidCompleteWith state: WCSessionActivationState,
                 error: Error?) {
        if let error {
            logger.error("WCSession activation failed: \(error.localizedDescription, privacy: .public)")
        }
        // Whatever the phone last published, even if it arrived while we were dead.
        guard let payload = SessionPayload(context: session.receivedApplicationContext) else { return }
        Task { @MainActor in self.apply(payload) }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let payload = SessionPayload(context: applicationContext) else { return }
        Task { @MainActor in self.apply(payload) }
    }
}
