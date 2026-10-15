import AIDeskCore
import Foundation
import OSLog
import Observation

/// What the app saves and how (phase 05): sessions, runs, the event log, the
/// recording index and the window's layout, written in batches through the
/// one write queue (`StoreWriter`), and each run's terminal recording.
///
/// Changes are collected for a moment (`batchDelay`) and written together:
/// a title the program changes twice a second, a busy agent's events and a
/// panel being dragged do not each cost a transaction. The batch keeps the
/// order the database needs (workspaces, sessions, runs, events, segments).
/// A crash loses at most that moment of metadata and the recordings' flush
/// interval of output (`TranscriptPolicy`); Quit writes everything first.
///
/// Never saved: the environment, what the user typed, the agent status of
/// a live run (after a restart nobody reports it).
@MainActor
@Observable
final class SessionPersistence {
    /// A save that failed, or a recording problem the user must see.
    var problem: String?
    /// The recordings' policy; the total limit is a setting.
    var policy: TranscriptPolicy

    @ObservationIgnored let writer: StoreWriter
    /// Where the recordings go; nil records nothing (unit tests).
    @ObservationIgnored let paths: AppPaths?
    @ObservationIgnored private let time: any TimeSource
    @ObservationIgnored private var workspaces: [WorkspaceID: Workspace] = [:]
    @ObservationIgnored private var sessions: [SessionID: Session] = [:]
    @ObservationIgnored private var runs: [RunID: Run] = [:]
    @ObservationIgnored private var events: [SessionEvent] = []
    @ObservationIgnored private var segments: [RunIdentity: [Int: TranscriptSegment]] = [:]
    @ObservationIgnored private var dirtySegments: Set<SegmentKey> = []
    @ObservationIgnored private var layout: WindowLayout?
    @ObservationIgnored private var views: [ProjectID: ProjectView] = [:]
    @ObservationIgnored private var savedViews: [ProjectID: ProjectView] = [:]
    @ObservationIgnored private var savedLayout: WindowLayout?
    @ObservationIgnored private var batchTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "persistence")

    static let batchDelay = Duration.milliseconds(300)

    private struct SegmentKey: Hashable {
        let run: RunIdentity
        let index: Int
    }

    init(writer: StoreWriter, paths: AppPaths?, policy: TranscriptPolicy = .standard, time: any TimeSource) {
        self.writer = writer
        self.paths = paths
        self.policy = policy
        self.time = time
    }

    var store: any SessionStore { writer.store }

    /// What the last launch saved, so unchanged view state is not written again.
    func remember(_ saved: SavedState) {
        savedLayout = saved.layout
        savedViews = Dictionary(saved.projectViews.map { ($0.projectID, $0) }, uniquingKeysWith: { _, last in last })
    }

    // MARK: Batches

    func save(_ workspace: Workspace) {
        workspaces[workspace.id] = workspace
        scheduleBatch()
    }

    func save(_ session: Session) {
        sessions[session.id] = session
        scheduleBatch()
    }

    func save(_ run: Run) {
        runs[run.id] = run
        scheduleBatch()
    }

    func append(_ event: SessionEvent) {
        events.append(event)
        scheduleBatch()
    }

    func save(_ layout: WindowLayout) {
        guard layout != savedLayout else { return }
        self.layout = layout
        scheduleBatch()
    }

    func save(_ view: ProjectView) {
        guard view != savedViews[view.projectID] else { return }
        views[view.projectID] = view
        scheduleBatch()
    }

    /// Writes what waits now, in the queue's order (tests, Quit, before a read).
    func flushNow() {
        batchTask?.cancel()
        batchTask = nil
        writeBatch()
    }

    /// Writes everything and waits for the queue.
    func flush() async {
        flushNow()
        await writer.flush()
    }

    private func scheduleBatch() {
        guard batchTask == nil else { return }
        batchTask = Task { [weak self] in
            try? await Task.sleep(for: Self.batchDelay)
            guard !Task.isCancelled else { return }
            self?.batchTask = nil
            self?.writeBatch()
        }
    }

    private func writeBatch() {
        let workspaces = Array(self.workspaces.values)
        let sessions = Array(self.sessions.values)
        let runs = Array(self.runs.values)
        let events = self.events
        let segments = dirtySegments.compactMap { self.segments[$0.run]?[$0.index] }
        let layout = self.layout
        let views = Array(self.views.values)
        self.workspaces = [:]
        self.sessions = [:]
        self.runs = [:]
        self.events = []
        dirtySegments = []
        self.layout = nil
        self.views = [:]
        if let layout { savedLayout = layout }
        for view in views { savedViews[view.projectID] = view }
        guard
            !workspaces.isEmpty || !sessions.isEmpty || !runs.isEmpty || !events.isEmpty || !segments.isEmpty
                || layout != nil || !views.isEmpty
        else { return }
        let ordered = events.sorted {
            ($0.sessionID.description, $0.sequence) < ($1.sessionID.description, $1.sequence)
        }
        writer.enqueue("the sessions") { store in
            // Each part is tried, in the order the rows refer to each other:
            // one that fails (reported) does not keep the others from being saved.
            var failures: [any Error] = []
            func attempt(_ write: () async throws -> Void) async {
                do { try await write() } catch { failures.append(error) }
            }
            for workspace in workspaces { await attempt { try await store.save(workspace) } }
            await attempt { try await store.save(sessions) }
            for run in runs { await attempt { try await store.save(run) } }
            await attempt { try await store.append(ordered) }
            for segment in segments { await attempt { try await store.save(segment) } }
            for view in views { await attempt { try await store.save(view) } }
            if let layout { await attempt { try await store.save(layout) } }
            if let first = failures.first { throw first }
        }
    }

    // MARK: Recordings

    /// A recorder for a run that starts now; nil when the app records nothing.
    /// - Parameter onChange: the recording's state changed (on the main actor).
    func makeRecorder(
        for run: RunIdentity, onChange: @escaping @MainActor (RunIdentity, RunRecording) -> Void
    ) -> TranscriptRecorder? {
        guard let paths else { return nil }
        return TranscriptRecorder(
            run: run, directory: paths.transcriptDirectory(for: run), policy: policy, time: time
        ) { [weak self] event in
            Task { @MainActor in self?.recorderReported(event, for: run, onChange: onChange) }
        }
    }

    private func recorderReported(
        _ event: TranscriptRecorder.Event, for run: RunIdentity,
        onChange: @MainActor (RunIdentity, RunRecording) -> Void
    ) {
        switch event {
        case .segmentOpened(let segment), .segmentClosed(let segment), .segmentCompressed(let segment):
            merge(segment)
        case .recordingChanged(let recording):
            if [.failed, .stoppedAtLimit].contains(recording.state) {
                problem = "The terminal recording stopped: \(recording.problem ?? "unknown reason")."
            }
            onChange(run, recording)
        }
    }

    /// The events of a segment arrive from two threads; the most complete
    /// state wins (compressed over closed over open), never an older one.
    private func merge(_ segment: TranscriptSegment) {
        let known = segments[segment.run]?[segment.index]
        func rank(_ value: TranscriptSegment) -> Int { value.isCompressed ? 2 : value.isClosed ? 1 : 0 }
        if let known,
            rank(known) > rank(segment) || (rank(known) == rank(segment) && known.outputBytes > segment.outputBytes)
        {
            return
        }
        segments[segment.run, default: [:]][segment.index] = segment
        dirtySegments.insert(SegmentKey(run: segment.run, index: segment.index))
        scheduleBatch()
    }

    /// The segments of a run: this launch's from memory, earlier ones from the store.
    func segments(of run: RunIdentity) async -> [TranscriptSegment] {
        if let known = segments[run] { return known.values.sorted { $0.index < $1.index } }
        do {
            return try await store.segments(of: run)
        } catch {
            problem = "The recording index could not be read: \(error)."
            return []
        }
    }

    /// A run of an earlier launch that recorded when the app ended: its
    /// files are reconciled (a cut record removed, segments closed and
    /// compressed) and the index rebuilt from them, off the main actor.
    func reconcile(_ run: Run, onDone: @escaping @MainActor (RunRecording) -> Void) {
        guard let paths else { return }
        let directory = paths.transcriptDirectory(for: run.identity)
        let startedAt = run.startedAt
        let identity = run.identity
        var recording = run.recording
        Task.detached(priority: .utility) {
            let repaired = TranscriptArchive.reconcile(run: identity, directory: directory, startedAt: startedAt)
            await MainActor.run { [weak self] in
                guard let self else { return }
                for segment in repaired.segments { merge(segment) }
                recording.state = .interrupted
                recording.recordedBytes = repaired.recordedBytes
                recording.problem =
                    repaired.problems.isEmpty
                    ? "the app ended while the run was live; its last moment may be missing"
                    : repaired.problems.joined(separator: "; ")
                recording.changedAt = time.now().wall
                onDone(recording)
                logger.notice(
                    "run \(identity.run, privacy: .public): recording reconciled, \(repaired.cutBytes, privacy: .public) bytes cut"
                )
            }
        }
    }

    /// Keeps the recordings under the total limit: the oldest finished runs
    /// lose theirs first, a recording run never (`TranscriptPolicy`).
    /// - Parameter onRemoved: each run whose recording was deleted.
    func enforceTotalLimit(onRemoved: @escaping @MainActor (RunIdentity, Date) -> Void) {
        guard let paths else { return }
        flushNow()
        let limit = policy.totalLimitBytes
        let now = time.now().wall
        writer.enqueue("the recording limit") { store in
            var total = try await store.recordingsStoredBytes()
            guard total > limit else { return }
            // Down to 90 %, so the next run does not start the cleanup again at once.
            let target = limit / 10 * 9
            for (run, bytes) in try await store.removableRecordings() where total > target {
                try TranscriptArchive.remove(paths.transcriptDirectory(for: run))
                try await store.markRecordingRemoved(run, at: now)
                total -= bytes
                await MainActor.run { onRemoved(run, now) }
            }
        }
    }

    /// Bytes on disk of every recording, by the index (the settings).
    func storedBytes() async -> Int64 {
        await flush()
        return (try? await store.recordingsStoredBytes()) ?? 0
    }

    /// Deletes a session: its rows and its recordings (the user's "Delete").
    func deleteSession(_ id: SessionID) {
        flushNow()
        sessions[id] = nil
        let directory = paths?.transcripts.appending(path: id.description, directoryHint: .isDirectory)
        for key in segments.keys where key.session == id { segments[key] = nil }
        writer.enqueue("the deleted session") { store in
            try await store.deleteSession(id)
            if let directory { try TranscriptArchive.remove(directory) }
        }
    }

    /// The recordings of a session on disk, for the delete confirmation.
    func recordingBytes(of session: SessionID) -> Int64 {
        guard let paths else { return 0 }
        return TranscriptArchive.storedBytes(
            in: paths.transcripts.appending(path: session.description, directoryHint: .isDirectory))
    }
}
