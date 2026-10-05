//
//  SessionStore.swift
//  ThinRedLine
//
//  Persists the tracked movie and session across app launches so a background
//  kill mid-film doesn't lose the line. Backed by UserDefaults; the payload is
//  tiny.
//

import Foundation

nonisolated struct SessionRecord: Codable, Equatable {
    var state = SessionState()
    /// The movie the session belongs to, kept for the poster and title.
    var movie: Movie?
}

protocol SessionStoring {
    func load() -> SessionRecord
    func save(_ record: SessionRecord)
}

struct UserDefaultsSessionStore: SessionStoring {
    private let defaults: UserDefaults
    private let key = "sessionRecord"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> SessionRecord {
        guard let data = defaults.data(forKey: key),
              let record = try? JSONDecoder().decode(SessionRecord.self, from: data) else {
            return SessionRecord()
        }
        return record
    }

    func save(_ record: SessionRecord) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: key)
    }
}

/// In-memory store for previews and tests.
final class InMemorySessionStore: SessionStoring {
    var record = SessionRecord()
    func load() -> SessionRecord { record }
    func save(_ record: SessionRecord) { self.record = record }
}
