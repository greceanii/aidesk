/// The window's panels as the user left them (phase 05, `ViewPreferences`
/// of `DATA-MODEL.md`): sizes and visibility, never contents.
public struct WindowLayout: Hashable, Sendable, Codable {
    public var isSidebarVisible: Bool
    public var sidebarWidth: Double
    public var isSidePanelVisible: Bool
    public var isSidePanelVisibleInSplit: Bool
    public var sidePanelWidth: Double
    /// The left pane's share of a split.
    public var splitFraction: Double

    public init(
        isSidebarVisible: Bool = true, sidebarWidth: Double = 240, isSidePanelVisible: Bool = true,
        isSidePanelVisibleInSplit: Bool = false, sidePanelWidth: Double = 260, splitFraction: Double = 0.5
    ) {
        self.isSidebarVisible = isSidebarVisible
        self.sidebarWidth = sidebarWidth
        self.isSidePanelVisible = isSidePanelVisible
        self.isSidePanelVisibleInSplit = isSidePanelVisibleInSplit
        self.sidePanelWidth = sidePanelWidth
        self.splitFraction = splitFraction
    }
}

/// What a project shows: its session in the main pane and the split
/// (phase 05). The selected project is the one opened last
/// (`Project.lastOpenedAt`).
public struct ProjectView: Hashable, Sendable, Codable {
    public let projectID: ProjectID
    public var activeSession: SessionID?
    public var secondarySession: SessionID?
    public var isSplitOpen: Bool

    public init(
        projectID: ProjectID, activeSession: SessionID? = nil, secondarySession: SessionID? = nil,
        isSplitOpen: Bool = false
    ) {
        self.projectID = projectID
        self.activeSession = activeSession
        self.secondarySession = secondarySession
        self.isSplitOpen = isSplitOpen
    }
}

/// Everything the window needs at launch, read at once (phase 05): metadata
/// only, never a recording or the event log.
public struct SavedState: Hashable, Sendable {
    public var projects: [Project]
    public var workspaces: [Workspace]
    /// Every session, archived ones included, in creation order.
    public var sessions: [Session]
    /// The newest run of each session that has one.
    public var latestRuns: [SessionID: Run]
    /// The highest event sequence of each session: new events continue after it.
    public var lastEventSequences: [SessionID: Int64]
    public var layout: WindowLayout?
    public var projectViews: [ProjectView]

    public init(
        projects: [Project] = [], workspaces: [Workspace] = [], sessions: [Session] = [],
        latestRuns: [SessionID: Run] = [:], lastEventSequences: [SessionID: Int64] = [:], layout: WindowLayout? = nil,
        projectViews: [ProjectView] = []
    ) {
        self.projects = projects
        self.workspaces = workspaces
        self.sessions = sessions
        self.latestRuns = latestRuns
        self.lastEventSequences = lastEventSequences
        self.layout = layout
        self.projectViews = projectViews
    }
}
