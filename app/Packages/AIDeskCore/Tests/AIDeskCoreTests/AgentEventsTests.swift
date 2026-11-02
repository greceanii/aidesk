import AIDeskCore
import AIDeskTestSupport
import Foundation
import Synchronization
import Testing

/// An answer of `codex app-server` to `hooks/list`, shaped as Codex 0.162.1
/// gives it (phase 04): the user's own hooks and the app's session-flag hooks.
enum CodexTrustSamples {
    static func answer() -> String {
        func hook(_ event: String, _ key: String) -> [String: Any] {
            [
                "key": "/<session-flags>/config.toml:\(key):0:0", "eventName": event, "source": "sessionFlags",
                "command": "\"$AIDESK_HOOK\" codex x", "currentHash": "sha256:\(key)", "trustStatus": "untrusted",
            ]
        }
        let user: [String: Any] = [
            "key": "/Users/u/.codex/hooks.json:stop:0:0", "eventName": "stop", "source": "user",
            "command": "/Users/u/hook.sh", "currentHash": "sha256:user", "trustStatus": "trusted",
        ]
        let result: [String: Any] = [
            "id": 2,
            "result": [
                "data": [["cwd": "/p", "hooks": [user, hook("stop", "stop"), hook("sessionStart", "session_start")]]]
            ],
        ]
        let lines: [[String: Any]] = [["id": 1, "result": [:] as [String: Any]], ["method": "x"], result]
        return lines.map { String(decoding: try! JSONSerialization.data(withJSONObject: $0), as: UTF8.self) }
            .joined(separator: "\n") + "\n"
    }

    static let expectedTable =
        #"hooks.state={"/<session-flags>/config.toml:session_start:0:0"={trusted_hash="sha256:session_start"},"#
        + #""/<session-flags>/config.toml:stop:0:0"={trusted_hash="sha256:stop"}}"#
}

struct HookMessageTests {
    private let run = RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))

    @Test func roundTripsAndKeepsOnlyTheAllowedFields() throws {
        let message = HookMessage(
            id: UUID(), run: run, provider: .claude, event: "Stop",
            sentAt: Date(timeIntervalSince1970: 1_800_000_000.5),
            fields: ["session_id": "abc", "prompt": "secret text", "tool_name": String(repeating: "x", count: 500)])
        #expect(message.fields["prompt"] == nil)
        #expect(message.fields["tool_name"]?.count == HookMessage.maximumFieldLength)
        #expect(HookMessage.payloadFields.contains("agent_id"), "a subagent's tool calls are told apart")
        let parsed = try HookMessage.parse(message.encoded())
        #expect(parsed == message)
    }

    @Test func theAppFiltersTheFieldsAgain() throws {
        let line = """
            {"v":1,"id":"\(UUID().uuidString)","session":"\(run.session)","run":"\(run.run)","provider":"codex",\
            "event":"Stop","sentAt":1800000000,"fields":{"last_assistant_message":"reply text","turn_id":"t1"}}
            """
        let parsed = try HookMessage.parse(Data(line.utf8))
        #expect(parsed.fields == ["turn_id": "t1"])
        #expect(parsed.provider == .codex)
    }

    @Test(arguments: [
        (#"not json"#, HookMessage.Problem.notAMessage),
        (
            #"{"v":2,"id":"x","session":"x","run":"x","provider":"claude","event":"Stop","sentAt":1}"#,
            .unsupportedVersion(2)
        ),
        (#"{"v":1,"id":"x","session":"","run":"","provider":"claude","event":"Stop","sentAt":1}"#, .missingRun),
    ])
    func rejectsWhatIsNotAMessage(line: String, problem: HookMessage.Problem) {
        #expect(throws: problem) { try HookMessage.parse(Data(line.utf8)) }
    }

    @Test func rejectsUnknownProvidersEventsAndLongLines() {
        func line(provider: String, event: String) -> Data {
            Data(
                """
                {"v":1,"id":"\(UUID().uuidString)","session":"\(run.session)","run":"\(run.run)",\
                "provider":"\(provider)","event":"\(event)","sentAt":1}
                """.utf8)
        }
        #expect(throws: HookMessage.Problem.unknownProvider("gemini")) {
            try HookMessage.parse(line(provider: "gemini", event: "Stop"))
        }
        #expect(throws: HookMessage.Problem.invalidEvent("Stop; rm")) {
            try HookMessage.parse(line(provider: "claude", event: "Stop; rm"))
        }
        #expect(throws: HookMessage.Problem.tooLong) {
            try HookMessage.parse(Data(count: HookMessage.maximumLineBytes + 1))
        }
    }
}

struct AgentStatusMachineTests {
    private let run = RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func hook(
        _ state: AgentState, at seconds: Double, _ detail: AgentStatusDetail? = nil, tool: String? = nil
    ) -> AgentObservation {
        AgentObservation(
            kind: .agentStateReported, source: .providerHook, confidence: .confirmed, state: state, detail: detail,
            tool: tool, occurredAt: start.addingTimeInterval(seconds))
    }

    @Test func followsTheEventsOfItsRun() {
        var machine = AgentStatusMachine(run: run)
        #expect(machine.apply(hook(.working, at: 1), of: run, receivedAt: start) == .changed(from: .unknown))
        #expect(machine.status.state == .working)
        #expect(machine.status.since == start.addingTimeInterval(1))
        #expect(machine.apply(hook(.waitingForInput, at: 2, .permission), of: run, receivedAt: start) != .unchanged)
        #expect(machine.status.detail == .permission)
        _ = machine.apply(hook(.taskCompleted, at: 3), of: run, receivedAt: start)
        #expect(machine.status.state == .taskCompleted)
        #expect(machine.status.source == .providerHook)
    }

