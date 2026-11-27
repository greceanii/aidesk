/// The window's panels as the user left them (phase 05, `ViewPreferences`
/// of `DATA-MODEL.md`): sizes and visibility, never contents.
public struct WindowLayout: Hashable, Sendable, Codable {
    public var isSidebarVisible: Bool
    public var sidebarWidth: Double
    /// The Attention island's height under the projects island (phase 15).
    public var attentionHeight: Double
    /// The Usage island's height under the side panel, and whether it is
    /// folded to its header (phase 16).
    public var usageHeight: Double
    public var isUsageFolded: Bool
    public var isSidePanelVisible: Bool
    public var isSidePanelVisibleInSplit: Bool
    public var sidePanelWidth: Double
    /// The left pane's share of a split.
    public var splitFraction: Double

    public init(
        isSidebarVisible: Bool = true, sidebarWidth: Double = 240, attentionHeight: Double = 200,
        usageHeight: Double = 320, isUsageFolded: Bool = false, isSidePanelVisible: Bool = true,
        isSidePanelVisibleInSplit: Bool = false, sidePanelWidth: Double = 260,
        splitFraction: Double = 0.5
    ) {
        self.isSidebarVisible = isSidebarVisible
        self.sidebarWidth = sidebarWidth
        self.attentionHeight = attentionHeight
        self.usageHeight = usageHeight
        self.isUsageFolded = isUsageFolded
        self.isSidePanelVisible = isSidePanelVisible
        self.isSidePanelVisibleInSplit = isSidePanelVisibleInSplit
        self.sidePanelWidth = sidePanelWidth
        self.splitFraction = splitFraction
    }

    /// A layout saved before phase 15 has no Attention height, and one saved
    /// before phase 16 no Usage island: the defaults.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isSidebarVisible = try container.decode(Bool.self, forKey: .isSidebarVisible)
        sidebarWidth = try container.decode(Double.self, forKey: .sidebarWidth)
        attentionHeight = try container.decodeIfPresent(Double.self, forKey: .attentionHeight) ?? 200
        usageHeight = try container.decodeIfPresent(Double.self, forKey: .usageHeight) ?? 320
        isUsageFolded = try container.decodeIfPresent(Bool.self, forKey: .isUsageFolded) ?? false
        isSidePanelVisible = try container.decode(Bool.self, forKey: .isSidePanelVisible)
        isSidePanelVisibleInSplit = try container.decode(Bool.self, forKey: .isSidePanelVisibleInSplit)
        sidePanelWidth = try container.decode(Double.self, forKey: .sidePanelWidth)
        splitFraction = try container.decode(Double.self, forKey: .splitFraction)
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

/// The tabs of a project in the order the user put them (F17, phase 16).
public struct SavedTabOrder: Hashable, Sendable, Codable {
    public let project: ProjectID
    public let sessions: [SessionID]

    public init(project: ProjectID, sessions: [SessionID]) {
        self.project = project
        self.sessions = sessions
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
    /// The attention queue when the last launch ended, of sessions that still exist.
    public var attention: [SavedAttention]
    /// The tabs' order of the projects where the user changed it; of
    /// sessions that still exist.
    public var tabOrder: [SavedTabOrder]
    /// The projects hidden until a moment (F10), of projects that still exist.
    public var hiddenUntil: [SavedHiddenUntil]
    /// The folded trees of the projects island (phase 20, F25), of projects that still exist.
    public var foldedTrees: [SavedFoldedTree]
    /// The tab groups (phase 21, F29), of projects and sessions that still exist.
    public var tabGroups: [SavedTabGroup]
    /// The last notifications, newest first (phase 21, F28).
    public var notices: [SavedNotice]
    /// The view mode chosen per Markdown file (phase 21, F32).
    public var markdownModes: [SavedMarkdownMode]
    /// The Codex tabs started as "Codex — Full Access" (phase 21, F31), of sessions that still exist.
    public var fullAccess: [SavedFullAccess]
    /// The groups of projects in the user's order, empty ones included
    /// (phase 22, F40). A project's group is its own `group`.
    public var projectGroups: [String]
    /// The day's projects and which tab of the projects island is shown (phase 22, F43).
    public var inWork: SavedInWork

    public init(
        projects: [Project] = [], workspaces: [Workspace] = [], sessions: [Session] = [],
        latestRuns: [SessionID: Run] = [:], lastEventSequences: [SessionID: Int64] = [:], layout: WindowLayout? = nil,
        projectViews: [ProjectView] = [], attention: [SavedAttention] = [],
        tabOrder: [SavedTabOrder] = [], hiddenUntil: [SavedHiddenUntil] = [], foldedTrees: [SavedFoldedTree] = [],
        tabGroups: [SavedTabGroup] = [], notices: [SavedNotice] = [], markdownModes: [SavedMarkdownMode] = [],
        fullAccess: [SavedFullAccess] = [], projectGroups: [String] = [], inWork: SavedInWork = SavedInWork()
    ) {
        self.projects = projects
        self.workspaces = workspaces
        self.sessions = sessions
        self.latestRuns = latestRuns
        self.lastEventSequences = lastEventSequences
        self.layout = layout
        self.projectViews = projectViews
        self.attention = attention
        self.tabOrder = tabOrder
        self.hiddenUntil = hiddenUntil
        self.foldedTrees = foldedTrees
        self.tabGroups = tabGroups
        self.notices = notices
        self.markdownModes = markdownModes
        self.fullAccess = fullAccess
        self.projectGroups = projectGroups
        self.inWork = inWork
    }
}

/// "In Work", the day's projects in the user's order, and whether the
/// projects island shows that tab rather than Projects (phase 22, F43).
public struct SavedInWork: Hashable, Sendable, Codable {
    public var projects: [ProjectID]
    public var isShown: Bool

    public init(projects: [ProjectID] = [], isShown: Bool = false) {
        self.projects = projects
        self.isShown = isShown
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        projects = try container.decodeIfPresent([ProjectID].self, forKey: .projects) ?? []
        isShown = try container.decodeIfPresent(Bool.self, forKey: .isShown) ?? false
    }
}

/// A folded tree of the projects island, as saved (phase 20, F25): a
/// project's worktrees, or the worktrees of one repository in its folder.
/// A tree is open unless saved folded.
public struct SavedFoldedTree: Hashable, Sendable, Codable {
    public let project: ProjectID
    /// The repository's folder; nil for the project's own tree.
    public let repository: String?

    public init(project: ProjectID, repository: String? = nil) {
        self.project = project
        self.repository = repository
    }
}

/// A tab group of a project and its tabs (phase 21, F29). The tabs' order is
/// the project's `SavedTabOrder`; `sessions` says only which tabs are in it.
public struct SavedTabGroup: Hashable, Sendable, Codable {
    public let project: ProjectID
    public let group: TabGroup
    public let sessions: [SessionID]

    public init(project: ProjectID, group: TabGroup, sessions: [SessionID]) {
        self.project = project
        self.group = group
        self.sessions = sessions
    }
}

/// A Codex tab started as "Codex — Full Access" (phase 21, F31): every run of
/// it, a resume too, starts without the sandbox and approvals.
public struct SavedFullAccess: Hashable, Sendable, Codable {
    public let session: SessionID

    public init(session: SessionID) {
        self.session = session
    }
}
