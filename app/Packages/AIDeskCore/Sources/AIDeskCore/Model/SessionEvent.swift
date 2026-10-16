import Foundation

/// One entry of a session's event log.
///
/// Timestamps are stored separately from the terminal stream: the app never
/// writes dates into the PTY output (`AGENTS.md`, rule 7).
public struct SessionEvent: Identifiable, Hashable, Sendable, Codable {
    public enum Kind: String, Hashable, Sendable, Codable, CaseIterable {
        case sessionCreated
        case runStarted
        case inputSubmitted
        /// Aggregated, never recorded per character.
        case outputObserved
        case taskStarted
        case inputRequired
        case taskCompleted
        case runExited
        case runInterrupted
        case historyOpened
        case providerResumed
        case runtimeReattached
        case titleChanged
        case terminalTitleObserved
        case attentionSignal
        /// The agent reported a state that is not a task boundary: ready at
        /// its prompt, working again after a permission, interrupted, ended.
        case agentStateReported
        case attentionRead
        /// The agent's own session reference changed: Claude Code after
        /// `/clear`, Codex after `/new` (phase 05). `metadata` has the
        /// previous and the new reference.
        case providerSessionChanged
        case cwdReported
        case workspaceUnavailable
    }

    public let id: SessionEventID
    public let sessionID: SessionID
    public let runID: RunID?
    /// Order within the session; stable across restarts.
    public let sequence: Int64
    public let kind: Kind
    /// When it happened, by the source's clock if the source reports one.
    public let occurredAt: Date
    /// When the app received it.
    public let receivedAt: Date
    public let source: EventSource
    public let confidence: Confidence
    /// A short summary. Never prompt or reply text, never environment values.
    public let metadata: [String: String]

    public init(
        id: SessionEventID, sessionID: SessionID, runID: RunID?, sequence: Int64, kind: Kind, occurredAt: Date,
        receivedAt: Date, source: EventSource, confidence: Confidence, metadata: [String: String] = [:]
    ) {
        self.id = id
        self.sessionID = sessionID
        self.runID = runID
        self.sequence = sequence
        self.kind = kind
        self.occurredAt = occurredAt
        self.receivedAt = receivedAt
        self.source = source
        self.confidence = confidence
        self.metadata = metadata
    }
}

/// Where an event or a status came from (`DATA-MODEL.md`, "Events").
public enum EventSource: String, Hashable, Sendable, Codable, CaseIterable {
    /// The app's own process runtime: launch, exit, signals.
    case runtime
    /// A hook of the agent CLI, bound to this run (ADR-005).
    case providerHook
    case providerStructuredEvent
    /// OSC / BEL from the terminal stream. Any program can print these.
    case terminalSignal
    case user
    /// A guess from indirect evidence. It never counts as confirmed.
    case heuristic
}

/// How much an event can be trusted.
public enum Confidence: String, Hashable, Sendable, Codable, CaseIterable {
    case confirmed
    case inferred
    case unknown
}
