import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// Sessions, runs, events and recordings saved and restored (phase 05):
/// fixture runs only, a database and recordings in a temporary directory,
/// never the user's data and never a login shell.
@MainActor
@Suite(.serialized)
final class PersistenceTests {
    private let root: URL
    private let paths: AppPaths
    private let projectFolder: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-persistence-\(UUID().uuidString)", directoryHint: .isDirectory)
        paths = AppPaths(root: root.appending(path: "data"), caches: root.appending(path: "caches"))
        // A space and Cyrillic in the project's folder.
        projectFolder = root.appending(path: "Проекты/my project", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// A launch of the app on the test data: the SQLite store and the
    /// recordings in `root`; no login shell (the fixtures need none).
    private func launch() throws -> AppModel {
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
            store: try SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths)
        model.shell.isWindowOpen = true
        return model
    }

    @discardableResult
    private func fixture(
        _ model: AppModel, _ title: String, in project: ProjectID, provider: SessionProvider = .shell,
        script: String = "silent.sh"
    ) throws -> SessionItem {
        let folder = projectFolder.path
        return try model.addResolvedSession(title: title, in: project, provider: provider) { run in
            ResolvedLaunch(
                executable: "/bin/zsh", arguments: ["-f", FixturePaths.fixture(script)], workingDirectory: folder,
                environment: FixtureLaunch.environment(for: run))
        }
    }

    private func waitForOutput(_ model: AppModel, _ item: SessionItem, _ text: String) async throws {
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(await eventually { terminal.text.contains(text) }, "no \(text)")
    }

    private func end(_ model: AppModel, _ item: SessionItem) async {
        model.runtime.write(Array("bye\r".utf8), to: item.run)
        #expect(await eventually(.seconds(10)) { !item.isLive && item.recorder == nil })
    }

    /// 05.8: titles, folders, tabs, the selected sessions, the split, the
    /// panels and the provider reference come back; nothing starts.
    @Test func aRestartRestoresTheListAndContextWithoutStartingAnything() async throws {
        let first = try launch()
        await first.loadProjects()
        let project = first.addProject(directory: projectFolder.path).id
        let shell = try fixture(first, "Shell one", in: project)
        let agent = try fixture(first, "Claude two", in: project, provider: .claude)
        let closed = try fixture(first, "Closed three", in: project)
        let archived = first.addRecord(title: "Archived", provider: .codex, in: project, visibility: .archived)
        agent.providerSessionRef = ProviderSessionRef(provider: .claude, value: "4f3c2a10-0000-4000-8000-0000000000aa")
        first.rename(shell, to: "Мой шелл ✳")
        first.activate(agent)
        first.showInSecondPane(shell)
        first.closeTab(closed)
        first.shell.sidebarWidth = 300
        first.shell.sidePanelWidth = 333
        first.shell.splitFraction = 0.4
        for item in [shell, agent, closed] { try await waitForOutput(first, item, "SILENT-READY") }
        for item in [shell, agent, closed] { await end(first, item) }
        await first.finishSavingForQuit()

        let second = try launch()
        await second.loadProjects()
        #expect(second.runtime.liveRuns.isEmpty)
        #expect(second.runsStarted == 0, "a restart never starts a run")
        #expect(second.selectedProjectID == project)
        #expect(second.sessions.map(\.title) == ["Мой шелл ✳", "Claude two", "Closed three", "Archived"])
        #expect(second.sessions.map(\.visibility) == [.visible, .visible, .hidden, .archived])
        #expect(second.sessions.allSatisfy { $0.workingDirectory == projectFolder.path })
        #expect(second.activeSession?.title == "Claude two")
        #expect(second.isSplitOpen)
        #expect(second.secondarySession?.title == "Мой шелл ✳")
        #expect(second.shell.sidebarWidth == 300)
        #expect(second.shell.sidePanelWidth == 333)
        #expect(second.shell.splitFraction == 0.4)
        let restoredAgent = try #require(second.session(agent.id))
        #expect(restoredAgent.providerSessionRef == agent.providerSessionRef)
        #expect(restoredAgent.isFromEarlierLaunch)
        #expect(restoredAgent.lifecycle.state == .exited)
        #expect(restoredAgent.indicator == .ended)
        #expect(restoredAgent.recording.state == .complete)
        #expect(restoredAgent.recording.recordedBytes > 0)
        #expect(second.surface(for: restoredAgent) == nil, "no terminal: the history replays the recording")
        #expect(second.session(archived?.id)?.isFromEarlierLaunch == true)
        #expect(second.canResume(restoredAgent))
        #expect(!second.canResume(try #require(second.session(shell.id))), "a shell has no conversation")
    }

