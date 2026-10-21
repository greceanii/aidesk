import AIDeskCore
import AIDeskStore
import AppKit
import Foundation
import Synchronization
import Testing

@testable import AIDesk

/// The session timeline in the app (phase 08): the log it is built from,
/// the task time on the monotonic clock, input and output reports, notes in
/// SQLite, a history opened at a moment, a refused resume, and nothing ever
/// written into a terminal. Fixture runs only, a database and recordings in
/// a temporary directory, an injected clock; no real CLI, no login shell.
@MainActor
@Suite(.serialized)
final class TimelineAppTests {
    private let root: URL
    private let paths: AppPaths
    private let folder: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-timeline-\(UUID().uuidString)", directoryHint: .isDirectory)
        paths = AppPaths(root: root.appending(path: "data"), caches: root.appending(path: "caches"))
        folder = root.appending(path: "Проект ✳", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func launch(time: any TimeSource = SystemTimeSource(), runtime: PTYSessionRuntime? = nil) throws
        -> AppModel
    {
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
            store: try SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths, time: time,
            runtime: runtime)
        model.shell.isWindowOpen = true
        return model
    }

    @discardableResult
    private func fixture(
        _ model: AppModel, _ title: String, in project: ProjectID, provider: SessionProvider = .shell,
        script: String = "silent.sh", arguments: [String] = [], resuming: ProviderSessionRef? = nil
    ) throws -> SessionItem {
        let folder = folder.path
        return try model.addResolvedSession(title: title, in: project, provider: provider, resuming: resuming) {
            run in
            ResolvedLaunch(
                executable: "/bin/zsh", arguments: ["-f", FixturePaths.fixture(script)] + arguments,
                workingDirectory: folder, environment: FixtureLaunch.environment(for: run))
        }
    }

    private func hook(_ model: AppModel, _ item: SessionItem, _ event: String, at date: Date = .now) {
        model.receiveHook(HookMessage(id: UUID(), run: item.run, provider: item.provider, event: event, sentAt: date))
    }

    private func loadedTimeline(_ model: AppModel, of item: SessionItem) async throws -> SessionTimelineModel {
        model.showTimeline(of: item)
        let timeline = try #require(model.timeline)
        #expect(await eventually { !timeline.isLoading })
        return timeline
    }

