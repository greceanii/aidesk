import Foundation

/// Claude Code (verified with 2.1.300, phase 04; ADR-005).
///
/// Hooks come with the launch: `--settings '<json>'` adds the app's hooks to
/// the user's own, which keep running (Q21). Each hook runs
/// `"$AIDESK_HOOK" claude <Event>`. Claude Code also reports its state in
/// the terminal stream (OSC 7501), which keeps the status when hooks are off
/// and covers what no hook reports, such as an interrupted turn.
///
/// `--settings` also sets the status line (phase 16, F12): the hook command
/// takes the limits from its input and runs the user's own status line, so what
/// it prints stays as it is. Only the one in the user's global settings: a
/// status line in a project's files is a command of that repository, and this
/// launch has no way to know whether the user trusted it.
public struct ClaudeAdapter: AgentAdapter {
    public let provider = SessionProvider.claude

    /// The hook events the app listens to.
    public static let hookEvents = [
        "SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "PostToolUseFailure", "Notification",
        "Stop", "StopFailure", "SessionEnd",
    ]

    public init() {}

    public func launchAdditions(for run: RunIdentity, context: LaunchContext) async -> LaunchAdditions {
        // The terminal shows OSC 8 hyperlinks: Claude Code prints its links as
        // such only when told (`supports-hyperlinks` does not know AIDesk; F1).
        // For Claude's launch alone: other programs of a session would write
        // the sequences into files and pipes too, as the variable beats their
        // TTY check. A value the user set for the session stays.
        let links = context.environment["FORCE_HYPERLINK"] == nil ? ["FORCE_HYPERLINK": "1"] : [:]
        guard let hooks = context.hooks else {
            return LaunchAdditions(
                environment: links, hooks: context.hooksUnavailable.map { .unavailable(reason: $0) } ?? .off)
        }
        let statusLine = Self.userStatusLine(environment: context.environment)
        let environment = hooks.environment.merging(links) { own, _ in own }
        return LaunchAdditions(
            arguments: ["--settings", Self.settingsJSON(userStatusLine: statusLine)],
            environment: environment.merging([HookWire.userStatusLineVariable: statusLine.command ?? ""]) { $1 },
            hooks: .attached)
    }

    /// The user's status line, read and never written: the command, and its
    /// other settings (such as `padding`) to keep.
    public struct UserStatusLine: Sendable {
        public let command: String?
        let settings: [String: Double]

        public init(command: String? = nil, settings: [String: Double] = [:]) {
            self.command = command
            self.settings = settings
        }
    }

