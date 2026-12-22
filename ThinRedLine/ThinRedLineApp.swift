//
//  ThinRedLineApp.swift
//  ThinRedLine
//
//  Created by Maximiliano Ihnen on 19-01-26.
//

import SwiftUI

@main
struct ThinRedLineApp: App {
    @StateObject private var viewModel = MovieSearchViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            // Timers don't fire while suspended; re-check on return.
            if phase == .active {
                viewModel.autoEndIfNeeded()
                viewModel.refreshLiveActivity()
            }
        }
    }
}
