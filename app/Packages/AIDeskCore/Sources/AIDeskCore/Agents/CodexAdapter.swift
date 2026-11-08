import Foundation

/// Codex CLI (verified with 0.162.1, phase 04; ADR-005).
///
/// Hooks come with the launch as `-c hooks.<Event>=…` and are trusted for
/// this launch only by `-c hooks.state={…}` with the hashes Codex itself
/// computes (`CodexHookTrust`). Nothing is written to `~/.codex`, and
/// `--dangerously-bypass-hook-trust` is never used. Without trusted hooks the
/// launch goes on without them, and the status stays unknown.
///
/// Every launch also gets `-c tui.notification_method="osc9"`: Codex then
/// ends a turn with OSC 9 instead of BEL, a confirmed attention request in
/// any terminal (its text, the agent's reply, is never kept).
public struct CodexAdapter: AgentAdapter {
    public let provider = SessionProvider.codex
    private let trust: CodexHookTrust

    public static let notificationArguments = ["-c", #"tui.notification_method="osc9""#]

    /// "Codex — Full Access" (phase 21, F31): the `/permissions` preset Full
    /// Access of Codex 0.166.0 — no sandbox, never asks — for one tab the user
    /// started so. Never `--dangerously-bypass-approvals-and-sandbox` or
    /// `--dangerously-bypass-hook-trust`; nothing is written to `~/.codex`.
    public static let fullAccessArguments = ["--sandbox", "danger-full-access", "--ask-for-approval", "never"]

    public init(trust: CodexHookTrust = CodexHookTrust()) {
        self.trust = trust
    }

    public func launchAdditions(for run: RunIdentity, context: LaunchContext) async -> LaunchAdditions {
        guard let hooks = context.hooks else {
            return LaunchAdditions(
                arguments: Self.notificationArguments,
                hooks: context.hooksUnavailable.map { .unavailable(reason: $0) } ?? .off)
        }
        do throws(CodexHookTrust.Problem) {
            let hookArguments = try await trust.arguments(
                codex: context.executable, directory: context.workingDirectory,
                environment: context.environment.filter { !$0.key.hasPrefix("AIDESK_") })
            return LaunchAdditions(
                arguments: Self.notificationArguments + hookArguments, environment: hooks.environment,
                hooks: .attached)
        } catch {
            return LaunchAdditions(
                arguments: Self.notificationArguments, hooks: .unavailable(reason: error.description))
        }
    }

    public func interpret(_ input: AgentInput, for run: RunIdentity) -> [AgentObservation] {
        switch input {
        case .hook(let message):
            return hookObservation(message).map { [$0] } ?? []
        case .terminal(let signal, let time):
            // Codex has no status sequence; a spinner in its title is not a status.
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
        // Codex sends it with the first prompt, not when its window opens.
        case "SessionStart": return observe(.agentStateReported, .idle)
        case "UserPromptSubmit": return observe(.taskStarted, .working)
        case "PermissionRequest":
            return observe(.inputRequired, .waitingForInput, .permission, tool: message.toolKey)
        // As with Claude Code: a finished tool ends only the wait for its own call.
        case "PostToolUse": return observe(.agentStateReported, .working, tool: message.toolKey)
        case "Stop": return observe(.taskCompleted, .taskCompleted)
        case "Interrupt": return observe(.agentStateReported, .idle, .interrupted)
        case "SessionEnd": return observe(.agentStateReported, .unknown, .ended)
        default: return nil
        }
    }
}

/// Trust for the app's Codex hooks, one launch at a time (ADR-005, RISKS Q24).
///
/// Codex keeps hook trust as `hooks.state."<key>".trusted_hash` and reads it
/// from the session flags (`-c`) too. The key and the hash belong to Codex: the
/// app asks the installed Codex for them with `codex app-server` →
/// `hooks/list` (about 0.4 s, no model request) and passes them back as one
/// inline table (the key contains a dot, which a dotted `-c` path would split).
/// The user's own hooks keep their trust (checked in phase 04).
///
/// The answer depends only on the Codex binary and the hook definitions, so it
/// is cached per binary (path, size, modification time); a Codex update asks
/// again. A failure is kept for `retryAfter` too: a Codex whose app-server
/// does not answer would otherwise hold every new session for the probe's
/// timeout and start one more app-server each time.
public actor CodexHookTrust {
    /// The hook events the app listens to (Codex 0.162.1 knows these; it
    /// ignores unknown names without an error).
    public static let events = [
        "SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop", "Interrupt", "SessionEnd",
    ]

    public enum Problem: Error, Hashable, Sendable, CustomStringConvertible {
        case probeFailed(String)
        case noAnswer
        case hooksNotListed

        public var description: String {
            switch self {
            case .probeFailed(let reason): "codex app-server failed: \(reason)"
            case .noAnswer: "codex app-server gave no hook list"
            case .hooksNotListed: "Codex did not list the app's hooks"
            }
        }
    }

    /// Runs `codex app-server <arguments>` in `directory`, writes `requests`
    /// and returns its output once `hooks/list` answered.
    public typealias Probe =
        @Sendable (
            _ codex: String, _ arguments: [String], _ directory: String, _ environment: [String: String],
            _ requests: String
        ) async throws -> String

    private struct Binary: Hashable {
        let path: String
        let size: Int
        let modified: Date
    }

    private struct Answer {
        let result: Result<[String], Problem>
        let at: ContinuousClock.Instant
    }

    private var cache: [Binary: Answer] = [:]
    private let probe: Probe
    private let retryAfter: Duration

    /// - Parameter retryAfter: how long a failed probe stands for its binary.
    public init(probe: @escaping Probe = CodexHookTrust.appServer, retryAfter: Duration = .seconds(300)) {
        self.probe = probe
        self.retryAfter = retryAfter
    }

    /// `-c hooks.<Event>=…` for every event, then the trust table.
    public func arguments(codex: String, directory: String, environment: [String: String])
        async throws(Problem) -> [String]
    {
        let binary = Self.binary(codex)
        if let binary, let cached = cache[binary] {
            switch cached.result {
            case .success: return try cached.result.get()
            case .failure: if ContinuousClock.now - cached.at < retryAfter { return try cached.result.get() }
            }
        }
        let result = await ask(codex: codex, directory: directory, environment: environment)
        if let binary { cache[binary] = Answer(result: result, at: .now) }
        return try result.get()
    }

    private func ask(
        codex: String, directory: String, environment: [String: String]
    ) async -> Result<[String], Problem> {
        let output: String
        do {
            output = try await probe(codex, Self.hookArguments, directory, environment, Self.requests(directory))
        } catch {
            return .failure(.probeFailed(String(describing: error)))
        }
        return Result { () throws(Problem) in
            Self.hookArguments + ["-c", try Self.trustTable(fromAppServerOutput: output)]
        }
    }

    public static var hookArguments: [String] {
        events.flatMap { event in
            let command = "\"$\(HookEndpoint.commandVariable)\" codex \(event)"
            return ["-c", "hooks.\(event)=[{hooks=[{type=\"command\",command=\(tomlString(command)),timeout=3}]}]"]
        }
    }

    /// `hooks.state={"<key>"={trusted_hash="<hash>"},…}` for the app's hooks
    /// in the `hooks/list` answer.
    public static func trustTable(fromAppServerOutput output: String) throws(Problem) -> String {
        guard let answer = listAnswer(in: output) else { throw .noAnswer }
        let groups = (answer["result"] as? [String: Any])?["data"] as? [[String: Any]] ?? []
        let entries =
            groups
            .flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
            .filter { entry in
                entry["source"] as? String == "sessionFlags"
                    && (entry["command"] as? String)?.contains(HookEndpoint.commandVariable) == true
            }
            .compactMap { entry -> String? in
                guard let key = entry["key"] as? String, let hash = entry["currentHash"] as? String else { return nil }
                return "\(tomlString(key))={trusted_hash=\(tomlString(hash))}"
            }
        guard !entries.isEmpty else { throw .hooksNotListed }
        return "hooks.state={\(entries.sorted().joined(separator: ","))}"
    }

    static func listAnswer(in output: String) -> [String: Any]? {
        for line in output.split(separator: "\n") {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                object["id"] as? Int == 2
            else { continue }
            return object
        }
        return nil
    }

    static func requests(_ directory: String) -> String {
        let messages: [[String: Any]] = [
            ["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "aidesk", "version": "1"]]],
            ["method": "initialized"],
            ["id": 2, "method": "hooks/list", "params": ["cwds": [directory]]],
        ]
        return
            messages
            .compactMap {
                try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .withoutEscapingSlashes])
            }
            .map { String(decoding: $0, as: UTF8.self) + "\n" }
            .joined()
    }

    /// A TOML basic string; JSON's escaping is valid TOML for these values.
    static func tomlString(_ text: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [text], options: [.withoutEscapingSlashes])) ?? Data()
        return String(String(decoding: data, as: UTF8.self).dropFirst().dropLast())
    }

    private static func binary(_ path: String) -> Binary? {
        let resolved = (path as NSString).resolvingSymlinksInPath
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: resolved),
            let size = attributes[.size] as? Int, let modified = attributes[.modificationDate] as? Date
        else { return nil }
        return Binary(path: resolved, size: size, modified: modified)
    }

    /// The real probe: `codex app-server` without a terminal, its input kept
    /// open until the hook list arrived (it ends at the end of its input).
    public static let appServer: Probe = { codex, arguments, directory, environment, requests in
        let result = try await ProcessRunner.run(
            codex, ["app-server"] + arguments, workingDirectory: directory, environment: environment,
            timeout: .seconds(8), input: ProcessInput(text: requests) { listAnswer(in: $0) != nil })
        return result.output
    }
}