    /// F3: Claude's Stop with background work in flight keeps the agent
    /// working; the terminal's own "done" and "idle" of that pause add
    /// nothing, its next turn and the next Stop move it on.
    @Test func backgroundWorkOutlivesTheTerminalsDone() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.working, at: 1), of: run, receivedAt: start)
        _ = machine.apply(hook(.working, at: 2, .background), of: run, receivedAt: start)
        #expect(machine.status.detail == .background)
        func terminal(_ state: AgentState, at seconds: Double) -> AgentObservation {
            AgentObservation(
                kind: .agentStateReported, source: .terminalSignal, confidence: .confirmed, state: state,
                occurredAt: start.addingTimeInterval(seconds))
        }
        #expect(machine.apply(terminal(.taskCompleted, at: 3), of: run, receivedAt: start) == .unchanged)
        #expect(machine.apply(terminal(.idle, at: 4), of: run, receivedAt: start) == .unchanged)
        #expect(machine.status.state == .working)
        // The background work ended and woke the agent: a turn of its own.
        _ = machine.apply(terminal(.working, at: 60), of: run, receivedAt: start)
        #expect(machine.status.detail == nil)
        _ = machine.apply(hook(.taskCompleted, at: 70), of: run, receivedAt: start)
        #expect(machine.status.state == .taskCompleted)
    }

    /// PR 17 review: background work killed by the user leaves no hook. After
    /// the silence the status is unknown, not "done", and reports count again.
    @Test func backgroundWorkThatWentSilentIsUnknown() {
        var machine = AgentStatusMachine(run: run)
        #expect(machine.backgroundWorkWentSilent(at: start) == .unchanged, "only background work goes silent")
        _ = machine.apply(hook(.working, at: 1, .background), of: run, receivedAt: start)
        let silent = start.addingTimeInterval(900)
        guard case .changed = machine.backgroundWorkWentSilent(at: silent) else {
            Issue.record("the claim stayed")
            return
        }
        #expect(machine.status.state == .unknown && machine.status.detail == nil)
        #expect(machine.status.since == silent)
        _ = machine.apply(hook(.taskCompleted, at: 1000), of: run, receivedAt: start)
        #expect(machine.status.state == .taskCompleted)
    }

    /// A19: another run's event never changes this session.
    @Test func refusesAnotherRun() {
        var machine = AgentStatusMachine(run: run)
        let other = RunIdentity(session: run.session, run: RunID(UUID()))
        #expect(machine.apply(hook(.working, at: 1), of: other, receivedAt: start) == .otherRun)
        let otherSession = RunIdentity(session: SessionID(UUID()), run: run.run)
        #expect(machine.apply(hook(.working, at: 1), of: otherSession, receivedAt: start) == .otherRun)
        #expect(machine.status == .unknown)
    }

    @Test func aMessageDeliveredTwiceCountsOnce() {
        var machine = AgentStatusMachine(run: run)
        let id = UUID()
        _ = machine.apply(hook(.working, at: 1), of: run, messageID: id, receivedAt: start)
        _ = machine.apply(hook(.taskCompleted, at: 2), of: run, receivedAt: start)
        #expect(machine.apply(hook(.working, at: 3), of: run, messageID: id, receivedAt: start) == .duplicate)
        #expect(machine.status.state == .taskCompleted)
    }

    @Test func aLateEventDoesNotUndoANewerOne() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.taskCompleted, at: 5), of: run, receivedAt: start)
        // The prompt of this turn arrived after its end.
        #expect(machine.apply(hook(.working, at: 4), of: run, receivedAt: start) == .stale)
        #expect(machine.status.state == .taskCompleted)
    }

    /// Phase 08, a clock jump: the user sets the Mac's clock back an hour
    /// while the agent works. The hook command's clock went back too, so its
    /// reports look an hour older than the last one; they arrive at an
    /// earlier wall time than the last one did, which says the clock moved,
    /// and they are taken in order from there. A genuinely late report (its
    /// arrival time did not go back) is still stale.
    @Test func aClockSetBackDoesNotMakeEveryReportStale() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.working, at: 10), of: run, receivedAt: start.addingTimeInterval(10))
        let back = -3600.0
        let working = machine.status
        #expect(
            machine.apply(hook(.taskCompleted, at: 20 + back), of: run, receivedAt: start.addingTimeInterval(20 + back))
                == .changed(from: working))
        #expect(machine.status.state == .taskCompleted)
        #expect(
            machine.apply(hook(.working, at: 15 + back), of: run, receivedAt: start.addingTimeInterval(21 + back))
                == .stale)
        #expect(
            machine.apply(hook(.working, at: 25 + back), of: run, receivedAt: start.addingTimeInterval(25 + back))
                != .stale)
        #expect(machine.status.state == .working)
    }

    /// The clock is set back an hour; a hook sent just before that arrives
    /// after a report of the new clock. Its date is in the future of the new
    /// clock: it is ordered by its arrival, so it does not make every report
    /// of the next hour stale.
    @Test func aReportSentBeforeTheClockWasSetBackIsOrderedByItsArrival() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.working, at: -1), of: run, receivedAt: start)
        let back = -3600.0
        _ = machine.apply(
            hook(.waitingForInput, at: back, .permission), of: run, receivedAt: start.addingTimeInterval(back))
        #expect(
            machine.apply(hook(.working, at: -0.1), of: run, receivedAt: start.addingTimeInterval(back + 1))
                != .stale)
        #expect(machine.status.since == start.addingTimeInterval(back + 1))
        #expect(
            machine.apply(hook(.taskCompleted, at: back + 5), of: run, receivedAt: start.addingTimeInterval(back + 5))
                != .stale)
        #expect(machine.status.state == .taskCompleted)
    }

    /// Delivered as working@10, working@30, waiting@20: the wait is older
    /// than the newest report, although the status started at 10.
    @Test func aRepeatedReportIsNewerEvidenceThanTheStateStart() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.working, at: 10), of: run, receivedAt: start)
        #expect(machine.apply(hook(.working, at: 30), of: run, receivedAt: start) == .unchanged)
        #expect(machine.apply(hook(.waitingForInput, at: 20, .permission), of: run, receivedAt: start) == .stale)
        #expect(machine.status.state == .working)
        #expect(machine.status.since == start.addingTimeInterval(10))
    }

    /// A tool finishing beside a permission request (a parallel call, a
    /// subagent) does not end the wait; the tool the permission was for does.
    @Test func onlyTheToolAPermissionWasForEndsTheWait() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.working, at: 1), of: run, receivedAt: start)
        _ = machine.apply(hook(.waitingForInput, at: 2, .permission, tool: "Bash"), of: run, receivedAt: start)
        #expect(machine.apply(hook(.working, at: 3, tool: "Read"), of: run, receivedAt: start) == .unchanged)
        #expect(machine.apply(hook(.working, at: 4, tool: "agent-1/Bash"), of: run, receivedAt: start) == .unchanged)
        #expect(machine.status.state == .waitingForInput)
        #expect(machine.apply(hook(.working, at: 5, tool: "Bash"), of: run, receivedAt: start) != .unchanged)
        #expect(machine.status.state == .working)
        #expect(machine.status.since == start.addingTimeInterval(5))
    }

    @Test func aWaitForTwoPermissionsEndsWithTheSecond() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.waitingForInput, at: 1, .permission, tool: "a/Bash"), of: run, receivedAt: start)
        // The terminal reports the same wait without naming the tool.
        let blocked = AgentObservation(
            kind: .inputRequired, source: .terminalSignal, confidence: .confirmed, state: .waitingForInput,
            detail: .permission, occurredAt: start.addingTimeInterval(1.5))
        #expect(machine.apply(blocked, of: run, receivedAt: start) == .unchanged)
        _ = machine.apply(hook(.waitingForInput, at: 2, .permission, tool: "b/Edit"), of: run, receivedAt: start)
        #expect(machine.apply(hook(.working, at: 3, tool: "a/Bash"), of: run, receivedAt: start) == .unchanged)
        #expect(machine.status.state == .waitingForInput)
        _ = machine.apply(hook(.working, at: 4, tool: "b/Edit"), of: run, receivedAt: start)
        #expect(machine.status.state == .working)
    }

    /// The agent's own report of another state ends the wait at once; a wait
    /// that names no tool ends with any finished tool, as before.
    @Test func aReportWithoutAToolEndsTheWait() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.waitingForInput, at: 1, .permission, tool: "Bash"), of: run, receivedAt: start)
        _ = machine.apply(hook(.working, at: 2), of: run, receivedAt: start)
        #expect(machine.status.state == .working)
        _ = machine.apply(hook(.waitingForInput, at: 3, .question), of: run, receivedAt: start)
        _ = machine.apply(hook(.working, at: 4, tool: "Read"), of: run, receivedAt: start)
        #expect(machine.status.state == .working)
        // A new wait after another state does not inherit the old tools.
        _ = machine.apply(hook(.waitingForInput, at: 5, .permission, tool: "Bash"), of: run, receivedAt: start)
        _ = machine.apply(hook(.taskCompleted, at: 6), of: run, receivedAt: start)
        _ = machine.apply(hook(.waitingForInput, at: 7, .permission, tool: "Edit"), of: run, receivedAt: start)
        _ = machine.apply(hook(.working, at: 8, tool: "Bash"), of: run, receivedAt: start)
        #expect(machine.status.state == .waitingForInput)
    }

    @Test func theSameStateAgainChangesNothing() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.waitingForInput, at: 1, .permission), of: run, receivedAt: start)
        let signal = AgentObservation(
            kind: .inputRequired, source: .terminalSignal, confidence: .confirmed, state: .waitingForInput,
            detail: .permission)
        #expect(machine.apply(signal, of: run, receivedAt: start.addingTimeInterval(1.5)) == .unchanged)
        #expect(machine.status.source == .providerHook)
        #expect(machine.status.since == start.addingTimeInterval(1))
    }

    @Test func idleKeepsAFinishedTurnButEndsAWaitOrWork() {
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.taskCompleted, at: 1), of: run, receivedAt: start)
        #expect(machine.apply(hook(.idle, at: 2), of: run, receivedAt: start) == .unchanged)
        _ = machine.apply(hook(.working, at: 3), of: run, receivedAt: start)
        _ = machine.apply(hook(.waitingForInput, at: 4, .permission), of: run, receivedAt: start)
        _ = machine.apply(hook(.idle, at: 5, .interrupted), of: run, receivedAt: start)
        #expect(machine.status.state == .idle)
        #expect(machine.status.detail == .interrupted)
    }

    @Test func observationsWithoutAStateOnlyCount() {
        var machine = AgentStatusMachine(run: run)
        let bell = AgentObservation(kind: .attentionSignal, source: .terminalSignal, confidence: .inferred)
        #expect(machine.apply(bell, of: run, receivedAt: start) == .unchanged)
        #expect(machine.status == .unknown)
    }

    @Test func theEndOfTheRunMakesTheStatusUnknown() {
        var silent = AgentStatusMachine(run: run)
        #expect(silent.runEnded(at: start) == .unchanged)
        var machine = AgentStatusMachine(run: run)
        _ = machine.apply(hook(.working, at: 1), of: run, receivedAt: start)
        #expect(machine.runEnded(at: start.addingTimeInterval(2)) != .unchanged)
        #expect(machine.status.state == .unknown)
        #expect(machine.status.source == .runtime)
        #expect(machine.status.detail == .ended)
        // A signal read before the exit but delivered after it changes nothing.
        #expect(machine.apply(hook(.waitingForInput, at: 1.5, .permission), of: run, receivedAt: start) == .stale)
        #expect(machine.apply(hook(.taskCompleted, at: 3), of: run, receivedAt: start) == .stale)
        let notice = AgentObservation(kind: .attentionSignal, source: .terminalSignal, confidence: .confirmed)
        #expect(machine.apply(notice, of: run, receivedAt: start) == .stale)
        #expect(machine.status.detail == .ended)
    }
}

