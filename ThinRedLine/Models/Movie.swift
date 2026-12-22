//
//  Movie.swift
//  ThinRedLine
//
//  The app-level movie model used by the iPhone UI. Decoded from TMDB via
//  `TMDBMovie`. Codable so the movie being tracked can be persisted across
//  app launches.
//

import Foundation

/// Anything that can produce a TMDB poster URL from a `posterPath`.
protocol PosterURLProvider {
    var posterPath: String? { get }
}

extension PosterURLProvider {
    /// Full poster URL at the given TMDB image size (e.g. "w342", "w500").
    func posterURL(size: String = "w342") -> URL? {
        guard let posterPath, !posterPath.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/\(size)\(posterPath)")
    }
}

nonisolated struct Movie: Identifiable, Hashable, Codable, PosterURLProvider {
    let id: Int
    let title: String
    /// Runtime in minutes. 0 until movie details have been fetched (or the
    /// user has entered one by hand).
    var runtime: Int
    let posterPath: String?
    let overview: String?
    /// ISO release date from TMDB, e.g. "2024-03-01".
    let releaseDate: String?
    /// Mid/post-credits scenes per TMDB keywords. nil until details load (and
    /// for records saved by older builds); empty when TMDB tags none — which
    /// doesn't prove there isn't one.
    var creditScenes: CreditScenes?

    /// Four-digit release year, when known. Disambiguates remakes in lists.
    var year: String? {
        guard let releaseDate, releaseDate.count >= 4 else { return nil }
        return String(releaseDate.prefix(4))
    }

    /// Total runtime expressed in seconds.
    var durationInSeconds: TimeInterval {
        TimeInterval(runtime * 60)
    }

    /// Human-readable runtime, e.g. "2h 16m" or "94m".
    var runtimeText: String {
        guard runtime > 0 else { return "—" }
        let hours = runtime / 60
        let minutes = runtime % 60
        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }

    /// A one-line "2024 · 2h 16m" style subtitle for detail screens.
    var subtitle: String {
        [year, runtime > 0 ? runtimeText : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

extension Movie {
    init(tmdb: TMDBMovie, runtime: Int = 0) {
        self.id = tmdb.id
        self.title = tmdb.title
        self.runtime = tmdb.runtime ?? runtime
        self.posterPath = tmdb.posterPath
        self.overview = tmdb.overview
        self.releaseDate = tmdb.releaseDate
        self.creditScenes = tmdb.keywords.map {
            CreditScenes(keywordNames: $0.keywords.map(\.name))
        }
    }

    /// Rebuilds a bare movie from a session payload, for when the phone has
    /// lost its own record (e.g. the app was reinstalled mid-film).
    init(active: ActiveMovie) {
        self.id = active.id
        self.title = active.title
        self.runtime = Int(active.durationInSeconds / 60)
        self.posterPath = nil
        self.overview = nil
        self.releaseDate = nil
        self.creditScenes = nil
    }

    /// The session payload for this movie, started `startTime`.
    func session(startingAt startTime: Date, now: Date = Date()) -> ActiveMovie {
        ActiveMovie(id: id,
                    title: title,
                    durationInSeconds: durationInSeconds,
                    startTime: startTime,
                    updatedAt: now)
    }
}

/// Which credits scenes a film has, from TMDB's community keywords
/// `duringcreditsstinger` / `aftercreditsstinger` (matched by name, not id).
/// TMDB has no timestamps for them.
nonisolated struct CreditScenes: OptionSet, Codable, Hashable {
    let rawValue: Int
    static let during = CreditScenes(rawValue: 1 << 0)
    static let after = CreditScenes(rawValue: 1 << 1)

    init(rawValue: Int) { self.rawValue = rawValue }

    init(keywordNames: [String]) {
        let names = Set(keywordNames.map { $0.lowercased() })
        var scenes: CreditScenes = []
        if names.contains("duringcreditsstinger") { scenes.insert(.during) }
        if names.contains("aftercreditsstinger") { scenes.insert(.after) }
        self = scenes
    }
}
