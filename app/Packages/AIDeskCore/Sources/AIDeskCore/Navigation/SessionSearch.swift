import Foundation

/// The filters of the session popup (`UX.md`, "Popup of all sessions").
public enum SessionScope: String, Hashable, Sendable, CaseIterable {
    /// Every session, archived ones included.
    case all
    /// Sessions that are not archived: the tabs and the closed tabs, whose
    /// processes may still run (`UX.md`, "Closing, archiving, stopping").
    case open
    /// Archived sessions.
    case history

    public var title: String {
        switch self {
        case .all: "All"
        case .open: "Open"
        case .history: "History"
        }
    }

    public func includes(_ visibility: SessionPresentation.Visibility) -> Bool {
        switch self {
        case .all: true
        case .open: visibility != .archived
        case .history: visibility == .archived
        }
    }
}

/// The metadata the popup searches: plain values, so the search needs no UI
/// and no terminal (1000 records are only text).
public struct SessionSearchFields: Hashable, Sendable {
    public var title: String
    public var provider: SessionProvider
    public var workingDirectory: String
    public var projectName: String
    /// The worktree's name when the session works in one (phase 07).
    public var worktreeName: String?

    public init(
        title: String, provider: SessionProvider, workingDirectory: String, projectName: String,
        worktreeName: String? = nil
    ) {
        self.title = title
        self.provider = provider
        self.workingDirectory = workingDirectory
        self.projectName = projectName
        self.worktreeName = worktreeName
    }

    /// Every field in one text, one field a line. A query word has no
    /// whitespace, so it never matches across two fields: one search of
    /// this text per word finds what a search of each field would, with a
    /// sixth of the work (phase 09: 1000 sessions searched per key).
    fileprivate var text: String {
        ([title, provider.displayName, provider.rawValue, workingDirectory, projectName]
            + [worktreeName].compactMap { $0 })
            .joined(separator: "\n")
    }
}

/// Search over the metadata of sessions: the title, the agent, the working
/// directory, the worktree and the project name. Never the terminal text.
public enum SessionSearch {
    /// True when every word of `query` is found in one of the fields,
    /// ignoring case and diacritics. An empty query matches everything.
    public static func matches(_ fields: SessionSearchFields, query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = fields.text
        return words.allSatisfy { text.localizedStandardContains($0) }
    }
}

extension SessionProvider {
    /// The name the user sees.
    public var displayName: String {
        switch self {
        case .shell: "Shell"
        case .claude: "Claude Code"
        case .codex: "Codex"
        }
    }
}
