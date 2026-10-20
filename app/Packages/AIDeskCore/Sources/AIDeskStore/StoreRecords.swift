import AIDeskCore
import Foundation
import GRDB

// Rows of `metadata.sqlite` and their mapping to the domain types. The
// domain does not depend on GRDB (ADR-004): only these records conform to
// its protocols, and a row that does not map back (a damaged value, a state
// the domain rejects) is reported, never guessed at.

/// A row that does not describe a valid domain value.
struct InvalidRow: Error, CustomStringConvertible {
    let table: String
    let reason: String

    var description: String { "a damaged \(table) row: \(reason)" }
}

func entityID<Entity>(_ text: String, in table: String) throws -> EntityID<Entity> {
    guard let id = EntityID<Entity>(text) else { throw InvalidRow(table: table, reason: "id \(text)") }
    return id
}

func value<Value: RawRepresentable<String>>(_ text: String, in table: String) throws -> Value {
    guard let value = Value(rawValue: text) else { throw InvalidRow(table: table, reason: "value \(text)") }
    return value
}

extension ProviderSessionRef {
    /// `claude:<uuid>`, `codex:<id>`: the value may itself contain colons.
    var stored: String { "\(provider.rawValue):\(value)" }

    init?(stored: String?) {
        guard let stored, let colon = stored.firstIndex(of: ":"),
            let provider = SessionProvider(rawValue: String(stored[..<colon]))
        else { return nil }
        let value = String(stored[stored.index(after: colon)...])
        guard !value.isEmpty else { return nil }
        self.init(provider: provider, value: value)
    }
}

struct ProjectRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "project"
    var id: String
    var name: String
    var rootPath: String
    var groupName: String?
    var isFavorite: Bool
    var sortOrder: Int
    var createdAt: Date
    var lastOpenedAt: Date?

    init(_ project: Project) {
        id = project.id.description
        name = project.name
        rootPath = project.rootPath
        groupName = project.group
        isFavorite = project.isFavorite
        sortOrder = project.sortOrder
        createdAt = project.createdAt
        lastOpenedAt = project.lastOpenedAt
    }

    func project() throws -> Project {
        Project(
            id: try entityID(id, in: Self.databaseTableName), name: name, rootPath: rootPath, group: groupName,
            isFavorite: isFavorite, sortOrder: sortOrder, createdAt: createdAt, lastOpenedAt: lastOpenedAt)
    }
}

struct WorkspaceRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "workspace"
    var id: String
    var projectId: String
    var kind: String
    var workingDirectory: String
    var gitCommonDirectory: String?
    var worktreeBranch: String?
    var availability: String

    init(_ workspace: Workspace) {
        id = workspace.id.description
        projectId = workspace.projectID.description
        kind = workspace.kind.rawValue
        workingDirectory = workspace.workingDirectory
        gitCommonDirectory = workspace.gitCommonDirectory
        worktreeBranch = workspace.worktreeBranch
        availability = workspace.availability.rawValue
    }

    func workspace() throws -> Workspace {
        let table = Self.databaseTableName
        return Workspace(
            id: try entityID(id, in: table), projectID: try entityID(projectId, in: table),
            kind: try value(kind, in: table), workingDirectory: workingDirectory,
            gitCommonDirectory: gitCommonDirectory,
            worktreeBranch: worktreeBranch, availability: try value(availability, in: table))
    }
}

