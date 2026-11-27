import AIDeskCore
import Foundation

/// A store in memory that counts the project writes and can fail to read
/// (phase 05 tests of the write queue and of a failed restore).
actor CountingStore: SessionStore {
    private let saved = InMemorySessionStore()
    private(set) var projectSaves = 0
    private(set) var batches = 0
    private let failsToRead: Bool

    struct ReadFailure: Error, CustomStringConvertible {
        var description: String { "the disk is gone" }
    }

    init(failsToRead: Bool = false) {
        self.failsToRead = failsToRead
    }

    func projects() async throws -> [Project] {
        if failsToRead { throw ReadFailure() }
        return await saved.projects()
    }

    func save(_ project: Project) async throws {
        projectSaves += 1
        await saved.save(project)
    }

    func deleteProject(_ id: ProjectID) async throws { await saved.deleteProject(id) }

    func savedState() async throws -> SavedState {
        if failsToRead { throw ReadFailure() }
        return await saved.savedState()
    }

    func workspaces(of project: ProjectID) async throws -> [Workspace] { await saved.workspaces(of: project) }
    func sessions(of project: ProjectID) async throws -> [Session] { await saved.sessions(of: project) }
    func runs(of session: SessionID) async throws -> [Run] { await saved.runs(of: session) }
    func save(_ workspace: Workspace) async throws { await saved.save(workspace) }
    func save(_ session: Session) async throws { await saved.save(session) }

    func save(_ sessions: [Session]) async throws {
        batches += 1
        await saved.save(sessions)
    }

    func save(_ run: Run) async throws { await saved.save(run) }
    func deleteSession(_ id: SessionID) async throws { await saved.deleteSession(id) }
    func append(_ events: [SessionEvent]) async throws { try await saved.append(events) }

    func events(of session: SessionID, after sequence: Int64?, limit: Int) async throws -> [SessionEvent] {
        await saved.events(of: session, after: sequence, limit: limit)
    }

    func save(_ layout: WindowLayout) async throws { await saved.save(layout) }
    func save(_ attention: [SavedAttention]) async throws { await saved.save(attention) }
    func save(_ tabOrder: [SavedTabOrder]) async throws { await saved.save(tabOrder) }
    func save(_ hiddenUntil: [SavedHiddenUntil]) async throws { await saved.save(hiddenUntil) }
    func save(_ foldedTrees: [SavedFoldedTree]) async throws { await saved.save(foldedTrees) }
    func save(_ tabGroups: [SavedTabGroup]) async throws { await saved.save(tabGroups) }
    func save(_ notices: [SavedNotice]) async throws { await saved.save(notices) }
    func save(_ markdownModes: [SavedMarkdownMode]) async throws { await saved.save(markdownModes) }
    func save(_ fullAccess: [SavedFullAccess]) async throws { await saved.save(fullAccess) }
    func save(projectGroups: [String]) async throws { await saved.save(projectGroups: projectGroups) }
    func save(_ inWork: SavedInWork) async throws { await saved.save(inWork) }
    func save(_ view: ProjectView) async throws { await saved.save(view) }
    func save(_ segment: TranscriptSegment) async throws { await saved.save(segment) }
    func segments(of run: RunIdentity) async throws -> [TranscriptSegment] { await saved.segments(of: run) }

    func removableRecordings() async throws -> [RemovableRecording] {
        await saved.removableRecordings()
    }

    func recordingsStoredBytes() async throws -> Int64 { await saved.recordingsStoredBytes() }
    func markRecordingRemoved(_ run: RunIdentity, at date: Date, problem: String) async throws {
        await saved.markRecordingRemoved(run, at: date, problem: problem)
    }

    func notes(of session: SessionID) async throws -> [SessionNote] { await saved.notes(of: session) }
    func save(_ note: SessionNote) async throws { try await saved.save(note) }
    func deleteNote(_ id: NoteID) async throws { await saved.deleteNote(id) }

    func searchSessions(matching query: String, limit: Int) async throws -> [SessionTextMatch] {
        await saved.searchSessions(matching: query, limit: limit)
    }
}

