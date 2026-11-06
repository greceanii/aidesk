import AIDeskCore
import AIDeskStore
import AppKit
import Foundation
import SwiftUI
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
    /// - Parameter store: a store over the same database (a launch that crashes).
    /// - Parameter time: an injected clock (the age limit, phase 11).
    private func launch(store: (any SessionStore)? = nil, time: (any TimeSource)? = nil) throws -> AppModel {
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
            store: try store ?? SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths,
            time: time ?? SystemTimeSource())
        model.shell.isWindowOpen = true
        return model
    }

    /// A launch whose writes stop at `CrashableStore.crash()`.
    private func crashableLaunch() throws -> (AppModel, CrashableStore) {
        let store = CrashableStore(try SQLiteSessionStore(url: paths.metadataDatabase))
        return (try launch(store: store), store)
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

    /// 09 (the soak and `perf-scale.sh e --cycle-end archive`: 40 archived
    /// sessions kept 40 terminals, +6 MB each): a finished run whose session
    /// left the tab row releases its terminal once its output is recorded in
    /// full; the session then shows its history from the recording, as after
    /// a restart. Not recorded in full, or still with a tab, it keeps it.
    @Test func aFinishedSessionOffTheTabRowReleasesItsTerminal() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let archived = try fixture(model, "Archived", in: project)
        let closed = try fixture(model, "Closed", in: project)
        let kept = try fixture(model, "Kept", in: project)
        let hiddenLive = try fixture(model, "Hidden while live", in: project)
        for item in [archived, closed, kept, hiddenLive] { try await waitForOutput(model, item, "SILENT-READY") }
        model.closeTab(hiddenLive)
        for item in [archived, closed, kept, hiddenLive] { await end(model, item) }
        #expect(archived.recording.state == .complete)
        #expect(model.archive(archived))
        model.closeTab(closed)
        // Released: no terminal, the history from the recording instead.
        #expect(model.runtime.terminal(for: archived.run) == nil)
        #expect(model.runtime.terminal(for: closed.run) == nil)
        #expect(await eventually { model.runtime.terminal(for: hiddenLive.run) == nil }, "ended without a tab")
        #expect(model.runtime.terminal(for: kept.run) != nil, "a finished session with a tab keeps its terminal")
        #expect(model.showsHistory(of: archived))
        model.activate(archived)
        let history = model.history(for: archived)
        await model.loadHistory(history, of: archived)
        #expect(await eventually { history.text.contains("GOT bye") })
        // Deleting a released session still works.
        #expect(model.delete(closed))
    }

    /// 09 (review of phase 09): a session closed while what its run left
    /// running still ran gives up its terminal once that ends.
    @Test func aClosedSessionReleasesItsTerminalOnceItsLeftoversEnd() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let folder = projectFolder.path
        // A child that ignores the closed terminal's SIGHUP and ends 5 s
        // later; off the terminal, so the run's end is reported at once.
        let item = try model.addResolvedSession(title: "Leftover", in: project, provider: .shell) { run in
            ResolvedLaunch(
                executable: "/bin/zsh",
                arguments: [
                    "-f", "-c",
                    "trap '' HUP; sleep 5 </dev/null >/dev/null 2>&1 & echo LEFTOVER-READY; read -r line; echo GOT $line",
                ],
                workingDirectory: folder, environment: FixtureLaunch.environment(for: run))
        }
        try await waitForOutput(model, item, "LEFTOVER-READY")
        model.runtime.write(Array("bye\r".utf8), to: item.run)
        #expect(await eventually { item.leftoverProcesses == 1 && item.recorder == nil })
        #expect(item.recording.state == .complete)
        model.closeTab(item)
        #expect(model.runtime.terminal(for: item.run) != nil, "kept while its leftover runs")
        #expect(await eventually(.seconds(10)) { model.runtime.terminal(for: item.run) == nil })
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

    /// The second beta day (F13): Stop & Quit kept nothing of the attention
    /// queue. Now what waited for the user is back after a restart, in its
    /// order, with the Dock counter and without a notification; a session
    /// deleted before Quit is not.
    @Test func theAttentionQueueOutlivesQuit() async throws {
        let first = try launch()
        await first.loadProjects()
        let project = first.addProject(directory: projectFolder.path).id
        let finished = try #require(
            first.addRecord(title: "Finished", provider: .claude, in: project, visibility: .visible))
        let marked = try #require(first.addRecord(title: "Marked", provider: .codex, in: project, visibility: .visible))
        let deleted = try #require(
            first.addRecord(title: "Deleted", provider: .claude, in: project, visibility: .visible))
        // Before the mark, which is set now.
        let since = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 3600).rounded())
        first.attentionChanged(first.attention.signal(finished.id, confidence: .confirmed, at: since))
        first.attentionChanged(first.attention.signal(deleted.id, confidence: .confirmed, at: since))
        first.markUnread(marked)
        #expect(first.delete(deleted))
        await first.finishSavingForQuit()

        let second = try launch()
        await second.loadProjects()
        #expect(second.attention.items.map(\.session) == [finished.id, marked.id])
        #expect(second.attention.items.map(\.reason) == [.attentionSignal, .userMark])
        #expect(second.attention.items.first?.since == since)
        #expect(second.pendingNotices.isEmpty && second.postedNotices.isEmpty, "no notification for what was known")
        // Read in this launch: gone for the next one too.
        second.markRead(finished.id)
        await second.finishSavingForQuit()
        let third = try launch()
        await third.loadProjects()
        #expect(third.attention.items.map(\.session) == [marked.id])
    }

    /// 05.8, 05.10: a run that was live when the app ended is interrupted
    /// after the restart, never running by its old PID; its recording is
    /// reconciled and shows what was written.
    @Test func aRunLiveWhenTheAppEndedIsInterruptedAfterARestart() async throws {
        let (first, firstStore) = try crashableLaunch()
        await first.loadProjects()
        let project = first.addProject(directory: projectFolder.path).id
        let item = try fixture(first, "Crashed", in: project)
        try await waitForOutput(first, item, "SILENT-READY")
        // The start reached the log: nothing of the first launch is on its
        // way when the second one reads the database.
        #expect(await eventually { item.startedAt != nil })
        item.recorder?.flushNow()
        await first.persistence.flush()
        // The first launch "crashes": its state stays as saved while it ran,
        // and the end of its fixture process at the end of the test is not written.
        await firstStore.crash()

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
        #expect(await eventually { !item.isLive && item.recorder == nil })
        await first.persistence.flush()
        await second.persistence.flush()
        #expect(first.persistence.problem == nil, "the crashed launch writes nothing")
        #expect(second.persistence.problem == nil)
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
        // Launch additions (the real-CLI tests' updates off) reach a resume too.
        second.launchAdditions[.claude] = ProviderLaunchAdditions(
            arguments: ["--flag"], environment: ["DISABLE_AUTOUPDATER": "1"])
        let resumed = second.request(for: restored, arguments: ["--own"], resume: restored.resumed)
        #expect(resumed.arguments == ["--flag", "--own"])
        #expect(resumed.environmentOverrides == ["DISABLE_AUTOUPDATER": "1"])
        #expect(await eventually { restored.problem != nil })
        #expect(second.histories[restored.id] == nil)
        await second.persistence.flush()
        let events = try await second.persistence.store.events(of: agent.id, after: nil, limit: 50)
        let kinds = events.map(\.kind)
        #expect(kinds.contains(.historyOpened))
        #expect(kinds.contains(.providerResumed))
        #expect(kinds.firstIndex(of: .runStarted)! < kinds.firstIndex(of: .runExited)!)
        // The log goes on after the restart: one order, no number used twice.
        #expect(events.map(\.sequence) == Array(1...Int64(events.count)))
        #expect(second.persistence.problem == nil)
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
        #expect(await model.persistence.recordingBytes(of: [item.id]) > 0)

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
        model.persistence.enforceRetention()
        await model.persistence.flush()
        #expect(old.recording.state == .removedByLimit)
        #expect(!FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: old.run).path))
        #expect(live.recording.state == .recording)
        #expect(FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: live.run).path))
        await model.stopAll(mode: .forced(.standard))
    }

    /// The age limit (phase 11, the user's decision of 2026-10-27), on an
    /// injected clock: a finished run's recording older than the limit is
    /// removed and its history says so, a newer one stays, a run that is
    /// still recording keeps its files whatever its age; a shorter limit in
    /// Settings applies at once, "Never" keeps the rest; after a restart the
    /// removed history still says why.
    @Test func theAgeLimitRemovesOldFinishedRecordingsOnly() async throws {
        let clock = TestClock()
        let day = Duration.seconds(86_400)
        let model = try launch(time: clock)
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let live = try fixture(model, "Live", in: project)
        try await waitForOutput(model, live, "SILENT-READY")
        let old = try fixture(model, "Old", in: project)
        try await waitForOutput(model, old, "SILENT-READY")
        await end(model, old)
        clock.advance(by: day * 60)
        let recent = try fixture(model, "Recent", in: project)
        try await waitForOutput(model, recent, "SILENT-READY")
        await end(model, recent)
        live.recorder?.flushNow()
        await model.persistence.flush()
        #expect(old.recording.state == .complete)

        // 100 days after the old run, 40 after the recent one.
        clock.advance(by: day * 40)
        model.persistence.enforceRetention()
        await model.persistence.flush()
        #expect(old.recording.state == .removedByLimit)
        #expect(old.recording.removalReason == .age)
        #expect(old.recording.problem == "removed after the retention period of 90 days")
        #expect(!FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: old.run).path))
        #expect(recent.recording.state == .complete)
        #expect(FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: recent.run).path))
        #expect(live.recording.state == .recording)
        #expect(FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: live.run).path))

        model.recordingSettings.setMaxAge(days: nil)
        await model.persistence.flush()
        #expect(recent.recording.state == .complete, "Never keeps it")
        model.recordingSettings.setMaxAge(days: 30)
        await model.persistence.flush()
        #expect(recent.recording.removalReason == .age)
        #expect(recent.recording.problem == "removed after the retention period of 30 days")
        #expect(live.recording.state == .recording)
        #expect(FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: live.run).path))
        await model.stopAll(mode: .forced(.standard))
        #expect(await eventually { !live.isLive && live.recorder == nil })
        await model.persistence.flush()
        #expect(model.persistence.problem == nil)

        let second = try launch(time: clock)
        await second.loadProjects()
        let restored = try #require(second.session(old.id))
        #expect(restored.recording.removalReason == .age)
        #expect(restored.recording.problem == "removed after the retention period of 90 days")
        #expect(try #require(second.session(live.id)).recording.state == .complete, "ended at the stop, today")
    }

    /// The age limit passes with time alone: the app checks it now and then
    /// while it runs (every 6 hours; here 0.2 s), not only at a run's end.
    @Test func theAgeLimitIsCheckedWhileTheAppRuns() async throws {
        let clock = TestClock()
        let model = try launch(time: clock)
        model.persistence.retentionInterval = .milliseconds(200)
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let item = try fixture(model, "Ages", in: project)
        try await waitForOutput(model, item, "SILENT-READY")
        await end(model, item)
        await model.persistence.flush()
        try await Task.sleep(for: .milliseconds(500))
        #expect(item.recording.state == .complete)
        clock.advance(by: .seconds(91 * 86_400))
        #expect(await eventually { item.recording.removalReason == .age })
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

    // MARK: Review of PR 7

    /// Stop while the launch is resolved, then New Run: the stopped launch
    /// never starts, neither as its own run nor as the new one.
    @Test func aLaunchStoppedWhileResolvingNeverStartsForTheNextRun() async throws {
        let shell = root.appending(path: "sh")
        // A login shell whose PATH probe waits for the test; a session runs /bin/sh.
        try #"""
        #!/bin/sh
        if [ "$2" = '-i' ]; then
            /usr/bin/touch "$FIXTURE_ROOT/probing"
            while [ ! -e "$FIXTURE_ROOT/release" ]; do /bin/sleep 0.01; done
            printf '__AIDESK_PATH__=/usr/bin:/bin\n'
            exit 0
        fi
        if [ "$1" = '-l' ]; then shift; fi
        exec /bin/sh "$@"
        """#.write(to: shell, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: shell.path)
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: LoginShell(path: shell.path), homeDirectory: root.path,
                appEnvironment: ["HOME": root.path, "FIXTURE_ROOT": root.path], lang: "en_US.UTF-8"))
        await model.loadProjects()
        _ = model.addProject(directory: projectFolder.path)
        let item = try #require(model.newSession(.shell, arguments: ["-c", "printf 'STALE-LAUNCH\\n'"]))
        #expect(await eventually { FileManager.default.fileExists(atPath: root.appending(path: "probing").path) })
        model.stop(item)
        #expect(item.launchWasCancelled)
        model.startNewRun(item, resuming: false)
        let next = item.run
        try Data().write(to: root.appending(path: "release"))

        #expect(await eventually { model.runtime.terminal(for: next) != nil })
        let terminal = try #require(model.runtime.terminal(for: next))
        model.runtime.write(Array("echo RUN=$AIDESK_RUN_ID\r".utf8), to: next)
        #expect(await eventually { terminal.text.contains("RUN=\(next.run.description)") })
        #expect(!terminal.text.contains("STALE-LAUNCH"))
        #expect(model.runsStarted == 1)
        await model.stopAll(mode: .forced(.standard))
    }

    /// A panel or a tab that goes back to the saved value before the batch
    /// is written leaves the saved value, not the one in between.
    @Test func goingBackToTheSavedLayoutOrTabBeforeTheBatchKeepsIt() async throws {
        let store = InMemorySessionStore()
        let original = WindowLayout()
        await store.save(original)
        let model = AppModel(store: store)
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let first = try #require(model.addRecord(title: "First", provider: .shell, in: project, visibility: .visible))
        let second = try #require(model.addRecord(title: "Second", provider: .shell, in: project, visibility: .visible))
        model.activate(first)
        await model.persistence.flush()

        model.shell.isSidebarVisible.toggle()
        model.shell.isSidebarVisible.toggle()
        model.activate(second)
        model.activate(first)
        await model.persistence.flush()
        let saved = await store.savedState()
        #expect(saved.layout == original)
        #expect(saved.projectViews.first?.activeSession == first.id)
    }

    /// New Run of a Codex session without hooks starts a new conversation the
    /// app has no reference for: Resume must not reopen the previous one. A
    /// resume keeps its conversation, a launch that never started the old one.
    @Test func aNewConversationWithoutAReferenceForgetsThePreviousOne() throws {
        let session = Session(
            id: SessionID(UUID()), projectID: ProjectID(UUID()), workspaceID: WorkspaceID(UUID()), provider: .codex,
            title: "Codex", createdAt: .now)
        let item = SessionItem(
            record: session, run: RunIdentity(session: session.id, run: RunID(UUID())),
            workingDirectory: projectFolder.path)
        let old = ProviderSessionRef(provider: .codex, value: "old-conversation")
        item.providerSessionRef = old
        item.beginRun(RunIdentity(session: item.id, run: RunID(UUID())), at: .now, resuming: nil)
        #expect(item.providerSessionRef == old, "nothing started yet")
        item.adoptLaunchReference(nil)
        #expect(item.providerSessionRef == nil)

        item.providerSessionRef = old
        item.beginRun(RunIdentity(session: item.id, run: RunID(UUID())), at: .now, resuming: old)
        item.adoptLaunchReference(old)
        #expect(item.providerSessionRef == old)
    }

    /// A resume or New Run in the same tab starts a new process tree (F30,
    /// the review of PR 24): the old run's helpers and background work are
    /// forgotten, so the new run's first task learns its own helpers.
    @Test func aNewRunForgetsTheOldRunsProcesses() throws {
        let session = Session(
            id: SessionID(UUID()), projectID: ProjectID(UUID()), workspaceID: WorkspaceID(UUID()), provider: .claude,
            title: "Claude", createdAt: .now)
        let item = SessionItem(
            record: session, run: RunIdentity(session: session.id, run: RunID(UUID())),
            workingDirectory: projectFolder.path)
        let old = ProcessIdentity(pid: 4242, startTimeMicroseconds: 1)
        item.helperProcesses = [old]
        item.backgroundProcesses = [old]
        let look = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        item.treeLook = look
        item.beginRun(RunIdentity(session: item.id, run: RunID(UUID())), at: .now, resuming: nil)
        #expect(item.helperProcesses == nil)
        #expect(item.backgroundProcesses.isEmpty)
        #expect(item.treeLook == nil)
        #expect(look.isCancelled, "a look at the old tree hands nothing to the new run")
    }

    /// Removing a project with sessions: its view is not written after its
    /// row is gone (the database refuses it).
    @Test func removingAProjectWithSessionsLeavesNoWriteBehind() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        model.addRecord(title: "One", provider: .shell, in: project, visibility: .visible)
        let second = try #require(model.addRecord(title: "Two", provider: .shell, in: project, visibility: .visible))
        model.activate(second)
        await model.persistence.flush()

        #expect(model.removeProject(project))
        await model.persistence.flush()
        #expect(model.persistence.problem == nil)
        let saved = try await model.persistence.store.savedState()
        #expect(saved.projects.isEmpty)
        #expect(saved.sessions.isEmpty)
        #expect(saved.projectViews.isEmpty)
    }

    /// Quit while a run's end event is still on its way: the runtime knows
    /// the run ended, so its recording is closed and saved as complete.
    @Test func quitClosesTheRecordingOfARunWhoseEndIsOnItsWay() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let item = try fixture(model, "Quit", in: project)
        try await waitForOutput(model, item, "SILENT-READY")
        let live = item.lifecycle
        let recorder = try #require(item.recorder)
        await end(model, item)
        // As the item was before the end event reached it: running, recording.
        item.lifecycle = live
        item.recorder = recorder
        await model.finishSavingForQuit()
        #expect(item.recorder == nil)
        let saved = try await model.persistence.store.savedState()
        #expect(saved.latestRuns[item.id]?.recording.state == .complete)
        #expect(saved.latestRuns[item.id]?.recording.recordedBytes ?? 0 > 0)
    }

    /// A session deleted right after its run ended: the recorder's last
    /// reports (the compressed segment) write nothing and leave no file.
    @Test func aDeletedSessionsLastRecordingReportsWriteNothing() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let item = try fixture(model, "Short", in: project)
        try await waitForOutput(model, item, "SILENT-READY")
        // The recordings' queue waits, so the last segment's compression and
        // its report come after the delete.
        let gate = DispatchSemaphore(value: 0)
        let held = Task.detached { await TranscriptRecorder.performFileWork { gate.wait() } }
        await end(model, item)
        #expect(model.delete(item))
        gate.signal()
        await held.value
        _ = await TranscriptRecorder.performFileWork {}
        try await Task.sleep(for: .milliseconds(100))
        await model.persistence.flush()
        #expect(model.persistence.problem == nil)
        #expect(!FileManager.default.fileExists(atPath: paths.transcripts.appending(path: item.id.description).path))
        #expect(try await model.persistence.store.segments(of: item.run).isEmpty)
        #expect(try await model.persistence.store.savedState().sessions.isEmpty)
    }

    /// A finished recording counts toward the total limit as soon as its last
    /// file is written, without waiting for another run.
    @Test func aFinishedRecordingCountsTowardTheTotalLimitAtOnce() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        model.persistence.policy.totalLimitBytes = 1
        let item = try fixture(model, "Over the limit", in: project)
        try await waitForOutput(model, item, "SILENT-READY")
        await end(model, item)
        #expect(await eventually { item.recording.state == .removedByLimit })
        await model.persistence.flush()
        #expect(try await model.persistence.store.recordingsStoredBytes() == 0)
        #expect(!FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: item.run).path))
    }

    /// After a crash, a recording over the total limit is removed whether the
    /// removal comes before or after its reconciliation, and stays removed:
    /// in the window, in the database and on disk.
    @Test func aRecordingRemovedWhileItIsReconciledStaysRemoved() async throws {
        let (first, firstStore) = try crashableLaunch()
        await first.loadProjects()
        let project = first.addProject(directory: projectFolder.path).id
        // Small segments: closed ones are indexed with their size before the crash.
        first.persistence.policy.segmentBytes = 8
        let item = try fixture(first, "Crashed", in: project)
        try await waitForOutput(first, item, "SILENT-READY")
        #expect(await eventually { item.startedAt != nil })
        item.recorder?.flushNow()
        _ = await TranscriptRecorder.performFileWork {}
        try await Task.sleep(for: .milliseconds(100))
        await first.persistence.flush()
        #expect(try await first.persistence.store.recordingsStoredBytes() > 1)
        await firstStore.crash()

        let second = try launch()
        second.persistence.policy.totalLimitBytes = 1
        await second.loadProjects()
        let restored = try #require(second.session(item.id))
        #expect(await eventually { restored.recording.state == .removedByLimit })
        _ = await TranscriptRecorder.performFileWork {}
        try await Task.sleep(for: .milliseconds(200))
        await second.persistence.flush()
        #expect(restored.recording.state == .removedByLimit)
        let run = try await second.persistence.store.runs(of: item.id).last
        #expect(run?.recording.state == .removedByLimit)
        #expect(try await second.persistence.store.segments(of: item.run).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: paths.transcriptDirectory(for: item.run).path))
        await first.stopAll(mode: .forced(.standard))
        #expect(await eventually { !item.isLive && item.recorder == nil })
        await first.persistence.flush()
        await second.persistence.flush()
        #expect(first.persistence.problem == nil, "the crashed launch writes nothing")
        #expect(second.persistence.problem == nil)
    }

    /// While a run records, the window shows how much its recording holds.
    @Test func aLiveRunShowsHowMuchItsRecordingHolds() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let item = try fixture(model, "Live", in: project)
        try await waitForOutput(model, item, "SILENT-READY")
        #expect(await eventually { item.recording.recordedBytes > 0 })
        #expect(item.recording.state == .recording)
        await model.stopAll(mode: .forced(.standard))
    }

    /// The history pane of a run the app lost loads once the reconciliation
    /// found its output: the size it had saved was zero.
    @Test func theHistoryLoadsOnceTheReconciliationFindsOutput() async throws {
        let store = InMemorySessionStore()
        let model = AppModel(store: store, recordings: paths)
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let item = try #require(model.addRecord(title: "Lost", provider: .shell, in: project, visibility: .visible))
        model.activate(item)
        item.recording = RunRecording(state: .interrupted)
        let directory = paths.transcriptDirectory(for: item.run)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let segment = TranscriptSegment(run: item.run, index: 1, firstOffset: 0, outputBytes: 5, startedAt: .now)
        var bytes = TranscriptFormat.header(firstOffset: 0)
        TranscriptFormat.append(.output(Data("saved".utf8), at: .now), to: &bytes)
        try Data(bytes).write(to: directory.appending(path: segment.fileName))
        await store.save(segment)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.borderless], backing: .buffered,
            defer: false)
        window.contentView = NSHostingView(rootView: HistoryPane(model: model, item: item, role: .primary))
        window.orderFront(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
        }
        #expect(await eventually { model.histories[item.id] != nil })
        #expect(model.histories[item.id]?.page == nil, "nothing to load yet")
        item.recording.recordedBytes = 5
        #expect(await eventually { model.histories[item.id]?.page != nil })
        #expect(model.histories[item.id]?.text.contains("saved") == true)
    }

    /// The history pages through a run longer than the terminal's scrollback:
    /// every line can be reached, one page loads at a time.
    @Test func theHistoryPagesThroughARunLongerThanTheScrollback() async throws {
        let store = InMemorySessionStore()
        let model = AppModel(store: store, recordings: paths)
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let item = try #require(model.addRecord(title: "Long", provider: .shell, in: project, visibility: .visible))
        model.activate(item)
        let run = item.run
        let directory = paths.transcriptDirectory(for: run)
        let recorder = TranscriptRecorder(
            run: run, directory: directory, policy: TranscriptPolicy(segmentBytes: 50_000), time: SystemTimeSource())
        recorder.recordSize(TerminalSize(columns: 100, rows: 30))
        for line in 1...12_000 { recorder.record(Array(String(format: "history-line-%05d\r\n", line).utf8)[...]) }
        item.recording = recorder.finish()
        _ = await TranscriptRecorder.performFileWork {}
        let segments = await Task.detached {
            TranscriptArchive.reconcile(run: run, directory: directory, startedAt: .now).segments
        }.value
        for segment in segments { await store.save(segment) }

        let history = model.history(for: item)
        var seen = Set<String>()
        func collect() {
            for line in history.text.split(whereSeparator: \.isNewline) where line.hasPrefix("history-line-") {
                seen.insert(String(line))
            }
        }
        await model.loadHistory(history, of: item)
        #expect(history.page?.hasLaterOutput == false)
        #expect(history.text.contains("history-line-12000"))
        collect()
        // Two clicks at once move one page.
        let newest = try #require(history.page)
        async let click: Void = model.loadHistory(history, of: item, page: .earlier)
        async let again: Void = model.loadHistory(history, of: item, page: .earlier)
        _ = await (click, again)
        #expect(history.page?.endOffset == newest.startOffset)
        collect()
        while history.page?.hasEarlierOutput == true {
            await model.loadHistory(history, of: item, page: .earlier)
            collect()
        }
        #expect(history.text.contains("history-line-00001"))
        #expect(seen.count == 12_000)
        await model.loadHistory(history, of: item, page: .later)
        #expect(history.page?.startOffset ?? 0 > 0)
        await model.persistence.flush()
        let events = await store.events(of: item.id, after: nil, limit: 50)
        #expect(events.filter { $0.kind == .historyOpened }.count == 1)
    }

    /// Only the replays the panes show are kept; the others replay again
    /// when shown.
    @Test func onlyTheHistoriesThePanesShowAreKept() async throws {
        let model = AppModel(store: InMemorySessionStore())
        await model.loadProjects()
        let project = model.addProject(directory: projectFolder.path).id
        let first = try #require(model.addRecord(title: "First", provider: .shell, in: project, visibility: .visible))
        let second = try #require(model.addRecord(title: "Second", provider: .shell, in: project, visibility: .visible))
        model.activate(first)
        _ = model.history(for: first)
        model.activate(second)
        _ = model.history(for: second)
        #expect(Set(model.histories.keys) == [second.id])
        model.showInSecondPane(first)
        _ = model.history(for: first)
        model.activate(second)
        #expect(Set(model.histories.keys) == [first.id, second.id])
    }
}
