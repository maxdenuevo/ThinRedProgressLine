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

    private override init() {
        super.init()
        guard WCSession.isSupported() else {
            status = .unsupported
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Publish the current session state to the watch.
    func send(_ payload: SessionPayload) {
        let session = WCSession.default
        guard session.activationState == .activated else {
            logger.error("Tried to send before WCSession activated")
            return
        }
        do {
            try session.updateApplicationContext(payload.context)
            Task { @MainActor in
                self.lastDelivery = Date()
                self.refreshStatus(session)
            }
            logger.info("Updated application context for watch")
        } catch {
            logger.error("updateApplicationContext failed: \(error.localizedDescription, privacy: .public)")
            Task { @MainActor in self.status = .failed(error.localizedDescription) }
        }
    }

    @MainActor
    private func refreshStatus(_ session: WCSession) {
        if case .failed = status { return }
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
            self.refreshStatus(session)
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