/// The store of a launch that crashes (phase 05 tests of a restart after a
/// crash): it writes through to the real store until `crash()`, then drops
/// every write, as the process of a crashed app writes nothing more. The
/// test's model and its fixture processes stay alive in the test process;
/// without this, stopping them at the end of the test wrote the run's end
/// with event sequences the next launch had already used.
actor CrashableStore: SessionStore {
    private let base: any SessionStore
    private var crashed = false

    init(_ base: any SessionStore) {
        self.base = base
    }

    func crash() {
        crashed = true
    }

    func projects() async throws -> [Project] { try await base.projects() }
    func savedState() async throws -> SavedState { try await base.savedState() }
    func workspaces(of project: ProjectID) async throws -> [Workspace] { try await base.workspaces(of: project) }
    func sessions(of project: ProjectID) async throws -> [Session] { try await base.sessions(of: project) }
    func runs(of session: SessionID) async throws -> [Run] { try await base.runs(of: session) }

    func events(of session: SessionID, after sequence: Int64?, limit: Int) async throws -> [SessionEvent] {
        try await base.events(of: session, after: sequence, limit: limit)
    }

    func segments(of run: RunIdentity) async throws -> [TranscriptSegment] { try await base.segments(of: run) }

    func removableRecordings() async throws -> [RemovableRecording] {
        try await base.removableRecordings()
    }

    func recordingsStoredBytes() async throws -> Int64 { try await base.recordingsStoredBytes() }

    func save(_ project: Project) async throws { if !crashed { try await base.save(project) } }
    func deleteProject(_ id: ProjectID) async throws { if !crashed { try await base.deleteProject(id) } }
    func save(_ workspace: Workspace) async throws { if !crashed { try await base.save(workspace) } }
    func save(_ session: Session) async throws { if !crashed { try await base.save(session) } }
    func save(_ sessions: [Session]) async throws { if !crashed { try await base.save(sessions) } }
    func save(_ run: Run) async throws { if !crashed { try await base.save(run) } }
    func deleteSession(_ id: SessionID) async throws { if !crashed { try await base.deleteSession(id) } }
    func append(_ events: [SessionEvent]) async throws { if !crashed { try await base.append(events) } }
    func save(_ layout: WindowLayout) async throws { if !crashed { try await base.save(layout) } }
    func save(_ attention: [SavedAttention]) async throws { if !crashed { try await base.save(attention) } }
    func save(_ tabOrder: [SavedTabOrder]) async throws { if !crashed { try await base.save(tabOrder) } }
    func save(_ hiddenUntil: [SavedHiddenUntil]) async throws { if !crashed { try await base.save(hiddenUntil) } }
    func save(_ foldedTrees: [SavedFoldedTree]) async throws { if !crashed { try await base.save(foldedTrees) } }
    func save(_ tabGroups: [SavedTabGroup]) async throws { if !crashed { try await base.save(tabGroups) } }
    func save(_ notices: [SavedNotice]) async throws { if !crashed { try await base.save(notices) } }
    func save(_ markdownModes: [SavedMarkdownMode]) async throws {
        if !crashed { try await base.save(markdownModes) }
    }
    func save(_ fullAccess: [SavedFullAccess]) async throws { if !crashed { try await base.save(fullAccess) } }
    func save(projectGroups: [String]) async throws {
        if !crashed { try await base.save(projectGroups: projectGroups) }
    }
    func save(_ inWork: SavedInWork) async throws { if !crashed { try await base.save(inWork) } }
    func save(_ view: ProjectView) async throws { if !crashed { try await base.save(view) } }
    func save(_ segment: TranscriptSegment) async throws { if !crashed { try await base.save(segment) } }

    func markRecordingRemoved(_ run: RunIdentity, at date: Date, problem: String) async throws {
        if !crashed { try await base.markRecordingRemoved(run, at: date, problem: problem) }
    }

    func notes(of session: SessionID) async throws -> [SessionNote] { try await base.notes(of: session) }
    func save(_ note: SessionNote) async throws { if !crashed { try await base.save(note) } }
    func deleteNote(_ id: NoteID) async throws { if !crashed { try await base.deleteNote(id) } }

    func searchSessions(matching query: String, limit: Int) async throws -> [SessionTextMatch] {
        try await base.searchSessions(matching: query, limit: limit)
    }
}
