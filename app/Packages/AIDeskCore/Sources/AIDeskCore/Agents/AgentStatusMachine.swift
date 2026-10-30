import Foundation

/// The agent status of one run, built from the adapters' observations
/// (04.7). Hooks and terminal signals of the same run feed it; it decides
/// what each observation does to the status, so duplicates, late or foreign
/// events cannot corrupt it.
///
/// - An observation of another run is refused (A19): a session shows only
///   what its current run reports.
/// - A hook message delivered twice (the same message ID) counts once.
/// - An observation older than the newest accepted report is stale, even
///   when that report only repeated the status: events are ordered by when
///   they happened, not by when they arrived (`ReportOrder`, which also
///   copes with a clock set back, phase 08).
/// - Once the run ended, nothing changes the status any more: whatever still
///   arrives describes an agent that is gone.
/// - `idle` does not erase a finished or failed turn: the user has not seen
///   that report yet, and "nothing to report" adds nothing to it.
/// - While the agent's background work goes on (F3), the terminal's own
///   "done" or "idle" of the same pause adds nothing either: the hook knew
///   more. The agent's next turn or its hooks move it on; when none comes,
///   the caller ends the claim (`backgroundWorkWentSilent`).
/// - A wait for permissions ends when the agent reports another state, or
///   when every tool it asked for has finished; another tool finishing beside
///   them (a parallel call, a subagent) leaves the wait as it is.
public struct AgentStatusMachine: Sendable {
    public let run: RunIdentity
    public private(set) var status: AgentStatus = .unknown
    /// When the newest accepted report happened. Separate from `status.since`,
    /// the start of the state, which a report of the same state keeps.
    private var order = ReportOrder()
    /// The tool calls the agent waits to be allowed, oldest first; empty when
    /// the wait does not name them.
    private var waitingTools: [String] = []
    /// The run ended: nothing changes the status any more.
    public private(set) var hasEnded = false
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
        /// Older than the newest report, or after the end of the run.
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
        guard !hasEnded else { return .stale }
        guard let state = observation.state else { return .unchanged }
        guard let time = order.admit(occurredAt: observation.occurredAt, receivedAt: receivedAt) else {
            return .stale
        }
        if state == .working, let tool = observation.tool, status.state == .waitingForInput, !waitingTools.isEmpty {
            // A tool finished during a wait for permissions: only one of the
            // calls waiting ends it.
            guard let index = waitingTools.firstIndex(of: tool) else { return .unchanged }
            waitingTools.remove(at: index)
            order.accept(time)
            if !waitingTools.isEmpty { return .unchanged }
        } else if state == .waitingForInput {
            // The hook and the terminal report the same wait: each adds what it knows.
            if status.state != .waitingForInput { waitingTools = [] }
            if let tool = observation.tool { waitingTools.append(tool) }
        } else {
            waitingTools = []
        }
        order.accept(time)
        if state == status.state && observation.detail == status.detail { return .unchanged }
        if state == .idle && (status.state == .taskCompleted || status.state == .error) { return .unchanged }
        if status.detail == .background, observation.source == .terminalSignal,
            state == .taskCompleted || state == .idle
        {
            return .unchanged
        }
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

    /// Nothing reported the background work for a long time: it may have been
    /// killed, and no hook says so (F3). Not "done", which nothing confirmed:
    /// unknown (`AGENTS.md`, rule 8), and later reports are taken as usual.
    public mutating func backgroundWorkWentSilent(at time: Date) -> Outcome {
        guard !hasEnded, status.detail == .background else { return .unchanged }
        let previous = status
        status =
            (try? AgentStatus(state: .unknown, source: .runtime, confidence: .unknown, since: time)) ?? .unknown
        return .changed(from: previous)
    }

    /// The run ended: whatever the agent said last no longer describes a
    /// live agent. The runtime is the source.
    public mutating func runEnded(at time: Date) -> Outcome {
        hasEnded = true
        waitingTools = []
        guard status.state != .unknown || status.source != nil else { return .unchanged }
        let previous = status
        status =
            (try? AgentStatus(state: .unknown, source: .runtime, confidence: .confirmed, since: time, detail: .ended))
            ?? .unknown
        return previous == status ? .unchanged : .changed(from: previous)
    }
}