    /// `statusLine` of `$CLAUDE_CONFIG_DIR/settings.json` or
    /// `~/.claude/settings.json`; no other key of that file is looked at.
    public static func userStatusLine(environment: [String: String]) -> UserStatusLine {
        guard
            let folder = environment["CLAUDE_CONFIG_DIR"].flatMap({ $0.isEmpty ? nil : $0 })
                ?? environment["HOME"].map({ "\($0)/.claude" }),
            let data = FileManager.default.contents(atPath: "\(folder)/settings.json"),
            let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let line = settings["statusLine"] as? [String: Any], line["type"] as? String == "command",
            let command = line["command"] as? String, !command.isEmpty
        else { return UserStatusLine() }
        var numbers: [String: Double] = [:]
        for (key, value) in line {
            if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
                numbers[key] = number.doubleValue
            }
        }
        return UserStatusLine(command: command, settings: numbers)
    }

    /// The settings without a status line of the user's.
    public static var settingsJSON: String { settingsJSON(userStatusLine: UserStatusLine()) }

    /// `{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"\"$AIDESK_HOOK\" claude Stop","timeout":5}]}],…},
    /// "statusLine":{"type":"command","command":"\"$AIDESK_HOOK\" claude StatusLine"}}`.
    /// The commands name the hook through the variable, so the JSON holds no
    /// path, and the user's command is not in it either.
    public static func settingsJSON(userStatusLine: UserStatusLine) -> String {
        var hooks: [String: Any] = [:]
        for event in hookEvents {
            let command: [String: Any] = [
                "type": "command", "command": "\"$\(HookEndpoint.commandVariable)\" claude \(event)", "timeout": 5,
            ]
            hooks[event] = [["hooks": [command]]]
        }
        var statusLine: [String: Any] = userStatusLine.settings
        statusLine["type"] = "command"
        statusLine["command"] = "\"$\(HookEndpoint.commandVariable)\" claude \(HookWire.statusLineEvent)"
        let settings: [String: Any] = ["hooks": hooks, "statusLine": statusLine]
        let data = (try? JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    public func interpret(_ input: AgentInput, for run: RunIdentity) -> [AgentObservation] {
        switch input {
        case .hook(let message):
            return hookObservation(message).map { [$0] } ?? []
        case .terminal(.programStatus(let text), let time):
            return ProgramStatus(text, at: time).map { [$0.observation] } ?? []
        case .terminal(let signal, let time):
            return attentionObservation(for: signal, at: time).map { [$0] } ?? []
        }
    }

    private func hookObservation(_ message: HookMessage) -> AgentObservation? {
        func observe(
            _ kind: SessionEvent.Kind, _ state: AgentState, _ detail: AgentStatusDetail? = nil, tool: String? = nil
        ) -> AgentObservation {
            AgentObservation(
                kind: kind, source: .providerHook, confidence: .confirmed, state: state, detail: detail, tool: tool,
                occurredAt: message.sentAt, metadata: message.summary)
        }
        switch message.event {
        case "SessionStart":
            // Claude Code also starts its session again after a compaction,
            // an automatic one in the middle of a turn included: that says
            // nothing about whether the agent works.
            guard message.fields["source"] != "compact" else { return nil }
            return observe(.agentStateReported, .idle)
        case "UserPromptSubmit": return observe(.taskStarted, .working)
        case "PermissionRequest":
            return observe(.inputRequired, .waitingForInput, .permission, tool: message.toolKey)
        // A tool ran: after a permission for it the agent works again. Tools
        // run in parallel (subagents, parallel calls), so the tool says which
        // wait it ends.
        case "PostToolUse", "PostToolUseFailure": return observe(.agentStateReported, .working, tool: message.toolKey)
        case "Stop":
            // Background work still in flight wakes the session again when it
            // ends: the turn paused, the agent's work goes on (F3).
            if let count = message.fields["background_tasks"].flatMap(Int.init), count > 0 {
                return observe(.agentStateReported, .working, .background)
            }
            return observe(.taskCompleted, .taskCompleted)
        case "StopFailure": return observe(.taskCompleted, .error)
        case "SessionEnd": return observe(.agentStateReported, .unknown, .ended)
        case "Notification":
            // `permission_prompt` repeats PermissionRequest about 6 s later,
            // possibly after the user answered; `idle_prompt` comes after a
            // finished turn. Only a question from an MCP server is new.
            guard message.fields["notification_type"] == "elicitation_dialog" else { return nil }
            return observe(.inputRequired, .waitingForInput, .question)
        default:
            return nil
        }
    }

    /// Claude Code's OSC 7501 report: `state=working`,
    /// `state=blocked:kind=permission:msg=<base64>`, `state=done`,
    /// `state=idle`, `state=clear` (phase 00, 00.8). The message is never kept.
    struct ProgramStatus {
        let observation: AgentObservation

        init?(_ text: String, at time: Date) {
            let parts = text.split(separator: ":")
            guard let first = parts.first, first.hasPrefix("state=") else { return nil }
            let kind = parts.dropFirst().first { $0.hasPrefix("kind=") }.map { String($0.dropFirst(5)) }
            func observe(_ event: SessionEvent.Kind, _ state: AgentState, _ detail: AgentStatusDetail? = nil)
                -> AgentObservation
            {
                var metadata = ["signal": "OSC 7501", "state": String(first.dropFirst(6))]
                if let kind { metadata["kind"] = String(kind.prefix(32)) }
                // The program in a Claude session's terminal is Claude Code:
                // its own machine-readable report, though not a hook.
                return AgentObservation(
                    kind: event, source: .terminalSignal, confidence: .confirmed, state: state, detail: detail,
                    occurredAt: time, metadata: metadata)
            }
            switch first.dropFirst(6) {
            case "working": observation = observe(.agentStateReported, .working)
            case "blocked":
                observation = observe(.inputRequired, .waitingForInput, kind == "permission" ? .permission : nil)
            case "done": observation = observe(.taskCompleted, .taskCompleted)
            case "idle": observation = observe(.agentStateReported, .idle)
            case "clear": observation = observe(.agentStateReported, .unknown, .ended)
            default: return nil
            }
        }
    }
}

extension HookMessage {
    /// In a summary: the line's `session_id` could not be a session's name.
    public static let refusedSessionKey = "providerSessionRefused"

    /// What an event log keeps of a hook message: the event and the short
    /// fields, never content.
    var summary: [String: String] {
        var summary = ["event": event]
        // Any program in the session can write a hook line: what cannot be a
        // session's name is neither kept nor shown, only said (SEC-03).
        if let session = fields["session_id"] {
            if ProviderSessionRef.isSessionName(session) {
                summary["providerSession"] = session
            } else {
                summary[Self.refusedSessionKey] = "true"
            }
        }
        for key in ["notification_type", "source", "reason", "tool_name", "agent_id", "error", "background_tasks"] {
            if let value = fields[key] { summary[key] = value }
        }
        return summary
    }

    /// The tool call a permission request or a finished tool is about: the
    /// tool, and the subagent that called it when the hook ran inside one.
    /// Nil when the hook does not name the tool.
    var toolKey: String? {
        guard let tool = fields["tool_name"], !tool.isEmpty else { return nil }
        guard let agent = fields["agent_id"], !agent.isEmpty else { return tool }
        return "\(agent)/\(tool)"
    }
}