struct ClaudeAdapterTests {
    private let run = RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))
    private let adapter = ClaudeAdapter()

    private func message(_ event: String, _ fields: [String: String] = [:]) -> HookMessage {
        HookMessage(
            id: UUID(), run: run, provider: .claude, event: event, sentAt: Date(timeIntervalSince1970: 1_800_000_000),
            fields: fields)
    }

    @Test(arguments: [
        ("SessionStart", AgentState.idle, SessionEvent.Kind.agentStateReported),
        ("UserPromptSubmit", .working, .taskStarted),
        ("PermissionRequest", .waitingForInput, .inputRequired),
        ("PostToolUse", .working, .agentStateReported),
        ("PostToolUseFailure", .working, .agentStateReported),
        ("Stop", .taskCompleted, .taskCompleted),
        ("StopFailure", .error, .taskCompleted),
        ("SessionEnd", .unknown, .agentStateReported),
    ])
    func mapsHooks(event: String, state: AgentState, kind: SessionEvent.Kind) throws {
        let observation = try #require(adapter.interpret(.hook(message(event, ["session_id": "s1"])), for: run).first)
        #expect(observation.state == state)
        #expect(observation.kind == kind)
        #expect(observation.source == .providerHook)
        #expect(observation.confidence == .confirmed)
        #expect(observation.occurredAt == Date(timeIntervalSince1970: 1_800_000_000))
        #expect(observation.metadata["event"] == event)
        #expect(observation.metadata["providerSession"] == "s1")
    }

    /// F3: background work in flight at the end of a turn (the hook keeps
    /// the list's count only) is no finished task.
    @Test func aStopWithBackgroundWorkKeepsTheAgentWorking() throws {
        let paused = try #require(
            adapter.interpret(.hook(message("Stop", ["background_tasks": "2"])), for: run).first)
        #expect(paused.state == .working)
        #expect(paused.detail == .background)
        #expect(paused.metadata["background_tasks"] == "2")
        for fields in [["background_tasks": "0"], [:]] {
            #expect(adapter.interpret(.hook(message("Stop", fields)), for: run).first?.state == .taskCompleted)
        }
    }

    @Test func onlyAnElicitationNotificationIsNew() {
        #expect(
            adapter.interpret(.hook(message("Notification", ["notification_type": "permission_prompt"])), for: run)
                .isEmpty)
        #expect(
            adapter.interpret(.hook(message("Notification", ["notification_type": "idle_prompt"])), for: run).isEmpty)
        let question = adapter.interpret(
            .hook(message("Notification", ["notification_type": "elicitation_dialog"])), for: run)
        #expect(question.first?.state == .waitingForInput)
        #expect(question.first?.detail == .question)
        #expect(adapter.interpret(.hook(message("PreCompact")), for: run).isEmpty)
    }

    /// After a compaction, automatic ones in the middle of a turn included,
    /// SessionStart says nothing about the state; the other sources do.
    @Test func aSessionStartAfterACompactionIsNotIdle() {
        #expect(adapter.interpret(.hook(message("SessionStart", ["source": "compact"])), for: run).isEmpty)
        for source in ["startup", "resume", "clear"] {
            #expect(
                adapter.interpret(.hook(message("SessionStart", ["source": source])), for: run).first?.state == .idle)
        }
    }

    @Test func permissionsAndFinishedToolsNameTheirCall() {
        let asked = adapter.interpret(.hook(message("PermissionRequest", ["tool_name": "Bash"])), for: run).first
        #expect(asked?.tool == "Bash")
        let finished = adapter.interpret(
            .hook(message("PostToolUse", ["tool_name": "Bash", "agent_id": "a1"])), for: run
        ).first
        #expect(finished?.tool == "a1/Bash")
        #expect(adapter.interpret(.hook(message("PostToolUse")), for: run).first?.tool == nil)
        #expect(adapter.interpret(.hook(message("Stop", ["tool_name": "Bash"])), for: run).first?.tool == nil)
    }

    @Test(arguments: [
        ("state=working", AgentState?.some(.working), AgentStatusDetail?.none),
        ("state=blocked:kind=permission:msg=Q2xhdWRl", .waitingForInput, .permission),
        ("state=done", .taskCompleted, nil),
        ("state=idle", .idle, nil),
        ("state=clear", .unknown, .ended),
        ("?", nil, nil),
        ("state=thinking", nil, nil),
    ])
    func readsTheProgramStatus(payload: String, state: AgentState?, detail: AgentStatusDetail?) {
        let read = Date(timeIntervalSince1970: 1_800_000_001)
        let observation = adapter.interpret(.terminal(.programStatus(payload), at: read), for: run).first
        #expect(observation?.state == state)
        #expect(observation?.detail == detail)
        if let observation {
            #expect(observation.source == .terminalSignal)
            #expect(observation.occurredAt == read, "dated when the terminal read it")
            #expect(observation.metadata.values.allSatisfy { !$0.contains("Q2xhdWRl") }, "the message is not kept")
        }
    }

    @Test func notificationsAndBellsAreAttentionSignals() {
        let read = Date(timeIntervalSince1970: 1_800_000_001)
        let osc = adapter.interpret(.terminal(.notification(code: 9), at: read), for: run).first
        #expect(osc?.kind == .attentionSignal)
        #expect(osc?.confidence == .confirmed)
        #expect(osc?.state == nil)
        #expect(osc?.occurredAt == read)
        #expect(adapter.interpret(.terminal(.bell, at: read), for: run).first?.confidence == .inferred)
        #expect(adapter.interpret(.terminal(.title("x"), at: read), for: run).isEmpty)
    }

    @Test func settingsAddEveryHookThroughTheVariable() throws {
        let json = try #require(
            JSONSerialization.jsonObject(with: Data(ClaudeAdapter.settingsJSON.utf8)) as? [String: Any])
        let hooks = try #require(json["hooks"] as? [String: [[String: Any]]])
        #expect(Set(hooks.keys) == Set(ClaudeAdapter.hookEvents))
        for (event, groups) in hooks {
            let command = (groups.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String
            #expect(command == "\"$AIDESK_HOOK\" claude \(event)")
        }
        let statusLine = try #require(json["statusLine"] as? [String: Any])
        #expect(statusLine["command"] as? String == "\"$AIDESK_HOOK\" claude StatusLine")
        #expect(Set(json.keys) == ["hooks", "statusLine"], "no other setting of the user is replaced")
    }
}

