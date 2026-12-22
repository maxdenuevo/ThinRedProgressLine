//
//  ThinRedLineTests.swift
//  ThinRedLineTests
//
//  Created by Maximiliano Ihnen on 19-01-26.
//

import Testing
import Foundation
@testable import ThinRedLine

struct ActiveMovieProgressTests {

    private func make(durationMinutes: Int, startedSecondsAgo: TimeInterval, now: Date) -> ActiveMovie {
        ActiveMovie(
            id: 1,
            title: "Test",
            durationInSeconds: TimeInterval(durationMinutes * 60),
            startTime: now.addingTimeInterval(-startedSecondsAgo),
            updatedAt: now
        )
    }

    @Test func progressIsHalfwayAtMidpoint() {
        let now = Date(timeIntervalSince1970: 10_000)
        let movie = make(durationMinutes: 100, startedSecondsAgo: 3_000, now: now) // 50 min in of 100
        #expect(abs(movie.progress(at: now) - 0.5) < 0.0001)
        #expect(abs(movie.elapsed(at: now) - 3_000) < 0.0001)
    }

    @Test func progressClampsAtBounds() {
        let now = Date(timeIntervalSince1970: 10_000)
        let notStarted = make(durationMinutes: 90, startedSecondsAgo: -60, now: now) // starts in future
        #expect(notStarted.progress(at: now) == 0)
        #expect(notStarted.elapsed(at: now) == 0)

        let overrun = make(durationMinutes: 90, startedSecondsAgo: 90 * 60 + 500, now: now)
        #expect(overrun.progress(at: now) == 1)
        #expect(overrun.elapsed(at: now) == 90 * 60)
        #expect(overrun.hasEnded(at: now))
    }

    @Test func zeroDurationIsSafe() {
        let now = Date(timeIntervalSince1970: 10_000)
        let movie = make(durationMinutes: 0, startedSecondsAgo: 100, now: now)
        #expect(movie.progress(at: now) == 0)
        #expect(!movie.hasEnded(at: now))
        #expect(!movie.shouldAutoEnd(at: now.addingTimeInterval(1_000_000)))
    }

    @Test func reanchorMovesStartAndClamps() {
        let now = Date(timeIntervalSince1970: 10_000)
        let movie = make(durationMinutes: 100, startedSecondsAgo: 0, now: now)
        let later = now.addingTimeInterval(60)

        let scrubbed = movie.reanchored(toElapsed: 600, now: later)
        #expect(scrubbed.elapsed(at: later) == 600)
        #expect(scrubbed.updatedAt == later)
        #expect(scrubbed.isNewer(than: movie))

        let past = movie.reanchored(toElapsed: -50, now: later)
        #expect(past.elapsed(at: later) == 0)

        let beyond = movie.reanchored(toElapsed: 99_999, now: later)
        #expect(beyond.elapsed(at: later) == 6_000)
        #expect(beyond.hasEnded(at: later))
    }

    @Test func nudgeShiftsElapsed() {
        let now = Date(timeIntervalSince1970: 10_000)
        let movie = make(durationMinutes: 100, startedSecondsAgo: 1_200, now: now)
        #expect(movie.nudged(by: 300, now: now).elapsed(at: now) == 1_500)
        #expect(movie.nudged(by: -300, now: now).elapsed(at: now) == 900)
    }

    @Test func autoEndWaitsForGrace() {
        let now = Date(timeIntervalSince1970: 10_000)
        let movie = make(durationMinutes: 100, startedSecondsAgo: 6_000, now: now) // just ended
        #expect(movie.hasEnded(at: now))
        #expect(!movie.shouldAutoEnd(at: now))
        #expect(movie.shouldAutoEnd(at: now.addingTimeInterval(ActiveMovie.autoEndGrace)))
    }
}

struct SessionPayloadTests {

    @Test func activeRoundTripsThroughContext() throws {
        let movie = ActiveMovie(id: 7, title: "Round Trip", durationInSeconds: 5_400,
                                startTime: Date(timeIntervalSince1970: 1_000),
                                updatedAt: Date(timeIntervalSince1970: 1_001))
        let payload = SessionPayload.active(movie)
        let decoded = try #require(SessionPayload(context: payload.context))
        #expect(decoded == payload)
    }

    @Test func endedRoundTripsThroughContext() throws {
        let at = Date(timeIntervalSince1970: 2_000)
        let decoded = try #require(SessionPayload(context: SessionPayload.ended(at: at).context))
        #expect(decoded == .ended(at: at))
    }

    @Test func unknownContextIsNil() {
        #expect(SessionPayload(context: [:]) == nil)
        #expect(SessionPayload(context: ["junk": 1]) == nil)
    }
}

struct SessionStateMergeTests {

    private func movie(updatedAt seconds: TimeInterval, start: TimeInterval = 0) -> ActiveMovie {
        ActiveMovie(id: 1, title: "M", durationInSeconds: 6_000,
                    startTime: Date(timeIntervalSince1970: start),
                    updatedAt: Date(timeIntervalSince1970: seconds))
    }

