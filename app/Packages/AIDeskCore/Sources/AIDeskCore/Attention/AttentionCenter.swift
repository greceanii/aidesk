import Foundation

/// A session that needs the user.
public struct AttentionItem: Hashable, Sendable {
    public enum Reason: String, Hashable, Sendable {
        case inputRequired
        case taskCompleted
        case attentionSignal
    }

    public let session: SessionID
    public let reason: Reason
    public let since: Date

    public init(session: SessionID, reason: Reason, since: Date) {
        self.session = session
        self.reason = reason
        self.since = since
    }
}

/// The attention queue: badges, notifications, the Dock counter and the jump
/// to the next waiting session (phase 04).
///
/// Only confirmed events or explicit user marks enter the queue; silence and
/// keywords never do (`AGENTS.md`, rule 8).
@MainActor
public protocol AttentionCenter: AnyObject {
    /// Oldest first.
    var items: [AttentionItem] { get }

    func record(_ event: SessionEvent)

    /// The user has seen the session; its item leaves the queue.
    func markRead(_ session: SessionID)

    /// The next item after `session` in queue order, wrapping around.
    func next(after session: SessionID?) -> AttentionItem?
}
