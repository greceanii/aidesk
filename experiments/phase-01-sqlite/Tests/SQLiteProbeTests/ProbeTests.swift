import Foundation
import GRDB
import SQLiteProbe
import Testing

struct ProbeTests {
    private func temporaryPath() throws -> String {
        let directory = FileManager.default.temporaryDirectory.appending(path: "aidesk-sqlite-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "metadata.sqlite").path
    }

    @Test func newDatabaseUsesWALAndAllMigrations() throws {
        let store = try ProbeStore(path: try temporaryPath())
        let mode = try store.pool.read { db in try String.fetchOne(db, sql: "PRAGMA journal_mode") }
        #expect(mode == "wal")
        let applied = try store.pool.read { db in try ProbeMigrations.migrator(upTo: 2).appliedIdentifiers(db) }
        #expect(applied == ["v1-sessions", "v2-archived"])
    }

    @Test func previousVersionIsUpgradedInPlace() async throws {
        let path = try temporaryPath()
        do {
            let old = try ProbeStore(path: path, version: 1)
            try await old.save(SessionRow(id: "s1", title: "Before upgrade", createdAt: Date()))
        }
        let upgraded = try ProbeStore(path: path, version: 2)
        let columns = try await upgraded.pool.read { db in try db.columns(in: "session").map(\.name) }
        #expect(columns.contains("archivedAt"))
        #expect(try await upgraded.sessions().map(\.title) == ["Before upgrade"])
    }

    @Test func failedMigrationRollsBack() throws {
        let path = try temporaryPath()
        _ = try ProbeStore(path: path, version: 1)
        var broken = ProbeMigrations.migrator(upTo: 1)
        broken.registerMigration("v2-broken") { db in
            try db.execute(sql: "ALTER TABLE session ADD COLUMN half TEXT")
            try db.execute(sql: "THIS IS NOT SQL")
        }
        let pool = try DatabasePool(path: path)
        #expect(throws: (any Error).self) { try broken.migrate(pool) }
        let columns = try pool.read { db in try db.columns(in: "session").map(\.name) }
        #expect(!columns.contains("half"))
        let applied = try pool.read { db in try broken.appliedIdentifiers(db) }
        #expect(applied == ["v1-sessions"])
    }

    @Test func concurrentWritersAreSerialized() async throws {
        let store = try ProbeStore(path: try temporaryPath())
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<100 {
                group.addTask {
                    try await store.save(SessionRow(id: "s\(index)", title: "Session \(index)", createdAt: Date()))
                }
            }
            try await group.waitForAll()
        }
        #expect(try await store.sessions().count == 100)
    }

    @Test func backupIsAConsistentSnapshot() async throws {
        let store = try ProbeStore(path: try temporaryPath())
        try await store.save(SessionRow(id: "s1", title: "Kept", createdAt: Date()))
        let copy = try DatabaseQueue(path: try temporaryPath())
        try store.pool.backup(to: copy)
        let titles = try await copy.read { db in try String.fetchAll(db, sql: "SELECT title FROM session") }
        #expect(titles == ["Kept"])
    }

    @Test func systemSQLiteHasFTS5() throws {
        let store = try ProbeStore(path: try temporaryPath())
        let version = try store.pool.read { db in try String.fetchOne(db, sql: "SELECT sqlite_version()") }
        print("system SQLite \(version ?? "?")")
        try store.pool.write { db in
            try db.execute(sql: "CREATE VIRTUAL TABLE titleSearch USING fts5(title)")
            try db.execute(sql: "INSERT INTO titleSearch(title) VALUES ('MR 2370 code review')")
        }
        let hits = try store.pool.read { db in
            try Int.fetchOne(db, sql: "SELECT count(*) FROM titleSearch WHERE titleSearch MATCH 'review'")
        }
        #expect(hits == 1)
    }

    @Test func unicodeTextAndLongPathsRoundTrip() async throws {
        // A space, Cyrillic letters (escaped) and a 150-character name.
        let cyrillic = "\u{043F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}"
        let name = "aidesk sqlite \(cyrillic) \(String(repeating: "x", count: 150))"
        let directory = FileManager.default.temporaryDirectory.appending(path: name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = try ProbeStore(path: directory.appending(path: "metadata.sqlite").path)
        let title = "\u{2733} \u{041E}\u{0431}\u{0437}\u{043E}\u{0440} MR \u{1F680}"
        try await store.save(SessionRow(id: "s1", title: title, createdAt: Date()))
        #expect(try await store.sessions().first?.title == title)
    }
}
