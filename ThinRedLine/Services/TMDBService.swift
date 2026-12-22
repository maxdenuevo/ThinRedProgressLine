//
//  TMDBService.swift
//  ThinRedLine
//
//  Thin async/await client for the TMDB REST API. Auth uses the v4 Read Access
//  Token (Bearer), read from `Secrets.tmdbBearerToken`.
//

import Foundation
import os

enum TMDBError: LocalizedError {
    case missingToken
    case badResponse(status: Int)
    case invalidURL

    var errorDescription: String? {
        switch self {
        case .missingToken:
            return "No TMDB token configured. Add it to Secrets.swift."
        case .badResponse(let status):
            return "TMDB request failed (HTTP \(status))."
        case .invalidURL:
            return "Could not build the TMDB request URL."
        }
    }
}

protocol MovieProviding {
    func searchMovies(query: String) async throws -> [TMDBMovie]
    func nowPlaying() async throws -> [TMDBMovie]
    func movieDetails(id: Int) async throws -> TMDBMovie
}

struct TMDBService: MovieProviding {
    private let baseURL = URL(string: "https://api.themoviedb.org/3")!
    private let session: URLSession
    private let logger = Logger(subsystem: "com.maxdenuevo.ThinRedLine", category: "TMDBService")

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    init(session: URLSession = .shared) {
        self.session = session
    }

    func searchMovies(query: String) async throws -> [TMDBMovie] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let list: TMDBMovieList = try await get(
            path: "/search/movie",
            queryItems: [URLQueryItem(name: "query", value: trimmed)]
        )
        return list.results
    }

    func nowPlaying() async throws -> [TMDBMovie] {
        let list: TMDBMovieList = try await get(path: "/movie/now_playing")
        return list.results
    }

    func movieDetails(id: Int) async throws -> TMDBMovie {
        // Keywords carry the mid/post-credits scene tags.
        try await get(path: "/movie/\(id)",
                      queryItems: [URLQueryItem(name: "append_to_response", value: "keywords")])
    }

    // MARK: - Request plumbing

    private func get<T: Decodable>(path: String, queryItems: [URLQueryItem] = []) async throws -> T {
        let token = Secrets.tmdbBearerToken
        guard !token.isEmpty, token != "PASTE_YOUR_TMDB_READ_ACCESS_TOKEN" else {
            throw TMDBError.missingToken
        }

        guard var components = URLComponents(
            url: baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        ) else { throw TMDBError.invalidURL }
        if !queryItems.isEmpty { components.queryItems = queryItems }
        guard let url = components.url else { throw TMDBError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TMDBError.badResponse(status: -1)
        }
        guard (200..<300).contains(http.statusCode) else {
            logger.error("TMDB \(path, privacy: .public) -> HTTP \(http.statusCode)")
            throw TMDBError.badResponse(status: http.statusCode)
        }
        return try decoder.decode(T.self, from: data)
    }
}
