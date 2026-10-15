import Foundation

/// A tab the user works in. It exists before its first launch and after its
/// process ends; every launch is a separate `Run`.
///
/// The process, the agent and the presentation are three independent states
/// (`DATA-MODEL.md`): a session does not store a process state, it has runs.
public struct Session: Identifiable, Hashable, Sendable, Codable {
    /// Who set the current title. A title set by the user is never replaced
    /// by a terminal title suggestion.
    public enum TitleSource: String, Hashable, Sendable, Codable {
        case user
        case terminal
        case `default`
    }

    public let id: SessionID
    public let projectID: ProjectID
    public let workspaceID: WorkspaceID
    public private(set) var title: String
    public private(set) var titleSource: TitleSource
    /// The latest title the program set (OSC 0 / 2); only a suggestion.
    public private(set) var terminalTitle: String?
    public let provider: SessionProvider
    public var presentation: SessionPresentation
    public var agentStatus: AgentStatus
    public let createdAt: Date
    public var archivedAt: Date?
    public var providerSessionRef: ProviderSessionRef?
    public var lastOutputAt: Date?
    public var lastInteractionAt: Date?

    public init(
        id: SessionID, projectID: ProjectID, workspaceID: WorkspaceID, provider: SessionProvider,
        title: String, createdAt: Date
    ) {
        self.id = id
        self.projectID = projectID
        self.workspaceID = workspaceID
        self.provider = provider
        self.title = title
        self.titleSource = .default
        self.presentation = SessionPresentation()
        self.agentStatus = .unknown
        self.createdAt = createdAt
    }

    /// A session as it was saved (phase 05). The agent status is not saved:
    /// after a restart nobody reports it, so it is unknown.
    public init(
        restoring id: SessionID, projectID: ProjectID, workspaceID: WorkspaceID, provider: SessionProvider,
        title: String, titleSource: TitleSource, terminalTitle: String?, presentation: SessionPresentation,
        createdAt: Date, archivedAt: Date?, providerSessionRef: ProviderSessionRef?, lastOutputAt: Date?,
        lastInteractionAt: Date?
    ) {
        self.id = id
        self.projectID = projectID
        self.workspaceID = workspaceID
        self.provider = provider
        self.title = title
        self.titleSource = titleSource
        self.terminalTitle = terminalTitle
        self.presentation = presentation
        self.agentStatus = .unknown
        self.createdAt = createdAt
        self.archivedAt = archivedAt
        self.providerSessionRef = providerSessionRef
        self.lastOutputAt = lastOutputAt
        self.lastInteractionAt = lastInteractionAt
    }

    /// The user renamed the session. From now on terminal titles are only stored.
    public mutating func rename(to title: String) {
        self.title = title
        titleSource = .user
    }

    /// The program suggested a title. It becomes the title unless the user set
    /// one. An empty suggestion, which programs send to reset the title (for
    /// example on exit), is stored but never leaves the tab without a name.
    public mutating func observeTerminalTitle(_ suggestion: String) {
        terminalTitle = suggestion
        let isBlank = suggestion.allSatisfy(\.isWhitespace)
        if titleSource != .user && !isBlank {
            title = suggestion
            titleSource = .terminal
        }
    }
}
