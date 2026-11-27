import AIDeskCore
import Darwin
import Foundation
import GRDB

/// `SessionStore` on SQLite through GRDB (phase 05, ADR-004).
///
/// One `DatabasePool` per database: WAL, one serialized writer and readers
/// that never wait for it. Every call is one short transaction. The database
/// and its WAL are created for the user only (0600, the directory 0700): the
/// metadata names projects and sessions. It never holds the environment,
/// input or the terminal output; the recordings live in files
/// (`TranscriptRecorder`) and only their index is here.
///
/// The database is opened only if this version knows every migration it
/// has: a newer AIDesk's database is reported and never written
/// (`Problem.newerDatabase`).
public final class SQLiteSessionStore: SessionStore {
    public let url: URL
    let pool: DatabasePool

    public enum Problem: Error, Hashable, Sendable, CustomStringConvertible {
        /// Written by a newer AIDesk: not opened, not changed.
        case newerDatabase(unknownMigrations: [String])
        case cannotOpen(String)
        case migrationFailed(String)

        public var description: String {
            switch self {
            case .newerDatabase(let names):
                "The saved data was written by a newer AIDesk (\(names.joined(separator: ", "))); nothing is saved in this launch."
            case .cannotOpen(let reason): "The saved data cannot be opened: \(reason)."
            case .migrationFailed(let reason): "The saved data could not be upgraded: \(reason). It was left as it was."
            }
        }
    }

    /// Opens or creates the database and applies the migrations it lacks.
    /// - Parameter lastMigration: stop after this migration (tests of an
    ///   upgrade from an older schema).
    public convenience init(url: URL) throws(Problem) {
        try self.init(url: url, migrator: StoreMigrations.migrator())
    }

