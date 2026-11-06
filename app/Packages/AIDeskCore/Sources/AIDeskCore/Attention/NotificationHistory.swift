import Foundation

/// One notification as macOS showed it (phase 21, F28): the agent and why
/// (its title), the session's name and the project's (its body), when, and
/// the session it opens. Never the agent's output or a path.
public struct SavedNotice: Hashable, Sendable, Codable {
    public let session: SessionID
    /// The notification's title: "Claude Code needs permission".
    public let title: String
    public let sessionTitle: String
    public let project: String
    public let date: Date

    public init(session: SessionID, title: String, sessionTitle: String, project: String, date: Date) {
        self.session = session
        self.title = title
        self.sessionTitle = sessionTitle
        self.project = project
        self.date = date
    }

    /// The notification's body, as it was shown.
    public var body: String { "\(sessionTitle) · \(project)" }
}

/// The last notifications, newest first (F28): what the history popup after
/// "Attention" lists. Kept across restarts; Clear History empties it.
public struct NotificationHistory: Hashable, Sendable {
    /// How many are kept (the user's decision of 2026-11-05).
    public static let limit = 20

    public private(set) var notices: [SavedNotice]

    /// `notices` newest first, as saved; more than `limit` are cut.
    public init(_ notices: [SavedNotice] = []) {
        self.notices = Array(notices.prefix(Self.limit))
    }

    public var isEmpty: Bool { notices.isEmpty }

    /// A notification was posted: it goes first, the oldest beyond the limit goes.
    public mutating func record(_ notice: SavedNotice) {
        notices.insert(notice, at: 0)
        if notices.count > Self.limit { notices.removeLast(notices.count - Self.limit) }
    }

    public mutating func clear() {
        notices = []
    }
}
