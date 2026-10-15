import Foundation

/// Where the hook command of a launch sends its events (ADR-005): the hook
/// command inside the app bundle and the app's event socket. A launch gets it
/// only while the user has hooks on for the provider and the socket listens.
public struct HookEndpoint: Hashable, Sendable {
    /// Absolute path of `aidesk-hook` in the app bundle.
    public let command: String
    /// Absolute path of the app's unix socket (`EventSocketServer`).
    public let socket: String

    public init(command: String, socket: String) {
        self.command = command
        self.socket = socket
    }

    /// The variables the hook command reads besides the run's IDs.
    public static let commandVariable = "AIDESK_HOOK"
    public static let socketVariable = "AIDESK_EVENTS_SOCKET"

    public var environment: [String: String] {
        [Self.commandVariable: command, Self.socketVariable: socket]
    }
}

/// Whether a launch has the app's hooks, shown with the session's status, so
/// an unknown status says why.
public enum HookAttachment: Hashable, Sendable {
    /// The provider has no hooks (a shell).
    case none
    /// The user switched the provider's hooks off in the settings.
    case off
    case attached
    /// Hooks were wanted but could not be attached; the status comes from
    /// terminal signals only.
    case unavailable(reason: String)
}

/// Additions to one launch of an agent CLI: per-launch hooks and flags
/// (ADR-005). The global CLI configuration is never written (`AGENTS.md`, rule 12).
public struct LaunchAdditions: Hashable, Sendable {
    public var arguments: [String]
    /// Set last, after the user's overrides, so they always name this app.
    public var environment: [String: String]
    public var hooks: HookAttachment

    public init(arguments: [String] = [], environment: [String: String] = [:], hooks: HookAttachment = .none) {
        self.arguments = arguments
        self.environment = environment
        self.hooks = hooks
    }
}

/// What an adapter knows about the launch it adds to.
public struct LaunchContext: Sendable {
    /// The CLI's absolute path, as the launch profile found it.
    public let executable: String
    public let workingDirectory: String
    /// The child environment without the additions.
    public let environment: [String: String]
    /// Nil when hooks are off for this provider or the app cannot receive events.
    public let hooks: HookEndpoint?
    /// Why `hooks` is nil, when the user wanted them.
    public let hooksUnavailable: String?

    public init(
        executable: String, workingDirectory: String, environment: [String: String], hooks: HookEndpoint?,
        hooksUnavailable: String? = nil
    ) {
        self.executable = executable
        self.workingDirectory = workingDirectory
        self.environment = environment
        self.hooks = hooks
        self.hooksUnavailable = hooksUnavailable
    }
}

/// Something an agent adapter is asked to interpret.
public enum AgentInput: Hashable, Sendable {
    /// One message from the hook command, already checked to belong to the run.
    case hook(HookMessage)
    /// A signal of the run's terminal and when the terminal engine read it
    /// (`TimedTerminalSignal`).
    case terminal(TerminalSignal, at: Date)
}

/// What an adapter concluded from one input. The app adds the IDs, the
/// sequence number and the receive time when it records the event.
public struct AgentObservation: Hashable, Sendable {
    public let kind: SessionEvent.Kind
    public let source: EventSource
    public let confidence: Confidence
    /// The agent state the input reports; nil when it reports none (an
    /// attention signal, a title).
    public let state: AgentState?
    public let detail: AgentStatusDetail?
    /// The tool call a permission is asked for, or the one that finished,
    /// when the source names it: a finished tool ends only a wait for the
    /// same call (`AgentStatusMachine`). The adapter decides what makes two
    /// calls the same (`HookMessage.toolKey`).
    public let tool: String?
    /// When it happened: the provider's own time, or when the terminal engine
    /// read a terminal signal.
    public let occurredAt: Date?
    /// A short summary. Never prompt or reply text (`SessionEvent.metadata`).
    public let metadata: [String: String]

    public init(
        kind: SessionEvent.Kind, source: EventSource, confidence: Confidence, state: AgentState? = nil,
        detail: AgentStatusDetail? = nil, tool: String? = nil, occurredAt: Date? = nil, metadata: [String: String] = [:]
    ) {
        self.kind = kind
        self.source = source
        self.confidence = confidence
        self.state = state
        self.detail = detail
        self.tool = tool
        self.occurredAt = occurredAt
        self.metadata = metadata
    }
}

/// The integration of one agent CLI (phase 04, ADR-005).
///
/// It never reads private CLI files as a contract and never derives a status
/// from silence or keywords; input it does not understand gives no
/// observations, and the status stays unknown.
public protocol AgentAdapter: Sendable {
    var provider: SessionProvider { get }

    /// Hooks and flags for this launch only (`claude --settings`, `codex -c`).
    /// It may ask the CLI itself (Codex hook trust), so it is async; it never
    /// fails the launch: without hooks the launch goes on and says why.
    func launchAdditions(for run: RunIdentity, context: LaunchContext) async -> LaunchAdditions

    func interpret(_ input: AgentInput, for run: RunIdentity) -> [AgentObservation]
}

extension AgentAdapter {
    /// The terminal signals every provider shares: a notification (OSC 9 /
    /// 99 / 777) is the program's confirmed request for attention, a bell only
    /// an inferred one (`CLI-INTEGRATION.md`, "Terminal signals"). Titles
    /// become name suggestions in the app, not statuses.
    func attentionObservation(for signal: TerminalSignal, at time: Date) -> AgentObservation? {
        switch signal {
        case .notification(let code):
            return AgentObservation(
                kind: .attentionSignal, source: .terminalSignal, confidence: .confirmed, occurredAt: time,
                metadata: ["signal": "OSC \(code)"])
        case .bell:
            return AgentObservation(
                kind: .attentionSignal, source: .terminalSignal, confidence: .inferred, occurredAt: time,
                metadata: ["signal": "BEL"])
        default:
            return nil
        }
    }
}
