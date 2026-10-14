import Foundation

/// What the agent in a session is doing (`DATA-MODEL.md`).
public enum AgentState: String, Hashable, Sendable, Codable, CaseIterable {
    case unknown
    case working
    case waitingForInput
    case taskCompleted
    case error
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

    public static let unknown = AgentStatus(uncheckedState: .unknown, source: nil, confidence: .unknown, since: nil)

    public enum Problem: Error, Hashable, Sendable {
        /// A known state needs a source and a confidence other than unknown.
        case missingEvidence
        /// A heuristic is at most inferred.
        case heuristicCannotBeConfirmed
    }

    public init(state: AgentState, source: EventSource, confidence: Confidence, since: Date) throws(Problem) {
        if state != .unknown && confidence == .unknown { throw .missingEvidence }
        if source == .heuristic && confidence == .confirmed { throw .heuristicCannotBeConfirmed }
        self.init(uncheckedState: state, source: source, confidence: confidence, since: since)
    }

    private init(uncheckedState: AgentState, source: EventSource?, confidence: Confidence, since: Date?) {
        self.state = uncheckedState
        self.source = source
        self.confidence = confidence
        self.since = since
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
            try self.init(state: state, source: source, confidence: confidence, since: since)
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