struct CodexAdapterTests {
    private let run = RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))

    @Test(arguments: [
        ("SessionStart", AgentState.idle, AgentStatusDetail?.none),
        ("UserPromptSubmit", .working, nil),
        ("PermissionRequest", .waitingForInput, .permission),
        ("PostToolUse", .working, nil),
        ("Stop", .taskCompleted, nil),
        ("Interrupt", .idle, .interrupted),
        ("SessionEnd", .unknown, .ended),
    ])
    func mapsHooks(event: String, state: AgentState, detail: AgentStatusDetail?) throws {
        let message = HookMessage(
            id: UUID(), run: run, provider: .codex, event: event, sentAt: Date(), fields: ["session_id": "019a-0000"])
        let observation = try #require(CodexAdapter().interpret(.hook(message), for: run).first)
        #expect(observation.state == state)
        #expect(observation.detail == detail)
        #expect(observation.metadata["providerSession"] == "019a-0000")
    }

    @Test func permissionsAndFinishedToolsNameTheirCall() {
        for event in ["PermissionRequest", "PostToolUse"] {
            let message = HookMessage(
                id: UUID(), run: run, provider: .codex, event: event, sentAt: Date(), fields: ["tool_name": "Bash"])
            #expect(CodexAdapter().interpret(.hook(message), for: run).first?.tool == "Bash")
        }
    }

    @Test func aProgramStatusInACodexSessionIsNotAStatus() {
        #expect(CodexAdapter().interpret(.terminal(.programStatus("state=working"), at: Date()), for: run).isEmpty)
        #expect(
            CodexAdapter().interpret(.terminal(.notification(code: 9), at: Date()), for: run).first?.kind
                == .attentionSignal)
    }

    @Test func hookArgumentsDefineEveryEventWithTheVariable() {
        let arguments = CodexHookTrust.hookArguments
        #expect(arguments.count == CodexHookTrust.events.count * 2)
        #expect(
            arguments.contains(
                #"hooks.Stop=[{hooks=[{type="command",command="\"$AIDESK_HOOK\" codex Stop",timeout=3}]}]"#))
        #expect(!arguments.contains { $0.contains("dangerously") })
    }

    @Test func trustComesFromTheHookListAndOnlyForTheAppsHooks() throws {
        #expect(
            try CodexHookTrust.trustTable(fromAppServerOutput: CodexTrustSamples.answer())
                == CodexTrustSamples.expectedTable)
        #expect(throws: CodexHookTrust.Problem.noAnswer) { try CodexHookTrust.trustTable(fromAppServerOutput: "{}\n") }
        let empty = #"{"id":2,"result":{"data":[{"cwd":"/p","hooks":[]}]}}"#
        #expect(throws: CodexHookTrust.Problem.hooksNotListed) {
            try CodexHookTrust.trustTable(fromAppServerOutput: empty)
        }
    }

    @Test func theAnswerIsCachedPerCodexBinary() async throws {
        let directory = try FixturePaths.makeTemporaryDirectory(named: "codex-trust")
        defer { try? FileManager.default.removeItem(at: directory) }
        let codex = directory.appending(path: "codex")
        try "#!/bin/sh\n".write(to: codex, atomically: true, encoding: .utf8)
        let calls = Mutex(0)
        let trust = CodexHookTrust { _, arguments, _, _, requests in
            calls.withLock { $0 += 1 }
            #expect(arguments == CodexHookTrust.hookArguments)
            #expect(requests.contains("hooks/list"))
            return CodexTrustSamples.answer()
        }
        let first = try await trust.arguments(codex: codex.path, directory: "/a", environment: [:])
        let second = try await trust.arguments(codex: codex.path, directory: "/b", environment: [:])
        #expect(first == second)
        #expect(calls.withLock { $0 } == 1)
        // An updated binary is asked again.
        try "#!/bin/sh\n# 0.163\n".write(to: codex, atomically: true, encoding: .utf8)
        _ = try await trust.arguments(codex: codex.path, directory: "/a", environment: [:])
        #expect(calls.withLock { $0 } == 2)
    }

    /// A Codex whose app-server fails is not asked again for every launch.
    @Test func aFailedProbeStandsForAWhile() async throws {
        let directory = try FixturePaths.makeTemporaryDirectory(named: "codex-trust-failure")
        defer { try? FileManager.default.removeItem(at: directory) }
        let codex = directory.appending(path: "codex")
        try "#!/bin/sh\n".write(to: codex, atomically: true, encoding: .utf8)
        struct Hung: Error {}
        let calls = Mutex(0)
        let probe: CodexHookTrust.Probe = { _, _, _, _, _ in
            calls.withLock { $0 += 1 }
            throw Hung()
        }
        let trust = CodexHookTrust(probe: probe)
        for _ in 0..<3 {
            await #expect(throws: CodexHookTrust.Problem.self) {
                try await trust.arguments(codex: codex.path, directory: "/a", environment: [:])
            }
        }
        #expect(calls.withLock { $0 } == 1)
        // Once the time is over, the binary is asked again.
        let impatient = CodexHookTrust(probe: probe, retryAfter: .zero)
        for _ in 0..<2 {
            await #expect(throws: CodexHookTrust.Problem.self) {
                try await impatient.arguments(codex: codex.path, directory: "/a", environment: [:])
            }
        }
        #expect(calls.withLock { $0 } == 3)
    }

    /// F1, the PR 17 review: only Claude's launch is told to print OSC 8.
    @Test func claudeAloneIsToldToPrintLinks() async {
        func additions(_ environment: [String: String]) async -> LaunchAdditions {
            await ClaudeAdapter().launchAdditions(
                for: run,
                context: LaunchContext(
                    executable: "/x/claude", workingDirectory: "/p", environment: environment, hooks: nil))
        }
        #expect(await additions([:]).environment["FORCE_HYPERLINK"] == "1")
        #expect(await additions(["FORCE_HYPERLINK": "0"]).environment["FORCE_HYPERLINK"] == nil, "the user's stays")
        let codex = await CodexAdapter().launchAdditions(
            for: run,
            context: LaunchContext(executable: "/x/codex", workingDirectory: "/p", environment: [:], hooks: nil))
        #expect(codex.environment["FORCE_HYPERLINK"] == nil)
    }

    @Test func withoutHooksOnlyTheNotificationMethodIsAdded() async {
        let context = LaunchContext(executable: "/x/codex", workingDirectory: "/p", environment: [:], hooks: nil)
        let additions = await CodexAdapter().launchAdditions(for: run, context: context)
        #expect(additions.arguments == CodexAdapter.notificationArguments)
        #expect(additions.hooks == .off)
        #expect(additions.environment.isEmpty)
    }
}

