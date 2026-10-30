import AIDeskCore
import Foundation
import Observation

/// The attention queue for the views: `AttentionQueue` of the domain, with
/// its items observable (badges, the banner, the Attention section).
@MainActor
@Observable
final class AttentionModel {
    private(set) var items: [AttentionItem] = []
    @ObservationIgnored private let queue = AttentionQueue()

    func item(for session: SessionID) -> AttentionItem? {
        items.first { $0.session == session }
    }

    func next(after session: SessionID?) -> AttentionItem? {
        queue.next(after: session)
    }

    func statusChanged(of session: SessionID, to status: AgentStatus) -> AttentionChange? {
        changed(queue.statusChanged(of: session, to: status))
    }

    func signal(_ session: SessionID, confidence: Confidence, at time: Date) -> AttentionChange? {
        changed(queue.signal(session, confidence: confidence, at: time))
    }

    func markRead(_ session: SessionID) -> AttentionChange? {
        changed(queue.markRead(session))
    }

    func markUnread(_ session: SessionID, at time: Date) -> AttentionChange? {
        changed(queue.markUnread(session, at: time))
    }

    func remove(_ session: SessionID) -> AttentionChange? {
        changed(queue.remove(session))
    }

    /// The queue as the store keeps it (F13).
    var saved: [SavedAttention] { queue.saved }

    /// The last launch's queue, before anything of this one.
    func restore(_ saved: [SavedAttention]) {
        queue.restore(saved)
        items = queue.items
    }

    /// Copies the queue only when it changed, so views redraw only then.
    private func changed(_ change: AttentionChange?) -> AttentionChange? {
        if change != nil { items = queue.items }
        return change
    }
}

extension AttentionItem.Reason {
    /// Two words for a narrow row.
    var shortPhrase: String {
        switch self {
        case .inputRequired: "needs input"
        case .agentError: "turn failed"
        case .taskCompleted: "finished"
        case .attentionSignal: "asks for attention"
        case .userMark: "marked"
        }
    }

    /// "is waiting for permission" for a notice or the banner.
    func phrase(detail: AgentStatusDetail?) -> String {
        switch self {
        case .inputRequired:
            switch detail {
            case .permission: "is waiting for permission"
            case .question: "is waiting for an answer"
            default: "is waiting for input"
            }
        case .agentError: "stopped with an error"
        case .taskCompleted: "finished its task"
        case .attentionSignal: "asks for attention"
        case .userMark: "is marked to come back to"
        }
    }
}
