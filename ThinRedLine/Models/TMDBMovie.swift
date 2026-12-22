//
//  TMDBMovie.swift
//  ThinRedLine
//
//  Codable DTOs mirroring the TMDB REST API responses. These map snake_case
//  JSON to Swift via an explicit decoding strategy (set on the decoder in
//  TMDBService). Kept separate from the app's `Movie` model so the wire format
//  and the UI model can evolve independently.
//

import Foundation

/// A single movie as returned by TMDB search, now-playing, and details endpoints.
/// `runtime` is only present on the details endpoint (`GET /movie/{id}`).
struct TMDBMovie: Codable, Identifiable, PosterURLProvider {
    let id: Int
    let title: String
    let posterPath: String?
    let overview: String?
    /// ISO date string, e.g. "2024-03-01". May be empty for unreleased titles.
    let releaseDate: String?
    let runtime: Int?
    /// Only present on details requests made with `append_to_response=keywords`.
    let keywords: TMDBKeywordList?

    init(id: Int,
         title: String,
         posterPath: String?,
         overview: String?,
         releaseDate: String? = nil,
         runtime: Int?,
         keywords: TMDBKeywordList? = nil) {
        self.id = id
        self.title = title
        self.posterPath = posterPath
        self.overview = overview
        self.releaseDate = releaseDate
        self.runtime = runtime
        self.keywords = keywords
    }
}

/// `keywords` block of a movie details response (`{"keywords": [{id, name}]}`).
struct TMDBKeywordList: Codable {
    let keywords: [TMDBKeyword]
}

struct TMDBKeyword: Codable {
    let id: Int
    let name: String
}

/// Wrapper for the paginated list endpoints (`/search/movie`, `/movie/now_playing`).
struct TMDBMovieList: Codable {
    let page: Int
    let results: [TMDBMovie]
    let totalPages: Int
    let totalResults: Int
}
