import Foundation

/// A `SessionStore` that lives only as long as the process: for tests and
/// the unit-test host, which must never write the user's database.
public actor InMemorySessionStore: SessionStore {
    private var projectsByID: [ProjectID: Project]
    private var workspacesByID: [WorkspaceID: Workspace] = [:]
    private var sessionsByID: [SessionID: Session] = [:]
    private var sessionOrder: [SessionID] = []
    private var runsByID: [RunID: Run] = [:]
    private var runOrder: [RunID] = []
    private var eventLog: [SessionID: [SessionEvent]] = [:]
    private var layout: WindowLayout?
    private var attention: [SavedAttention] = []
    private var tabOrder: [SavedTabOrder] = []
    private var hiddenUntil: [SavedHiddenUntil] = []
    private var foldedTrees: [SavedFoldedTree] = []
    private var tabGroups: [SavedTabGroup] = []
    private var notices: [SavedNotice] = []
    private var markdownModes: [SavedMarkdownMode] = []
    private var fullAccess: [SavedFullAccess] = []
    private var projectGroups: [String] = []
    private var inWork = SavedInWork()
    private var views: [ProjectID: ProjectView] = [:]
    private var segmentIndex: [RunIdentity: [Int: TranscriptSegment]] = [:]
    private var notesByID: [NoteID: SessionNote] = [:]

    public enum Problem: Error, Hashable, Sendable {
        case duplicateSequence(SessionID, Int64)
        case unknownSession(SessionID)
    }

    public init(_ projects: [Project] = []) {
        projectsByID = Dictionary(projects.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    // MARK: ProjectStore

    public func projects() -> [Project] {
        Project.inListOrder(Array(projectsByID.values))
    }

    public func save(_ project: Project) {
        projectsByID[project.id] = project
    }

    public func deleteProject(_ id: ProjectID) {
        projectsByID[id] = nil
        for session in sessionsByID.values where session.projectID == id { deleteSession(session.id) }
        workspacesByID = workspacesByID.filter { $0.value.projectID != id }
        views[id] = nil
    }

    // MARK: SessionStore

    public func savedState() -> SavedState {
        let sessions = sessionOrder.compactMap { sessionsByID[$0] }
        var latest: [SessionID: Run] = [:]
        for id in runOrder {
            if let run = runsByID[id] { latest[run.sessionID] = run }
        }
        return SavedState(
            projects: projects(), workspaces: Array(workspacesByID.values), sessions: sessions, latestRuns: latest,
            lastEventSequences: eventLog.compactMapValues { $0.last?.sequence }, layout: layout,
            projectViews: Array(views.values), attention: attention.filter { sessionsByID[$0.session] != nil },
            tabOrder: tabOrder.map { order in
                SavedTabOrder(project: order.project, sessions: order.sessions.filter { sessionsByID[$0] != nil })
            },
            hiddenUntil: hiddenUntil.filter { projectsByID[$0.project] != nil },
            foldedTrees: foldedTrees.filter { projectsByID[$0.project] != nil },
            tabGroups: tabGroups.filter { projectsByID[$0.project] != nil }.map { entry in
                SavedTabGroup(
                    project: entry.project, group: entry.group,
                    sessions: entry.sessions.filter { sessionsByID[$0] != nil })
            }.filter { !$0.sessions.isEmpty },
            notices: Array(notices.prefix(NotificationHistory.limit)),
            markdownModes: MarkdownModes(markdownModes).saved,
            fullAccess: fullAccess.filter { sessionsByID[$0.session] != nil }, projectGroups: projectGroups,
            inWork: SavedInWork(
                projects: inWork.projects.filter { projectsByID[$0] != nil }, isShown: inWork.isShown))
    }

    public func workspaces(of project: ProjectID) -> [Workspace] {
        workspacesByID.values.filter { $0.projectID == project }
    }

    public func sessions(of project: ProjectID) -> [Session] {
        sessionOrder.compactMap { sessionsByID[$0] }.filter { $0.projectID == project }
    }

    public func runs(of session: SessionID) -> [Run] {
        runOrder.compactMap { runsByID[$0] }.filter { $0.sessionID == session }
    }

    public func save(_ workspace: Workspace) {
        workspacesByID[workspace.id] = workspace
    }

    public func save(_ session: Session) {
        if sessionsByID[session.id] == nil { sessionOrder.append(session.id) }
        sessionsByID[session.id] = session
    }

    public func save(_ sessions: [Session]) {
        for session in sessions { save(session) }
    }

    public func save(_ run: Run) {
        if runsByID[run.id] == nil { runOrder.append(run.id) }
        runsByID[run.id] = run
    }

    public func deleteSession(_ id: SessionID) {
        sessionsByID[id] = nil
        sessionOrder.removeAll { $0 == id }
        for run in runsByID.values where run.sessionID == id {
            runsByID[run.id] = nil
            segmentIndex[run.identity] = nil
        }
        runOrder.removeAll { runsByID[$0] == nil }
        eventLog[id] = nil
        notesByID = notesByID.filter { $0.value.sessionID != id }
    }

    public func append(_ events: [SessionEvent]) throws(Problem) {
        var log = eventLog
        for event in events {
            guard sessionsByID[event.sessionID] != nil else { throw .unknownSession(event.sessionID) }
            if log[event.sessionID, default: []].contains(where: { $0.sequence == event.sequence }) {
                throw .duplicateSequence(event.sessionID, event.sequence)
            }
            log[event.sessionID, default: []].append(event)
            log[event.sessionID]?.sort { $0.sequence < $1.sequence }
        }
        eventLog = log
    }

    public func events(of session: SessionID, after sequence: Int64?, limit: Int) -> [SessionEvent] {
        Array((eventLog[session] ?? []).filter { $0.sequence > (sequence ?? Int64.min) }.prefix(limit))
    }

    public func save(_ layout: WindowLayout) {
        self.layout = layout
    }

    public func save(_ attention: [SavedAttention]) {
        self.attention = attention
    }

    public func save(_ tabOrder: [SavedTabOrder]) {
        self.tabOrder = tabOrder
    }

    public func save(_ hiddenUntil: [SavedHiddenUntil]) {
        self.hiddenUntil = hiddenUntil
    }

    public func save(_ foldedTrees: [SavedFoldedTree]) {
        self.foldedTrees = foldedTrees
    }

    public func save(_ tabGroups: [SavedTabGroup]) {
        self.tabGroups = tabGroups
    }

    public func save(_ notices: [SavedNotice]) {
        self.notices = notices
    }

    public func save(_ markdownModes: [SavedMarkdownMode]) {
        self.markdownModes = markdownModes
    }

    public func save(_ fullAccess: [SavedFullAccess]) {
        self.fullAccess = fullAccess
    }

    public func save(projectGroups: [String]) {
        self.projectGroups = projectGroups
    }

    public func save(_ inWork: SavedInWork) {
        self.inWork = inWork
    }

    public func save(_ view: ProjectView) {
        views[view.projectID] = view
    }

    public func save(_ segment: TranscriptSegment) {
        segmentIndex[segment.run, default: [:]][segment.index] = segment
    }

    public func segments(of run: RunIdentity) -> [TranscriptSegment] {
        (segmentIndex[run] ?? [:]).values.sorted { $0.index < $1.index }
    }

    public func removableRecordings() -> [RemovableRecording] {
        runOrder.compactMap { runsByID[$0] }
            .filter {
                !$0.recording.isActive && $0.recording.state != .removedByLimit && segmentIndex[$0.identity] != nil
            }
            .map { run in
                RemovableRecording(
                    run: run.identity,
                    storedBytes: (segmentIndex[run.identity] ?? [:]).values.reduce(0) { $0 + $1.storedBytes },
                    finishedAt: run.endedAt ?? run.recording.changedAt ?? run.startedAt)
            }
            .sorted { $0.finishedAt < $1.finishedAt }
    }

    public func recordingsStoredBytes() -> Int64 {
        segmentIndex.values.flatMap(\.values).reduce(0) { $0 + $1.storedBytes }
    }

    public func notes(of session: SessionID) -> [SessionNote] {
        notesByID.values.filter { $0.sessionID == session }.sorted {
            ($0.createdAt, $0.id.description) < ($1.createdAt, $1.id.description)
        }
    }

    public func save(_ note: SessionNote) throws(Problem) {
        guard sessionsByID[note.sessionID] != nil else { throw .unknownSession(note.sessionID) }
        notesByID[note.id] = note
    }

    public func deleteNote(_ id: NoteID) {
        notesByID[id] = nil
    }

    public func searchSessions(matching query: String, limit: Int) -> [SessionTextMatch] {
        let titles = sessionOrder.compactMap { sessionsByID[$0] }.filter { TextSearch.matches($0.title, query: query) }
            .map { SessionTextMatch(session: $0.id, field: .title, text: TextSearch.snippet($0.title)) }
        var noted = Set<SessionID>()
        let notes = notesByID.values.sorted { ($0.createdAt, $0.id.description) < ($1.createdAt, $1.id.description) }
            .filter { TextSearch.matches($0.text, query: query) && noted.insert($0.sessionID).inserted }
            .map { SessionTextMatch(session: $0.sessionID, field: .note, text: TextSearch.snippet($0.text)) }
        return Array(titles.prefix(limit)) + Array(notes.prefix(limit))
    }

    public func markRecordingRemoved(_ run: RunIdentity, at date: Date, problem: String) {
        segmentIndex[run] = nil
        guard var saved = runsByID[run.run] else { return }
        saved.recording.state = .removedByLimit
        saved.recording.problem = problem
        saved.recording.changedAt = date
        runsByID[run.run] = saved
    }
}