    private func returnKey(in window: NSWindow? = nil) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window?.windowNumber ?? 0,
            context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
    }

    // MARK: Task time

    /// 08.3: a confirmed start counts on the monotonic clock; setting the
    /// wall clock back changes nothing; the end saves the measured length.
    @Test func theTaskTimeCountsFromAConfirmedStartOnTheMonotonicClock() async throws {
        let clock = TestClock()
        let model = try launch(time: clock)
        let project = model.addProject(directory: folder.path).id
        let agent = try fixture(model, "Claude", in: project, provider: .claude)
        #expect(await eventually { agent.lifecycle.state == .running })
        #expect(!agent.hasOpenTask)
        // Every hook on the test's clock: a real time would be newer or older
        // than it depending on the time of day.
        hook(model, agent, "SessionStart", at: clock.now().wall)
        #expect(agent.agentDescription(withTaskTimeAt: clock.now().monotonic) == "ready")

        hook(model, agent, "UserPromptSubmit", at: clock.now().wall)
        #expect(agent.hasOpenTask)
        clock.advance(by: .seconds(100))
        clock.setWallClock(clock.now().wall.addingTimeInterval(-3600))
        clock.advance(by: .seconds(92))
        #expect(agent.agentDescription(withTaskTimeAt: clock.now().monotonic) == "working · 3m 12s")
        #expect(agent.taskTimeHelp(format: ActivityTimeFormat()).contains("monotonic clock"))

        hook(model, agent, "Stop", at: clock.now().wall)
        #expect(!agent.hasOpenTask)
        #expect(agent.agentDescription(withTaskTimeAt: clock.now().monotonic) == "task finished · took 3m 12s")
        let timeline = try await loadedTimeline(model, of: agent)
        let task = try #require(timeline.timeline.tasks.first)
        #expect(task.duration == .measured(.seconds(192)))
        #expect(task.reliability == .confirmed)
        model.runtime.write(Array("bye\r".utf8), to: agent.run)
        #expect(await eventually { !agent.isLive })
    }

    /// 08.3: Claude's terminal status alone (hooks off) says "working", but
    /// no hook confirmed a start: there is no time, not a zero, and the
    /// tooltip says why.
    @Test func withoutAConfirmedStartThereIsNoTaskTime() async throws {
        let clock = TestClock()
        let model = try launch(time: clock)
        let project = model.addProject(directory: folder.path).id
        let agent = try fixture(model, "Claude", in: project, provider: .claude)
        #expect(await eventually { agent.lifecycle.state == .running })
        model.receiveTerminalSignal(.programStatus("state=working"), at: clock.now().wall, for: agent)
        #expect(agent.agentStatus.state == .working)
        clock.advance(by: .seconds(60))
        #expect(!agent.hasOpenTask)
        #expect(agent.agentDescription(withTaskTimeAt: clock.now().monotonic) == "working")
        #expect(agent.taskTimeHelp(format: ActivityTimeFormat()).hasPrefix("No task time"))
        // The run ends while a task runs: the task ends with it, measured.
        hook(model, agent, "UserPromptSubmit", at: clock.now().wall)
        clock.advance(by: .seconds(7))
        model.runtime.write(Array("bye\r".utf8), to: agent.run)
        #expect(await eventually { !agent.isLive })
        let timeline = try await loadedTimeline(model, of: agent)
        #expect(timeline.timeline.tasks.map(\.result) == [.ended])
        #expect(timeline.timeline.tasks.first?.duration == .measured(.seconds(7)))
        #expect(!agent.hasOpenTask)
    }

    // MARK: The log, input and output

    /// 08.1, 08.2: the timeline follows the log as it grows: Return pressed
    /// in the terminal (never what was typed), the run's output reports, the
    /// run's end with its measured length. Last output, last input and the
    /// last task event are three facts.
    @Test func theTimelineFollowsInputOutputAndTheRunsEnd() async throws {
        let model = try launch()
        let project = model.addProject(directory: folder.path).id
        let shell = try fixture(model, "Ticker", in: project, script: "ticker.sh", arguments: ["0.1"])
        let timeline = try await loadedTimeline(model, of: shell)
        let surface = try #require(model.surface(for: shell))
        #expect(!surface.handleKeyDown(returnKey()), "the key is not consumed")
        #expect(shell.session.lastInteractionAt != nil)
        // Shift+Return is a line break in the CLIs, not an input.
        let lineBreak = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: 0, windowNumber: 0, context: nil,
            characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        #expect(!surface.handleKeyDown(lineBreak))
        #expect(await eventually { shell.liveLastOutputAt != nil })
        #expect(
            await eventually {
                timeline.timeline.entries.contains { $0.category == .output }
                    && timeline.timeline.entries.contains { $0.category == .input }
            })
        await model.stopAll(mode: .forced(.standard))
        #expect(await eventually { !shell.isLive })
        #expect(await eventually(.seconds(3)) { timeline.timeline.run(shell.run.run)?.endedAt != nil })
        let entries = timeline.timeline.entries
        #expect(entries.filter { $0.category == .input }.count == 1, "one Return, the Shift+Return is not one")
        #expect(entries.first { $0.category == .input }?.detail?.contains("never stored") == true)
        guard case .measured(let length)? = timeline.timeline.run(shell.run.run)?.duration else {
            Issue.record("the run's length is not measured")
            return
        }
        #expect(length > .zero)
        #expect(entries.map(\.category).first == .session)
        #expect(timeline.timeline.lastInput != nil)
        #expect(timeline.timeline.lastOutput != nil)
        #expect(timeline.timeline.lastTaskEvent == nil, "a shell has no task")
        // Every row says its source and reliability.
        #expect(entries.allSatisfy { !$0.source.displayName.isEmpty && !$0.confidence.displayName.isEmpty })
    }

    // MARK: History at a moment

    /// 08.7: a row of an ended run opens that run's recording at the page
    /// that ends with the row's moment; a row of a live run is only selected,
    /// and its terminal is not touched.
    @Test func aRowOfAnEndedRunOpensItsHistoryAtThatMomentALiveOneOnlySelects() async throws {
        let model = try launch()
        let project = model.addProject(directory: folder.path).id
        let ticker = try fixture(model, "Ticker", in: project, script: "ticker.sh", arguments: ["0.05"])
        let terminal = try #require(model.runtime.terminal(for: ticker.run))
        #expect(await eventually { terminal.text.contains("tick 10 ") })
        let timeline = try await loadedTimeline(model, of: ticker)
        // A moment in the middle of the run: Return pressed.
        try await Task.sleep(for: .milliseconds(1500))
        model.inputSubmitted(ticker)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(await eventually { timeline.timeline.entries.contains { $0.category == .input } })
        let input = try #require(timeline.timeline.entries.first { $0.category == .input })

        // Live: selected, no history, the terminal goes on as it was.
        model.select(input, in: ticker)
        #expect(timeline.selection == input.id)
        #expect(!model.canOpenHistory(at: input, of: ticker))
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.historyFocus[ticker.id] == nil)
        #expect(model.surface(for: ticker) != nil)

        await model.stopAll(mode: .forced(.standard))
        #expect(await eventually { !ticker.isLive && ticker.recorder == nil })
        #expect(model.canOpenHistory(at: input, of: ticker))
        model.select(input, in: ticker)
        #expect(await eventually { model.historyFocus[ticker.id] != nil })
        let focus = try #require(model.historyFocus[ticker.id])
        #expect(focus.moment == input.date)
        #expect(focus.run.id == ticker.run.run)
        let history = model.history(for: ticker, run: focus.run.identity)
        await model.loadHistory(history, of: ticker, page: .moment(input.date))
        let page = try #require(history.page)
        #expect(history.moment == input.date)
        #expect(page.endOffset > 0)
        #expect(page.hasLaterOutput, "the run printed after the moment")
        #expect(page.endOffset < page.totalOutputBytes)
        #expect(!history.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        model.closeHistory(of: ticker)
        #expect(model.historyFocus[ticker.id] == nil)
        // The opening is in the log, labelled as from the timeline.
        await model.persistence.flush()
        let events = try await model.persistence.store.events(of: ticker.id, after: nil, limit: 500)
        #expect(events.contains { $0.kind == .historyOpened && $0.metadata["from"] == "timeline" })
    }

    // MARK: Notes and search

    /// 08.5: notes are saved in SQLite with their times, follow the
    /// timeline, survive a restart and are found with the titles.
    @Test func notesAreSavedSearchedAndRestored() async throws {
        let first = try launch()
        await first.loadProjects()
        let project = first.addProject(directory: folder.path).id
        let agent = try fixture(first, "Корзина", in: project, provider: .claude)
        #expect(await eventually { agent.lifecycle.state == .running })
        hook(first, agent, "UserPromptSubmit")
        let timeline = try await loadedTimeline(first, of: agent)
        #expect(await eventually(.seconds(3)) { timeline.timeline.tasks.count == 1 })
        let start = try #require(timeline.timeline.entries.first { $0.title == "Task started" })
        first.addNote("Проверить КЭШ ✳", about: start, in: agent)
        let note = try #require(timeline.currentNotes.first)
        #expect(note.taskSequence == start.sequence)
        #expect(await eventually { timeline.timeline.entries.contains { $0.note?.id == note.id } })
        #expect(await first.searchTitlesAndNotes("кэш").map(\.session) == [agent.id])
        #expect(await first.searchTitlesAndNotes("корзина").map(\.field) == [.title])
        first.editNote(note, text: "Проверить кэш и логи")
        let other = SessionNote(id: NoteID(UUID()), sessionID: agent.id, text: "x", createdAt: .now)
        first.deleteNote(other)
        first.runtime.write(Array("bye\r".utf8), to: agent.run)
        #expect(await eventually { !agent.isLive })
        await first.finishSavingForQuit()

        let second = try launch()
        await second.loadProjects()
        let restored = try #require(second.session(agent.id))
        let notes = try await second.persistence.store.notes(of: restored.id)
        #expect(notes.map(\.text) == ["Проверить кэш и логи"])
        #expect(notes.first?.updatedAt ?? .distantPast > notes.first?.createdAt ?? .distantFuture)
        let reopened = try await loadedTimeline(second, of: restored)
        #expect(reopened.timeline.entries.contains { $0.note?.text == "Проверить кэш и логи" })
        reopened.query = "логи"
        #expect(await eventually { reopened.searchedQuery == "логи" })
        #expect(reopened.shownCount == 1)
        second.deleteNote(try #require(notes.first))
        await second.persistence.flush()
        #expect(try await second.persistence.store.notes(of: restored.id).isEmpty)
    }

    // MARK: Resume

    /// 09 (the cause of this suite's refused-resume test failing on a busy
    /// Mac): the runtime's events reach the model a moment after its state.
    /// When a start is handled late, the run may have ended already; the
    /// session shows the start with its leader, not the end before the end's
    /// own event brought its time and length, or a refused resume is not
    /// told as one meanwhile.
    @Test func aLateStartEventDoesNotShowTheEndBeforeItsFacts() throws {
        var requested = RunLifecycle()
        try requested.apply(.launchRequested)
        let identity = ProcessIdentity(pid: 4242, startTimeMicroseconds: 1)
        var running = requested
        try running.apply(.started(identity))
        var ended = running
        try ended.apply(.exited(code: 1))
        // Each event shows its own change, whatever the runtime is at.
        #expect(AppModel.lifecycle(RunLifecycle(), after: .launchRequested, runtime: ended) == requested)
        #expect(AppModel.lifecycle(requested, after: .started(identity), runtime: ended) == running)
        #expect(AppModel.lifecycle(running, after: .exited(code: 1), runtime: ended) == ended)
        // A copy ahead of the event (`copyLifecycle`) stays.
        #expect(AppModel.lifecycle(running, after: .started(identity), runtime: ended) == running)
        #expect(AppModel.lifecycle(ended, after: .exited(code: 1), runtime: ended) == ended)
        // A start lost on the way: the end still shows the runtime's end.
        #expect(AppModel.lifecycle(RunLifecycle(), after: .exited(code: 1), runtime: ended) == ended)
        #expect(AppModel.lifecycle(RunLifecycle(), after: .started(identity), runtime: ended) == RunLifecycle())
    }

    /// 08.6: a resume the CLI refuses (it exits with an error at once,
    /// before its agent reports anything) is said as a failed resume; the
    /// timeline names it; a session without a reference or without its
    /// folder says why it cannot resume. Never presented as a reattach.
    @Test func aRefusedResumeAndAnUnavailableOneSayWhy() async throws {
        let model = try launch()
        let project = model.addProject(directory: folder.path).id
        let reference = ProviderSessionRef(provider: .claude, value: "0badc0de-0000-4000-8000-000000000001")
        let refused = try fixture(
            model, "Refused", in: project, provider: .claude, script: "exit-with.sh", arguments: ["1"],
            resuming: reference)
        #expect(await eventually { !refused.isLive && refused.lifecycle.state == .exited })
        #expect(refused.resumed == reference)
        #expect(
            refused.isFailedResume,
            "\(refused.lifecycle.state) code \(String(describing: refused.lifecycle.exitCode)), length \(String(describing: refused.runLength)), events \(refused.agentEvents.map(\.kind))"
        )
        let problems = refused.resumeProblems(afterEndedRun: true, folderIsGone: false)
        #expect(problems.first?.hasPrefix("The resume did not start: Claude Code exited with code 1") == true)
        #expect(problems.first?.contains(reference.value) == true)
        let timeline = try await loadedTimeline(model, of: refused)
        #expect(await eventually(.seconds(3)) { timeline.timeline.run(refused.run.run)?.isFailedResume == true })
        #expect(timeline.timeline.entries.contains { $0.title == "Resume failed · exit code 1" })
        #expect(!timeline.timeline.entries.contains { $0.category == .reattach })

        // A run that resumed and worked is not a failed resume.
        let fine = try fixture(model, "Fine", in: project, provider: .claude, resuming: reference)
        #expect(await eventually { fine.lifecycle.state == .running })
        hook(model, fine, "SessionStart")
        model.runtime.write(Array("bye\r".utf8), to: fine.run)
        #expect(await eventually { !fine.isLive })
        #expect(!fine.isFailedResume)

        // No reference: Resume is not offered, and the banner says why.
        let codex = try fixture(model, "Codex", in: project, provider: .codex, script: "exit-with.sh", arguments: ["0"])
        #expect(await eventually { !codex.isLive })
        #expect(!model.canResume(codex))
        #expect(
            codex.resumeProblems(afterEndedRun: true, folderIsGone: false).last?.contains("through its hooks") == true)

        // The folder is gone: neither Resume nor New Run, and nothing recreated.
        refused.providerSessionRef = reference
        let gone = folder.appending(path: "gone")
        try FileManager.default.createDirectory(at: gone, withIntermediateDirectories: true)
        let away = try model.addResolvedSession(title: "Away", in: project, provider: .claude) { run in
            ResolvedLaunch(
                executable: "/bin/zsh", arguments: ["-f", FixturePaths.fixture("exit-with.sh"), "0"],
                workingDirectory: gone.path, environment: FixtureLaunch.environment(for: run))
        }
        #expect(await eventually { !away.isLive })
        away.providerSessionRef = reference
        try FileManager.default.removeItem(at: gone)
        #expect(away.folderIsGone)
        #expect(
            away.resumeProblems(afterEndedRun: false, folderIsGone: away.folderIsGone).contains {
                $0.contains("is gone")
            })
        #expect(!FileManager.default.fileExists(atPath: gone.path))
    }

    /// Found with Claude Code 2.1.304 (`cli-resume`): after `/clear` its
    /// terminal status was read after the new session's hook was sent and
    /// before the hook arrived; the hook was stale for the status and the
    /// reference stayed the old one. The reference follows the newest hook by
    /// its own time; an older one never replaces it; SessionEnd never does.
    @Test func theReferenceFollowsClearEvenWhenItsHookIsStaleForTheStatus() async throws {
        let model = try launch()
        let project = model.addProject(directory: folder.path).id
        let agent = try fixture(model, "Claude", in: project, provider: .claude)
        #expect(await eventually { agent.lifecycle.state == .running })
        let old = "aaaaaaaa-0000-4000-8000-000000000001"
        let new = "bbbbbbbb-0000-4000-8000-000000000002"
        let start = Date()
        func hook(_ event: String, at seconds: Double, _ fields: [String: String]) {
            model.receiveHook(
                HookMessage(
                    id: UUID(), run: agent.run, provider: .claude, event: event,
                    sentAt: start.addingTimeInterval(seconds), fields: fields))
        }
        hook("SessionStart", at: 0, ["session_id": old, "source": "resume"])
        #expect(agent.providerSessionRef?.value == old)
        hook("SessionEnd", at: 4.0, ["session_id": old, "reason": "clear"])
        // Claude's status, read 6 ms after the new session's hook was sent.
        model.receiveTerminalSignal(.programStatus("state=idle"), at: start.addingTimeInterval(4.232), for: agent)
        hook("SessionStart", at: 4.226, ["session_id": new, "source": "clear"])
        #expect(agent.providerSessionRef?.value == new)
        // A late report of the old session does not take it back.
        hook("PostToolUse", at: 3.9, ["session_id": old, "tool_name": "Bash"])
        #expect(agent.providerSessionRef?.value == new)
        await model.persistence.flush()
        let events = try await model.persistence.store.events(of: agent.id, after: nil, limit: 50)
        let change = try #require(events.last { $0.kind == .providerSessionChanged })
        #expect(change.metadata["previous"] == old)
        #expect(change.metadata["providerSession"] == new)
        model.runtime.write(Array("bye\r".utf8), to: agent.run)
        #expect(await eventually { !agent.isLive })
    }

    // MARK: Found by the review of phase 08

    /// A session record with no process, for `SessionItem` alone.
    private func record(_ provider: SessionProvider) -> SessionItem {
        let session = Session(
            id: SessionID(UUID()), projectID: ProjectID(UUID()), workspaceID: WorkspaceID(UUID()), provider: provider,
            title: provider.displayName, createdAt: .now)
        return SessionItem(
            record: session, run: RunIdentity(session: session.id, run: RunID(UUID())),
            workingDirectory: folder.path)
    }

    /// Claude Code's terminal status ("working") was read after its
    /// `UserPromptSubmit` hook was sent and before the hook arrived: the hook
    /// is stale for the status, but the task it confirms starts.
    @Test func aPromptHookStaleForTheStatusStillStartsTheTask() {
        let item = record(.claude)
        let sent = Date(timeIntervalSince1970: 1_792_494_192)
        let received = Timestamp(
            wall: sent.addingTimeInterval(0.2), monotonic: MonotonicInstant(nanoseconds: 1_000_000_000))
        let status = AgentObservation(
            kind: .agentStateReported, source: .terminalSignal, confidence: .confirmed, state: .working,
            occurredAt: sent.addingTimeInterval(0.1))
        _ = item.applyAgent(status, messageID: nil, received: received, eventID: SessionEventID(UUID()))
        let prompt = AgentObservation(
            kind: .taskStarted, source: .providerHook, confidence: .confirmed, state: .working, occurredAt: sent,
            metadata: ["event": "UserPromptSubmit"])
        let (outcome, event) = item.applyAgent(
            prompt, messageID: UUID(), received: received, eventID: SessionEventID(UUID()))
        #expect(outcome == .stale)
        #expect(event?.metadata[TaskRules.Key.ignored] == "stale")
        #expect(event?.metadata[TaskRules.Key.task] == "started")
        #expect(item.task.open?.startedAt == sent)
    }

    /// The Mac's clock is set back an hour, then `/clear`: the new
    /// conversation's hook is dated before the last reference, yet it is
    /// the newest. A new run starts the order again.
    @Test func theReferenceFollowsTheNewestAfterAClockSetBackAndInANewRun() {
        let item = record(.claude)
        let start = Date(timeIntervalSince1970: 1_792_494_192)
        func ref(_ value: String) -> ProviderSessionRef { ProviderSessionRef(provider: .claude, value: value) }
        #expect(item.adoptProviderSession(ref("a"), reportedAt: start, receivedAt: start).changed)
        let back = start.addingTimeInterval(-3600)
        #expect(item.adoptProviderSession(ref("b"), reportedAt: back, receivedAt: back).changed)
        #expect(item.providerSessionRef == ref("b"))
        // A genuinely late report of the old conversation (its arrival did
        // not go back) does not take it back.
        let late = item.adoptProviderSession(
            ref("a"), reportedAt: back.addingTimeInterval(-1), receivedAt: back.addingTimeInterval(1))
        #expect(!late.changed)
        item.beginRun(RunIdentity(session: item.id, run: RunID(UUID())), at: back, resuming: ref("b"))
        let next = item.adoptProviderSession(
            ref("c"), reportedAt: back.addingTimeInterval(-1), receivedAt: back.addingTimeInterval(1))
        #expect(next.changed)
        #expect(next.previous == ref("b"))
    }

    /// Return pressed many times a second writes the session's row and
    /// redraws its views at most once a second.
    @Test func returnPressesSaveTheSessionAtMostOnceASecond() {
        let item = record(.shell)
        var saves = 0
        item.onSessionChange = { _ in saves += 1 }
        let start = Date(timeIntervalSince1970: 1_792_494_192)
        let logged = (0..<10).filter { item.observeInput(at: start.addingTimeInterval(Double($0) * 0.1)) }
        #expect(logged == [0])
        #expect(saves == 1)
        #expect(item.session.lastInteractionAt == start)
        #expect(item.observeInput(at: start.addingTimeInterval(1.5)))
        #expect(saves == 2)
    }

    /// A note added before the timeline read the saved ones (its write may
    /// still wait in the queue) stays, beside the saved notes.
    @Test func aNoteAddedWhileTheTimelineLoadsStays() async throws {
        let store = InMemorySessionStore()
        let project = Project(id: ProjectID(UUID()), name: "p", rootPath: folder.path, createdAt: .now)
        let workspace = Workspace(
            id: WorkspaceID(UUID()), projectID: project.id, kind: .shared, workingDirectory: folder.path)
        let session = Session(
            id: SessionID(UUID()), projectID: project.id, workspaceID: workspace.id, provider: .claude,
            title: "Claude", createdAt: .now)
        await store.save(project)
        await store.save(workspace)
        await store.save(session)
        let saved = SessionNote(id: NoteID(UUID()), sessionID: session.id, text: "saved", createdAt: .now)
        try await store.save(saved)
        let model = SessionTimelineModel(session: session.id)
        let added = SessionNote(
            id: NoteID(UUID()), sessionID: session.id, text: "added", createdAt: .now.addingTimeInterval(1))
        model.noteSaved(added)
        await model.load(from: store)
        #expect(model.currentNotes.map(\.text) == ["saved", "added"])
        #expect(await eventually { model.timeline.entries.filter { $0.category == .note }.count == 2 })
        // Changes after the read apply to what was read.
        model.noteDeleted(saved.id)
        #expect(model.currentNotes.map(\.text) == ["added"])
    }

    // MARK: The terminal is never touched

    /// 08.4, A20: a full-screen program keeps its alternate screen byte for
    /// byte while its timeline grows: task events, Return reports, a note,
    /// the timeline shown and searched, a live row selected. The app writes
    /// nothing into the PTY for any of it.
    @Test func timelineEventsNeverWriteIntoTheTerminal() async throws {
        let model = try launch()
        let project = model.addProject(directory: folder.path).id
        let item = try model.addResolvedSession(title: "Full screen", in: project, provider: .claude) {
            FixtureLaunch.python("altscreen.py", run: $0)
        }
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(await eventually { terminal.bufferText(.alt).contains("press x to exit") })
        let before = terminal.bufferText(.alt)
        let timeline = try await loadedTimeline(model, of: item)
        for event in ["SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop"] {
            hook(model, item, event)
        }
        model.receiveTerminalSignal(.programStatus("state=done"), for: item)
        model.inputSubmitted(item)
        #expect(await eventually(.seconds(3)) { timeline.timeline.tasks.count == 1 })
        let start = try #require(timeline.timeline.entries.first { $0.title == "Task started" })
        model.addNote("about the box", about: start, in: item)
        model.select(start, in: item)
        timeline.query = "task"
        try await Task.sleep(for: .milliseconds(700))
        #expect(model.historyFocus[item.id] == nil)
        #expect(terminal.bufferText(.alt) == before)
        #expect(terminal.text == before, "the alternate screen is still the active one")
        model.runtime.write(Array("x".utf8), to: item.run)
        #expect(await eventually { terminal.text.contains("ALT-EXIT") })
        await model.stopAll(mode: .forced(.standard))
    }
}

/// A clock that moves only when a test moves it (the app tests do not link
/// `AIDeskTestSupport`, see `docs/BUILD.md`).
final class TestClock: TimeSource {
    private let current = Mutex(
        Timestamp(
            wall: Date(timeIntervalSince1970: 1_792_494_192), monotonic: MonotonicInstant(nanoseconds: 1_000_000_000)))

    func now() -> Timestamp { current.withLock { $0 } }

    /// Both clocks move forward together.
    func advance(by duration: Duration) {
        current.withLock { time in
            let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
            time = Timestamp(
                wall: time.wall.addingTimeInterval(seconds), monotonic: time.monotonic.advanced(by: duration))
        }
    }

    /// Only the wall clock jumps, as when the user changes the time.
    func setWallClock(_ wall: Date) {
        current.withLock { time in time = Timestamp(wall: wall, monotonic: time.monotonic) }
    }
}
