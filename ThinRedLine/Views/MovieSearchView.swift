//
//  MovieSearchView.swift
//  ThinRedLine
//
//  Browse "In Theatres" (TMDB now-playing) and search. Selecting a movie pushes
//  the NowPlayingView detail/session screen. A slim bar at the bottom keeps the
//  active session one tap away while browsing.
//

import SwiftUI

struct MovieSearchView: View {
    @EnvironmentObject private var viewModel: MovieSearchViewModel
    @AppStorage("hasSeenCinemaSetup") private var hasSeenCinemaSetup = false
    @State private var showsSetup = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 12)]

    private var query: String {
        viewModel.searchText.trimmingCharacters(in: .whitespaces)
    }

    private var isQuerying: Bool { !query.isEmpty }

    private var movies: [Movie] {
        isQuerying ? viewModel.searchResults : viewModel.nowPlaying
    }

    var body: some View {
        ScrollView {
            content
        }
        .refreshable { await viewModel.loadNowPlaying() }
        .background(Color.trplBlack.ignoresSafeArea())
        .navigationTitle("Thin Red Line")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Thin Red Line")
                    .font(.custom("Times New Roman", size: 22))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsSetup = true
                } label: {
                    Image(systemName: "applewatch")
                }
                .accessibilityLabel("Watch setup")
            }
        }
        .searchable(text: $viewModel.searchText, prompt: "Search movies")
        .onChange(of: viewModel.searchText) { _, _ in viewModel.searchChanged() }
        .task {
            if viewModel.nowPlaying.isEmpty { await viewModel.loadNowPlaying() }
        }
        .onAppear {
            if !hasSeenCinemaSetup { showsSetup = true }
        }
        .sheet(isPresented: $showsSetup, onDismiss: { hasSeenCinemaSetup = true }) {
            CinemaSetupView()
        }
        .safeAreaInset(edge: .bottom) {
            if let movie = viewModel.activeMovie, let session = viewModel.activeSession {
                NowPlayingBar(movie: movie, session: session) {
                    viewModel.path.append(movie)
                }
            }
        }
        .alert("Couldn't load movies",
               isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
               ),
               actions: { Button("OK") { viewModel.errorMessage = nil } },
               message: { Text(viewModel.errorMessage ?? "") })
    }

    // MARK: - Content states

    @ViewBuilder
    private var content: some View {
        if isQuerying {
            if movies.isEmpty {
                if viewModel.isSearching {
                    spinner
                } else {
                    emptyState(icon: "magnifyingglass",
                               title: "No results for “\(query)”",
                               message: "Check the spelling or try the original title.")
                }
            } else {
                grid.opacity(viewModel.isSearching ? 0.6 : 1)
            }
        } else if movies.isEmpty {
            if viewModel.isLoading {
                spinner
            } else {
                emptyState(icon: "film",
                           title: "Nothing to show",
                           message: viewModel.nowPlayingFailed
                               ? "Couldn't reach TMDB. Check your connection and try again."
                               : "No films are listed as in theatres right now.") {
                    Button("Try again") {
                        Task { await viewModel.loadNowPlaying() }
                    }
                    .buttonStyle(.bordered)
                    .tint(.trplRed)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("In Theatres")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.trplSecondary)
                    .textCase(.uppercase)
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
                grid
            }
        }
    }

    private var spinner: some View {
        ProgressView()
            .tint(.trplRed)
            .padding(.top, 80)
            .frame(maxWidth: .infinity)
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(movies) { movie in
                NavigationLink(value: movie) {
                    posterCell(movie)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilityLabel(for: movie))
            }
        }
        .padding()
    }

    private func emptyState<Action: View>(icon: String,
                                          title: String,
                                          message: String,
                                          @ViewBuilder action: () -> Action = { EmptyView() }) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(.trplSecondary)
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.trplSecondary)
                .multilineTextAlignment(.center)
            action()
        }
        .padding(.horizontal, 32)
        .padding(.top, 80)
        .frame(maxWidth: .infinity)
    }

    private func posterCell(_ movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            PosterImage(provider: movie)
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
            Text(movie.title)
                .font(.caption)
                .foregroundStyle(.white)
                .lineLimit(2)
            if let year = movie.year {
                Text(year)
                    .font(.caption2)
                    .foregroundStyle(.trplSecondary)
            }
        }
    }

    private func accessibilityLabel(for movie: Movie) -> String {
        movie.year.map { "\(movie.title), \($0)" } ?? movie.title
    }
}

/// Slim "now playing" strip shown above the tab bar area while a session is
/// active. Mirrors the watch line so the phone confirms what the watch shows.
struct NowPlayingBar: View {
    let movie: Movie
    let session: ActiveMovie
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ProgressLinePreview(session: session)
                HStack {
                    Text(movie.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    Text("Now playing")
                        .font(.caption)
                        .foregroundStyle(.trplSecondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.trplSecondary)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color(white: 0.08))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Now playing: \(movie.title)")
        .accessibilityHint("Opens the session")
    }
}

/// The phone-side mirror of the watch line. Updates once a second.
struct ProgressLinePreview: View {
    let session: ActiveMovie
    var height: CGFloat = 4
    var track: Color = Color(white: 0.15)
    /// When set, overrides the live progress (used while scrubbing).
    var overrideProgress: Double? = nil

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let progress = overrideProgress ?? session.progress(at: context.date)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    track
                    Rectangle()
                        .fill(Color.trplRed)
                        .frame(width: geo.size.width * progress)
                }
            }
            .frame(height: height)
            .clipShape(Capsule())
            .accessibilityElement()
            .accessibilityLabel("Progress")
            .accessibilityValue("\(Int((progress * 100).rounded())) percent")
        }
    }
}
