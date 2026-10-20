import GRDB

/// The schema of `metadata.sqlite`, as named migrations (ADR-004).
///
/// Each migration runs in its own transaction and is recorded in the
/// database, so a failed one leaves nothing behind and an upgrade applies
/// only the new ones. A migration is never edited once released: a change is
/// a new migration at the end.
///
/// Dates are stored as GRDB stores `Date`: UTC text with milliseconds
/// (`2026-10-15 08:30:00.250`), which sorts in time order. IDs are the UUID
/// text of `EntityID`. A provider session reference is `<provider>:<value>`.
enum StoreMigrations {
    /// The names in order; a database with a name not in this list was
    /// written by a newer AIDesk.
    static let names = ["v1-projects", "v2-sessions-runs-events", "v3-recordings-view", "v4-notes"]

    static func migrator(upTo last: String? = nil) -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        let all: [(String, @Sendable (Database) throws -> Void)] = [
            (names[0], v1Projects), (names[1], v2SessionsRunsEvents), (names[2], v3RecordingsView),
            (names[3], v4Notes),
        ]
        for (name, migrate) in all {
            migrator.registerMigration(name, migrate: migrate)
            if name == last { break }
        }
        return migrator
    }

    /// The project list of phase 03 (`projects.json` has the same fields).
    private static func v1Projects(_ db: Database) throws {
        try db.create(table: "project") { table in
            table.primaryKey("id", .text)
            table.column("name", .text).notNull()
            table.column("rootPath", .text).notNull()
            table.column("groupName", .text)
            table.column("isFavorite", .boolean).notNull().defaults(to: false)
            table.column("sortOrder", .integer).notNull().defaults(to: 0)
            table.column("createdAt", .datetime).notNull()
            table.column("lastOpenedAt", .datetime)
        }
        try db.create(index: "project_order", on: "project", columns: ["sortOrder", "createdAt"])
    }

    /// Workspaces, sessions, runs and the event log.
    private static func v2SessionsRunsEvents(_ db: Database) throws {
        try db.create(table: "workspace") { table in
            table.primaryKey("id", .text)
            table.column("projectId", .text).notNull().indexed().references("project", onDelete: .cascade)
            table.column("kind", .text).notNull()
            table.column("workingDirectory", .text).notNull()
            table.column("gitCommonDirectory", .text)
            table.column("worktreeBranch", .text)
            table.column("availability", .text).notNull()
        }
        try db.create(table: "session") { table in
            table.primaryKey("id", .text)
            table.column("projectId", .text).notNull().references("project", onDelete: .cascade)
            table.column("workspaceId", .text).notNull().references("workspace", onDelete: .cascade)
            table.column("provider", .text).notNull()
            table.column("title", .text).notNull()
            table.column("titleSource", .text).notNull()
            table.column("terminalTitle", .text)
            table.column("visibility", .text).notNull()
            table.column("isUnread", .boolean).notNull().defaults(to: false)
            table.column("createdAt", .datetime).notNull()
            table.column("archivedAt", .datetime)
            table.column("providerSessionRef", .text)
            table.column("lastOutputAt", .datetime)
            table.column("lastInteractionAt", .datetime)
            // The newest of creation, runs and events: the popup's order.
            table.column("lastActivityAt", .datetime).notNull()
        }
        try db.create(index: "session_project", on: "session", columns: ["projectId", "createdAt"])
        try db.create(index: "session_activity", on: "session", columns: ["lastActivityAt"])
        try db.create(index: "session_workspace", on: "session", columns: ["workspaceId"])
        try db.create(table: "run") { table in
            table.primaryKey("id", .text)
            table.column("sessionId", .text).notNull().references("session", onDelete: .cascade)
            table.column("startedAt", .datetime).notNull()
            table.column("endedAt", .datetime)
            table.column("state", .text).notNull()
            table.column("leaderPid", .integer)
            table.column("leaderStartTime", .integer)
            table.column("exitCode", .integer)
            table.column("terminationSignal", .integer)
            table.column("stopRequested", .boolean).notNull().defaults(to: false)
            table.column("failureReason", .text)
            table.column("workingDirectory", .text).notNull()
            table.column("columns", .integer).notNull()
            table.column("rows", .integer).notNull()
            table.column("cliVersion", .text)
            table.column("providerSessionRef", .text)
            table.column("resumedRef", .text)
        }
        try db.create(index: "run_session", on: "run", columns: ["sessionId", "startedAt"])
        try db.create(table: "sessionEvent") { table in
            table.primaryKey("id", .text)
            table.column("sessionId", .text).notNull().references("session", onDelete: .cascade)
            // No foreign key: an event may name a run of an older launch
            // whose row a later version prunes; the session owns the event.
            table.column("runId", .text)
            table.column("sequence", .integer).notNull()
            table.column("kind", .text).notNull()
            table.column("occurredAt", .datetime).notNull()
            table.column("receivedAt", .datetime).notNull()
            table.column("source", .text).notNull()
            table.column("confidence", .text).notNull()
            // JSON object of short strings; never prompt, reply or environment.
            table.column("metadata", .text).notNull().defaults(to: "{}")
            table.uniqueKey(["sessionId", "sequence"])
        }
    }

    /// The index of the terminal recordings, each run's recording state, and
    /// what the window shows.
    private static func v3RecordingsView(_ db: Database) throws {
        try db.alter(table: "run") { table in
            table.add(column: "recordingState", .text).notNull().defaults(to: "none")
            table.add(column: "recordedBytes", .integer).notNull().defaults(to: 0)
            table.add(column: "lostBytes", .integer).notNull().defaults(to: 0)
            table.add(column: "recordingProblem", .text)
            table.add(column: "recordingChangedAt", .datetime)
        }
        try db.create(table: "transcriptSegment") { table in
            table.column("runId", .text).notNull().references("run", onDelete: .cascade)
            table.column("sessionId", .text).notNull()
            table.column("segmentIndex", .integer).notNull()
            table.column("formatVersion", .integer).notNull()
            table.column("firstOffset", .integer).notNull()
            table.column("outputBytes", .integer).notNull()
            table.column("storedBytes", .integer).notNull()
            table.column("isClosed", .boolean).notNull()
            table.column("isCompressed", .boolean).notNull()
            table.column("startedAt", .datetime).notNull()
            table.primaryKey(["runId", "segmentIndex"])
        }
        try db.create(table: "projectView") { table in
            table.primaryKey("projectId", .text).references("project", onDelete: .cascade)
            table.column("activeSessionId", .text)
            table.column("secondarySessionId", .text)
            table.column("isSplitOpen", .boolean).notNull().defaults(to: false)
        }
        // Small values of the app itself: the window layout, the import marker.
        try db.create(table: "setting") { table in
            table.primaryKey("key", .text)
            table.column("value", .text).notNull()
        }
    }

    /// The user's notes on a session's tasks (phase 08). Only a new table:
    /// the rows of phases 05–07 stay as they are.
    private static func v4Notes(_ db: Database) throws {
        try db.create(table: "sessionNote") { table in
            table.primaryKey("id", .text)
            table.column("sessionId", .text).notNull().references("session", onDelete: .cascade)
            // No foreign key, as for events: the session owns the note.
            table.column("runId", .text)
            // The start event of the task the note is about, and the event it
            // was written at (sequences of the session's log).
            table.column("taskSequence", .integer)
            table.column("eventSequence", .integer)
            table.column("text", .text).notNull()
            table.column("createdAt", .datetime).notNull()
            table.column("updatedAt", .datetime).notNull()
        }
        try db.create(index: "sessionNote_session", on: "sessionNote", columns: ["sessionId", "createdAt"])
    }
}