    /// 05.8, 05.10: a run that was live when the app ended is interrupted
    /// after the restart, never running by its old PID; its recording is
    /// reconciled and shows what was written.
    @Test func aRunLiveWhenTheAppEndedIsInterruptedAfterARestart() async throws {
        let first = try launch()
        await first.loadProjects()
        let project = first.addProject(directory: projectFolder.path).id
        let item = try fixture(first, "Crashed", in: project)
        try await waitForOutput(first, item, "SILENT-READY")
        // The start reached the log: nothing of the first launch is on its
        // way when the second one reads the database.
        #expect(await eventually { item.startedAt != nil })
        item.recorder?.flushNow()
        await first.persistence.flush()
        // The first launch "crashes": its state stays as saved while it ran.

        let second = try launch()
        await second.loadProjects()
        let restored = try #require(second.session(item.id))
        #expect(restored.lifecycle.state == .unknown)
        #expect(restored.wasLostAtRestart)
        #expect(restored.stateDescription.contains("interrupted"))
        #expect(!restored.isLive)
        #expect(second.runtime.liveRuns.isEmpty)
        #expect(restored.recording.state == .interrupted)
        // The reconciliation reads the files off the main actor.
        #expect(await eventually { restored.recording.recordedBytes > 0 })
        await second.persistence.flush()
        let events = try await second.persistence.store.events(of: item.id, after: nil, limit: 50)
        #expect(events.contains { $0.kind == .runInterrupted && $0.metadata["reason"] != nil })

        let history = second.history(for: restored)
        await second.loadHistory(history, of: restored)
        #expect(history.text.contains("SILENT-READY"))
        await first.stopAll(mode: .forced(.standard))
    }

    /// 05.7: the history of an ended run is its recording, read-only, and its
    /// opening is logged; a resume is a new run with the provider's resume.
    @Test func historyIsTheRecordingAndResumeIsANewRun() async throws {
        let first = try launch()
        await first.loadProjects()
        let project = first.addProject(directory: projectFolder.path).id
        let agent = try fixture(first, "Agent", in: project, provider: .claude, script: "ansi-colors.sh")
        agent.providerSessionRef = ProviderSessionRef(provider: .claude, value: "4f3c2a10-0000-4000-8000-0000000000bb")
        try await waitForOutput(first, agent, "ANSI-READY")
        let live = try #require(first.runtime.terminal(for: agent.run)).text
        await end(first, agent)
        await first.finishSavingForQuit()

        let second = try launch()
        await second.loadProjects()
        let restored = try #require(second.session(agent.id))
        let history = second.history(for: restored)
        await second.loadHistory(history, of: restored)
        #expect(history.text.contains("ANSI-READY"))
        #expect(history.text.hasPrefix(live.prefix(200)))
        let oldRun = restored.run

        // The resume goes to the launch profile: there is no login shell in
        // this test, so the launch fails, but the run is a new one, asked for
        // as a resume, and nothing else started.
        second.startNewRun(restored, resuming: true)
        #expect(restored.run != oldRun)
        #expect(restored.run.session == restored.id)
        #expect(restored.resumed == agent.providerSessionRef)
        #expect(second.request(for: restored, resume: restored.resumed).resume == agent.providerSessionRef)
        #expect(await eventually { restored.problem != nil })
        #expect(second.histories[restored.id] == nil)
        await second.persistence.flush()
        let events = try await second.persistence.store.events(of: agent.id, after: nil, limit: 50)
        let kinds = events.map(\.kind)
        #expect(kinds.contains(.historyOpened))
        #expect(kinds.contains(.providerResumed))
        #expect(kinds.firstIndex(of: .runStarted)! < kinds.firstIndex(of: .runExited)!)
        let runs = try await second.persistence.store.runs(of: agent.id)
        #expect(runs.map(\.id) == [oldRun.run, restored.run.run])
        #expect(runs.last?.resumed == agent.providerSessionRef)
    }

    /// 05.4: agent events reach the log with their source; the provider
    /// reference follows the newest the agent reports (Claude after `/clear`).
    @Test func agentEventsAreLoggedAndTheReferenceFollowsClear() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let agent = try fixture(model, "Claude", in: project, provider: .claude)
        try await waitForOutput(model, agent, "SILENT-READY")
        let launched = ProviderSessionRef(provider: .claude, value: "aaaaaaaa-0000-4000-8000-000000000001")
        agent.providerSessionRef = launched
        func hook(_ event: String, _ fields: [String: String]) {
            model.receiveHook(
                HookMessage(
                    id: UUID(), run: agent.run, provider: .claude, event: event, sentAt: .now, fields: fields))
        }
        hook("SessionStart", ["session_id": launched.value, "source": "startup"])
        hook("UserPromptSubmit", ["session_id": launched.value])
        let cleared = "bbbbbbbb-0000-4000-8000-000000000002"
        hook("SessionStart", ["session_id": cleared, "source": "clear"])
        #expect(agent.providerSessionRef?.value == cleared)
        // The old session's end, delivered late, does not take the reference back.
        hook("SessionEnd", ["session_id": launched.value, "reason": "clear"])
        #expect(agent.providerSessionRef?.value == cleared)
        await end(model, agent)
        await model.finishSavingForQuit()

