//
//  ContentView.swift
//  ThinRedLine
//
//  Created by Maximiliano Ihnen on 19-01-26.
//
//  Root view. Hosts the navigation stack for the iPhone flow:
//  browse / search (MovieSearchView) → movie detail & session (NowPlayingView).
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var viewModel: MovieSearchViewModel

    var body: some View {
        NavigationStack(path: $viewModel.path) {
            MovieSearchView()
                .navigationDestination(for: Movie.self) { movie in
                    NowPlayingView(movie: movie)
                }
        }
        .tint(.trplRed)
    }
}

#Preview {
    ContentView()
        .environmentObject(MovieSearchViewModel())
        .preferredColorScheme(.dark)
}
