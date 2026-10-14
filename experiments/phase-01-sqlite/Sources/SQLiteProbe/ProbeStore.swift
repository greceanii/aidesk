import Foundation
import GRDB

/// A store shaped like the one phase 05 needs: one writer, many readers,
/// versioned migrations, Sendable records used from concurrent tasks.
public struct SessionRow: Codable, Sendable, Equatable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "session"
    public var id: String
    public var title: String
    public var createdAt: Date

    public init(id: String, title: String, createdAt: Date) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
    }
}

public enum ProbeMigrations {
    /// Version 1: sessions and their event log.
    public static func version1(_ migrator: inout DatabaseMigrator) {
        migrator.registerMigration("v1-sessions") { db in
            try db.create(table: "session") { table in
                table.primaryKey("id", .text)
                table.column("title", .text).notNull()
                table.column("createdAt", .datetime).notNull()
            }
            try db.create(table: "sessionEvent") { table in
                table.autoIncrementedPrimaryKey("rowid")
                table.column("sessionId", .text).notNull().references("session", onDelete: .cascade)
                table.column("sequence", .integer).notNull()
                table.column("kind", .text).notNull()
                table.uniqueKey(["sessionId", "sequence"])
            }
        }
    }

    /// Version 2: a column added to an existing table, as an upgrade.
    public static func version2(_ migrator: inout DatabaseMigrator) {
        migrator.registerMigration("v2-archived") { db in
            try db.alter(table: "session") { table in
                table.add(column: "archivedAt", .datetime)
            }
        }
    }

    public static func migrator(upTo version: Int) -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        version1(&migrator)
        if version >= 2 { version2(&migrator) }
        return migrator
    }
}

/// Owns the database; Sendable, so tasks and actors can share it.
public final class ProbeStore: Sendable {
    public let pool: DatabasePool

    public init(path: String, version: Int = 2) throws {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        pool = try DatabasePool(path: path, configuration: configuration)
        try ProbeMigrations.migrator(upTo: version).migrate(pool)
    }

    public func save(_ row: SessionRow) async throws {
        try await pool.write { db in try row.save(db) }
    }

    public func sessions() async throws -> [SessionRow] {
        try await pool.read { db in try SessionRow.order(Column("createdAt")).fetchAll(db) }
    }
}
