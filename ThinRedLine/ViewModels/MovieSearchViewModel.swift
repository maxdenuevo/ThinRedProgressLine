//
//  MovieSearchViewModel.swift
//  ThinRedLine
//
//  Drives the iPhone flow: browsing now-playing, debounced search, fetching
//  runtime details, and starting / adjusting / ending a watch session. The
//  session is persisted and merged with watch-originated changes so both
//  devices agree on the line.
//

import SwiftUI
import Combine

@MainActor
final class MovieSearchViewModel: ObservableObject {
    // Navigation
    @Published var path = NavigationPath()

    // Browse / search
    @Published var searchText = ""
    /// Results for the current query. Stale results are kept while a new
    /// query is in flight so the grid doesn't flash empty on every keystroke.
    @Published private(set) var searchResults: [Movie] = []
    @Published private(set) var isSearching = false
    @Published private(set) var nowPlaying: [Movie] = []
    @Published private(set) var isLoading = false
    /// Why "In Theatres" couldn't load, shown in place of the empty grid.
    @Published private(set) var nowPlayingError: String?
    /// Shown as an alert. Only for failures the screen has no other place for.
    @Published var errorMessage: String?

    // Movie detail (runtime arrives only from the details endpoint)
    @Published private(set) var detailedMovie: Movie?
    @Published private(set) var isLoadingDetails = false
    @Published private(set) var detailsFailed = false

    // Active session — the movie currently being tracked on the watch.
    @Published private(set) var activeMovie: Movie? {
        didSet { persist() }
    }
    @Published private(set) var state = SessionState() {
        didSet {
            persist()
            scheduleAutoEnd()
            liveActivity.sync(state.active)
        }
    }
    var activeSession: ActiveMovie? { state.active }

    // Watch delivery
    @Published private(set) var watchStatus: WatchConnectivityService.DeliveryStatus = .activating
    @Published private(set) var lastDelivery: Date?

    private let service: MovieProviding
    private let watch: WatchConnectivityService
    private let store: SessionStoring
    private let liveActivity: LiveActivityManaging
    private var searchTask: Task<Void, Never>?
    private var autoEndTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    /// Defaults are resolved inside the body (not as default arguments) so
    /// they're created on the main actor.
    init(service: MovieProviding? = nil,
         watch: WatchConnectivityService? = nil,
         store: SessionStoring? = nil,
         liveActivity: LiveActivityManaging? = nil) {
        self.service = service ?? TMDBService()
        let watch = watch ?? WatchConnectivityService.shared
        let store = store ?? UserDefaultsSessionStore()
        self.watch = watch
        self.store = store
        self.liveActivity = liveActivity ?? LiveActivityService()

        let record = store.load()
        state = record.state
        activeMovie = record.movie
        autoEndIfNeeded()
        scheduleAutoEnd()

        watch.$status.assign(to: &$watchStatus)
        watch.$lastDelivery.assign(to: &$lastDelivery)
        watch.$incoming
            .compactMap { $0 }
            .sink { [weak self] payload in
                Task { @MainActor in self?.apply(incoming: payload) }
            }
            .store(in: &cancellables)
    }

    // MARK: - Browse & search

    func loadNowPlaying() async {
        isLoading = true
        nowPlayingError = nil
        defer { isLoading = false }
        do {
            nowPlaying = try await service.nowPlaying().map { Movie(tmdb: $0) }
        } catch {
            // A TMDBError (missing token, HTTP status) says more than "offline".
            let message = (error as? TMDBError)?.localizedDescription
                ?? "Couldn't reach TMDB. Check your connection and try again."
            nowPlayingError = message
            // With films already on screen (pull to refresh) there's no empty state.
            if !nowPlaying.isEmpty { errorMessage = message }
        }
    }

    /// Debounced search driven by `searchText` changes.
    func searchChanged() {
        searchTask?.cancel()
        let query = searchText
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            searchResults = []
            isSearching = false
            return
        }
        isSearching = true
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
            do {
                let results = try await service.searchMovies(query: query)
                if Task.isCancelled { return }
                searchResults = results.map { Movie(tmdb: $0) }
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
            if !Task.isCancelled { isSearching = false }
        }
    }

    // MARK: - Details

    /// Fetch runtime for `movie` so the detail view can show it and start a session.
    func loadDetails(for movie: Movie) async {
        if let detailedMovie, detailedMovie.id == movie.id, detailedMovie.runtime > 0 { return }
        detailedMovie = movie
        detailsFailed = false
        isLoadingDetails = true
        defer { isLoadingDetails = false }
        do {
            let tmdb = try await service.movieDetails(id: movie.id)
            var enriched = movie
            enriched.runtime = tmdb.runtime ?? movie.runtime
            enriched.creditScenes = Movie(tmdb: tmdb).creditScenes
            detailedMovie = enriched
        } catch {
            detailsFailed = true
        }
    }

    /// Runtime entered by hand when TMDB has none (or the fetch failed).
    func setManualRuntime(_ minutes: Int, for movie: Movie) {
        var updated = detailedMovie?.id == movie.id ? detailedMovie! : movie
        updated.runtime = max(0, minutes)
        detailedMovie = updated
    }

    // MARK: - Session control

    /// Begin tracking `movie`, which started `startedMinutesAgo` minutes before
    /// `now`, and push it to the watch.
    func startMovie(_ movie: Movie, startedMinutesAgo: Int = 0, now: Date = Date()) {
        let start = now.addingTimeInterval(-TimeInterval(startedMinutesAgo * 60))
        activeMovie = movie
        state.start(movie.session(startingAt: start, now: now))
        publish()
    }

    /// Re-anchor the active movie so `elapsed` seconds have played (scrubber).
    func scrub(toElapsed elapsed: TimeInterval, now: Date = Date()) {
        guard let active = state.active else { return }
        state.active = active.reanchored(toElapsed: elapsed, now: now)
        publish()
    }

    /// Move the elapsed time by `delta` seconds (positive = further into the film).
    func nudge(by delta: TimeInterval, now: Date = Date()) {
        guard let active = state.active else { return }
        state.active = active.nudged(by: delta, now: now)
        publish()
    }

    /// Pause or resume the active movie. The watch line freezes with it.
    func togglePause(now: Date = Date()) {
        guard let active = state.active else { return }
        state.active = active.isPaused ? active.resumed(now: now) : active.paused(now: now)
        publish()
    }

    func endSession(now: Date = Date()) {
        state.end(at: now)
        activeMovie = nil
        publish()
    }

    /// Clears the session once the runtime and grace period have passed.
    /// Called on a timer and whenever the app returns to the foreground.
    func autoEndIfNeeded(now: Date = Date()) {
        guard state.autoEndIfNeeded(at: now) else { return }
        activeMovie = nil
        publish()
    }

    /// Re-applies the Live Activity setting (toggle changed, app foregrounded).
    func refreshLiveActivity() {
        liveActivity.sync(state.active)
    }

    // MARK: - Private

    private func publish() {
        guard let payload = state.payload else { return }
        watch.send(payload)
    }

    private func apply(incoming payload: SessionPayload) {
        guard state.merge(payload) else { return }
        switch payload {
        case .active(let movie):
            if activeMovie?.id != movie.id { activeMovie = Movie(active: movie) }
        case .ended:
            activeMovie = nil
        }
    }

    private func persist() {
        store.save(SessionRecord(state: state, movie: activeMovie))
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
