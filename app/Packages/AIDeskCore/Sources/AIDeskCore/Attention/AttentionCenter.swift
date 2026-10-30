import Foundation

/// A session that needs the user.
public struct AttentionItem: Hashable, Sendable {
    /// Why, most urgent first.
    public enum Reason: String, Hashable, Sendable, CaseIterable, Codable {
        /// The agent asks for a permission or an answer.
        case inputRequired
        /// The agent's turn failed.
        case agentError
        /// The agent ended its turn.
        case taskCompleted
        /// A program asked for attention (OSC 9 / 99 / 777) without saying why.
        case attentionSignal
        /// The user marked the session to come back to.
        case userMark

        /// Higher is more urgent; a more urgent reason replaces a less urgent one.
        public var urgency: Int {
            switch self {
            case .inputRequired: 4
            case .agentError: 3
            case .taskCompleted: 2
            case .attentionSignal: 1
            case .userMark: 0
            }
        }
    }

    public let session: SessionID
    public let reason: Reason
    /// When the event happened; the queue is in this order.
    public let since: Date

    public init(session: SessionID, reason: Reason, since: Date) {
        self.session = session
        self.reason = reason
        self.since = since
    }
}

/// An item of the queue as the store keeps it across a restart (the second
/// beta day, F13): with whether the user had marked the session too, so a
/// mark under an agent's reason comes back.
public struct SavedAttention: Hashable, Sendable, Codable {
    public let session: SessionID
    public let reason: AttentionItem.Reason
    public let since: Date
    public let marked: Bool

    public init(session: SessionID, reason: AttentionItem.Reason, since: Date, marked: Bool) {
        self.session = session
        self.reason = reason
        self.since = since
        self.marked = marked
    }
}

/// How the queue changed, so the app can notify or withdraw a notification.
public enum AttentionChange: Hashable, Sendable {
    case added(AttentionItem)
    /// The session's item got a more urgent reason.
    case escalated(AttentionItem)
    /// The agent's reason ended, but the user had marked the session: the
    /// item is the user's mark again.
    case lowered(AttentionItem)
    case removed(SessionID)
}

/// The attention queue: badges, notifications, the Dock counter and the jump
/// to the next waiting session (phase 04).
///
/// Only confirmed events or explicit user marks enter the queue; silence and
/// keywords never do (`AGENTS.md`, rule 8). A session has at most one item.
///
/// Phase 04 refined the phase 01 contract: the queue follows a session's
/// agent status (`statusChanged`) and the terminal's attention signals
/// (`signal`), rather than every raw event, because the status machine
/// already removed duplicates, stale and foreign events.
@MainActor
public protocol AttentionCenter: AnyObject {
    /// Oldest first.
    var items: [AttentionItem] { get }

    /// The session's agent status changed. A confirmed wait, failure or
    /// finished turn adds the session; the agent working again ends the
    /// agent's reason (the user answered), and so does the agent's end for a
    /// wait. The user's own mark stays until the session is read.
    @discardableResult
    func statusChanged(of session: SessionID, to status: AgentStatus) -> AttentionChange?

    /// A program in the session asked for attention. Only a confirmed signal
    /// counts; it never replaces a more specific reason.
    @discardableResult
    func signal(_ session: SessionID, confidence: Confidence, at time: Date) -> AttentionChange?

    /// The user has seen the session; its item leaves the queue.
    @discardableResult
    func markRead(_ session: SessionID) -> AttentionChange?

    /// The user marks a session to come back to.
    @discardableResult
    func markUnread(_ session: SessionID, at time: Date) -> AttentionChange?

    /// The next item after `session` in queue order, wrapping around.
    func next(after session: SessionID?) -> AttentionItem?
}