@MainActor
struct AttentionQueueTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func status(_ state: AgentState, at seconds: Double, confidence: Confidence = .confirmed) -> AgentStatus {
        try! AgentStatus(
            state: state, source: .providerHook, confidence: confidence, since: start.addingTimeInterval(seconds))
    }

    @Test func confirmedWaitsAndEndsEnterInEventOrder() {
        let queue = AttentionQueue()
        let a = SessionID(UUID())
        let b = SessionID(UUID())
        let c = SessionID(UUID())
        #expect(
            queue.statusChanged(of: b, to: status(.taskCompleted, at: 2))
                == .added(.init(session: b, reason: .taskCompleted, since: start.addingTimeInterval(2))))
        _ = queue.statusChanged(of: a, to: status(.waitingForInput, at: 1))
        _ = queue.statusChanged(of: c, to: status(.error, at: 3))
        #expect(queue.items.map(\.session) == [a, b, c])
        #expect(queue.items.map(\.reason) == [.inputRequired, .taskCompleted, .agentError])
    }

    @Test func workingAgainRemovesTheItemAndOtherStatesChangeNothing() {
        let queue = AttentionQueue()
        let a = SessionID(UUID())
        _ = queue.statusChanged(of: a, to: status(.waitingForInput, at: 1))
        #expect(queue.statusChanged(of: a, to: status(.idle, at: 2)) == nil)
        #expect(queue.items.count == 1)
        #expect(queue.statusChanged(of: a, to: status(.working, at: 3)) == .removed(a))
        #expect(queue.items.isEmpty)
        #expect(queue.statusChanged(of: a, to: status(.taskCompleted, at: 4, confidence: .inferred)) == nil)
    }

    /// The agent is gone: its question can no longer be answered, but what
    /// it finished or failed stays until the user saw it.
    @Test func theEndOfTheAgentEndsAWaitOnly() {
        let queue = AttentionQueue()
        let waiting = SessionID(UUID())
        let finished = SessionID(UUID())
        _ = queue.statusChanged(of: waiting, to: status(.waitingForInput, at: 1))
        _ = queue.statusChanged(of: finished, to: status(.taskCompleted, at: 2))
        #expect(queue.statusChanged(of: waiting, to: status(.unknown, at: 3)) == .removed(waiting))
        #expect(queue.statusChanged(of: finished, to: status(.unknown, at: 3)) == nil)
        #expect(queue.items.map(\.session) == [finished])
    }

    /// "Mark as Unread" is kept until the session is read: the agent working
    /// again does not remove it, and an agent reason over it gives it back.
    @Test func theUsersMarkOutlivesTheAgentsReasons() {
        let queue = AttentionQueue()
        let a = SessionID(UUID())
        _ = queue.markUnread(a, at: start)
        #expect(queue.statusChanged(of: a, to: status(.working, at: 1)) == nil)
        #expect(queue.items.map(\.reason) == [.userMark])
        _ = queue.statusChanged(of: a, to: status(.taskCompleted, at: 2))
        #expect(queue.items.map(\.reason) == [.taskCompleted])
        #expect(
            queue.statusChanged(of: a, to: status(.working, at: 3))
                == .lowered(.init(session: a, reason: .userMark, since: start)))
        _ = queue.markRead(a)
        _ = queue.statusChanged(of: a, to: status(.taskCompleted, at: 4))
        #expect(queue.statusChanged(of: a, to: status(.working, at: 5)) == .removed(a), "read: the mark is gone")
    }

    @Test func aSignalNeverReplacesAReasonButAReasonReplacesASignal() {
        let queue = AttentionQueue()
        let a = SessionID(UUID())
        #expect(queue.signal(a, confidence: .inferred, at: start) == nil)
        #expect(queue.signal(a, confidence: .confirmed, at: start) != nil)
        guard case .escalated(let item) = queue.statusChanged(of: a, to: status(.taskCompleted, at: 1)) else {
            Issue.record("a finished turn makes a signal more specific")
            return
        }
        #expect(item.reason == .taskCompleted)
        #expect(item.since == start, "the session keeps its place")
        #expect(queue.signal(a, confidence: .confirmed, at: start.addingTimeInterval(2)) == nil)
        #expect(queue.statusChanged(of: a, to: status(.taskCompleted, at: 3)) == nil)
    }

    /// The second beta day (F13): the queue outlives Quit. Back in event
    /// order with each reason; a wait for input is gone with its agent, the
    /// user's mark under it stays, as at a run's end.
    @Test func theSavedQueueComesBackWithoutTheWaitsOfEndedAgents() {
        let queue = AttentionQueue()
        let finished = SessionID(UUID())
        let failed = SessionID(UUID())
        let waiting = SessionID(UUID())
        let markedWaiting = SessionID(UUID())
        let marked = SessionID(UUID())
        _ = queue.statusChanged(of: failed, to: status(.error, at: 2))
        _ = queue.statusChanged(of: finished, to: status(.taskCompleted, at: 1))
        _ = queue.statusChanged(of: waiting, to: status(.waitingForInput, at: 3))
        _ = queue.markUnread(markedWaiting, at: start.addingTimeInterval(4))
        _ = queue.statusChanged(of: markedWaiting, to: status(.waitingForInput, at: 5))
        _ = queue.markUnread(marked, at: start.addingTimeInterval(6))
        let saved = queue.saved
        #expect(saved.map(\.marked) == [false, false, false, true, true])

        let next = AttentionQueue()
        next.restore(saved.reversed())
        #expect(next.items.map(\.session) == [finished, failed, markedWaiting, marked])
        #expect(next.items.map(\.reason) == [.taskCompleted, .agentError, .userMark, .userMark])
        #expect(next.items.first?.since == start.addingTimeInterval(1))
        // The mark is the user's again: the agent finishing over it and
        // working again gives the mark back.
        _ = next.statusChanged(of: marked, to: status(.taskCompleted, at: 7))
        #expect(next.statusChanged(of: marked, to: status(.working, at: 8)) != .removed(marked))
        #expect(
            next.saved
                == next.items.map {
                    SavedAttention(
                        session: $0.session, reason: $0.reason, since: $0.since, marked: $0.reason == .userMark)
                })
    }

    @Test func readUnreadAndNextWrapAround() {
        let queue = AttentionQueue()
        let a = SessionID(UUID())
        let b = SessionID(UUID())
        #expect(queue.next(after: nil) == nil)
        _ = queue.statusChanged(of: a, to: status(.waitingForInput, at: 1))
        _ = queue.markUnread(b, at: start.addingTimeInterval(2))
        #expect(queue.next(after: nil)?.session == a)
        #expect(queue.next(after: a)?.session == b)
        #expect(queue.next(after: b)?.session == a)
        #expect(queue.next(after: SessionID(UUID()))?.session == a)
        #expect(queue.markRead(a) == .removed(a))
        #expect(queue.markRead(a) == nil)
        #expect(queue.items.map(\.reason) == [.userMark])
    }
}

