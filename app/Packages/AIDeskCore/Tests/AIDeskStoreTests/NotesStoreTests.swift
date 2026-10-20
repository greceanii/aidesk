import AIDeskCore
import AIDeskTestSupport
import Foundation
import GRDB
import Testing

@testable import AIDeskStore

/// Notes on a session's tasks and the search of titles and notes (phase 08,
/// 08.5): migration `v4-notes` on a database of phase 05, every field round
/// trips, a deleted session takes its notes, and the search ignores case and
/// diacritics in SQLite as the popup does. Temporary databases only.
@Suite final class NotesStoreTests {
    private let base: URL
    private let url: URL
    private let ids = SequentialIDSource()
    private let created = Date(timeIntervalSince1970: 1_792_494_192.125)

    init() throws {
        base = try FixturePaths.makeTemporaryDirectory(named: "notes store ✳")
        url = base.appending(path: "metadata.sqlite")
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    private func session(_ title: String, in store: any SessionStore) async throws -> Session {
        let project = Project(id: ids.makeID(), name: "p", rootPath: "/p", createdAt: created)
        let workspace = Workspace(id: ids.makeID(), projectID: project.id, kind: .shared, workingDirectory: "/p")
        var session = Session(
            id: ids.makeID(), projectID: project.id, workspaceID: workspace.id, provider: .claude, title: title,
            createdAt: created)
        session.rename(to: title)
        try await store.save(project)
        try await store.save(workspace)
        try await store.save(session)
        return session
    }

    /// The user's data of phases 05–07 (schema v3) is upgraded in place:
    /// sessions, runs and events stay, notes can be added.
    @Test func aPhase05DatabaseGetsNotesAndKeepsItsData() async throws {
        let session: Session
        let event: SessionEvent
        do {
            let old = try SQLiteSessionStore(url: url, migrator: StoreMigrations.migrator(upTo: "v3-recordings-view"))
            #expect(try old.appliedMigrations() == Array(StoreMigrations.names.prefix(3)))
            session = try await self.session("Review ✳", in: old)
            event = SessionEvent(
                id: ids.makeID(), sessionID: session.id, runID: nil, sequence: 1, kind: .sessionCreated,
                occurredAt: created, receivedAt: created, source: .runtime, confidence: .confirmed)
            try await old.append([event])
            let tables = try await old.pool.read { db in try db.tableExists("sessionNote") }
            #expect(!tables)
        }
        let store = try SQLiteSessionStore(url: url)
        #expect(try store.appliedMigrations() == StoreMigrations.names)
        #expect(try await store.sessions(of: session.projectID) == [session])
        #expect(try await store.events(of: session.id, after: nil, limit: 10) == [event])
        let note = SessionNote(
            id: ids.makeID(), sessionID: session.id, text: "проверить", createdAt: created.addingTimeInterval(1))
        try await store.save(note)
        #expect(try await store.notes(of: session.id) == [note])
    }

    @Test func notesRoundTripEditAndGoWithTheirSession() async throws {
        let store = try SQLiteSessionStore(url: url)
        let session = try await session("Cart", in: store)
        var note = SessionNote(
            id: ids.makeID(), sessionID: session.id, runID: ids.makeID(), taskSequence: 12, eventSequence: 14,
            text: "Проверить кэш ✳ before the release\nsecond line", createdAt: created)
        let other = SessionNote(
            id: ids.makeID(), sessionID: session.id, text: "earlier", createdAt: created.addingTimeInterval(-60))
        try await store.save(note)
        try await store.save(other)
        #expect(try await store.notes(of: session.id) == [other, note])
        note.edit("  changed  ", at: created.addingTimeInterval(30.5))
        try await store.save(note)
        let saved = try await store.notes(of: session.id)
        #expect(saved.last?.text == "changed")
        #expect(saved.last?.createdAt == created)
        #expect(saved.last?.updatedAt == created.addingTimeInterval(30.5))
        try await store.deleteNote(other.id)
        #expect(try await store.notes(of: session.id).map(\.id) == [note.id])
        try await store.deleteSession(session.id)
        let rows = try await store.pool.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM sessionNote") }
        #expect(rows == 0)
        // A note of a session that is not there is refused (foreign key).
        await #expect(throws: (any Error).self) { try await store.save(note) }
    }

    /// Titles and notes, every word in any order, without case or
    /// diacritics, Cyrillic included; titles first.
    @Test func theSearchFindsTitlesAndNotesInSQLite() async throws {
        let sqlite = try SQLiteSessionStore(url: url)
        for store in [sqlite as any SessionStore, InMemorySessionStore()] {
            let review = try await session("Ревью корзины", in: store)
            let cache = try await session("Cache warmup", in: store)
            try await store.save(
                SessionNote(
                    id: ids.makeID(), sessionID: cache.id, text: "Спросить про КОРЗИНУ и café\nдетали",
                    createdAt: created))
            let matches = try await store.searchSessions(matching: "корзин", limit: 10)
            #expect(matches.map(\.session) == [review.id, cache.id])
            #expect(matches.map(\.field) == [.title, .note])
            #expect(matches.last?.text == "Спросить про КОРЗИНУ и café")
            #expect(try await store.searchSessions(matching: "cafe корзину", limit: 10).map(\.session) == [cache.id])
            #expect(try await store.searchSessions(matching: "WARMUP", limit: 10).map(\.field) == [.title])
            #expect(try await store.searchSessions(matching: "nothing here", limit: 10).isEmpty)
            #expect(try await store.searchSessions(matching: "  ", limit: 10).isEmpty)
            // The limit is per field: a title never crowds a note out.
            #expect(try await store.searchSessions(matching: "корзин", limit: 1).map(\.field) == [.title, .note])
        }
    }

    /// The popup keeps only the note matches: as many titles as the limit
    /// do not crowd them out, and the notes of one session count once.
    @Test func theTitlesAndOneSessionsNotesDoNotCrowdOtherNotesOut() async throws {
        let sqlite = try SQLiteSessionStore(url: url)
        for store in [sqlite as any SessionStore, InMemorySessionStore()] {
            for index in 0..<3 { _ = try await session("claude \(index)", in: store) }
            let chatty = try await session("Chatty", in: store)
            let quiet = try await session("Quiet", in: store)
            for (index, owner) in [chatty, chatty, chatty, quiet].enumerated() {
                try await store.save(
                    SessionNote(
                        id: ids.makeID(), sessionID: owner.id, text: "ask claude \(index)",
                        createdAt: created.addingTimeInterval(Double(index))))
            }
            let matches = try await store.searchSessions(matching: "claude", limit: 2)
            #expect(matches.filter { $0.field == .title }.count == 2)
            let notes = matches.filter { $0.field == .note }
            #expect(notes.map(\.session) == [chatty.id, quiet.id])
            #expect(notes.first?.text == "ask claude 0")
        }
    }

    /// The search of 1000 sessions with a note each answers quickly enough
    /// for typing (the popup asks after each pause).
    @Test func aThousandNotesAreSearchedQuickly() async throws {
        let store = try SQLiteSessionStore(url: url)
        let first = try await session("first", in: store)
        try await store.pool.write { [ids, created] db in
            for index in 0..<1000 {
                var session = Session(
                    id: ids.makeID(), projectID: first.projectID, workspaceID: first.workspaceID, provider: .shell,
                    title: "Session \(index)", createdAt: created)
                session.rename(to: "Session \(index)")
                try SessionRow(session, lastActivityAt: nil).insert(db)
                try NoteRow(
                    SessionNote(
                        id: ids.makeID(), sessionID: session.id, text: "note \(index) про задачу", createdAt: created)
                ).insert(db)
            }
        }
        let clock = ContinuousClock()
        let start = clock.now
        let matches = try await store.searchSessions(matching: "задачу 999", limit: 50)
        let elapsed = clock.now - start
        #expect(matches.count == 1)
        #expect(elapsed < .milliseconds(500), "search took \(elapsed)")
    }
}
