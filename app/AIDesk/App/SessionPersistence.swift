import AIDeskCore
import Foundation
import OSLog
import Observation
import Synchronization

/// What the app saves and how (phase 05): sessions, runs, the event log, the
/// recording index, the window's layout and the attention queue (the second
/// beta day), written in batches through the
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
    /// The recordings' policy; the total and the age limit are settings.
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
    @ObservationIgnored private var attention: [SavedAttention]?
    @ObservationIgnored private var savedAttention: [SavedAttention] = []
    @ObservationIgnored private var tabOrder: [SavedTabOrder]?
    @ObservationIgnored private var savedTabOrder: [SavedTabOrder] = []
    @ObservationIgnored private var hiddenUntil: [SavedHiddenUntil]?
    @ObservationIgnored private var savedHiddenUntil: [SavedHiddenUntil] = []
    @ObservationIgnored private var foldedTrees: [SavedFoldedTree]?
    @ObservationIgnored private var savedFoldedTrees: [SavedFoldedTree] = []
    @ObservationIgnored private var tabGroups: [SavedTabGroup]?
    @ObservationIgnored private var savedTabGroups: [SavedTabGroup] = []
    @ObservationIgnored private var notices: [SavedNotice]?
    @ObservationIgnored private var savedNotices: [SavedNotice] = []
    @ObservationIgnored private var markdownModes: [SavedMarkdownMode]?
    @ObservationIgnored private var savedMarkdownModes: [SavedMarkdownMode] = []
    @ObservationIgnored private var fullAccess: [SavedFullAccess]?
    @ObservationIgnored private var savedFullAccess: [SavedFullAccess] = []
    @ObservationIgnored private var projectGroups: [String]?
    @ObservationIgnored private var savedProjectGroups: [String] = []
    @ObservationIgnored private var inWork: SavedInWork?
    @ObservationIgnored private var savedInWork = SavedInWork()
    /// Sessions the user deleted: a late report about one (a title, a
    /// recorder's last segment) is not written, or it would bring back a row
    /// of a deleted session.
    @ObservationIgnored private var deletedSessions: Set<SessionID> = []
    /// Recordings deleted by the retention, read by the write queue.
    @ObservationIgnored private let removedRecordings = RemovedRecordings()
    /// Runs with a recorder in this launch: never removed, whatever the index says.
    @ObservationIgnored private var recordingRuns: Set<RunIdentity> = []
    /// A recording was deleted by the retention (the app shows it): the run,
    /// when, and the problem its history names.
    @ObservationIgnored var onRecordingRemoved: (@MainActor (RunIdentity, Date, String) -> Void)?
    @ObservationIgnored private var retentionTask: Task<Void, Never>?
    /// How often the age limit is checked while the app runs, besides the
    /// launch, a run's end and a change of a setting: one wakeup in hours.
    @ObservationIgnored var retentionInterval = Duration.seconds(6 * 3600)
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
        savedAttention = saved.attention
        savedTabOrder = saved.tabOrder
        savedHiddenUntil = saved.hiddenUntil
        savedFoldedTrees = saved.foldedTrees
        savedTabGroups = saved.tabGroups
        savedNotices = saved.notices
        savedMarkdownModes = saved.markdownModes
        savedFullAccess = saved.fullAccess
        savedProjectGroups = saved.projectGroups
        savedInWork = saved.inWork
        savedViews = Dictionary(saved.projectViews.map { ($0.projectID, $0) }, uniquingKeysWith: { _, last in last })
    }

    // MARK: Batches

    func save(_ workspace: Workspace) {
        workspaces[workspace.id] = workspace
        scheduleBatch()
    }

    func save(_ session: Session) {
        guard !deletedSessions.contains(session.id) else { return }
        sessions[session.id] = session
        scheduleBatch()
    }

    func save(_ run: Run) {
        guard !deletedSessions.contains(run.sessionID) else { return }
        runs[run.id] = run
        scheduleBatch()
    }

    func append(_ event: SessionEvent) {
        guard !deletedSessions.contains(event.sessionID) else { return }
        events.append(event)
        scheduleBatch()
    }

    /// Back to the saved layout before the batch: what waits is dropped, so
    /// an intermediate one (a restore sets the sizes one by one) is not written.
    func save(_ layout: WindowLayout) {
        self.layout = layout == savedLayout ? nil : layout
        if self.layout != nil { scheduleBatch() }
    }

    /// The attention queue after a change (the second beta day, F13): the
    /// whole queue, a few rows, written with the next batch.
    func save(_ attention: [SavedAttention]) {
        self.attention = attention == savedAttention ? nil : attention
        if self.attention != nil { scheduleBatch() }
    }

    /// The tabs' order after a move (phase 16, F17), written with the next batch.
    func save(_ tabOrder: [SavedTabOrder]) {
        self.tabOrder = tabOrder == savedTabOrder ? nil : tabOrder
        if self.tabOrder != nil { scheduleBatch() }
    }

    /// The Hide Until… moments after a change (phase 16, F10).
    func save(_ hiddenUntil: [SavedHiddenUntil]) {
        self.hiddenUntil = hiddenUntil == savedHiddenUntil ? nil : hiddenUntil
        if self.hiddenUntil != nil { scheduleBatch() }
    }

    /// The folded trees of the projects island after a fold (phase 20, F25).
    func save(_ foldedTrees: [SavedFoldedTree]) {
        self.foldedTrees = foldedTrees == savedFoldedTrees ? nil : foldedTrees
        if self.foldedTrees != nil { scheduleBatch() }
    }

    /// The tab groups after a change (phase 21, F29).
    func save(_ tabGroups: [SavedTabGroup]) {
        self.tabGroups = tabGroups == savedTabGroups ? nil : tabGroups
        if self.tabGroups != nil { scheduleBatch() }
    }

    /// The notification history after a notification or Clear History (phase 21, F28).
    func save(_ notices: [SavedNotice]) {
        self.notices = notices == savedNotices ? nil : notices
        if self.notices != nil { scheduleBatch() }
    }

    /// The Markdown view modes after a switch (phase 21, F32).
    func save(_ markdownModes: [SavedMarkdownMode]) {
        self.markdownModes = markdownModes == savedMarkdownModes ? nil : markdownModes
        if self.markdownModes != nil { scheduleBatch() }
    }

    /// The Full Access tabs after one was started or deleted (phase 21, F31).
    func save(_ fullAccess: [SavedFullAccess]) {
        self.fullAccess = fullAccess == savedFullAccess ? nil : fullAccess
        if self.fullAccess != nil { scheduleBatch() }
    }

    /// The groups of projects in their order (phase 22, F40).
    func save(projectGroups: [String]) {
        self.projectGroups = projectGroups == savedProjectGroups ? nil : projectGroups
        if self.projectGroups != nil { scheduleBatch() }
    }

    /// The In Work list and tab (phase 22, F43).
    func save(_ inWork: SavedInWork) {
        self.inWork = inWork == savedInWork ? nil : inWork
        if self.inWork != nil { scheduleBatch() }
    }

    func save(_ view: ProjectView) {
        views[view.projectID] = view == savedViews[view.projectID] ? nil : view
        if views[view.projectID] != nil { scheduleBatch() }
    }

    /// A project leaves the list: its view is not written after its row is
    /// gone, and what waits is written before the project's delete is queued.
    func projectRemoved(_ id: ProjectID) {
        views[id] = nil
        savedViews[id] = nil
        flushNow()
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
        let removed = removedRecordings
        let layout = self.layout
        let views = Array(self.views.values)
        let attention = self.attention
        let tabOrder = self.tabOrder
        let hiddenUntil = self.hiddenUntil
        let foldedTrees = self.foldedTrees
        let tabGroups = self.tabGroups
        let notices = self.notices
        let markdownModes = self.markdownModes
        let fullAccess = self.fullAccess
        let projectGroups = self.projectGroups
        let inWork = self.inWork
        self.workspaces = [:]
        self.sessions = [:]
        self.runs = [:]
        self.events = []
        dirtySegments = []
        self.layout = nil
        self.views = [:]
        self.attention = nil
        self.tabOrder = nil
        self.hiddenUntil = nil
        self.foldedTrees = nil
        self.tabGroups = nil
        self.notices = nil
        self.markdownModes = nil
        self.fullAccess = nil
        self.projectGroups = nil
        self.inWork = nil
        if let layout { savedLayout = layout }
        if let attention { savedAttention = attention }
        if let tabOrder { savedTabOrder = tabOrder }
        if let hiddenUntil { savedHiddenUntil = hiddenUntil }
        if let foldedTrees { savedFoldedTrees = foldedTrees }
        if let tabGroups { savedTabGroups = tabGroups }
        if let notices { savedNotices = notices }
        if let markdownModes { savedMarkdownModes = markdownModes }
        if let fullAccess { savedFullAccess = fullAccess }
        if let projectGroups { savedProjectGroups = projectGroups }
        if let inWork { savedInWork = inWork }
        for view in views { savedViews[view.projectID] = view }
        guard
            !workspaces.isEmpty || !sessions.isEmpty || !runs.isEmpty || !events.isEmpty || !segments.isEmpty
                || layout != nil || !views.isEmpty || attention != nil || tabOrder != nil || hiddenUntil != nil
                || foldedTrees != nil || tabGroups != nil || notices != nil || markdownModes != nil
                || fullAccess != nil || projectGroups != nil || inWork != nil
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
            // A recording the retention removed after this batch was made
            // stays removed: the run says so, its segments are not indexed again.
            for run in runs { await attempt { try await store.save(removed.applied(to: run)) } }
            await attempt { try await store.append(ordered) }
            for segment in segments where !removed.contains(segment.run) {
                await attempt { try await store.save(segment) }
            }
            for view in views { await attempt { try await store.save(view) } }
            if let layout { await attempt { try await store.save(layout) } }
            // After the sessions: the queue names only saved ones.
            if let attention { await attempt { try await store.save(attention) } }
            if let tabOrder { await attempt { try await store.save(tabOrder) } }
            if let hiddenUntil { await attempt { try await store.save(hiddenUntil) } }
            if let foldedTrees { await attempt { try await store.save(foldedTrees) } }
            if let tabGroups { await attempt { try await store.save(tabGroups) } }
            if let notices { await attempt { try await store.save(notices) } }
            if let markdownModes { await attempt { try await store.save(markdownModes) } }
            if let fullAccess { await attempt { try await store.save(fullAccess) } }
            if let projectGroups { await attempt { try await store.save(projectGroups: projectGroups) } }
            if let inWork { await attempt { try await store.save(inWork) } }
            if let first = failures.first { throw first }
        }
    }

    // MARK: Recordings

    /// A recorder for a run that starts now; nil when the app records nothing.
    ///
    /// Its events reach the main actor through one ordered channel, so an
    /// older report never follows a newer one. Once its last file is written
    /// and indexed, the retention is checked: the run's recording counts now.
    /// - Parameter onChange: the recording's state or size changed.
    func makeRecorder(
        for run: RunIdentity, onChange: @escaping @MainActor (RunIdentity, RunRecording) -> Void
    ) -> TranscriptRecorder? {
        guard let paths else { return nil }
        let (events, channel) = AsyncStream.makeStream(of: TranscriptRecorder.Event.self)
        let recorder = TranscriptRecorder(
            run: run, directory: paths.transcriptDirectory(for: run), policy: policy, time: time
        ) { event in
            channel.yield(event)
            if event == .finished { channel.finish() }
        }
        recordingRuns.insert(run)
        Task { [weak self] in
            for await event in events {
                self?.recorderReported(event, for: run, onChange: onChange)
            }
            self?.recordingRuns.remove(run)
            self?.enforceRetention()
        }
        return recorder
    }

    private func recorderReported(
        _ event: TranscriptRecorder.Event, for run: RunIdentity,
        onChange: @MainActor (RunIdentity, RunRecording) -> Void
    ) {
        switch event {
        case .segmentOpened(let segment), .segmentClosed(let segment), .segmentCompressed(let segment):
            merge(segment)
        case .recordingChanged(let recording), .recordingWritten(let recording):
            if [.failed, .stoppedAtLimit].contains(recording.state) {
                problem = "The terminal recording stopped: \(recording.problem ?? "unknown reason")."
            }
            onChange(run, recording)
        case .finished:
            break
        }
    }

    /// A segment's newest state for the index. Never one of a deleted session
    /// or of a recording the retention removed: its row would come back.
    private func merge(_ segment: TranscriptSegment) {
        guard !deletedSessions.contains(segment.run.session), !removedRecordings.contains(segment.run) else { return }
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
    /// compressed) and the index rebuilt from them, on the recordings' queue,
    /// so a removal of the same files waits for it. Then its size is known
    /// and counts toward the retention.
    func reconcile(_ run: Run, onDone: @escaping @MainActor (RunRecording) -> Void) {
        guard let paths else { return }
        let directory = paths.transcriptDirectory(for: run.identity)
        let startedAt = run.startedAt
        let identity = run.identity
        var recording = run.recording
        Task { [weak self] in
            let repaired = await TranscriptRecorder.performFileWork {
                TranscriptArchive.reconcile(run: identity, directory: directory, startedAt: startedAt)
            }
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
            enforceRetention()
        }
    }

    /// Keeps the recordings within the retention (`RecordingRetention`):
    /// finished runs older than the age limit lose theirs, then the oldest
    /// finished ones while the total limit is passed; a recording run never.
    /// Each removed run is reported to `onRecordingRemoved`. Runs on the write
    /// queue, so it never meets a batch half-written.
    func enforceRetention() {
        guard let paths else { return }
        flushNow()
        let policy = self.policy
        let now = time.now().wall
        let recording = recordingRuns
        let removed = removedRecordings
        writer.enqueue("the recording retention") { [weak self] store in
            let total = try await store.recordingsStoredBytes()
            let candidates = try await store.removableRecordings()
            let removals = RecordingRetention.removals(
                of: candidates, totalBytes: total, policy: policy, now: now, recording: recording)
            for removal in removals {
                let directory = paths.transcriptDirectory(for: removal.run)
                try await TranscriptRecorder.performFileWork { Result { try TranscriptArchive.remove(directory) } }
                    .get()
                try await store.markRecordingRemoved(removal.run, at: now, problem: removal.problem)
                removed.insert(removal.run, at: now, problem: removal.problem)
                await self?.recordingWasRemoved(removal.run, at: now, problem: removal.problem)
            }
            if !removals.isEmpty {
                Logger(subsystem: AppModel.bundleIdentifier, category: "persistence").notice(
                    "retention removed \(removals.count, privacy: .public) recordings")
            }
        }
    }

    /// Checks the retention every `retentionInterval` while the app runs (the
    /// age limit passes with time alone). Started once, with the recordings.
    func startRetentionSchedule() {
        guard paths != nil, retentionTask == nil else { return }
        let interval = retentionInterval
        retentionTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { return }
                enforceRetention()
            }
        }
    }

    private func recordingWasRemoved(_ run: RunIdentity, at date: Date, problem: String) {
        segments[run] = nil
        dirtySegments = dirtySegments.filter { $0.run != run }
        onRecordingRemoved?(run, date, problem)
    }

    /// Bytes on disk of every recording, by the index (the settings).
    func storedBytes() async -> Int64 {
        await flush()
        return (try? await store.recordingsStoredBytes()) ?? 0
    }

    /// Deletes a session: its rows and its recordings (the user's "Delete").
    /// The files go once the recordings' queue has finished with them.
    func deleteSession(_ id: SessionID) {
        flushNow()
        sessions[id] = nil
        deletedSessions.insert(id)
        let directory = paths?.transcripts.appending(path: id.description, directoryHint: .isDirectory)
        for key in segments.keys where key.session == id { segments[key] = nil }
        dirtySegments = dirtySegments.filter { $0.run.session != id }
        writer.enqueue("the deleted session") { store in
            try await store.deleteSession(id)
            if let directory {
                try await TranscriptRecorder.performFileWork { Result { try TranscriptArchive.remove(directory) } }
                    .get()
            }
        }
    }

    /// The recordings of sessions on disk, for the delete confirmations; the
    /// folders are walked off the main actor.
    func recordingBytes(of sessions: [SessionID]) async -> Int64 {
        guard let paths else { return 0 }
        let directories = sessions.map {
            paths.transcripts.appending(path: $0.description, directoryHint: .isDirectory)
        }
        return await Task.detached(priority: .userInitiated) {
            directories.reduce(Int64(0)) { $0 + TranscriptArchive.storedBytes(in: $1) }
        }.value
    }
}

/// The recordings the retention deleted, for the write queue: a batch made
/// before a removal and written after it must not bring the recording back
/// (`SessionPersistence.writeBatch`).
private final class RemovedRecordings: Sendable {
    private let removed = Mutex<[RunIdentity: (date: Date, problem: String)]>([:])

    func insert(_ run: RunIdentity, at date: Date, problem: String) {
        removed.withLock { $0[run] = (date, problem) }
    }

    func contains(_ run: RunIdentity) -> Bool {
        removed.withLock { $0[run] != nil }
    }

    /// The run as saved: with its recording marked removed if it was.
    func applied(to run: Run) -> Run {
        guard let removal = removed.withLock({ $0[run.identity] }) else { return run }
        var run = run
        run.recording.state = .removedByLimit
        run.recording.changedAt = removal.date
        run.recording.problem = removal.problem
        return run
    }
}
