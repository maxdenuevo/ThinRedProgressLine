//
//  ThinRedLineWatchApp.swift
//  ThinRedLineWatch
//
//  watchOS app entry point. Owns the session manager and shows nothing but
//  the thin red progress line.
//

import SwiftUI

@main
struct ThinRedLineWatchApp: App {
    @StateObject private var session = WatchSessionManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ProgressLineView()
                .environmentObject(session)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { session.autoEndIfNeeded() }
        }
    }
}