struct SessionRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "session"
    var id: String
    var projectId: String
    var workspaceId: String
    var provider: String
    var title: String
    var titleSource: String
    var terminalTitle: String?
    var visibility: String
    var isUnread: Bool
    var createdAt: Date
    var archivedAt: Date?
    var providerSessionRef: String?
    var lastOutputAt: Date?
    var lastInteractionAt: Date?
    var lastActivityAt: Date

    init(_ session: Session, lastActivityAt: Date? = nil) {
        id = session.id.description
        projectId = session.projectID.description
        workspaceId = session.workspaceID.description
        provider = session.provider.rawValue
        title = session.title
        titleSource = session.titleSource.rawValue
        terminalTitle = session.terminalTitle
        visibility = session.presentation.visibility.rawValue
        isUnread = session.presentation.isUnread
        createdAt = session.createdAt
        archivedAt = session.archivedAt
        providerSessionRef = session.providerSessionRef?.stored
        lastOutputAt = session.lastOutputAt
        lastInteractionAt = session.lastInteractionAt
        self.lastActivityAt =
            [lastActivityAt, session.lastOutputAt, session.lastInteractionAt, session.archivedAt, session.createdAt]
            .compactMap { $0 }.max() ?? session.createdAt
    }

    func session() throws -> Session {
        let table = Self.databaseTableName
        return Session(
            restoring: try entityID(id, in: table), projectID: try entityID(projectId, in: table),
            workspaceID: try entityID(workspaceId, in: table), provider: try value(provider, in: table), title: title,
            titleSource: try value(titleSource, in: table), terminalTitle: terminalTitle,
            presentation: SessionPresentation(visibility: try value(visibility, in: table), isUnread: isUnread),
            createdAt: createdAt, archivedAt: archivedAt,
            providerSessionRef: ProviderSessionRef(stored: providerSessionRef),
            lastOutputAt: lastOutputAt, lastInteractionAt: lastInteractionAt)
    }
}

struct RunRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "run"
    var id: String
    var sessionId: String
    var startedAt: Date
    var endedAt: Date?
    var state: String
    var leaderPid: Int32?
    var leaderStartTime: Int64?
    var exitCode: Int32?
    var terminationSignal: Int32?
    var stopRequested: Bool
    var failureReason: String?
    var workingDirectory: String
    var columns: Int
    var rows: Int
    var cliVersion: String?
    var providerSessionRef: String?
    var resumedRef: String?
    var recordingState: String
    var recordedBytes: Int64
    var lostBytes: Int64
    var recordingProblem: String?
    var recordingChangedAt: Date?

    init(_ run: Run) {
        id = run.id.description
        sessionId = run.sessionID.description
        startedAt = run.startedAt
        endedAt = run.endedAt
        let lifecycle = run.lifecycle
        state = lifecycle.state.rawValue
        leaderPid = lifecycle.leader?.pid
        leaderStartTime = lifecycle.leader?.startTimeMicroseconds
        exitCode = lifecycle.exitCode
        terminationSignal = lifecycle.terminationSignal
        stopRequested = lifecycle.stopWasRequested
        failureReason = lifecycle.failureReason
        workingDirectory = run.workingDirectory
        columns = run.size.columns
        rows = run.size.rows
        cliVersion = run.cliVersion
        providerSessionRef = run.providerSessionRef?.stored
        resumedRef = run.resumed?.stored
        recordingState = run.recording.state.rawValue
        recordedBytes = run.recording.recordedBytes
        lostBytes = run.recording.lostBytes
        recordingProblem = run.recording.problem
        recordingChangedAt = run.recording.changedAt
    }

    func run() throws -> Run {
        let table = Self.databaseTableName
        var run = Run(
            id: try entityID(id, in: table), sessionID: try entityID(sessionId, in: table), startedAt: startedAt,
            workingDirectory: workingDirectory, size: TerminalSize(columns: columns, rows: rows))
        let leader = leaderPid.map { ProcessIdentity(pid: $0, startTimeMicroseconds: leaderStartTime ?? 0) }
        do {
            run.lifecycle = try RunLifecycle(
                restoring: try value(state, in: table), leader: leader, exitCode: exitCode,
                terminationSignal: terminationSignal, stopWasRequested: stopRequested, failureReason: failureReason)
        } catch let error as RunLifecycle.InvalidRecord {
            throw InvalidRow(table: table, reason: "fields do not fit the state \(error.state)")
        }
        run.endedAt = endedAt
        run.leader = leader
        run.cliVersion = cliVersion
        run.providerSessionRef = ProviderSessionRef(stored: providerSessionRef)
        run.resumed = ProviderSessionRef(stored: resumedRef)
        run.recording = RunRecording(
            state: try value(recordingState, in: table), recordedBytes: recordedBytes, lostBytes: lostBytes,
            problem: recordingProblem, changedAt: recordingChangedAt)
        return run
    }
}