struct TerminalTitleTests {
    @Test(arguments: [
        ("✳ MR 2370 code review", "MR 2370 code review"),
        ("✶ MR 2370 code review", "MR 2370 code review"),
        ("· MR 2370 code review", "MR 2370 code review"),
        ("⠋ proj-a", "proj-a"),
        ("✳️ Fix", "Fix"),
        ("Reply OK | proj-a", "Reply OK | proj-a"),
        ("~/Sites/aidesk", "~/Sites/aidesk"),
        ("Fix the 👨‍💻 tab", "Fix the 👨‍💻 tab"),
        ("bad\u{7}title\u{1B}", "badtitle"),
        ("◐ Installing", "Installing"),
        ("✅ Tests passed", "✅ Tests passed"),
        ("*scratch*", "*scratch*"),
        ("★ Starred", "★ Starred"),
        ("", ""),
        ("✳ ", ""),
    ])
    func dropsTheProgressMark(title: String, expected: String) {
        #expect(TerminalTitle.suggestion(from: title) == expected)
    }

    @Test func aSpinnerAloneDoesNotChangeTheSuggestion() {
        let frames = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"].map { "\($0) proj-a" }
        #expect(Set(frames.map(TerminalTitle.suggestion)) == ["proj-a"])
        #expect(TerminalTitle.suggestion(from: String(repeating: "a", count: 500)).count == TerminalTitle.maximumLength)
    }
}

