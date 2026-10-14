import Foundation

/// Additions to one launch of an agent CLI: per-launch hooks and flags
/// (ADR-005). The global CLI configuration is never written (`AGENTS.md`, rule 12).
public struct LaunchAdditions: Hashable, Sendable {
    public var arguments: [String]
    public var environment: [String: String]

    public init(arguments: [String] = [], environment: [String: String] = [:]) {
        self.arguments = arguments
        self.environment = environment
    }
}

/// Something an agent adapter is asked to interpret.
public enum AgentInput: Hashable, Sendable {
    /// One message from the hook command, already checked to belong to the run.
    case hook(event: String, payload: Data)
    case terminal(TerminalSignal)
}

/// What an adapter concluded from one input. The app adds the IDs, the
/// sequence number and the receive time when it records the event.
public struct AgentObservation: Hashable, Sendable {
    public let kind: SessionEvent.Kind
    public let source: EventSource
    public let confidence: Confidence
    /// The provider's own time, when it reports one.
    public let occurredAt: Date?
    public let metadata: [String: String]

    public init(
        kind: SessionEvent.Kind, source: EventSource, confidence: Confidence, occurredAt: Date? = nil,
        metadata: [String: String] = [:]
    ) {
        self.kind = kind
        self.source = source
        self.confidence = confidence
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
    func launchAdditions(for run: RunIdentity, providerSession: ProviderSessionRef?) -> LaunchAdditions

    func interpret(_ input: AgentInput, for run: RunIdentity) -> [AgentObservation]
}
