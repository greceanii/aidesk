import AIDeskCore
import AIDeskTestSupport
import Foundation
import GRDB
import Testing

@testable import AIDeskStore

/// Saving and reading every entity of `metadata.sqlite` (05.2–05.4, 05.11).
@Suite final class SQLiteSessionStoreTests {
    private let base: URL
    private let url: URL
    private let ids = SequentialIDSource()
    private let time = ManualTimeSource()

    init() throws {
        base = try FixturePaths.makeTemporaryDirectory(named: "session store")
        url = base.appending(path: "metadata.sqlite")
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    /// A project with a workspace, a session with two runs, and events.
    private struct Sample {
        var project: Project
        var workspace: Workspace
        var session: Session
        var firstRun: Run
        var secondRun: Run
    }

    private func sample(name: String = "AI Radar", path: String = "/Users/someone/Sites/Проект ✳ с пробелом") -> Sample
    {
        let created = time.now().wall
        let project = Project(
            id: ids.makeID(), name: name, rootPath: path, group: "Клиенты", isFavorite: true, sortOrder: 2,
            createdAt: created, lastOpenedAt: created.addingTimeInterval(5.125))
        let workspace = Workspace(id: ids.makeID(), projectID: project.id, kind: .shared, workingDirectory: path)
        var session = Session(
            id: ids.makeID(), projectID: project.id, workspaceID: workspace.id, provider: .claude, title: "Claude Code",
            createdAt: created)
        session.observeTerminalTitle("MR 2370 — ревью")
        session.rename(to: "Review ✳")
        session.presentation = SessionPresentation(visibility: .hidden, isUnread: true)
        session.providerSessionRef = ProviderSessionRef(
            provider: .claude, value: "4f3c2a10-0000-4000-8000-000000000001")
        session.lastOutputAt = created.addingTimeInterval(30.5)
        session.lastInteractionAt = created.addingTimeInterval(20.25)
        var first = Run(
            id: ids.makeID(), sessionID: session.id, startedAt: created.addingTimeInterval(1), workingDirectory: path,
            size: TerminalSize(columns: 120, rows: 40))
        try? first.lifecycle.apply(.launchRequested)
        try? first.lifecycle.apply(.started(ProcessIdentity(pid: 4242, startTimeMicroseconds: 1_800_000_001_000_000)))
        try? first.lifecycle.apply(.exited(code: 0))
        first.leader = first.lifecycle.leader
        first.endedAt = created.addingTimeInterval(60)
        first.providerSessionRef = session.providerSessionRef
        first.recording = RunRecording(state: .complete, recordedBytes: 1024, changedAt: first.endedAt)
        var second = Run(
            id: ids.makeID(), sessionID: session.id, startedAt: created.addingTimeInterval(120), workingDirectory: path,
            size: TerminalSize(columns: 100, rows: 30))
        try? second.lifecycle.apply(.launchRequested)
        second.resumed = session.providerSessionRef
        second.providerSessionRef = session.providerSessionRef
        second.recording = RunRecording(state: .recording)
        return Sample(project: project, workspace: workspace, session: session, firstRun: first, secondRun: second)
    }

    private func save(_ sample: Sample, in store: SQLiteSessionStore) async throws {
        try await store.save(sample.project)
        try await store.save(sample.workspace)
        try await store.save(sample.session)
        try await store.save(sample.firstRun)
        try await store.save(sample.secondRun)
    }

    private func event(
        _ session: SessionID, _ sequence: Int64, _ kind: SessionEvent.Kind = .runStarted, run: RunID? = nil
    ) -> SessionEvent {
        SessionEvent(
            id: ids.makeID(), sessionID: session, runID: run, sequence: sequence, kind: kind,
            occurredAt: time.now().wall.addingTimeInterval(Double(sequence)), receivedAt: time.now().wall,
            source: .providerHook, confidence: .confirmed,
            metadata: ["event": "SessionStart", "providerSession": "абв-✳"])
    }

    /// A layout saved before phase 15 has no Attention height: it still
    /// loads, with the default height.
    @Test func aLayoutWithoutTheAttentionHeightLoads() throws {
        let json =
            #"{"isSidebarVisible":true,"sidebarWidth":300,"isSidePanelVisible":false,"#
            + #""isSidePanelVisibleInSplit":false,"sidePanelWidth":280,"splitFraction":0.5}"#
        let layout = try JSONDecoder().decode(WindowLayout.self, from: Data(json.utf8))
        #expect(layout.sidebarWidth == 300 && layout.sidePanelWidth == 280 && !layout.isSidePanelVisible)
        #expect(layout.attentionHeight == 200)
    }

    @Test func everyEntityRoundTripsWithUnicodeAndLongPaths() async throws {
        let store = try SQLiteSessionStore(url: url)
        let long = "/Users/someone/" + String(repeating: "очень длинная папка/", count: 12) + "проект"
        let item = sample(path: long)
        try await save(item, in: store)
        let layout = WindowLayout(
            isSidebarVisible: false, sidebarWidth: 312.5, attentionHeight: 260, isSidePanelVisible: true,
            isSidePanelVisibleInSplit: true, sidePanelWidth: 300, splitFraction: 0.375)
        try await store.save(layout)
        let view = ProjectView(
            projectID: item.project.id, activeSession: item.session.id, secondarySession: nil, isSplitOpen: true)
        try await store.save(view)
        try await store.append([event(item.session.id, 1, run: item.firstRun.id), event(item.session.id, 2)])

        let reopened = try SQLiteSessionStore(url: url)
        let saved = try await reopened.savedState()
        #expect(saved.projects == [item.project])
        #expect(saved.workspaces == [item.workspace])
        #expect(saved.sessions == [item.session])
        #expect(saved.sessions.first?.agentStatus == .unknown)
        #expect(saved.latestRuns[item.session.id] == item.secondRun)
        #expect(saved.lastEventSequences[item.session.id] == 2)
        #expect(saved.layout == layout)
        #expect(saved.projectViews == [view])
        #expect(try await reopened.runs(of: item.session.id) == [item.firstRun, item.secondRun])
        #expect(try await reopened.events(of: item.session.id, after: nil, limit: 10).map(\.sequence) == [1, 2])
        #expect(
            try await reopened.events(of: item.session.id, after: 1, limit: 10).first?.metadata["providerSession"]
                == "абв-✳")
    }

