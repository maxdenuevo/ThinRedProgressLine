//
//  WatchConnectivityService.swift
//  ThinRedLine
//
//  iPhone-side Watch Connectivity. Publishes the session to the paired watch
//  with `updateApplicationContext` — "latest state wins" semantics that survive
//  relaunches on both ends and collapse rapid scrubber updates into one
//  delivery — and surfaces watch-originated changes (crown scrubs) back to the
//  view model. Also reports pairing/reachability so the UI can confirm the
//  watch actually has the session before the phone goes in a pocket.
//

import Combine
import Foundation
import WatchConnectivity
import os

/// The part of `WCSession` this service relies on, so tests can stand in for it.
protocol WatchSession {
    var activationState: WCSessionActivationState { get }
    var isPaired: Bool { get }
    var isWatchAppInstalled: Bool { get }
    var isReachable: Bool { get }
    func updateApplicationContext(_ applicationContext: [String: Any]) throws
}

extension WCSession: WatchSession {}

final class WatchConnectivityService: NSObject, ObservableObject {
    static let shared = WatchConnectivityService()

    /// Whether the watch can be expected to receive what we send.
    enum DeliveryStatus: Equatable {
        case unsupported
        case activating
        case notPaired
        case appNotInstalled
        /// Session is active. `reachable` means the watch app is live right now;
        /// otherwise the context is delivered the next time it wakes.
        case ready(reachable: Bool)
        case failed(String)
    }

    @Published private(set) var status: DeliveryStatus = .activating
    /// When the last payload was handed to the session successfully.
    @Published private(set) var lastDelivery: Date?
    /// Changes made on the watch (crown scrubs) or found in the received
    /// context on activation. The view model merges these.
    @Published private(set) var incoming: SessionPayload?

    private let logger = Logger(subsystem: "com.maxdenuevo.ThinRedLine", category: "WatchConnectivity")

    /// nil when Watch Connectivity isn't supported on this device.
    private let session: WatchSession?
    /// The latest payload that couldn't go out because the session wasn't
    /// active yet. Sent on activation; only the newest one matters.
    private var pending: SessionPayload?

    /// For tests: uses `session` as is, without activating anything.
    init(session: WatchSession) {
        self.session = session
        super.init()
    }

    private override init() {
        session = WCSession.isSupported() ? WCSession.default : nil
        super.init()
        guard session != nil else {
            status = .unsupported
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Publish the current session state to the watch.
    func send(_ payload: SessionPayload) {
        guard let session else { return }
        guard session.activationState == .activated else {
            pending = payload
            logger.info("WCSession not active yet; payload kept for activation")
            return
        }
        pending = nil
        do {
            try session.updateApplicationContext(payload.context)
            lastDelivery = Date()
            refreshStatus(session, clearingFailure: true)
            logger.info("Updated application context for watch")
        } catch {
            logger.error("updateApplicationContext failed: \(error.localizedDescription, privacy: .public)")
            status = .failed(error.localizedDescription)
        }
    }

    /// Called once the session finishes activating.
    func activationCompleted() {
        guard let session else { return }
        refreshStatus(session)
        if session.activationState == .activated, let pending { send(pending) }
    }

    /// A failed send stays visible until a later one succeeds; reachability
    /// changes alone don't clear it.
    private func refreshStatus(_ session: WatchSession, clearingFailure: Bool = false) {
        if case .failed = status, !clearingFailure { return }
        guard session.activationState == .activated else {
            status = .activating
            return
        }
        if !session.isPaired {
            status = .notPaired
        } else if !session.isWatchAppInstalled {
            status = .appNotInstalled
        } else {
            status = .ready(reachable: session.isReachable)
        }
    }
}

extension WatchConnectivityService: WCSessionDelegate {
    func session(_ session: WCSession,
                 activationDidCompleteWith state: WCSessionActivationState,
                 error: Error?) {
        if let error {
            logger.error("WCSession activation failed: \(error.localizedDescription, privacy: .public)")
        }
        let received = SessionPayload(context: session.receivedApplicationContext)
        Task { @MainActor in
            self.activationCompleted()
            if let received { self.incoming = received }
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.refreshStatus(session) }
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.refreshStatus(session) }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let payload = SessionPayload(context: applicationContext) else { return }
        Task { @MainActor in self.incoming = payload }
    }

    // Required no-op stubs on iOS so the session can re-activate after a switch.
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
}
