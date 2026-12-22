//
//  SessionErrorsTests.swift
//  ThinRedLineTests
//
//  How failures surface: watch delivery and TMDB errors.
//

import Foundation
import Testing
import WatchConnectivity
@testable import ThinRedLine

private final class FakeWatchSession: WatchSession {
    var activationState: WCSessionActivationState = .activated
    var isPaired = true
    var isWatchAppInstalled = true
    var isReachable = true
    var fails = false
    var sent: [SessionPayload?] = []

    func updateApplicationContext(_ applicationContext: [String: Any]) throws {
        if fails { throw URLError(.unknown) }
        sent.append(SessionPayload(context: applicationContext))
    }
}

@MainActor
struct WatchDeliveryTests {
    private let first = SessionPayload.ended(at: Date(timeIntervalSince1970: 1))
    private let second = SessionPayload.ended(at: Date(timeIntervalSince1970: 2))

    @Test func successAfterFailureClearsTheError() {
        let session = FakeWatchSession()
        let service = WatchConnectivityService(session: session)
        session.fails = true
        service.send(first)
        guard case .failed = service.status else {
            Issue.record("Expected .failed, got \(service.status)")
            return
        }
        session.fails = false
        service.send(second)
        #expect(service.status == .ready(reachable: true))
    }

    @Test func latestPayloadWaitsForActivation() {
        let session = FakeWatchSession()
        session.activationState = .notActivated
        let service = WatchConnectivityService(session: session)
        service.send(first)
        service.send(second)
        #expect(session.sent.isEmpty)

        session.activationState = .activated
        service.activationCompleted()
        #expect(session.sent == [second])
        #expect(service.lastDelivery != nil)

        service.activationCompleted()
        #expect(session.sent == [second])
    }
}

private final class FakeProvider: MovieProviding {
    var error: Error?
    private let movie = TMDBMovie(id: 1, title: "A", posterPath: nil, overview: nil, runtime: nil)

    func searchMovies(query: String) async throws -> [TMDBMovie] { try result() }
    func nowPlaying() async throws -> [TMDBMovie] { try result() }
    func movieDetails(id: Int) async throws -> TMDBMovie { try result()[0] }

    private func result() throws -> [TMDBMovie] {
        if let error { throw error }
        return [movie]
    }
}

@MainActor
struct ErrorReportingTests {
    private let provider = FakeProvider()

    private func makeViewModel() -> MovieSearchViewModel {
        MovieSearchViewModel(service: provider,
                             watch: WatchConnectivityService(session: FakeWatchSession()),
                             store: InMemorySessionStore(),
                             liveActivity: NoLiveActivities())
    }

    @Test func firstLoadFailureUsesTheEmptyStateOnly() async {
        provider.error = TMDBError.missingToken
        let viewModel = makeViewModel()
        await viewModel.loadNowPlaying()
        #expect(viewModel.nowPlayingError == TMDBError.missingToken.localizedDescription)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func refreshFailureWithFilmsOnScreenAlerts() async {
        let viewModel = makeViewModel()
        await viewModel.loadNowPlaying()
        provider.error = URLError(.notConnectedToInternet)
        await viewModel.loadNowPlaying()
        #expect(!viewModel.nowPlaying.isEmpty)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func detailsFailureIsReportedInline() async {
        provider.error = URLError(.notConnectedToInternet)
        let viewModel = makeViewModel()
        await viewModel.loadDetails(for: Movie(tmdb: TMDBMovie(id: 1, title: "A", posterPath: nil,
                                                               overview: nil, runtime: nil)))
        #expect(viewModel.detailsFailed)
        #expect(viewModel.errorMessage == nil)
    }
}
