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
    func save(_ view: ProjectView) async throws { await saved.save(view) }
    func save(_ segment: TranscriptSegment) async throws { await saved.save(segment) }
    func segments(of run: RunIdentity) async throws -> [TranscriptSegment] { await saved.segments(of: run) }

    func removableRecordings() async throws -> [(run: RunIdentity, storedBytes: Int64)] {
        await saved.removableRecordings()
    }

    func recordingsStoredBytes() async throws -> Int64 { await saved.recordingsStoredBytes() }
    func markRecordingRemoved(_ run: RunIdentity, at date: Date) async throws {
        await saved.markRecordingRemoved(run, at: date)
    }
}
