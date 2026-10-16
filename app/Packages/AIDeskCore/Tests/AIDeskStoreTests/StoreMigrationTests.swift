import AIDeskCore
import AIDeskTestSupport
import Foundation
import GRDB
import Testing

@testable import AIDeskStore

/// The schema of `metadata.sqlite`: a new database, an upgrade, a failed
/// migration and a database of a newer version (05.1, `DATA-MODEL.md`,
/// "SQLite and migrations").
@Suite final class StoreMigrationTests {
    private let base: URL
    private let url: URL

    init() throws {
        // A space, Cyrillic and a long name, as Application Support paths can be.
        base = try FixturePaths.makeTemporaryDirectory(named: "store migrations")
        url = base.appending(path: "Данные " + String(repeating: "x", count: 120), directoryHint: .isDirectory)
            .appending(path: "metadata.sqlite")
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    @Test func aNewDatabaseHasEveryMigrationWALAndPrivateFiles() async throws {
        let store = try SQLiteSessionStore(url: url)
        #expect(try store.appliedMigrations() == StoreMigrations.names)
        let (journal, foreignKeys) = try await store.pool.read { db in
            (try String.fetchOne(db, sql: "PRAGMA journal_mode"), try Bool.fetchOne(db, sql: "PRAGMA foreign_keys"))
        }
        #expect(journal == "wal")
        #expect(foreignKeys == true)
        try await store.save(Project(id: SequentialIDSource().makeID(), name: "p", rootPath: "/p", createdAt: .now))
        for suffix in ["", "-wal", "-shm"] {
            let path = url.path + suffix
            let mode = try #require(FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int)
            #expect(mode == 0o600, "\(suffix.isEmpty ? "database" : suffix) mode \(String(mode, radix: 8))")
        }
        let directoryMode =
            try FileManager.default.attributesOfItem(atPath: url.deletingLastPathComponent().path)[
                .posixPermissions] as? Int
        #expect(directoryMode == 0o700)
    }

    /// A database of the first schema version (the projects only) with data
    /// is upgraded in place; the data stays.
    @Test func anOlderSchemaIsUpgradedInPlace() async throws {
        let ids = SequentialIDSource()
        let project = Project(
            id: ids.makeID(), name: "Проект ✳", rootPath: "/Users/someone/Sites/проект", group: "Clients",
            isFavorite: true, sortOrder: 3, createdAt: Date(timeIntervalSince1970: 1_800_000_000.25))
        do {
            let old = try SQLiteSessionStore(url: url, migrator: StoreMigrations.migrator(upTo: "v1-projects"))
            #expect(try old.appliedMigrations() == ["v1-projects"])
            try await old.save(project)
        }
        let store = try SQLiteSessionStore(url: url)
        #expect(try store.appliedMigrations() == StoreMigrations.names)
        #expect(try await store.projects() == [project])
        // The tables of the later migrations exist and work.
        let session = Session(
            id: ids.makeID(), projectID: project.id, workspaceID: ids.makeID(), provider: .claude, title: "t",
            createdAt: project.createdAt)
        try await store.save(
            Workspace(id: session.workspaceID, projectID: project.id, kind: .shared, workingDirectory: "/p"))
        try await store.save(session)
        #expect(try await store.sessions(of: project.id).map(\.id) == [session.id])
    }

    /// A migration that fails leaves neither its changes nor its name; the
    /// database stays usable by this version.
    @Test func aFailedMigrationRollsBackAsAWhole() async throws {
        _ = try SQLiteSessionStore(url: url)
        var broken = StoreMigrations.migrator()
        broken.registerMigration("v4-broken") { db in
            try db.create(table: "halfDone") { $0.column("x", .text) }
            try db.alter(table: "session") { $0.add(column: "halfColumn", .text) }
            throw DatabaseError(resultCode: .SQLITE_ERROR, message: "planned failure")
        }
        #expect {
            _ = try SQLiteSessionStore(url: url, migrator: broken)
        } throws: { error in
            guard case SQLiteSessionStore.Problem.migrationFailed(let reason) = error else { return false }
            return reason.contains("planned failure")
        }
        let store = try SQLiteSessionStore(url: url)
        #expect(try store.appliedMigrations() == StoreMigrations.names)
        let (tables, columns) = try await store.pool.read { db in
            (try db.tableExists("halfDone"), try db.columns(in: "session").map(\.name))
        }
        #expect(!tables)
        #expect(!columns.contains("halfColumn"))
    }

    /// A database a newer AIDesk wrote is not opened and not changed.
    @Test func aNewerDatabaseIsNotOpened() async throws {
        do {
            let store = try SQLiteSessionStore(url: url)
            try await store.save(Project(id: SequentialIDSource().makeID(), name: "p", rootPath: "/p", createdAt: .now))
            try await store.pool.write { db in
                try db.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('v9-future')")
            }
            try store.checkpoint()
        }
        #expect(throws: SQLiteSessionStore.Problem.newerDatabase(unknownMigrations: ["v9-future"])) {
            _ = try SQLiteSessionStore(url: url)
        }
        // Nothing was migrated or changed: read it without writing.
        var readOnly = Configuration()
        readOnly.readonly = true
        let (identifiers, projects) = try await DatabaseQueue(path: url.path, configuration: readOnly).read { db in
            (
                try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY identifier"),
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM project")
            )
        }
        #expect(identifiers == StoreMigrations.names + ["v9-future"])
        #expect(projects == 1)
    }

    @Test func aFileThatIsNotADatabaseIsReported() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not a database, just text that is long enough to have a header".utf8).write(to: url)
        #expect(throws: SQLiteSessionStore.Problem.self) { _ = try SQLiteSessionStore(url: url) }
        #expect(try String(contentsOf: url, encoding: .utf8).hasPrefix("not a database"))
    }
}
