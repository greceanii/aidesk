import Foundation

/// The agent status of one run, built from the adapters' observations
/// (04.7). Hooks and terminal signals of the same run feed it; it decides
/// what each observation does to the status, so duplicates, late or foreign
/// events cannot corrupt it.
///
/// - An observation of another run is refused (A19): a session shows only
///   what its current run reports.
/// - A hook message delivered twice (the same message ID) counts once.
/// - An observation older than the evidence of the current status is stale:
///   events are ordered by when they happened (the hook command's clock, or
///   the time a terminal signal arrived), not by when they arrived.
/// - `idle` does not erase a finished or failed turn: the user has not seen
///   that report yet, and "nothing to report" adds nothing to it.
public struct AgentStatusMachine: Sendable {
    public let run: RunIdentity
    public private(set) var status: AgentStatus = .unknown
    /// IDs of the last hook messages, to drop repeats; bounded.
    private var recentMessages: [UUID] = []
    private static let rememberedMessages = 256

    public init(run: RunIdentity) {
        self.run = run
    }

    public enum Outcome: Hashable, Sendable {
        /// The status changed; the previous one is given.
        case changed(from: AgentStatus)
        /// The observation agrees with the status, or reports no state.
        case unchanged
        case duplicate
        case stale
        case otherRun
    }

    /// Applies one observation of `run`. `messageID` is the hook message's ID,
    /// nil for a terminal signal; `receivedAt` dates an observation that has no
    /// time of its own.
    public mutating func apply(
        _ observation: AgentObservation, of run: RunIdentity, messageID: UUID? = nil, receivedAt: Date
    ) -> Outcome {
        guard run == self.run else { return .otherRun }
        if let messageID {
            if recentMessages.contains(messageID) { return .duplicate }
            recentMessages.append(messageID)
            if recentMessages.count > Self.rememberedMessages { recentMessages.removeFirst() }
        }
        guard let state = observation.state else { return .unchanged }
        let time = observation.occurredAt ?? receivedAt
        if let since = status.since, time < since { return .stale }
        if state == status.state && observation.detail == status.detail { return .unchanged }
        if state == .idle && (status.state == .taskCompleted || status.state == .error) { return .unchanged }
        // The adapters only report states with evidence, so this never throws;
        // an observation that would break the rule is ignored, not trusted.
        guard
            let next = try? AgentStatus(
                state: state, source: observation.source, confidence: observation.confidence, since: time,
                detail: observation.detail)
        else { return .unchanged }
        let previous = status
        status = next
        return .changed(from: previous)
    }

    /// The run ended: whatever the agent said last no longer describes a
    /// live agent. The runtime is the source.
    public mutating func runEnded(at time: Date) -> Outcome {
        guard status.state != .unknown || status.source != nil else { return .unchanged }
        let previous = status
        status =
            (try? AgentStatus(state: .unknown, source: .runtime, confidence: .confirmed, since: time, detail: .ended))
            ?? .unknown
        return previous == status ? .unchanged : .changed(from: previous)
    }
}