    init(url: URL, migrator: DatabaseMigrator) throws(Problem) {
        self.url = url
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            // SQLite gives the WAL and the shared-memory file the mode of the
            // database file, so creating it first keeps all three private.
            let descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
            guard descriptor >= 0 else { throw Problem.cannotOpen(String(cString: strerror(errno))) }
            close(descriptor)
            var configuration = Configuration()
            configuration.foreignKeysEnabled = true
            configuration.label = "AIDesk metadata"
            // The text search of titles and notes (phase 08) runs inside
            // SQLite with the app's own matching, so it ignores case and
            // diacritics in every script, as the popup does.
            configuration.prepareDatabase { db in db.add(function: Self.matchesFunction) }
            pool = try DatabasePool(path: url.path, configuration: configuration)
        } catch let problem as Problem {
            throw problem
        } catch {
            throw .cannotOpen(String(describing: error))
        }
        do {
            let applied = try pool.read { db in try migrator.appliedIdentifiers(db) }
            let unknown = applied.subtracting(StoreMigrations.names)
            guard unknown.isEmpty else { throw Problem.newerDatabase(unknownMigrations: unknown.sorted()) }
            try migrator.migrate(pool)
        } catch let problem as Problem {
            throw problem
        } catch {
            throw .migrationFailed(String(describing: error))
        }
    }

    /// The migrations applied to the database, in order.
    public func appliedMigrations() throws -> [String] {
        try pool.read { db in try StoreMigrations.migrator().appliedIdentifiers(db) }
            .sorted { StoreMigrations.names.firstIndex(of: $0) ?? 0 < StoreMigrations.names.firstIndex(of: $1) ?? 0 }
    }

    /// A consistent copy of the database, its WAL included (the SQLite
    /// online backup), never a file copy during a write.
    public func backup(to destination: URL) throws {
        let copy = try DatabaseQueue(path: destination.path)
        try pool.backup(to: copy)
    }

    /// Moves the WAL into the database and empties it (at Quit). SQLite also
    /// checkpoints by itself every 1000 pages.
    public func checkpoint() throws {
        try pool.writeWithoutTransaction { db in _ = try db.checkpoint(.truncate) }
    }

    // MARK: ProjectStore

    public func projects() async throws -> [Project] {
        try await pool.read { db in
            try ProjectRow.order(Column("sortOrder"), Column("createdAt"), Column("id")).fetchAll(db).map {
                try $0.project()
            }
        }
    }

    public func save(_ project: Project) async throws {
        try await pool.write { db in try ProjectRow(project).save(db) }
    }

    /// Removes the project with its workspaces, sessions, runs and events;
    /// the project's directory is never touched.
    public func deleteProject(_ id: ProjectID) async throws {
        _ = try await pool.write { db in try ProjectRow.deleteOne(db, key: id.description) }
    }

    // MARK: SessionStore

    public func savedState() async throws -> SavedState {
        try await pool.read { db in
            let projects = try ProjectRow.order(Column("sortOrder"), Column("createdAt"), Column("id")).fetchAll(db)
                .map { try $0.project() }
            let workspaces = try WorkspaceRow.fetchAll(db).map { try $0.workspace() }
            let sessions = try SessionRow.order(Column("createdAt"), Column("rowid")).fetchAll(db).map {
                try $0.session()
            }
            let latest = try RunRow.fetchAll(
                db,
                sql: """
                    SELECT * FROM (SELECT *, ROW_NUMBER() OVER (
                        PARTITION BY sessionId ORDER BY startedAt DESC, rowid DESC) AS position FROM run)
                    WHERE position = 1
                    """
            ).map { try $0.run() }
            var sequences: [SessionID: Int64] = [:]
            let rows = try Row.fetchAll(
                db, sql: "SELECT sessionId, MAX(sequence) AS last FROM sessionEvent GROUP BY sessionId")
            for row in rows {
                if let id = SessionID(row["sessionId"] as String) { sequences[id] = row["last"] }
            }
            let layout = try SettingRow.fetchOne(db, key: Self.layoutKey).flatMap { row in
                try? JSONDecoder().decode(WindowLayout.self, from: Data(row.value.utf8))
            }
            // A setting, not a table: an earlier AIDesk reads the same
            // database and ignores it. A deleted session's item is left out.
            let known = Set(sessions.map(\.id))
            let attention = try SettingRow.fetchOne(db, key: Self.attentionKey).flatMap { row in
                try? JSONDecoder().decode([SavedAttention].self, from: Data(row.value.utf8))
            }?.filter { known.contains($0.session) }
            // The same, for the tabs' order (phase 16, F17).
            let tabOrder = try SettingRow.fetchOne(db, key: Self.tabOrderKey).flatMap { row in
                try? JSONDecoder().decode([SavedTabOrder].self, from: Data(row.value.utf8))
            }?.map { order in
                SavedTabOrder(project: order.project, sessions: order.sessions.filter(known.contains))
            }.filter { !$0.sessions.isEmpty }
            // And the Hide Until… moments (phase 16, F10).
            let knownProjects = Set(projects.map(\.id))
            let hiddenUntil = try SettingRow.fetchOne(db, key: Self.hiddenUntilKey).flatMap { row in
                try? JSONDecoder().decode([SavedHiddenUntil].self, from: Data(row.value.utf8))
            }?.filter { knownProjects.contains($0.project) }
            // And the folded trees of the projects island (phase 20, F25).
            let foldedTrees = try SettingRow.fetchOne(db, key: Self.foldedTreesKey).flatMap { row in
                try? JSONDecoder().decode([SavedFoldedTree].self, from: Data(row.value.utf8))
            }?.filter { knownProjects.contains($0.project) }
            // Phase 21: the tab groups (F29), the notification history (F28)
            // and the Markdown view modes (F32), settings like the above.
            let tabGroups = try SettingRow.fetchOne(db, key: Self.tabGroupsKey).flatMap { row in
                try? JSONDecoder().decode([SavedTabGroup].self, from: Data(row.value.utf8))
            }?.filter { knownProjects.contains($0.project) }.map { entry in
                SavedTabGroup(
                    project: entry.project, group: entry.group, sessions: entry.sessions.filter(known.contains))
            }.filter { !$0.sessions.isEmpty }
            let notices = try SettingRow.fetchOne(db, key: Self.noticesKey).flatMap { row in
                try? JSONDecoder().decode([SavedNotice].self, from: Data(row.value.utf8))
            }
            let markdownModes = try SettingRow.fetchOne(db, key: Self.markdownModesKey).flatMap { row in
                try? JSONDecoder().decode([SavedMarkdownMode].self, from: Data(row.value.utf8))
            }
            let fullAccess = try SettingRow.fetchOne(db, key: Self.fullAccessKey).flatMap { row in
                try? JSONDecoder().decode([SavedFullAccess].self, from: Data(row.value.utf8))
            }?.filter { known.contains($0.session) }
            let projectGroups = try SettingRow.fetchOne(db, key: Self.projectGroupsKey).flatMap { row in
                try? JSONDecoder().decode([String].self, from: Data(row.value.utf8))
            }
            let projectIDs = Set(projects.map(\.id))
            let inWork = try SettingRow.fetchOne(db, key: Self.inWorkKey).flatMap { row in
                try? JSONDecoder().decode(SavedInWork.self, from: Data(row.value.utf8))
            }.map { SavedInWork(projects: $0.projects.filter(projectIDs.contains), isShown: $0.isShown) }
            return SavedState(
                projects: projects, workspaces: workspaces, sessions: sessions,
                latestRuns: Dictionary(latest.map { ($0.sessionID, $0) }, uniquingKeysWith: { first, _ in first }),
                lastEventSequences: sequences, layout: layout,
                projectViews: try ProjectViewRow.fetchAll(db).map { try $0.view() }, attention: attention ?? [],
                tabOrder: tabOrder ?? [], hiddenUntil: hiddenUntil ?? [], foldedTrees: foldedTrees ?? [],
                tabGroups: tabGroups ?? [], notices: Array((notices ?? []).prefix(NotificationHistory.limit)),
                markdownModes: MarkdownModes(markdownModes ?? []).saved, fullAccess: fullAccess ?? [],
                projectGroups: projectGroups ?? [], inWork: inWork ?? SavedInWork())
        }
    }

    public func workspaces(of project: ProjectID) async throws -> [Workspace] {
        try await pool.read { db in
            try WorkspaceRow.filter(Column("projectId") == project.description).fetchAll(db).map { try $0.workspace() }
        }
    }

    public func sessions(of project: ProjectID) async throws -> [Session] {
        try await pool.read { db in
            try SessionRow.filter(Column("projectId") == project.description).order(
                Column("createdAt"), Column("rowid")
            )
            .fetchAll(db).map { try $0.session() }
        }
    }

    public func runs(of session: SessionID) async throws -> [Run] {
        try await pool.read { db in
            try RunRow.filter(Column("sessionId") == session.description).order(Column("startedAt"), Column("rowid"))
                .fetchAll(db).map { try $0.run() }
        }
    }

    public func save(_ workspace: Workspace) async throws {
        try await pool.write { db in try WorkspaceRow(workspace).save(db) }
    }

    public func save(_ session: Session) async throws {
        try await save([session])
    }

    public func save(_ sessions: [Session]) async throws {
        guard !sessions.isEmpty else { return }
        try await pool.write { db in
            for session in sessions {
                // The newest event of the session counts as activity too.
                let lastEvent = try Date.fetchOne(
                    db, sql: "SELECT MAX(occurredAt) FROM sessionEvent WHERE sessionId = ?",
                    arguments: [session.id.description])
                try SessionRow(session, lastActivityAt: lastEvent).save(db)
            }
        }
    }

    public func save(_ run: Run) async throws {
        try await pool.write { db in try RunRow(run).save(db) }
    }

    public func deleteSession(_ id: SessionID) async throws {
        _ = try await pool.write { db in try SessionRow.deleteOne(db, key: id.description) }
    }

    public func append(_ events: [SessionEvent]) async throws {
        guard !events.isEmpty else { return }
        try await pool.write { db in
            // One transaction: a duplicate sequence rolls back the whole batch.
            for event in events { try EventRow(event).insert(db) }
        }
    }

    public func events(of session: SessionID, after sequence: Int64?, limit: Int) async throws -> [SessionEvent] {
        try await pool.read { db in
            try EventRow.filter(Column("sessionId") == session.description && Column("sequence") > (sequence ?? -1))
                .order(Column("sequence")).limit(limit).fetchAll(db).map { try $0.event() }
        }
    }

    public func save(_ layout: WindowLayout) async throws {
        let data = try JSONEncoder().encode(layout)
        try await pool.write { db in
            try SettingRow(key: Self.layoutKey, value: String(decoding: data, as: UTF8.self)).save(db)
        }
    }

    public func save(_ attention: [SavedAttention]) async throws {
        let data = try JSONEncoder().encode(attention)
        try await pool.write { db in
            try SettingRow(key: Self.attentionKey, value: String(decoding: data, as: UTF8.self)).save(db)
        }
    }

    public func save(_ tabOrder: [SavedTabOrder]) async throws {
        let data = try JSONEncoder().encode(tabOrder)
        try await pool.write { db in
            try SettingRow(key: Self.tabOrderKey, value: String(decoding: data, as: UTF8.self)).save(db)
        }
    }

    public func save(_ hiddenUntil: [SavedHiddenUntil]) async throws {
        let data = try JSONEncoder().encode(hiddenUntil)
        try await pool.write { db in
            try SettingRow(key: Self.hiddenUntilKey, value: String(decoding: data, as: UTF8.self)).save(db)
        }
    }

    public func save(_ foldedTrees: [SavedFoldedTree]) async throws {
        let data = try JSONEncoder().encode(foldedTrees)
        try await pool.write { db in
            try SettingRow(key: Self.foldedTreesKey, value: String(decoding: data, as: UTF8.self)).save(db)
        }
    }

    public func save(_ tabGroups: [SavedTabGroup]) async throws {
        try await saveSetting(tabGroups, key: Self.tabGroupsKey)
    }

    public func save(_ notices: [SavedNotice]) async throws {
        try await saveSetting(notices, key: Self.noticesKey)
    }

    public func save(_ markdownModes: [SavedMarkdownMode]) async throws {
        try await saveSetting(markdownModes, key: Self.markdownModesKey)
    }

    public func save(_ fullAccess: [SavedFullAccess]) async throws {
        try await saveSetting(fullAccess, key: Self.fullAccessKey)
    }

    public func save(projectGroups: [String]) async throws {
        try await saveSetting(projectGroups, key: Self.projectGroupsKey)
    }

    public func save(_ inWork: SavedInWork) async throws {
        try await saveSetting(inWork, key: Self.inWorkKey)
    }

    private func saveSetting(_ value: some Encodable, key: String) async throws {
        let data = try JSONEncoder().encode(value)
        try await pool.write { db in
            try SettingRow(key: key, value: String(decoding: data, as: UTF8.self)).save(db)
        }
    }

    public func save(_ view: ProjectView) async throws {
        try await pool.write { db in try ProjectViewRow(view).save(db) }
    }

    public func save(_ segment: TranscriptSegment) async throws {
        try await pool.write { db in try SegmentRow(segment).save(db) }
    }

    public func segments(of run: RunIdentity) async throws -> [TranscriptSegment] {
        try await pool.read { db in
            try SegmentRow.filter(Column("runId") == run.run.description).order(Column("segmentIndex")).fetchAll(db)
                .map { try $0.segment() }
        }
    }

    public func removableRecordings() async throws -> [RemovableRecording] {
        try await pool.read { db in
            // A run lost when the app ended has no end: the next launch's
            // reconciliation changed its recording, which is when it was found.
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT run.id AS runId, run.sessionId AS sessionId, SUM(segment.storedBytes) AS stored,
                        COALESCE(run.endedAt, run.recordingChangedAt, run.startedAt) AS finishedAt
                    FROM run JOIN transcriptSegment AS segment ON segment.runId = run.id
                    WHERE run.recordingState NOT IN ('recording', 'removedByLimit')
                    GROUP BY run.id ORDER BY finishedAt, run.rowid
                    """)
            return rows.compactMap { row in
                guard let session = SessionID(row["sessionId"] as String), let run = RunID(row["runId"] as String),
                    let finishedAt = row["finishedAt"] as Date?
                else { return nil }
                return RemovableRecording(
                    run: RunIdentity(session: session, run: run), storedBytes: row["stored"] as Int64,
                    finishedAt: finishedAt)
            }
        }
    }

    public func recordingsStoredBytes() async throws -> Int64 {
        try await pool.read { db in
            try Int64.fetchOne(db, sql: "SELECT COALESCE(SUM(storedBytes), 0) FROM transcriptSegment") ?? 0
        }
    }

    public func markRecordingRemoved(_ run: RunIdentity, at date: Date, problem: String) async throws {
        try await pool.write { db in
            try db.execute(
                sql: "DELETE FROM transcriptSegment WHERE runId = ?", arguments: [run.run.description])
            try db.execute(
                sql: """
                    UPDATE run SET recordingState = 'removedByLimit', recordingProblem = ?, recordingChangedAt = ?
                    WHERE id = ?
                    """,
                arguments: [problem, date, run.run.description])
        }
    }

    // MARK: Notes and search

    public func notes(of session: SessionID) async throws -> [SessionNote] {
        try await pool.read { db in
            try NoteRow.filter(Column("sessionId") == session.description).order(Column("createdAt"), Column("id"))
                .fetchAll(db).map { try $0.note() }
        }
    }

    public func save(_ note: SessionNote) async throws {
        try await pool.write { db in try NoteRow(note).save(db) }
    }

    public func deleteNote(_ id: NoteID) async throws {
        _ = try await pool.write { db in try NoteRow.deleteOne(db, key: id.description) }
    }

    public func searchSessions(matching query: String, limit: Int) async throws -> [SessionTextMatch] {
        guard query.contains(where: { !$0.isWhitespace }) else { return [] }
        return try await pool.read { db in
            let rows = try Row.fetchAll(
                db,
                // Each field has its own limit, and a session's first matching
                // note stands for its others: the titles never crowd the notes
                // out, nor the notes of one session those of another.
                sql: """
                    WITH titles AS (
                        SELECT id AS sessionId, 'title' AS field, title AS text, 0 AS rank, createdAt
                        FROM session WHERE aidesk_matches(title, :query)
                        ORDER BY createdAt LIMIT :limit),
                    notes AS (
                        SELECT sessionId, 'note' AS field, text, 1 AS rank, createdAt FROM (
                            SELECT sessionId, text, createdAt,
                                ROW_NUMBER() OVER (PARTITION BY sessionId ORDER BY createdAt, id) AS position
                            FROM sessionNote WHERE aidesk_matches(text, :query))
                        WHERE position = 1 ORDER BY createdAt LIMIT :limit)
                    SELECT * FROM titles UNION ALL SELECT * FROM notes
                    ORDER BY rank, createdAt
                    """, arguments: ["query": query, "limit": limit])
            return rows.compactMap { row in
                guard let session = SessionID(row["sessionId"] as String),
                    let field = SessionTextMatch.Field(rawValue: row["field"])
                else { return nil }
                return SessionTextMatch(session: session, field: field, text: TextSearch.snippet(row["text"]))
            }
        }
    }

    /// `aidesk_matches(text, query)`: every word of the query in the text
    /// (`TextSearch`).
    static let matchesFunction = DatabaseFunction("aidesk_matches", argumentCount: 2, pure: true) { values in
        guard let text = String.fromDatabaseValue(values[0]), let query = String.fromDatabaseValue(values[1]) else {
            return false
        }
        return TextSearch.matches(text, query: query)
    }

    // MARK: Settings

    static let layoutKey = "windowLayout"
    static let attentionKey = "attentionQueue"
    static let tabOrderKey = "tabOrder"
    static let hiddenUntilKey = "hiddenUntil"
    static let foldedTreesKey = "foldedTrees"
    static let tabGroupsKey = "tabGroups"
    static let noticesKey = "notificationHistory"
    static let markdownModesKey = "markdownModes"
    static let fullAccessKey = "fullAccessSessions"
    static let projectGroupsKey = "projectGroups"
    static let inWorkKey = "inWork"
    static let importKey = "projectListImport"

    func setting(_ key: String) async throws -> String? {
        try await pool.read { db in try SettingRow.fetchOne(db, key: key)?.value }
    }
}