struct EventRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "sessionEvent"
    var id: String
    var sessionId: String
    var runId: String?
    var sequence: Int64
    var kind: String
    var occurredAt: Date
    var receivedAt: Date
    var source: String
    var confidence: String
    var metadata: String

    init(_ event: SessionEvent) {
        id = event.id.description
        sessionId = event.sessionID.description
        runId = event.runID?.description
        sequence = event.sequence
        kind = event.kind.rawValue
        occurredAt = event.occurredAt
        receivedAt = event.receivedAt
        source = event.source.rawValue
        confidence = event.confidence.rawValue
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        metadata = (try? encoder.encode(event.metadata)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    func event() throws -> SessionEvent {
        let table = Self.databaseTableName
        let fields: [String: String]
        do {
            fields = try JSONDecoder().decode([String: String].self, from: Data(metadata.utf8))
        } catch {
            throw InvalidRow(table: table, reason: "metadata")
        }
        return SessionEvent(
            id: try entityID(id, in: table), sessionID: try entityID(sessionId, in: table),
            runID: try runId.map { try entityID($0, in: table) }, sequence: sequence, kind: try value(kind, in: table),
            occurredAt: occurredAt, receivedAt: receivedAt, source: try value(source, in: table),
            confidence: try value(confidence, in: table), metadata: fields)
    }
}

struct SegmentRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "transcriptSegment"
    var runId: String
    var sessionId: String
    var segmentIndex: Int
    var formatVersion: Int
    var firstOffset: Int64
    var outputBytes: Int64
    var storedBytes: Int64
    var isClosed: Bool
    var isCompressed: Bool
    var startedAt: Date

    init(_ segment: TranscriptSegment) {
        runId = segment.run.run.description
        sessionId = segment.run.session.description
        segmentIndex = segment.index
        formatVersion = segment.formatVersion
        firstOffset = segment.firstOffset
        outputBytes = segment.outputBytes
        storedBytes = segment.storedBytes
        isClosed = segment.isClosed
        isCompressed = segment.isCompressed
        startedAt = segment.startedAt
    }

    func segment() throws -> TranscriptSegment {
        let table = Self.databaseTableName
        return TranscriptSegment(
            run: RunIdentity(session: try entityID(sessionId, in: table), run: try entityID(runId, in: table)),
            index: segmentIndex, formatVersion: formatVersion, firstOffset: firstOffset, outputBytes: outputBytes,
            storedBytes: storedBytes, isClosed: isClosed, isCompressed: isCompressed, startedAt: startedAt)
    }
}

struct ProjectViewRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "projectView"
    var projectId: String
    var activeSessionId: String?
    var secondarySessionId: String?
    var isSplitOpen: Bool

    init(_ view: ProjectView) {
        projectId = view.projectID.description
        activeSessionId = view.activeSession?.description
        secondarySessionId = view.secondarySession?.description
        isSplitOpen = view.isSplitOpen
    }

    func view() throws -> ProjectView {
        ProjectView(
            projectID: try entityID(projectId, in: Self.databaseTableName),
            activeSession: activeSessionId.flatMap(SessionID.init),
            secondarySession: secondarySessionId.flatMap(SessionID.init),
            isSplitOpen: isSplitOpen)
    }
}

struct SettingRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "setting"
    var key: String
    var value: String
}

struct NoteRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "sessionNote"
    var id: String
    var sessionId: String
    var runId: String?
    var taskSequence: Int64?
    var eventSequence: Int64?
    var text: String
    var createdAt: Date
    var updatedAt: Date

    init(_ note: SessionNote) {
        id = note.id.description
        sessionId = note.sessionID.description
        runId = note.runID?.description
        taskSequence = note.taskSequence
        eventSequence = note.eventSequence
        text = note.text
        createdAt = note.createdAt
        updatedAt = note.updatedAt
    }

    func note() throws -> SessionNote {
        let table = Self.databaseTableName
        return SessionNote(
            id: try entityID(id, in: table), sessionID: try entityID(sessionId, in: table),
            runID: try runId.map { try entityID($0, in: table) }, taskSequence: taskSequence,
            eventSequence: eventSequence, text: text, createdAt: createdAt, updatedAt: updatedAt)
    }
}
