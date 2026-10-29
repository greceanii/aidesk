import Foundation

/// What the agent in a session is doing (`DATA-MODEL.md`).
public enum AgentState: String, Hashable, Sendable, Codable, CaseIterable {
    /// No evidence: no events yet, events are off, or the agent has gone.
    case unknown
    /// The agent itself reported that it sits at its prompt with nothing to
    /// report: it started, or the user interrupted a turn (phase 04). Never
    /// derived from silence.
    case idle
    case working
    /// The agent asks the user for something: a permission or an answer.
    case waitingForInput
    /// The agent ended its turn.
    case taskCompleted
    /// The turn ended with an error (an API failure, for example).
    case error
}

/// What a status is about, when the source says more than the state.
public enum AgentStatusDetail: String, Hashable, Sendable, Codable {
    /// Waiting for a permission (a tool call, a command).
    case permission
    /// Waiting for an answer to a question (an MCP elicitation).
    case question
    /// Idle because the user interrupted the turn.
    case interrupted
    /// The agent's session ended; its process is exiting.
    case ended
    /// Working while the turn is over: the agent's background work (a shell
    /// command or a subagent it started) is still in flight and will wake it
    /// (Claude Code's Stop hook, F3). Nothing for the user yet.
    case background
}

/// The agent state together with its evidence.
///
/// A known state always names its source and confidence; when the evidence is
/// missing the status is `unknown`. Silence or keywords in the output are not
/// evidence (`AGENTS.md`, rule 8), so a heuristic source can never make a
/// status confirmed.
public struct AgentStatus: Hashable, Sendable, Codable {
    public let state: AgentState
    public let source: EventSource?
    public let confidence: Confidence
    public let since: Date?
    public let detail: AgentStatusDetail?

    public static let unknown = AgentStatus(
        uncheckedState: .unknown, source: nil, confidence: .unknown, since: nil, detail: nil)

    public enum Problem: Error, Hashable, Sendable {
        /// A known state needs a source and a confidence other than unknown.
        case missingEvidence
        /// A heuristic is at most inferred.
        case heuristicCannotBeConfirmed
    }

    public init(
        state: AgentState, source: EventSource, confidence: Confidence, since: Date, detail: AgentStatusDetail? = nil
    ) throws(Problem) {
        if state != .unknown && confidence == .unknown { throw .missingEvidence }
        if source == .heuristic && confidence == .confirmed { throw .heuristicCannotBeConfirmed }
        self.init(uncheckedState: state, source: source, confidence: confidence, since: since, detail: detail)
    }

    private init(
        uncheckedState: AgentState, source: EventSource?, confidence: Confidence, since: Date?,
        detail: AgentStatusDetail?
    ) {
        self.state = uncheckedState
        self.source = source
        self.confidence = confidence
        self.since = since
        self.detail = detail
    }

    /// Decoding goes through the same checks as the initializer, so a stored
    /// or damaged record cannot bring back a status without evidence or a
    /// confirmed heuristic.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let state = try container.decode(AgentState.self, forKey: .state)
        let source = try container.decodeIfPresent(EventSource.self, forKey: .source)
        let confidence = try container.decode(Confidence.self, forKey: .confidence)
        let since = try container.decodeIfPresent(Date.self, forKey: .since)
        let detail = try container.decodeIfPresent(AgentStatusDetail.self, forKey: .detail)
        if source == nil, since == nil, state == .unknown, confidence == .unknown {
            self = .unknown
            return
        }
        guard let source, let since else {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath, debugDescription: "a known agent status needs a source and a time"))
        }
        do {
            try self.init(state: state, source: source, confidence: confidence, since: since, detail: detail)
        } catch {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "invalid agent status", underlyingError: error))
        }
    }
}

/// How a session appears in the UI and in history. Independent of the
/// process: hiding a tab or archiving a session does not stop its run.
public struct SessionPresentation: Hashable, Sendable, Codable {
    public enum Visibility: String, Hashable, Sendable, Codable {
        case visible
        case hidden
        case archived
    }

    public var visibility: Visibility
    /// Attention the user has not seen yet. Separate from the agent state.
    public var isUnread: Bool

    public init(visibility: Visibility = .visible, isUnread: Bool = false) {
        self.visibility = visibility
        self.isUnread = isUnread
    }
}