    /// No environment, input or output is in the database: only the columns
    /// of the schema, which hold names, paths, states and counts.
    @Test func theSchemaHasNoPlaceForEnvironmentOrOutput() async throws {
        let store = try SQLiteSessionStore(url: url)
        let columns = try await store.pool.read { db in
            try ["project", "workspace", "session", "run", "sessionEvent", "transcriptSegment"].flatMap { table in
                try db.columns(in: table).map(\.name)
            }
        }
        for forbidden in ["environment", "env", "stdin", "input", "output", "arguments", "prompt"] {
            #expect(!columns.contains { $0.lowercased() == forbidden }, "\(forbidden)")
        }
    }

    /// The events of one batch are written together or not at all; a
    /// sequence is never written twice.
    /// 05.9: dates are stored in UTC with milliseconds, whatever the Mac's
    /// time zone (Europe/Chisinau, UTC+3, on the target Mac).
    @Test func datesAreStoredInUTC() async throws {
        let store = try SQLiteSessionStore(url: url)
        // 1 800 000 000 s after 1970 is 15 January 2027, 08:00 UTC.
        let project = Project(
            id: ids.makeID(), name: "p", rootPath: "/p", createdAt: Date(timeIntervalSince1970: 1_800_000_000.25))
        try await store.save(project)
        let raw = try await store.pool.read { db in try String.fetchOne(db, sql: "SELECT createdAt FROM project") }
        #expect(raw == "2027-01-15 08:00:00.250")
        #expect(try await store.projects().first?.createdAt == project.createdAt)
    }