    @Test func newerActiveWins() {
        var state = SessionState()
        let first = state.merge(.active(movie(updatedAt: 10)))
        #expect(first)
        #expect(state.active?.updatedAt == Date(timeIntervalSince1970: 10))

        let older = state.merge(.active(movie(updatedAt: 5, start: 99)))
        #expect(!older)
        #expect(state.active?.startTime == Date(timeIntervalSince1970: 0))

        let newer = state.merge(.active(movie(updatedAt: 20, start: 42)))
        #expect(newer)
        #expect(state.active?.startTime == Date(timeIntervalSince1970: 42))
    }

    @Test func endOnlyAppliesIfNewerThanActive() {
        var state = SessionState()
        state.start(movie(updatedAt: 10))

        let stale = state.merge(.ended(at: Date(timeIntervalSince1970: 5)))
        #expect(!stale)
        #expect(state.active != nil)

        let fresh = state.merge(.ended(at: Date(timeIntervalSince1970: 15)))
        #expect(fresh)
        #expect(state.active == nil)
        #expect(state.endedAt == Date(timeIntervalSince1970: 15))
    }

    @Test func staleActiveIsRejectedAfterEnd() {
        var state = SessionState()
        state.end(at: Date(timeIntervalSince1970: 100))
        let stale = state.merge(.active(movie(updatedAt: 50)))
        #expect(!stale)
        #expect(state.active == nil)

        let fresh = state.merge(.active(movie(updatedAt: 150)))
        #expect(fresh)
        #expect(state.active != nil)
    }

    @Test func startClearsEndedAt() {
        var state = SessionState()
        state.end(at: Date(timeIntervalSince1970: 100))
        state.start(movie(updatedAt: 200))
        #expect(state.endedAt == nil)
        #expect(state.payload == .active(movie(updatedAt: 200)))
    }

    @Test func autoEndClearsAfterGrace() {
        var state = SessionState()
        let start = Date(timeIntervalSince1970: 0)
        state.start(ActiveMovie(id: 1, title: "M", durationInSeconds: 600, startTime: start, updatedAt: start))
        let tooEarly = state.autoEndIfNeeded(at: start.addingTimeInterval(600))
        #expect(!tooEarly)
        let done = start.addingTimeInterval(600 + ActiveMovie.autoEndGrace)
        let ended = state.autoEndIfNeeded(at: done)
        #expect(ended)
        #expect(state.active == nil)
        #expect(state.endedAt == done)
    }

    @Test func stateRoundTripsThroughJSON() throws {
        var state = SessionState()
        state.start(movie(updatedAt: 10))
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(SessionState.self, from: data)
        #expect(decoded == state)
    }
}

struct MovieModelTests {

    @Test func runtimeTextFormatsHoursAndMinutes() {
        var m = Movie(tmdb: TMDBMovie(id: 1, title: "A", posterPath: nil, overview: nil, runtime: 136))
        #expect(m.runtimeText == "2h 16m")
        m.runtime = 94
        #expect(m.runtimeText == "1h 34m")
        m.runtime = 45
        #expect(m.runtimeText == "45m")
        m.runtime = 0
        #expect(m.runtimeText == "—")
    }

    @Test func durationInSecondsMatchesRuntime() {
        let m = Movie(tmdb: TMDBMovie(id: 1, title: "A", posterPath: nil, overview: nil, runtime: 120))
        #expect(m.durationInSeconds == 7_200)
    }

    @Test func posterURLBuildsFromPath() {
        let m = Movie(tmdb: TMDBMovie(id: 1, title: "A", posterPath: "/abc.jpg", overview: nil, runtime: 100))
        #expect(m.posterURL(size: "w500")?.absoluteString == "https://image.tmdb.org/t/p/w500/abc.jpg")

        let none = Movie(tmdb: TMDBMovie(id: 2, title: "B", posterPath: nil, overview: nil, runtime: 100))
        #expect(none.posterURL() == nil)
    }

    @Test func yearAndSubtitleComeFromReleaseDate() {
        let m = Movie(tmdb: TMDBMovie(id: 1, title: "A", posterPath: nil, overview: nil,
                                      releaseDate: "2024-03-01", runtime: 136))
        #expect(m.year == "2024")
        #expect(m.subtitle == "2024 · 2h 16m")

        let blank = Movie(tmdb: TMDBMovie(id: 2, title: "B", posterPath: nil, overview: nil,
                                          releaseDate: "", runtime: nil))
        #expect(blank.year == nil)
        #expect(blank.subtitle == "")
    }

    @Test func sessionCarriesMovieIdentity() {
        let m = Movie(tmdb: TMDBMovie(id: 9, title: "Nine", posterPath: nil, overview: nil, runtime: 90))
        let start = Date(timeIntervalSince1970: 500)
        let s = m.session(startingAt: start, now: start)
        #expect(s.id == 9)
        #expect(s.title == "Nine")
        #expect(s.durationInSeconds == 5_400)
        #expect(Movie(active: s).runtime == 90)
    }
}