struct EventSocketTests {
    private final class Received: Sendable {
        let lines = Mutex<[Data]>([])
        var count: Int { lines.withLock { $0.count } }
    }

    private struct NotConnected: Error {
        let code: Int32
    }

    private static func send(_ data: Data, to path: String) throws {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw NotConnected(code: errno) }
        defer { close(fd) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: Array(path.utf8))
            raw[path.utf8.count] = 0
        }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { throw NotConnected(code: errno) }
        _ = data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    }

    /// A short private directory under /tmp: test directories under
    /// `$TMPDIR` are too long for a socket address.
    private static func shortDirectory() throws -> URL {
        let directory = URL(filePath: "/tmp/aidesk-t-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test func receivesLinesOnAPrivateSocket() async throws {
        let root = try Self.shortDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let path = try EventSocketLocation.path(root: root, temporary: root, pid: getpid())
        #expect(path == root.appending(path: "sockets/events-\(getpid()).sock").path)
        let received = Received()
        let server = EventSocketServer(path: path, maximumLineBytes: 1024) { line in
            received.lines.withLock { $0.append(line) }
        }
        try server.start()
        #expect(server.isListening)
        var info = stat()
        #expect(lstat(path, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o600)
        #expect(lstat(root.appending(path: "sockets").path, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o700)

        try Self.send(Data("one\ntwo\n".utf8), to: path)
        try Self.send(Data("three".utf8), to: path)
        try Self.send(Data(String(repeating: "x", count: 4096).utf8) + Data("\n".utf8), to: path)
        try await waitUntil { received.count >= 3 }
        try await Task.sleep(for: .milliseconds(200))
        #expect(
            Set(received.lines.withLock { $0 }.map { String(decoding: $0, as: UTF8.self) }) == ["one", "two", "three"])

        server.stop()
        #expect(!server.isListening)
        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(throws: (any Error).self) { try Self.send(Data("late\n".utf8), to: path) }
    }

    @Test func aPathTooLongForASocketGoesToTheTemporaryDirectory() throws {
        let temporary = try Self.shortDirectory()
        defer { try? FileManager.default.removeItem(at: temporary) }
        let root = try FixturePaths.makeTemporaryDirectory(named: String(repeating: "r", count: 60))
        defer { try? FileManager.default.removeItem(at: root) }
        let path = try EventSocketLocation.path(root: root, temporary: temporary, pid: 4242)
        #expect(path == temporary.appending(path: "aidesk-sockets/events-4242.sock").path)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "sockets").path))
        #expect(throws: EventSocketServer.Problem.self) {
            try EventSocketLocation.path(root: root, temporary: root, pid: 4242)
        }
    }

    @Test func aDirectoryOpenToOthersIsClosedAgain() throws {
        let root = try Self.shortDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let sockets = root.appending(path: "sockets")
        try FileManager.default.createDirectory(
            at: sockets, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o777])
        _ = try EventSocketLocation.path(root: root, temporary: root, pid: 4242)
        var info = stat()
        #expect(lstat(sockets.path, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o700)
    }

    @Test func socketsOfEndedProcessesAreRemoved() throws {
        let root = try Self.shortDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let sockets = root.appending(path: "sockets")
        try FileManager.default.createDirectory(at: sockets, withIntermediateDirectories: true)
        // PID 999999 does not exist; the test's parent does.
        for name in ["events-999999.sock", "events-\(getppid()).sock", "notes.txt"] {
            FileManager.default.createFile(atPath: sockets.appending(path: name).path, contents: nil)
        }
        _ = try EventSocketLocation.path(root: root, temporary: root, pid: getpid())
        let left = try FileManager.default.contentsOfDirectory(atPath: sockets.path).sorted()
        #expect(left == ["events-\(getppid()).sock", "notes.txt"].sorted())
    }
}

struct ProcessInputTests {
    /// The input stays open until the program answered, then closes, so a
    /// program that ends at the end of its input answers first.
    @Test func inputStaysOpenUntilTheAnswerArrives() async throws {
        let result = try await ProcessRunner.run(
            "/bin/cat", environment: [:], timeout: .seconds(5),
            input: ProcessInput(text: "request\n") { $0.contains("request") })
        #expect(result.output == "request\n")
        #expect(!result.timedOut)
        #expect(result.termination == .exited(code: 0))
    }
}

private func waitUntil(_ timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while !condition() {
        guard clock.now < deadline else {
            Issue.record("timed out")
            return
        }
        try await Task.sleep(for: .milliseconds(20))
    }
}
