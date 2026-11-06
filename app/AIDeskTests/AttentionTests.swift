import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// Agent statuses and attention in the app (phase 04, 04.11): fixture
/// sessions play the agent CLIs (`Fixtures/agent-events.sh`) and send their
/// hook events through the real `aidesk-hook` of the app bundle and the event
/// socket, or print terminal signals. No real CLI, no network.
@MainActor
@Suite(.serialized)
struct AttentionTests {
    /// A model listening on a socket under a short private directory, with
    /// two projects; the window is "open" so navigation behaves as in the app.
    @MainActor
    private final class Bench {
        let root: URL
        let model: AppModel
        let notifier = RecordingAttentionNotifier()
        let projectA: ProjectID
        let projectB: ProjectID

        init(hooks: Bool = true) throws {
            root = URL(filePath: "/tmp/aidesk-t-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
            for name in ["a", "b"] {
                try FileManager.default.createDirectory(
                    at: root.appending(path: name), withIntermediateDirectories: true)
            }
            model = AppModel(notifier: notifier, agentEventsRoot: hooks ? root : nil)
            projectA = model.addProject(directory: root.appending(path: "a").path).id
            projectB = model.addProject(directory: root.appending(path: "b").path).id
            model.shell.isWindowOpen = true
            if hooks { #expect(model.hub.endpoint != nil, "no event socket: \(model.hub.problem ?? "")") }
        }

        deinit { try? FileManager.default.removeItem(at: root) }

        /// Each session's action directory, by the name it started with
        /// (its title follows the terminal title later).
        private var directories: [SessionID: URL] = [:]

        func actions(_ title: String) -> URL { root.appending(path: "agents").appending(path: title) }

        /// A session that plays an agent; its actions are files in `actions(title)`.
        @discardableResult
        func agent(_ title: String, in project: ProjectID, provider: SessionProvider = .claude) throws -> SessionItem {
            let directory = actions(title).path
            let hub = model.hub
            let item = try model.addResolvedSession(title: title, in: project, provider: provider) { run in
                ResolvedLaunch(
                    executable: "/bin/zsh",
                    arguments: ["-f", FixturePaths.fixture("agent-events.sh"), directory, provider.rawValue],
                    workingDirectory: NSTemporaryDirectory(),
                    environment: ChildEnvironment.make(
                        appEnvironment: ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"], path: "/usr/bin:/bin",
                        lang: "en_US.UTF-8", run: run, agent: hub.endpoint?.environment ?? [:]),
                    hooks: hub.endpoint == nil ? .off : .attached)
            }
            directories[item.id] = actions(title)
            return item
        }

        private var actionNumber = 0

        /// Makes the session's fixture do `line` and waits until it did.
        func play(_ line: String, in item: SessionItem) async throws {
            actionNumber += 1
            let directory = try #require(directories[item.id])
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try line.write(
                to: directory.appending(path: String(format: "%04d.event", actionNumber)), atomically: true,
                encoding: .utf8)
            let terminal = try #require(model.runtime.terminal(for: item.run))
            let done = await eventually { terminal.text.contains("DID \(line)") }
            let left = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            let shown = terminal.text.trimmingCharacters(in: .whitespacesAndNewlines).suffix(300)
            #expect(
                done,
                "the fixture did not do \(line); files left: \(left), alive: \(item.isLive); the terminal shows: \(shown)"
            )
        }

        /// Makes the fixture do several lines in one pass, as a CLI does when
        /// two signals leave it at the same moment.
        func playTogether(_ lines: [String], in item: SessionItem) async throws {
            let directory = try #require(directories[item.id])
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let staging = root.appending(path: "staging-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            for line in lines {
                actionNumber += 1
                let name = String(format: "%04d.event", actionNumber)
                try line.write(to: staging.appending(path: name), atomically: true, encoding: .utf8)
            }
            // Moved in together, so the fixture finds them in the same pass.
            for name in try FileManager.default.contentsOfDirectory(atPath: staging.path).sorted() {
                try FileManager.default.moveItem(at: staging.appending(path: name), to: directory.appending(path: name))
            }
            let terminal = try #require(model.runtime.terminal(for: item.run))
            let done = await eventually { lines.allSatisfy { terminal.text.contains("DID \($0)") } }
            #expect(done, "the fixture did not do \(lines)")
        }

        /// The window shows `item` in focus, as after a click on its tab.
        func look(at item: SessionItem) {
            model.activate(item)
            model.focusChanged(windowIsKey: true, appIsActive: true)
        }

        func finish() async {
            await model.stopAll(mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
            model.hub.stop()
        }
    }

    /// A19: the hook events of two concurrent runs reach only their own
    /// session; a message naming one session with another's run is refused.
    @Test func eventsOfConcurrentRunsDoNotMix() async throws {
        let bench = try Bench()
        let first = try bench.agent("First", in: bench.projectA)
        let second = try bench.agent("Second", in: bench.projectA)
        #expect(first.hooks == .attached)

        try await bench.play("hook PermissionRequest", in: first)
        #expect(await eventually { first.agentStatus.state == .waitingForInput })
        #expect(first.agentStatus.source == .providerHook)
        #expect(first.agentStatus.detail == .permission)
        #expect(second.agentStatus == .unknown)

        try await bench.play("hook Stop", in: second)
        #expect(await eventually { second.agentStatus.state == .taskCompleted })
        #expect(first.agentStatus.state == .waitingForInput)

        // The hook command run with the first session's ID and the second's run.
        let refused = bench.model.hub.refused
        let forged = RunIdentity(session: first.id, run: second.run.run)
        try await HookCommand.run(
            ["claude", "Stop"], run: forged, socket: try #require(bench.model.hub.endpoint?.socket))
        #expect(await eventually { bench.model.hub.refused == refused + 1 })
        #expect(first.agentStatus.state == .waitingForInput)
        #expect(bench.model.hub.lastRefusal?.contains("no run") == true)
        await bench.finish()
    }

    /// F12: the status-line command and a Codex hook, as the CLIs run them,
    /// report the limits of AIDesk's live sessions; a forged run reports nothing.
    @Test func theLimitsReachTheBoardFromLiveSessionsOnly() async throws {
        let bench = try Bench()
        let claude = try bench.agent("Checkout", in: bench.projectA)
        let socket = try #require(bench.model.hub.endpoint?.socket)
        let statusLine =
            #"{"cwd":"/secret","rate_limits":{"five_hour":{"used_percentage":42.4,"resets_at":1893456000},"#
            + #""seven_day":{"used_percentage":81,"resets_at":1893456000}}}"#
        let forged = RunIdentity(session: claude.id, run: RunID(UUID()))
        let refused = bench.model.hub.refused
        try await HookCommand.run(["claude", "StatusLine"], run: forged, socket: socket, input: statusLine)
        #expect(await eventually { bench.model.hub.refused == refused + 1 })
        #expect(bench.model.usage.reports[.claude] == nil)
        try await HookCommand.run(["claude", "StatusLine"], run: claude.run, socket: socket, input: statusLine)
        #expect(await eventually { bench.model.usage.reports[.claude] != nil })
        let report = try #require(bench.model.usage.reports[.claude])
        #expect(report.fiveHour?.usedPercent == 42)
        #expect(report.week?.level == .high)
        #expect(report.sessionTitle == "Checkout")
        // A status line without limits says nothing to the app.
        let accepted = bench.model.hub.accepted
        try await HookCommand.run(["claude", "StatusLine"], run: claude.run, socket: socket, input: #"{"cwd":"/"}"#)
        try await Task.sleep(for: .milliseconds(200))
        #expect(bench.model.hub.accepted == accepted)
        await bench.finish()
    }

    /// TESTING.md, UI regression 8, in the model: a hidden session of another
    /// project asks for a permission → its badge, a notification, the Dock
    /// counter; Cmd+Shift+U opens exactly that session, which is then read.
    @Test func aWaitingSessionElsewhereIsBadgedNotifiedAndJumpedTo() async throws {
        let bench = try Bench()
        let here = try bench.agent("Here", in: bench.projectA)
        let waiting = try bench.agent("Waiting", in: bench.projectB)
        bench.look(at: here)
        #expect(bench.model.selectedProjectID == bench.projectA)

        try await bench.play("hook UserPromptSubmit", in: waiting)
        try await bench.play("hook PermissionRequest", in: waiting)
        #expect(await eventually { bench.model.attention.item(for: waiting.id)?.reason == .inputRequired })
        #expect(bench.model.attentionItems(in: bench.projectB).count == 1)
        #expect(bench.model.attentionItems(in: bench.projectA).isEmpty)
        #expect(bench.model.attentionElsewhere?.item === waiting)
        #expect(await eventually { bench.notifier.posted.count == 1 })
        let notice = try #require(bench.notifier.posted.first)
        #expect(notice.session == waiting.id)
        #expect(notice.title == "Claude Code is waiting for permission")
        #expect(notice.body == "Waiting · b")
        #expect(bench.notifier.badge == 1)
        // The history keeps what the notification showed (F28).
        #expect(bench.model.notificationHistory.notices.map(\.title) == [notice.title])
        #expect(bench.model.notificationHistory.notices.first?.body == notice.body)

        bench.model.showNextAttention()
        #expect(bench.model.selectedProjectID == bench.projectB)
        #expect(bench.model.activeSession === waiting)
        #expect(bench.model.attention.items.isEmpty, "shown in focus is read")
        #expect(bench.notifier.withdrawn == [waiting.id])
        #expect(bench.notifier.badge == 0)
        // The agent goes on after the permission: nothing comes back.
        try await bench.play("hook PostToolUse", in: waiting)
        #expect(await eventually { waiting.agentStatus.state == .working })
        #expect(bench.notifier.posted.count == 1)
        await bench.finish()
    }

    /// The session the user looks at is never notified or badged; when the
    /// app is in the background the same event notifies.
    @Test func theSessionInFocusIsNotNotified() async throws {
        let bench = try Bench()
        let item = try bench.agent("Focus", in: bench.projectA)
        bench.look(at: item)
        try await bench.play("hook Stop", in: item)
        #expect(await eventually { item.agentStatus.state == .taskCompleted })
        try await Task.sleep(for: .milliseconds(400))
        #expect(bench.model.attention.items.isEmpty)
        #expect(bench.notifier.posted.isEmpty)

        bench.model.focusChanged(appIsActive: false)
        try await bench.play("hook UserPromptSubmit", in: item)
        try await bench.play("hook Stop", in: item)
        #expect(await eventually { bench.notifier.posted.count == 1 })
        #expect(bench.notifier.posted.first?.title == "Claude Code finished its task")
        #expect(bench.notifier.badge == 1)
        bench.model.focusChanged(appIsActive: true)
        #expect(bench.model.attention.items.isEmpty, "coming back to the app reads the session it shows")
        await bench.finish()
    }

    /// Codex ends a turn with OSC 9 and its Stop hook a moment later: one
    /// notification, with the more specific reason.
    @Test func oneTurnGivesOneNotification() async throws {
        let bench = try Bench()
        bench.look(at: try bench.agent("Here", in: bench.projectA))
        let codex = try bench.agent("Codex", in: bench.projectB, provider: .codex)
        try await bench.playTogether(["notify", "hook Stop"], in: codex)
        #expect(await eventually { bench.model.attention.item(for: codex.id)?.reason == .taskCompleted })
        // Waited for, not timed: the main actor may lag while other suites run.
        #expect(await eventually { !bench.notifier.posted.isEmpty })
        try await Task.sleep(for: .milliseconds(500))
        #expect(bench.notifier.posted.map(\.title) == ["Codex finished its task"])
        await bench.finish()
    }

    /// Without hooks (or when the transport fails) the status stays unknown
    /// and the terminal keeps working; Claude's own terminal status still counts.
    @Test func withoutTheTransportTheStatusIsUnknownAndTheTerminalWorks() async throws {
        let bench = try Bench()
        let item = try bench.agent("Lost", in: bench.projectA)
        bench.model.hub.stop()  // the socket is gone
        try await bench.play("hook PermissionRequest", in: item)
        try await Task.sleep(for: .milliseconds(300))
        #expect(item.agentStatus == .unknown)
        #expect(item.agentDescription == "status unknown")
        #expect(item.isLive)
        let terminal = try #require(bench.model.runtime.terminal(for: item.run))
        bench.model.runtime.write(Array("x".utf8), to: item.run)
        #expect(await eventually { terminal.text.contains("x") })

        try await bench.play("osc state=blocked:kind=permission", in: item)
        #expect(await eventually { item.agentStatus.state == .waitingForInput })
        #expect(item.agentStatus.source == .terminalSignal)

        // New sessions start without hooks and say why (no real CLI is started here).
        #expect(bench.model.hub.endpoint == nil)
        #expect(bench.model.hub.problem == "agent events stopped")
        await bench.finish()
    }

    @Test func terminalSignalsWithoutHooks() async throws {
        let bench = try Bench(hooks: false)
        bench.look(at: try bench.agent("Here", in: bench.projectA))
        let claude = try bench.agent("Claude", in: bench.projectB)
        #expect(claude.hooks == .off)
        try await bench.play("osc state=working", in: claude)
        #expect(await eventually { claude.agentStatus.state == .working })
        try await bench.play("osc state=done", in: claude)
        #expect(await eventually { claude.agentStatus.state == .taskCompleted })
        #expect(bench.model.attention.item(for: claude.id)?.reason == .taskCompleted)

        let shell = try bench.agent("Shell", in: bench.projectB, provider: .shell)
        try await bench.play("bell", in: shell)
        try await Task.sleep(for: .milliseconds(200))
        #expect(bench.model.attention.item(for: shell.id) == nil, "a bell is only inferred")
        try await bench.play("osc state=blocked", in: shell)
        try await Task.sleep(for: .milliseconds(200))
        #expect(shell.agentStatus == .unknown, "a status sequence in a shell is not an agent status")
        try await bench.play("notify", in: shell)
        #expect(await eventually { bench.model.attention.item(for: shell.id)?.reason == .attentionSignal })
        await bench.finish()
    }

    /// Duplicates, events older than the status, events of an ended run.
    @Test func duplicateLateAndStaleMessagesDoNotCorruptTheStatus() async throws {
        let bench = try Bench()
        let item = try bench.agent("Agent", in: bench.projectA)
        let socket = try #require(bench.model.hub.endpoint?.socket)
        let start = Date()
        func message(_ event: String, at seconds: Double, id: UUID = UUID()) -> HookMessage {
            HookMessage(
                id: id, run: item.run, provider: .claude, event: event, sentAt: start.addingTimeInterval(seconds))
        }
        try HookCommand.send(message("Stop", at: 2), to: socket)
        #expect(await eventually { item.agentStatus.state == .taskCompleted })
        // The prompt of the same turn, delivered late.
        try HookCommand.send(message("UserPromptSubmit", at: 1), to: socket)
        let duplicateID = UUID()
        try HookCommand.send(message("PermissionRequest", at: 3, id: duplicateID), to: socket)
        #expect(await eventually { item.agentStatus.state == .waitingForInput })
        try HookCommand.send(message("UserPromptSubmit", at: 4), to: socket)
        #expect(await eventually { item.agentStatus.state == .working })
        try HookCommand.send(message("PermissionRequest", at: 5, id: duplicateID), to: socket)
        try await Task.sleep(for: .milliseconds(300))
        #expect(item.agentStatus.state == .working, "a message delivered twice counts once")
        #expect(item.agentEvents.filter { $0.metadata["event"] == "PermissionRequest" }.count == 1)

        await bench.model.stopAll(mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        #expect(await eventually { !item.isLive })
        #expect(item.agentStatus.state == .unknown)
        let refused = bench.model.hub.refused
        try HookCommand.send(message("Stop", at: 6), to: socket)
        #expect(await eventually { bench.model.hub.refused == refused + 1 })
        #expect(item.agentStatus.state == .unknown)
        bench.model.hub.stop()
    }

    /// A20: statuses and their times live outside the terminal: a full-screen
    /// program on the alternate screen keeps exactly what it drew while
    /// its session's status changes, and the app writes nothing to the PTY.
    @Test func statusesNeverWriteIntoTheTerminal() async throws {
        let bench = try Bench()
        let item = try bench.model.addResolvedSession(title: "Full screen", in: bench.projectA, provider: .claude) {
            FixtureLaunch.python("altscreen.py", run: $0)
        }
        let terminal = try #require(bench.model.runtime.terminal(for: item.run))
        #expect(await eventually { terminal.bufferText(.alt).contains("press x to exit") })
        let before = terminal.bufferText(.alt)
        let socket = try #require(bench.model.hub.endpoint?.socket)
        for event in ["UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop"] {
            try HookCommand.send(
                HookMessage(id: UUID(), run: item.run, provider: .claude, event: event, sentAt: Date()), to: socket)
        }
        bench.model.receiveTerminalSignal(.programStatus("state=done"), for: item)
        #expect(await eventually { item.agentStatus.state == .taskCompleted })
        try await Task.sleep(for: .milliseconds(300))
        #expect(terminal.bufferText(.alt) == before)
        #expect(terminal.text == before, "the alternate screen is still the active one")
        bench.model.runtime.write(Array("x".utf8), to: item.run)
        #expect(await eventually { terminal.text.contains("ALT-EXIT") })
        await bench.finish()
    }

    /// 04.10, Q14: a spinner in the title renames nothing; real changes reach
    /// the tab at most twice a second, the last one last; a manual name stays.
    @Test func titlesAreSuggestionsAtMostTwiceASecond() async throws {
        let bench = try Bench(hooks: false)
        let item = try bench.agent("Agent", in: bench.projectA, provider: .codex)
        item.observeTerminalTitle("⠋ proj-a")
        #expect(item.title == "proj-a")
        for frame in ["⠙", "⠹", "⠸", "⠼"] { item.observeTerminalTitle("\(frame) proj-a") }
        item.observeTerminalTitle("Fix the bug | proj-a")
        item.observeTerminalTitle("Fix the tests | proj-a")
        #expect(item.title == "proj-a", "a second change within 0.5 s waits")
        #expect(await eventually(.seconds(2)) { item.title == "Fix the tests | proj-a" })
        #expect(item.session.titleSource == .terminal)

        bench.model.rename(item, to: "My name")
        item.observeTerminalTitle("Another topic")
        try await Task.sleep(for: .milliseconds(700))
        #expect(item.title == "My name")
        #expect(item.session.terminalTitle == "Another topic")

        // Through the terminal: a flickering title at 10 changes a second.
        let shell = try bench.agent("Flicker", in: bench.projectA, provider: .codex)
        for frame in ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧"] {
            try await bench.play("title \(frame) proj-b", in: shell)
        }
        #expect(shell.title == "proj-b")
        await bench.finish()
    }

    // MARK: Review of phase 04 (PR #6)

    /// PR 17 review: background work killed by the user leaves no hook; the
    /// session does not stay "working" forever, and the silence asks nothing.
    @Test func backgroundWorkWithoutReportsEndsInAnUnknownStatus() async throws {
        let bench = try Bench()
        bench.look(at: try bench.agent("Here", in: bench.projectA))
        bench.model.backgroundSilenceLimit = .milliseconds(100)
        let item = try bench.agent("Agent", in: bench.projectB)
        let socket = try #require(bench.model.hub.endpoint?.socket)
        try HookCommand.send(
            HookMessage(
                id: UUID(), run: item.run, provider: .claude, event: "Stop", sentAt: Date(),
                fields: ["background_tasks": "1"]), to: socket)
        #expect(await eventually { item.agentStatus.detail == .background })
        #expect(await eventually { item.agentStatus.state == .unknown })
        #expect(bench.model.attention.item(for: item.id) == nil)
        #expect(item.agentDescription == "status unknown")
        #expect(item.lastAgentEvent?.metadata[TaskRules.Key.state] == AgentState.unknown.rawValue, "in the log too")
    }

    /// F30 (the user, 2026-11-05): an agent's background command running
    /// longer than the silence limit (15 min; a Mac asleep counts too) lost
    /// the working ring while the command went on. Now the claim lasts while
    /// the processes the work left run: a helper that ran before the first
    /// task (an MCP server) does not count, and once the command ends with
    /// no report, the status is unknown as before.
    @Test func backgroundWorkLastsWhileItsProcessesRun() async throws {
        let bench = try Bench()
        bench.look(at: try bench.agent("Here", in: bench.projectA))
        bench.model.backgroundSilenceLimit = .milliseconds(300)
        let item = try bench.agent("Agent", in: bench.projectB)
        try await bench.play("spawn 30", in: item)
        try await bench.play("hook UserPromptSubmit", in: item)
        #expect(await eventually { item.agentStatus.state == .working && item.helperProcesses != nil })
        try await bench.play("spawn 3", in: item)
        try await bench.play(#"hookjson Stop "background_tasks":[{"type":"shell"}]"#, in: item)
        #expect(await eventually { item.agentStatus.detail == .background })
        // The command (and whatever the fixture ran that moment, gone at once); the helper is left out below.
        #expect(await eventually { !item.backgroundProcesses.isEmpty })
        // Several limits pass while the command runs: still working, the ring stays.
        try await Task.sleep(for: .milliseconds(1500))
        #expect(item.agentStatus.state == .working && item.agentStatus.detail == .background)
        #expect(item.indicator == .working)
        // The command ended and nothing reported: unknown, though the helper runs on; nothing asked.
        #expect(await eventually(.seconds(5)) { item.agentStatus.state == .unknown })
        #expect(bench.model.attention.item(for: item.id) == nil)
        await bench.finish()
    }

    /// A tool finishing beside a permission request (a subagent, a parallel
    /// call) keeps the wait, its item and its notice; the tool the permission
    /// was for ends it.
    @Test func aParallelToolDoesNotEndAWaitForPermission() async throws {
        let bench = try Bench()
        bench.look(at: try bench.agent("Here", in: bench.projectA))
        let item = try bench.agent("Agent", in: bench.projectB)
        let socket = try #require(bench.model.hub.endpoint?.socket)
        let start = Date()
        func send(_ event: String, at seconds: Double, _ fields: [String: String] = [:]) throws {
            try HookCommand.send(
                HookMessage(
                    id: UUID(), run: item.run, provider: .claude, event: event,
                    sentAt: start.addingTimeInterval(seconds), fields: fields), to: socket)
        }
        try send("UserPromptSubmit", at: 0)
        try send("PermissionRequest", at: 1, ["tool_name": "Bash"])
        #expect(await eventually { bench.model.attention.item(for: item.id)?.reason == .inputRequired })
        #expect(await eventually { bench.notifier.posted.count == 1 })
        try send("PostToolUse", at: 2, ["tool_name": "Read", "agent_id": "a1"])
        try send("PostToolUse", at: 3, ["tool_name": "Bash", "agent_id": "a1"])
        #expect(await eventually { item.agentEvents.count { $0.metadata["event"] == "PostToolUse" } == 2 })
        #expect(item.agentStatus.state == .waitingForInput)
        #expect(bench.model.attention.item(for: item.id)?.reason == .inputRequired)
        #expect(bench.notifier.withdrawn.isEmpty)
        #expect(item.lastAgentEvent?.metadata["event"] == "PermissionRequest", "only a change replaces it")
        try send("PostToolUse", at: 4, ["tool_name": "Bash"])
        #expect(await eventually { item.agentStatus.state == .working })
        #expect(bench.model.attention.item(for: item.id) == nil)
        await bench.finish()
    }

    /// A terminal signal is ordered by when the terminal read it: one read
    /// before a hook but handled after it does not undo the hook.
    @Test func aTerminalSignalIsOrderedByWhenItWasRead() async throws {
        let bench = try Bench()
        let item = try bench.agent("Agent", in: bench.projectA)
        let socket = try #require(bench.model.hub.endpoint?.socket)
        let start = Date()
        try HookCommand.send(
            HookMessage(id: UUID(), run: item.run, provider: .claude, event: "PermissionRequest", sentAt: start),
            to: socket)
        #expect(await eventually { item.agentStatus.state == .waitingForInput })
        bench.model.receiveTerminalSignal(
            .programStatus("state=working"), at: start.addingTimeInterval(-0.08), for: item)
        #expect(item.agentStatus.state == .waitingForInput)
        bench.model.receiveTerminalSignal(.programStatus("state=working"), at: start.addingTimeInterval(1), for: item)
        #expect(item.agentStatus.state == .working)
        await bench.finish()
    }

    /// The run ends while its agent waits: the wait and its notice go, a
    /// finished turn stays. A signal the terminal read before the end but
    /// handed over after it changes nothing.
    @Test func theEndOfARunEndsItsWait() async throws {
        let bench = try Bench()
        bench.look(at: try bench.agent("Here", in: bench.projectA))
        let waiting = try bench.agent("Waiting", in: bench.projectB)
        let finished = try bench.agent("Finished", in: bench.projectB)
        try await bench.play("hook PermissionRequest", in: waiting)
        try await bench.play("hook Stop", in: finished)
        #expect(await eventually { bench.notifier.posted.count == 2 })
        bench.model.forceStop(waiting)
        bench.model.forceStop(finished)
        #expect(await eventually { waiting.agentStatus.detail == .ended && finished.agentStatus.detail == .ended })
        #expect(bench.model.attention.items.map(\.session) == [finished.id])
        #expect(bench.notifier.withdrawn == [waiting.id])
        #expect(bench.notifier.badge == 1)

        let beforeTheEnd = try #require(waiting.endedAt).addingTimeInterval(-0.05)
        bench.model.receiveTerminalSignal(
            .programStatus("state=blocked:kind=permission"), at: beforeTheEnd, for: waiting)
        bench.model.receiveTerminalSignal(.notification(code: 9), at: beforeTheEnd, for: waiting)
        #expect(waiting.agentStatus.detail == .ended)
        #expect(bench.model.attention.item(for: waiting.id) == nil)
        await bench.finish()
    }

    /// "Mark as Unread" on the session in view stays while the user goes on
    /// working in it; reading it later removes it.
    @Test func theUsersMarkStaysWhileTheAgentWorks() async throws {
        let bench = try Bench()
        let item = try bench.agent("Marked", in: bench.projectA)
        bench.look(at: item)
        bench.model.markUnread(item)
        try await bench.play("hook UserPromptSubmit", in: item)
        #expect(await eventually { item.agentStatus.state == .working })
        #expect(bench.model.attention.item(for: item.id)?.reason == .userMark)
        bench.look(at: try bench.agent("Other", in: bench.projectA))
        bench.look(at: item)
        #expect(bench.model.attention.item(for: item.id) == nil)
        await bench.finish()
    }

    /// "Mark as Unread" from the tab's menu (the second beta day, 2026-10-29):
    /// the menu's Islands panel takes the key status while it is open, so the
    /// mark comes with the window not key; the window key again must not read
    /// the session the user has just marked.
    @Test func aMarkFromTheTabsMenuStays() async throws {
        let bench = try Bench()
        let item = try bench.agent("Marked", in: bench.projectA)
        bench.look(at: item)
        bench.model.focusChanged(windowIsKey: false)
        bench.model.markUnread(item)
        bench.model.focusChanged(windowIsKey: true)
        #expect(bench.model.attention.item(for: item.id)?.reason == .userMark)
        #expect(bench.notifier.badge == 1)
        bench.look(at: try bench.agent("Other", in: bench.projectA))
        bench.look(at: item)
        #expect(bench.model.attention.item(for: item.id) == nil)
        await bench.finish()
    }

    /// An archived session leaves the queue: no badge, no banner.
    @Test func anArchivedSessionLeavesTheQueue() async throws {
        let bench = try Bench()
        bench.look(at: try bench.agent("Here", in: bench.projectA))
        let item = try bench.agent("Done", in: bench.projectB)
        try await bench.play("hook Stop", in: item)
        #expect(await eventually { bench.model.attention.item(for: item.id)?.reason == .taskCompleted })
        bench.model.forceStop(item)
        #expect(await eventually { !item.isLive })
        #expect(bench.model.archive(item))
        #expect(bench.model.attention.items.isEmpty)
        #expect(bench.model.attentionElsewhere == nil)
        #expect(bench.notifier.badge == 0)
        #expect(item.visibility == .archived)
        await bench.finish()
    }

    /// `/new` in Codex: the hooks bring a new session ID, and `codex resume`
    /// needs the newest one.
    @Test func aNewCodexSessionInTheSameProcessUpdatesTheReference() async throws {
        let bench = try Bench()
        let item = try bench.agent("Codex", in: bench.projectA, provider: .codex)
        let socket = try #require(bench.model.hub.endpoint?.socket)
        let start = Date()
        for (seconds, reference) in [(1.0, "019a-first"), (2.0, "019b-second")] {
            try HookCommand.send(
                HookMessage(
                    id: UUID(), run: item.run, provider: .codex, event: "SessionStart",
                    sentAt: start.addingTimeInterval(seconds), fields: ["session_id": reference]), to: socket)
            #expect(await eventually { item.providerSessionRef?.value == reference })
        }
        await bench.finish()
    }

    /// Notifications switched off while a notice waits its moment: it is not
    /// posted. The Dock counter is a setting of its own.
    @Test func noticesWaitingWhenNotificationsAreSwitchedOffAreNotPosted() async throws {
        let bench = try Bench()
        bench.look(at: try bench.agent("Here", in: bench.projectA))
        let item = try bench.agent("Elsewhere", in: bench.projectB)
        let socket = try #require(bench.model.hub.endpoint?.socket)
        try HookCommand.send(
            HookMessage(id: UUID(), run: item.run, provider: .claude, event: "Stop", sentAt: Date()), to: socket)
        #expect(await eventually { bench.model.attention.item(for: item.id) != nil })
        bench.model.attentionSettings.set(.notifications, false)
        try await Task.sleep(for: AppModel.noticeDelay * 2)
        #expect(bench.notifier.posted.isEmpty)
        #expect(bench.notifier.badge == 1)
        await bench.finish()
    }

    /// A title applied directly once the interval is over drops an older one
    /// still waiting, also when the main actor was too busy to apply that one
    /// in time.
    @Test func aNewerTitleIsNeverFollowedByAnOlderOne() async throws {
        let bench = try Bench(hooks: false)
        let item = try bench.agent("Agent", in: bench.projectA, provider: .codex)
        item.observeTerminalTitle("First")
        item.observeTerminalTitle("Second")
        #expect(item.title == "First", "the second waits for the interval")
        // The interval is over, but the task of the second has not run yet
        // (the main actor was busy): the third is applied directly.
        item.titleClock = { .now + .seconds(1) }
        item.observeTerminalTitle("Third")
        #expect(item.title == "Third")
        try await Task.sleep(for: SessionItem.titleInterval + .milliseconds(300))
        #expect(item.title == "Third")
        await bench.finish()
    }

    /// The bundled hook command: one line in `HookMessage` format with the
    /// allowed fields only, nothing on stdout, exit 0 — also without an app.
    @Test func theBundledHookCommandSendsOnlyTheAllowedFields() async throws {
        _ = try #require(AgentHub.bundledHookCommand, "aidesk-hook is in the app bundle")
        let directory = URL(filePath: "/tmp/aidesk-t-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let socket = directory.appending(path: "e.sock").path
        let lines = LineBox()
        let server = EventSocketServer(path: socket) { line in lines.add(line) }
        try server.start()
        defer { server.stop() }

        let run = RunIdentity.make()
        let input = """
            {"hook_event_name":"PermissionRequest","session_id":"s-1","prompt":"secret prompt","agent_id":"a1",
            "tool_name":"Bash","tool_input":{"command":"rm -rf /"},"cwd":"/Users/u/p","stop_hook_active":false}
            """
        let result = try await HookCommand.run(["claude", "PermissionRequest"], run: run, socket: socket, input: input)
        #expect(result.output.isEmpty && result.errorOutput.isEmpty)
        #expect(result.termination == .exited(code: 0))
        #expect(await eventually { lines.count == 1 })
        let message = try HookMessage.parse(try #require(lines.first))
        #expect(message.run == run)
        #expect(message.provider == .claude)
        #expect(message.event == "PermissionRequest")
        #expect(
            message.fields == [
                "hook_event_name": "PermissionRequest", "session_id": "s-1", "tool_name": "Bash", "agent_id": "a1",
            ])
        #expect(abs(message.sentAt.timeIntervalSinceNow) < 10)

        // F3: Claude's Stop names its background work; only how many leaves
        // the hook. F18: a watch (`monitor`) is not work that ends.
        let stop = """
            {"hook_event_name":"Stop","session_id":"s-1","last_assistant_message":"secret reply",
            "background_tasks":[{"id":"b1","type":"shell","status":"running","command":"npm test"},
            {"id":"b2","type":"shell","status":"running","command":"sleep 60"},
            {"id":"m1","type":"monitor","status":"running","description":"artifact comments"}]}
            """
        try await HookCommand.run(["claude", "Stop"], run: run, socket: socket, input: stop)
        #expect(await eventually { lines.count == 2 })
        let paused = try HookMessage.parse(try #require(lines.last))
        #expect(paused.fields == ["hook_event_name": "Stop", "session_id": "s-1", "background_tasks": "2"])
        let watching = """
            {"hook_event_name":"Stop","session_id":"s-1",
            "background_tasks":[{"id":"m1","type":"monitor","status":"running","description":"artifact comments"}]}
            """
        try await HookCommand.run(["claude", "Stop"], run: run, socket: socket, input: watching)
        #expect(await eventually { lines.count == 3 })
        let finished = try HookMessage.parse(try #require(lines.last))
        #expect(finished.fields == ["hook_event_name": "Stop", "session_id": "s-1", "background_tasks": "0"])

        // No app: still nothing printed and exit 0, at once.
        server.stop()
        let clock = ContinuousClock()
        let started = clock.now
        let alone = try await HookCommand.run(["codex", "Stop"], run: run, socket: socket, input: "not json")
        #expect(alone.termination == .exited(code: 0))
        #expect(alone.output.isEmpty && alone.errorOutput.isEmpty)
        #expect(clock.now - started < .seconds(2))
    }
}

/// Plays the hook command: the bundled `aidesk-hook`, or a message written
/// straight to the socket.
@MainActor
enum HookCommand {
    @discardableResult
    static func run(_ arguments: [String], run: RunIdentity, socket: String, input: String = "{}") async throws
        -> ProcessRunResult
    {
        let hook = try #require(AgentHub.bundledHookCommand)
        let script = FileManager.default.temporaryDirectory.appending(path: "hook-input-\(UUID().uuidString)")
        try input.write(to: script, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: script) }
        // The shell gives the hook its stdin, as the CLI's pipe would.
        return try await ProcessRunner.run(
            "/bin/sh", ["-c", "exec \"$0\" \"$@\" < \"$HOOK_INPUT\"", hook] + arguments,
            environment: [
                "AIDESK_EVENTS_SOCKET": socket, "AIDESK_SESSION_ID": run.session.description,
                "AIDESK_RUN_ID": run.run.description, "HOOK_INPUT": script.path, "PATH": "/usr/bin:/bin",
            ], timeout: .seconds(5))
    }

    static func send(_ message: HookMessage, to path: String) throws {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        try #require(descriptor >= 0)
        defer { close(descriptor) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: Array(path.utf8))
            raw[path.utf8.count] = 0
        }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        try #require(connected == 0)
        var line = message.encoded()
        line.append(0x0A)
        _ = line.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
    }
}

private final class LineBox: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [Data] = []

    func add(_ line: Data) { lock.withLock { lines.append(line) } }
    var count: Int { lock.withLock { lines.count } }
    var first: Data? { lock.withLock { lines.first } }
    var last: Data? { lock.withLock { lines.last } }
}