        let events = try await model.persistence.store.events(of: agent.id, after: nil, limit: 50)
        let hooks = events.filter { $0.source == .providerHook }
        #expect(
            hooks.map { $0.metadata["event"] ?? $0.kind.rawValue }.prefix(3) == [
                "SessionStart", "UserPromptSubmit", "SessionStart",
            ])
        let change = try #require(events.first { $0.kind == .providerSessionChanged })
        #expect(change.metadata["previous"] == launched.value)
        #expect(change.metadata["providerSession"] == cleared)
        #expect(events.map(\.sequence) == Array(1...Int64(events.count)), "one order, no gaps")
        let saved = try await model.persistence.store.savedState()
        #expect(saved.sessions.first { $0.id == agent.id }?.providerSessionRef?.value == cleared)
        #expect(saved.latestRuns[agent.id]?.providerSessionRef?.value == cleared)
    }

    /// 05.10: a recording the app may not write is shown, and the run goes on.
    @Test func aRecordingThatCannotBeWrittenIsShownAndTheRunGoesOn() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        try FileManager.default.createDirectory(at: paths.transcripts, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: paths.transcripts.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: paths.transcripts.path)
        }
        let item = try fixture(model, "Denied", in: project)
        try await waitForOutput(model, item, "SILENT-READY")
        #expect(await eventually { item.recording.state == .failed })
        #expect(model.persistence.problem?.contains("The terminal recording stopped") == true)
        #expect(item.lifecycle.state == .running, "the run is not affected")
        await end(model, item)
        #expect(item.recording.state == .failed)
        #expect(item.recording.lostBytes > 0)
    }

    /// "Delete Session…" deletes its rows and its recording, nothing else.
    @Test func deletingASessionDeletesItsRecording() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let item = try fixture(model, "Doomed", in: project)
        try await waitForOutput(model, item, "SILENT-READY")
        await end(model, item)
        await model.persistence.flush()
        let directory = paths.transcripts.appending(path: item.id.description)
        #expect(FileManager.default.fileExists(atPath: directory.path))
        #expect(model.persistence.recordingBytes(of: item.id) > 0)

        #expect(model.delete(item))
        await model.persistence.flush()
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        #expect(try await model.persistence.store.savedState().sessions.isEmpty)
        #expect(FileManager.default.fileExists(atPath: projectFolder.path), "the project folder stays")
    }

    /// The total limit removes the oldest finished recording first and
    /// never a run that still records; the run says its recording was removed.
    @Test func theTotalLimitRemovesTheOldestFinishedRecording() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let old = try fixture(model, "Old", in: project)
        try await waitForOutput(model, old, "SILENT-READY")
        await end(model, old)
        let live = try fixture(model, "Live", in: project)
        try await waitForOutput(model, live, "SILENT-READY")
        live.recorder?.flushNow()
        await model.persistence.flush()

        model.persistence.policy.totalLimitBytes = 1
        model.persistence.enforceTotalLimit { run, date in model.recordingRemoved(run, at: date) }
        await model.persistence.flush()
        #expect(old.recording.state == .removedByLimit)
        #expect(!FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: old.run).path))
        #expect(live.recording.state == .recording)
        #expect(FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: live.run).path))
        await model.stopAll(mode: .forced(.standard))
    }

    /// P-A at launch: 50 projects and 1000 saved sessions restore without a
    /// terminal or a process, and the popup's search over them is fast.
    @Test func aThousandSavedSessionsRestoreAndSearch() async throws {
        let store = try SQLiteSessionStore(url: paths.metadataDatabase)
        try await StoreSeed.fill(store, projects: 50, sessionsPerProject: 20, root: projectFolder.path)
        let model = try launch()
        let clock = ContinuousClock()
        let start = clock.now
        await model.loadProjects()
        let restore = clock.now - start
        #expect(model.sessions.count == 1000)
        #expect(model.runtime.liveRuns.isEmpty)
        #expect(model.runtime.renderingTerminalCount == 0)
        #expect(model.histories.isEmpty, "no history is replayed until a session is shown")

        let names = Dictionary(model.projects.projects.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        var durations: [Duration] = []
        var found = 0
        for query in ["✳ work", "Task 7-1", "codex", "project-4", "Project 42", "claude 3-", "nothing-like-this"] {
            let begin = clock.now
            found =
                model.sessions.filter {
                    SessionSearch.matches(
                        SessionSearchFields(
                            title: $0.title, provider: $0.provider, workingDirectory: $0.workingDirectory,
                            projectName: names[$0.projectID] ?? ""), query: query)
                }.count
            durations.append(clock.now - begin)
        }
        #expect(found == 0)
        print("STORE-1000 app: restore \(restore), searches \(durations)")
        #expect(restore < .seconds(3))
        #expect(durations.allSatisfy { $0 < .milliseconds(100) })
    }
}