    @Test func eventsAreAppendedInOneTransaction() async throws {
        let store = try SQLiteSessionStore(url: url)
        let item = sample()
        try await save(item, in: store)
        try await store.append([event(item.session.id, 1), event(item.session.id, 2)])
        await #expect(throws: (any Error).self) {
            try await store.append([self.event(item.session.id, 3), self.event(item.session.id, 2)])
        }
        #expect(try await store.events(of: item.session.id, after: nil, limit: 10).map(\.sequence) == [1, 2])
        #expect(try await store.events(of: item.session.id, after: 0, limit: 1).map(\.sequence) == [1])
    }

    @Test func deletingASessionOrAProjectRemovesWhatBelongsToIt() async throws {
        let store = try SQLiteSessionStore(url: url)
        let one = sample(name: "one", path: "/one")
        let two = sample(name: "two", path: "/two")
        try await save(one, in: store)
        try await save(two, in: store)
        try await store.append([event(one.session.id, 1)])
        try await store.save(
            TranscriptSegment(run: one.firstRun.identity, index: 1, firstOffset: 0, outputBytes: 10, startedAt: .now))

        try await store.deleteSession(one.session.id)
        #expect(try await store.runs(of: one.session.id).isEmpty)
        #expect(try await store.events(of: one.session.id, after: nil, limit: 10).isEmpty)
        #expect(try await store.segments(of: one.firstRun.identity).isEmpty)
        #expect(try await store.sessions(of: one.project.id).isEmpty)

        try await store.deleteProject(two.project.id)
        let saved = try await store.savedState()
        #expect(saved.projects.map(\.name) == ["one"])
        #expect(saved.sessions.isEmpty)
        #expect(saved.workspaces.map(\.projectID) == [one.project.id])
    }

    /// The second beta day (F13): the attention queue is a setting, read
    /// back with the state; an item of a session deleted since is left out.
    @Test func theAttentionQueueRoundTripsAndForgetsDeletedSessions() async throws {
        let store = try SQLiteSessionStore(url: url)
        let one = sample(name: "one", path: "/one")
        let two = sample(name: "two", path: "/two")
        try await save(one, in: store)
        try await save(two, in: store)
        #expect(try await store.savedState().attention.isEmpty)
        let since = Date(timeIntervalSince1970: 1_800_000_000.25)
        let queue = [
            SavedAttention(session: one.session.id, reason: .taskCompleted, since: since, marked: false),
            SavedAttention(
                session: two.session.id, reason: .userMark, since: since.addingTimeInterval(1), marked: true),
        ]
        try await store.save(queue)
        let reopened = try SQLiteSessionStore(url: url)
        #expect(try await reopened.savedState().attention == queue)
        try await reopened.deleteSession(one.session.id)
        #expect(try await reopened.savedState().attention == [queue[1]])
        // No new migration: an earlier AIDesk reads the same database.
        #expect(try reopened.appliedMigrations() == StoreMigrations.names)
    }

    /// Phase 16, F17: a setting too; a deleted session leaves the saved order.
    @Test func theTabOrderOutlivesARestart() async throws {
        let store = try SQLiteSessionStore(url: url)
        let item = sample()
        try await store.save(item.project)
        try await store.save(item.workspace)
        let other = Session(
            id: ids.makeID(), projectID: item.project.id, workspaceID: item.workspace.id, provider: .shell,
            title: "Shell", createdAt: item.session.createdAt)
        try await store.save([item.session, other])
        let order = [SavedTabOrder(project: item.project.id, sessions: [other.id, item.session.id])]
        try await store.save(order)
        let reopened = try SQLiteSessionStore(url: url)
        #expect(try await reopened.savedState().tabOrder == order)
        try await reopened.deleteSession(other.id)
        #expect(
            try await reopened.savedState().tabOrder == [
                SavedTabOrder(project: item.project.id, sessions: [item.session.id])
            ])
        // No new migration: an earlier AIDesk reads the same database.
        #expect(try reopened.appliedMigrations() == StoreMigrations.names)
    }

    /// Phase 21: the tab groups (F29), the notification history (F28) and
    /// the Markdown view modes (F32) are settings too; no migration.
    @Test func groupsNoticesAndMarkdownModesOutliveARestart() async throws {
        let store = try SQLiteSessionStore(url: url)
        let item = sample()
        try await store.save(item.project)
        try await store.save(item.workspace)
        let other = Session(
            id: ids.makeID(), projectID: item.project.id, workspaceID: item.workspace.id, provider: .shell,
            title: "Shell", createdAt: item.session.createdAt)
        try await store.save([item.session, other])
        let group = TabGroup(id: ids.makeID(), name: "API", color: .teal, isCollapsed: true)
        let groups = [SavedTabGroup(project: item.project.id, group: group, sessions: [item.session.id, other.id])]
        let notices = (0..<25).map { index in
            SavedNotice(
                session: item.session.id, title: "Claude Code needs permission", sessionTitle: "Fix \(index)",
                project: "shop", date: Date(timeIntervalSince1970: 1_800_000_000 - Double(index)))
        }
        let modes = [SavedMarkdownMode(path: "/p/README.md", mode: .preview)]
        try await store.save(groups)
        try await store.save(notices)
        try await store.save(modes)
        let reopened = try SQLiteSessionStore(url: url)
        let state = try await reopened.savedState()
        #expect(state.tabGroups == groups)
        #expect(state.notices == Array(notices.prefix(20)))
        #expect(state.markdownModes == modes)
        // A deleted session leaves its group; a group with no tab left is gone.
        try await reopened.deleteSession(other.id)
        #expect(
            try await reopened.savedState().tabGroups == [
                SavedTabGroup(project: item.project.id, group: group, sessions: [item.session.id])
            ])
        try await reopened.deleteSession(item.session.id)
        #expect(try await reopened.savedState().tabGroups.isEmpty)
        // The history keeps what the notification showed, also of a deleted session.
        #expect(try await reopened.savedState().notices.count == 20)
        #expect(try reopened.appliedMigrations() == StoreMigrations.names)
    }

    @Test func aBackupIsAConsistentCopy() async throws {
        let store = try SQLiteSessionStore(url: url)
        let item = sample()
        try await save(item, in: store)
        let copy = base.appending(path: "backup.sqlite")
        try store.backup(to: copy)
        try await store.save(Project(id: ids.makeID(), name: "after", rootPath: "/after", createdAt: .now))
        let restored = try SQLiteSessionStore(url: copy)
        #expect(try await restored.projects() == [item.project])
        #expect(try await restored.runs(of: item.session.id).count == 2)
    }

    /// The recording index: what the total limit may remove is finished runs
    /// only, oldest end first; a removed recording says so.
    @Test func recordingIndexAndTheRemovableRuns() async throws {
        let store = try SQLiteSessionStore(url: url)
        let item = sample()
        try await save(item, in: store)
        for run in [item.firstRun, item.secondRun] {
            for index in 1...2 {
                try await store.save(
                    TranscriptSegment(
                        run: run.identity, index: index, firstOffset: Int64(index - 1) * 100, outputBytes: 100,
                        storedBytes: 40, isClosed: true, isCompressed: true, startedAt: run.startedAt))
            }
        }
        #expect(try await store.segments(of: item.firstRun.identity).map(\.index) == [1, 2])
        #expect(try await store.recordingsStoredBytes() == 160)
        // The second run still records: never removable.
        let removable = try await store.removableRecordings()
        #expect(removable.map(\.run) == [item.firstRun.identity])
        #expect(removable.map(\.storedBytes) == [80])
        #expect(removable.map(\.finishedAt) == [item.firstRun.endedAt])

        let problem = RunRecording.removedByAgeProblem(days: 90)
        try await store.markRecordingRemoved(item.firstRun.identity, at: time.now().wall, problem: problem)
        let run = try #require(try await store.runs(of: item.session.id).first)
        #expect(run.recording.state == .removedByLimit)
        #expect(run.recording.problem == problem)
        #expect(run.recording.removalReason == .age)
        #expect(try await store.segments(of: item.firstRun.identity).isEmpty)
        #expect(try await store.removableRecordings().isEmpty)
    }

    /// A run lost when the app ended has no end: its age counts from when
    /// the next launch changed its recording, never from nothing (phase 11).
    @Test func aRunWithoutAnEndIsAgedFromItsRecordingsChange() async throws {
        let store = try SQLiteSessionStore(url: url)
        var item = sample()
        let found = time.now().wall.addingTimeInterval(86_400)
        item.firstRun.endedAt = nil
        item.firstRun.recording = RunRecording(state: .interrupted, recordedBytes: 10, changedAt: found)
        try await save(item, in: store)
        try await store.save(
            TranscriptSegment(
                run: item.firstRun.identity, index: 1, firstOffset: 0, outputBytes: 10, storedBytes: 10,
                isClosed: true, isCompressed: true, startedAt: item.firstRun.startedAt))
        let removable = try await store.removableRecordings()
        #expect(removable.map(\.finishedAt) == [found])
    }

    /// The test database of `PERFORMANCE.md` P-A: 50 projects, 1000 sessions
    /// with runs and events; the launch reads metadata only.
    @Test func aThousandSessionsAreReadAtOnce() async throws {
        let store = try SQLiteSessionStore(url: url)
        let seeded = try await StoreSeed.fill(store, projects: 50, sessionsPerProject: 20, ids: ids, time: time)
        let clock = ContinuousClock()
        let start = clock.now
        let saved = try await store.savedState()
        let elapsed = clock.now - start
        #expect(saved.projects.count == 50)
        #expect(saved.sessions.count == 1000)
        #expect(saved.latestRuns.count == 1000)
        #expect(saved.lastEventSequences.values.allSatisfy { $0 == Int64(seeded.eventsPerSession) })
        print("STORE-1000: savedState of 1000 sessions in \(elapsed)")
        #expect(elapsed < .seconds(2))
    }
}
