import Foundation

/// The `AttentionCenter` of the app: an in-memory queue (phase 05 saves the
/// events it comes from). The app's attention model observes it for the views.
///
/// One item per session, in the order the events happened. An item is
/// replaced only by a more urgent reason, so the queue does not move when the
/// same wait is reported twice (a hook and a terminal signal).
///
/// The user's mark outlives the agent's reasons: an agent reason that
/// replaced it and ends gives the mark back, until the session is read.
@MainActor
public final class AttentionQueue: AttentionCenter {
    public private(set) var items: [AttentionItem] = []
    /// Sessions the user marked to come back to.
    private var marks: Set<SessionID> = []

    public init() {}

    public func item(for session: SessionID) -> AttentionItem? {
        items.first { $0.session == session }
    }

    @discardableResult
    public func statusChanged(of session: SessionID, to status: AgentStatus) -> AttentionChange? {
        let reason: AttentionItem.Reason
        switch status.state {
        case .working:
            return endAgentReason(of: session)
        case .unknown:
            // The agent is gone: nobody is left to answer its question. A
            // finished or failed turn stays until the user saw it.
            guard item(for: session)?.reason == .inputRequired else { return nil }
            return endAgentReason(of: session)
        case .idle: return nil
        case .waitingForInput: reason = .inputRequired
        case .error: reason = .agentError
        case .taskCompleted: reason = .taskCompleted
        }
        guard status.confidence == .confirmed, let since = status.since else { return nil }
        return upsert(session, reason, since)
    }

    @discardableResult
    public func signal(_ session: SessionID, confidence: Confidence, at time: Date) -> AttentionChange? {
        guard confidence == .confirmed else { return nil }
        return upsert(session, .attentionSignal, time)
    }

    @discardableResult
    public func markRead(_ session: SessionID) -> AttentionChange? {
        remove(session)
    }

    @discardableResult
    public func markUnread(_ session: SessionID, at time: Date) -> AttentionChange? {
        marks.insert(session)
        return upsert(session, .userMark, time)
    }

    public func next(after session: SessionID?) -> AttentionItem? {
        guard !items.isEmpty else { return nil }
        guard let session, let index = items.firstIndex(where: { $0.session == session }) else { return items.first }
        return items[(index + 1) % items.count]
    }

    /// A session that no longer exists (deleted) leaves the queue, its mark included.
    @discardableResult
    public func remove(_ session: SessionID) -> AttentionChange? {
        marks.remove(session)
        guard let index = items.firstIndex(where: { $0.session == session }) else { return nil }
        items.remove(at: index)
        return .removed(session)
    }

    /// The agent's reason no longer holds: the item goes, or becomes the
    /// user's mark again in the same place. A mark alone stays.
    private func endAgentReason(of session: SessionID) -> AttentionChange? {
        guard let index = items.firstIndex(where: { $0.session == session }), items[index].reason != .userMark
        else { return nil }
        guard marks.contains(session) else {
            items.remove(at: index)
            return .removed(session)
        }
        items[index] = AttentionItem(session: session, reason: .userMark, since: items[index].since)
        return .lowered(items[index])
    }

    private func upsert(_ session: SessionID, _ reason: AttentionItem.Reason, _ since: Date) -> AttentionChange? {
        let item = AttentionItem(session: session, reason: reason, since: since)
        guard let index = items.firstIndex(where: { $0.session == session }) else {
            let position = items.firstIndex { $0.since > since } ?? items.endIndex
            items.insert(item, at: position)
            return .added(item)
        }
        guard reason.urgency > items[index].reason.urgency else { return nil }
        // The session keeps its place: it has needed the user since the first event.
        items[index] = AttentionItem(session: session, reason: reason, since: items[index].since)
        return .escalated(items[index])
    }
}