struct PauseTests {

    private let start = Date(timeIntervalSince1970: 10_000)

    private func playing() -> ActiveMovie {
        ActiveMovie(id: 1, title: "P", durationInSeconds: 6_000, startTime: start, updatedAt: start)
    }

    @Test func pauseFreezesElapsed() {
        let paused = playing().paused(now: start.addingTimeInterval(600))
        #expect(paused.isPaused)
        #expect(paused.elapsed(at: start.addingTimeInterval(600)) == 600)
        #expect(paused.elapsed(at: start.addingTimeInterval(3_000)) == 600)
        #expect(paused.updatedAt == start.addingTimeInterval(600))
    }

    @Test func resumeKeepsElapsed() {
        let paused = playing().paused(now: start.addingTimeInterval(600))
        let resumeAt = start.addingTimeInterval(1_800)
        let resumed = paused.resumed(now: resumeAt)
        #expect(!resumed.isPaused)
        #expect(resumed.elapsed(at: resumeAt) == 600)
        #expect(resumed.elapsed(at: resumeAt.addingTimeInterval(60)) == 660)
        #expect(resumed.updatedAt == resumeAt)
    }

    @Test func scrubWhilePausedStaysPaused() {
        let paused = playing().paused(now: start.addingTimeInterval(600))
        let later = start.addingTimeInterval(900)
        let scrubbed = paused.nudged(by: 120, now: later)
        #expect(scrubbed.isPaused)
        #expect(scrubbed.elapsed(at: later) == 720)
        #expect(scrubbed.elapsed(at: later.addingTimeInterval(500)) == 720)
        #expect(scrubbed.resumed(now: later).elapsed(at: later.addingTimeInterval(10)) == 730)
    }

    @Test func noAutoEndWhilePaused() {
        let paused = playing().paused(now: start.addingTimeInterval(600))
        let wayLater = start.addingTimeInterval(100_000)
        #expect(!paused.shouldAutoEnd(at: wayLater))
        #expect(!paused.hasEnded(at: wayLater))
        var state = SessionState()
        state.start(paused)
        let ended = state.autoEndIfNeeded(at: wayLater)
        #expect(!ended)
    }

    @Test func pausedPayloadRoundTrips() throws {
        let paused = playing().paused(now: start.addingTimeInterval(600))
        let decoded = try #require(SessionPayload(context: SessionPayload.active(paused).context))
        #expect(decoded == .active(paused))
    }

    @Test func pauseWinsMergeAsNewerUpdate() {
        var state = SessionState()
        state.start(playing())
        let changed = state.merge(.active(playing().paused(now: start.addingTimeInterval(60))))
        #expect(changed)
        #expect(state.active?.isPaused == true)
    }

    @Test func payloadWithoutPauseFieldDecodes() throws {
        let json = #"{"id":1,"title":"Old","durationInSeconds":600,"startTime":0,"updatedAt":0}"#
        let movie = try JSONDecoder().decode(ActiveMovie.self, from: Data(json.utf8))
        #expect(!movie.isPaused)
        #expect(movie.pausedElapsed == nil)
    }
}

struct CreditScenesTests {

    private func tmdb(keywords: [String]?) -> TMDBMovie {
        TMDBMovie(id: 1, title: "A", posterPath: nil, overview: nil, runtime: 120,
                  keywords: keywords.map { names in
                      TMDBKeywordList(keywords: names.enumerated().map { TMDBKeyword(id: $0.offset, name: $0.element) })
                  })
    }

    @Test func keywordsProduceCreditScenes() {
        let both = Movie(tmdb: tmdb(keywords: ["superhero", "duringcreditsstinger", "aftercreditsstinger"]))
        #expect(both.creditScenes == [.during, .after])

        let after = Movie(tmdb: tmdb(keywords: ["AfterCreditsStinger"]))
        #expect(after.creditScenes == [.after])

        let none = Movie(tmdb: tmdb(keywords: ["superhero"]))
        #expect(none.creditScenes?.isEmpty == true)

        let unknown = Movie(tmdb: tmdb(keywords: nil))
        #expect(unknown.creditScenes == nil)
    }

    @Test func detailsResponseDecodesKeywords() throws {
        let json = #"{"id":1,"title":"A","runtime":140,"keywords":{"keywords":[{"id":179430,"name":"aftercreditsstinger"}]}}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let dto = try decoder.decode(TMDBMovie.self, from: Data(json.utf8))
        #expect(Movie(tmdb: dto).creditScenes == [.after])
    }

    @Test func movieSavedWithoutCreditScenesDecodes() throws {
        let json = #"{"id":1,"title":"Old","runtime":90}"#
        let movie = try JSONDecoder().decode(Movie.self, from: Data(json.utf8))
        #expect(movie.creditScenes == nil)
    }
}
