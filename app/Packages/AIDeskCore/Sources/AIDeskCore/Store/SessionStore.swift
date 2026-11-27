import Foundation

/// Durable metadata and the event log (SQLite since phase 05, ADR-004;
/// `AIDeskStore.SQLiteSessionStore`).
///
/// Never stores the full environment, tokens or raw terminal input. The
/// database location comes from `AppPaths`, so tests use a temporary one.
/// The terminal recordings live in files (`TranscriptRecorder`); the store
/// keeps their index and each run's recording state.
///
/// The project list is the `ProjectStore` part (the JSON file of phase 03 is
/// imported once, step 05.12).
public protocol SessionStore: ProjectStore {
    /// Everything the window needs at launch, in one read.
    func savedState() async throws -> SavedState

    func workspaces(of project: ProjectID) async throws -> [Workspace]
    func sessions(of project: ProjectID) async throws -> [Session]
    /// Every run of a session, oldest first.
    func runs(of session: SessionID) async throws -> [Run]

    func save(_ workspace: Workspace) async throws
    func save(_ session: Session) async throws
    /// Saves sessions in one transaction (debounced changes).
    func save(_ sessions: [Session]) async throws
    func save(_ run: Run) async throws

    /// Removes the session with its runs, events and recording index. The
    /// recording files are the caller's to delete (`TranscriptArchive.remove`).
    func deleteSession(_ id: SessionID) async throws

    /// Appends events in one transaction; sequence numbers must be new.
    func append(_ events: [SessionEvent]) async throws

    /// Events of a session with a sequence greater than `sequence`, oldest first.
    func events(of session: SessionID, after sequence: Int64?, limit: Int) async throws -> [SessionEvent]

    func save(_ layout: WindowLayout) async throws
    func save(_ view: ProjectView) async throws
    /// Replaces the saved attention queue (the second beta day, F13).
    func save(_ attention: [SavedAttention]) async throws
    /// Replaces the saved order of the tabs (phase 16, F17).
    func save(_ tabOrder: [SavedTabOrder]) async throws
    /// Replaces the saved Hide Until… moments (phase 16, F10).
    func save(_ hiddenUntil: [SavedHiddenUntil]) async throws
    /// Replaces the saved folded trees of the projects island (phase 20, F25).
    func save(_ foldedTrees: [SavedFoldedTree]) async throws
    /// Replaces the saved tab groups (phase 21, F29).
    func save(_ tabGroups: [SavedTabGroup]) async throws
    /// Replaces the saved notification history (phase 21, F28).
    func save(_ notices: [SavedNotice]) async throws
    /// Replaces the saved Markdown view modes (phase 21, F32).
    func save(_ markdownModes: [SavedMarkdownMode]) async throws
    /// Replaces the saved Full Access tabs (phase 21, F31).
    func save(_ fullAccess: [SavedFullAccess]) async throws
    /// Replaces the saved order of the groups of projects (phase 22, F40).
    func save(projectGroups: [String]) async throws
    /// Replaces the saved In Work list and tab (phase 22, F43).
    func save(_ inWork: SavedInWork) async throws

    /// Adds or replaces a segment of a run's recording index.
    func save(_ segment: TranscriptSegment) async throws
    func segments(of run: RunIdentity) async throws -> [TranscriptSegment]
    /// Finished runs whose recordings are on disk, oldest end first, with
    /// their stored bytes: what the retention may remove.
    func removableRecordings() async throws -> [RemovableRecording]
    /// Bytes on disk of every recording together, by the index.
    func recordingsStoredBytes() async throws -> Int64
    /// The recording was deleted by a retention limit: the run says so with
    /// `problem` (`RunRecording.removedByLimitProblem`, `removedByAgeProblem`),
    /// its segment index is gone.
    func markRecordingRemoved(_ run: RunIdentity, at date: Date, problem: String) async throws

    // Notes and the text search (phase 08, 08.5).

    /// The notes of a session, oldest first.
    func notes(of session: SessionID) async throws -> [SessionNote]
    /// Adds or replaces a note; its session must exist.
    func save(_ note: SessionNote) async throws
    func deleteNote(_ id: NoteID) async throws
    /// Sessions whose title or one of whose notes has every word of `query`
    /// (`TextSearch`): titles first, then notes, at most `limit` sessions of
    /// each, a session's first matching note only, oldest first.
    func searchSessions(matching query: String, limit: Int) async throws -> [SessionTextMatch]
}
