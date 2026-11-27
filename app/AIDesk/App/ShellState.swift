import AIDeskCore
import CoreGraphics
import Observation

/// What the right panel shows (phase 06): the file tree of the shown
/// workspace, its Git changes (phase 07), or the session's details and the
/// diagnostics.
enum SidePanelTab: String, CaseIterable {
    case files
    case changes
    case session
    /// The shown session's timeline (phase 08).
    case timeline
}

/// A change of the files themselves asked from the tree's menu (phase 11).
struct FileRequest: Identifiable, Equatable {
    enum Kind: Equatable {
        case newFile
        case newFolder
        case rename
        case delete
    }

    let kind: Kind
    /// The folder a new item goes in; the item renamed or deleted.
    let path: String
    let isDirectory: Bool
    /// What a folder being deleted holds.
    var itemCount: Int?
    var id: String { "\(kind)|\(path)" }
}

/// Which pane of the split has the keyboard focus.
enum TerminalPaneRole: String {
    case primary
    case secondary
}

/// Where the session popup was opened and what it lists (03.4).
enum SessionListScope: Hashable {
    /// "All N" (Cmd+E): the sessions of one project.
    case project(ProjectID)
    /// Cmd+K: projects and sessions of every project.
    case everything
}

/// Window state that both the views and the menu commands change: panels,
/// the popup, the focused pane and the dialogs being asked. It lives in the
/// app model, so it outlives a closed window like the sessions do.
@MainActor
@Observable
final class ShellState {
    /// The main window is open. Commands that act on what it shows are off
    /// while it is closed: the app keeps running without it (ADR-002).
    var isWindowOpen = false {
        didSet {
            if !isWindowOpen { sessionList = nil }
        }
    }
    /// The main window is the key window, and the app is the active one: a
    /// session it shows is seen (phase 04, "read").
    var isWindowKey = false
    var isAppActive = false
    var isSidebarVisible = true {
        didSet {
            // Cmd+K's popup is anchored in the sidebar and goes with it.
            if !isSidebarVisible, sessionList == .everything { sessionList = nil }
            onLayoutChange?()
        }
    }
    /// The right panel (session details and diagnostics; the file tree in phase 06).
    var isSidePanelVisible = true {
        didSet { onLayoutChange?() }
    }
    /// The widths the user dragged the islands to (`IslandLayout`), saved
    /// with the panels' visibility (phase 05).
    var sidebarWidth: CGFloat = DesignTokens.sidebarWidth {
        didSet { onLayoutChange?() }
    }
    var sidePanelWidth: CGFloat = DesignTokens.sidePanelWidth {
        didSet { onLayoutChange?() }
    }
    /// The Attention island's height under the projects island (phase 15).
    var attentionHeight: CGFloat = DesignTokens.attentionIslandHeight {
        didSet { onLayoutChange?() }
    }
    /// The Usage island's height under the side panel (phase 16).
    var usageHeight: CGFloat = DesignTokens.usageIslandHeight {
        didSet { onLayoutChange?() }
    }
    var isUsageFolded = false {
        didSet { onLayoutChange?() }
    }
    /// The left pane's share of a split.
    var splitFraction: CGFloat = 0.5 {
        didSet { onLayoutChange?() }
    }
    /// The side panel's tab (phase 06); the file tree unless a launch option
    /// chose the details (`--side-panel session`, UI tests of the counters).
    var sidePanelTab: SidePanelTab = .files
    /// The editor island's share of the centre's height while it is shown.
    var editorFraction: CGFloat = 0.55
    /// Increased when "Find File" (Cmd+P) should focus the search field.
    var fileSearchFocusRequest = 0
    /// The last request a search field took. Kept here, not in the field: a
    /// field that the request itself brings up (the Files tab was not shown)
    /// takes it too.
    @ObservationIgnored var fileSearchFocusTaken = 0
    /// The highlighted row of the file search's results.
    var fileSearchHighlight = 0
    /// The editor's text view has the keyboard focus: Cmd+S saves only then.
    var isEditorFocused = false
    /// A dirty document whose close is being asked about (06.6).
    var closingDocument: TextDocument?
    /// A dirty document whose changes the user asked to discard.
    var revertingDocument: TextDocument?
    /// A document whose unsaved changes the user asked to throw away, with
    /// save as you type off: the file is read again, nothing is written.
    var discardingDocument: TextDocument?
    /// The project whose "New Session in Worktree" sheet is open (phase 07).
    var worktreeSheet: ProjectID?
    /// The base branch the sheet starts a new worktree from, when the
    /// worktree menu opened it (phase 15).
    var worktreeSheetBase: String?
    /// The worktree whose removal is being asked about (phase 15).
    var removingWorktree: WorktreeTarget?
    /// The tree row a new branch starts from (phase 15).
    var branchingFrom: WorktreeTarget?
    /// What a worktree action could not do, shown once.
    var worktreeActionProblem: String?
    /// The file tree's New File… / New Folder… / Rename… / Delete… being asked (phase 11).
    var fileRequest: FileRequest?
    /// Why the last of those could not be done.
    var fileActionProblem: String?
    /// The branch popup is open (phase 11, P3.A: the top bar's branch, ⌥⌘B).
    var isBranchPopupShown = false
    /// The repository the branch popup opens beside its list (Branches… in Files).
    var branchPopupOpening: String?
    /// One repository's branches in a popup at the pointer (a repository
    /// row's right click; the user, 2026-10-28).
    var repositoryPopup: RepositoryPopupRequest?
    /// A right click's Islands menu at the pointer (the user, 2026-10-28).
    var islandMenu: IslandMenuRequest?
    /// A branch action waiting for the user: a confirmation or a name.
    var branchRequest: BranchRequest?
    /// What Git refused or could not do, in its own words.
    var branchProblem: String?
    /// A size or a visibility above changed: the layout is saved (phase 05).
    @ObservationIgnored var onLayoutChange: (() -> Void)?
    /// The open popup; nil when it is closed.
    var sessionList: SessionListScope?
    /// The notification history popup after "Attention" is open (F28).
    var showsNotificationHistory = false
    /// The Find in Files popup is open (phase 21, F33).
    var showsFindInFiles = false
    /// The Go to File popup is open (Shift+Cmd+O, F33), and its field's focus requests.
    var showsGoToFile = false
    var goToFileFocusRequest = 0
    /// Where the top bar's buttons are, in the window's top-left coordinates:
    /// a double click elsewhere in the top bar is a title bar double click.
    /// A button that leaves the top bar takes its frame away.
    @ObservationIgnored var topBarControlFrames: [String: CGRect] = [:]
    /// The popup a click outside it closed, and when: the same click on its
    /// button must not open it again (`toggleSessionList`).
    @ObservationIgnored private var closedByOutsideClick: (scope: SessionListScope, time: ContinuousClock.Instant)?
    var focusedPane: TerminalPaneRole = .primary
    /// Increased when the main pane's terminal should take the keyboard
    /// focus (a tab chosen, Cmd+J, the popup closed with a choice).
    var terminalFocusRequest = 0

    // Dialogs: the session or project each one asks about.
    var renaming: SessionItem?
    var stopping: StopRequest?
    /// A live session whose close button or Cmd+W asks before it is stopped (F6).
    var closingLive: SessionItem?
    /// A tab group whose Close Group… asks first: some of its sessions run (F29).
    var closingTabGroup: ClosingTabGroup?
    /// The tab group whose panel is open by its chip (F29).
    var editingTabGroup: TabGroup.ID?
    var deleting: SessionItem?
    var renamingProject: ProjectID?
    /// Tab Overview (phase 22, F44), and whether the tabs that need the
    /// user lead its columns (on by default; kept while the app runs).
    var isTabOverviewShown = false
    var overviewNeedsFirst = true
    /// A group of projects named in the sidebar's field (phase 22, F40).
    var namingProjectGroup: ProjectGroupNaming?
    /// A group of projects whose Delete Group… asks first (F40).
    var deletingProjectGroup: String?
    /// The project of the Custom… sheet of Hide Until (phase 16, F10).
    var hidingUntilProject: ProjectID?
    var removingProject: ProjectID?

    /// A new group (`renaming` nil), which `moving` goes into once named,
    /// or a group being renamed.
    struct ProjectGroupNaming: Equatable {
        var renaming: String?
        var moving: ProjectID?
    }

    struct ClosingTabGroup: Equatable {
        let project: ProjectID
        let group: TabGroup.ID
        let name: String
        let running: Int
    }

    struct StopRequest {
        let item: SessionItem
        let forced: Bool
    }

    /// The side panel while a split is open: hidden unless shown with Cmd+B,
    /// as the mockup hides the tree while two terminals share the width.
    var isSidePanelVisibleInSplit = false {
        didSet { onLayoutChange?() }
    }

    /// The panels as they are saved.
    var layout: WindowLayout {
        get {
            WindowLayout(
                isSidebarVisible: isSidebarVisible, sidebarWidth: sidebarWidth, attentionHeight: attentionHeight,
                usageHeight: usageHeight, isUsageFolded: isUsageFolded, isSidePanelVisible: isSidePanelVisible,
                isSidePanelVisibleInSplit: isSidePanelVisibleInSplit, sidePanelWidth: sidePanelWidth,
                splitFraction: splitFraction)
        }
        set {
            isSidebarVisible = newValue.isSidebarVisible
            sidebarWidth = newValue.sidebarWidth
            attentionHeight = newValue.attentionHeight
            usageHeight = newValue.usageHeight
            isUsageFolded = newValue.isUsageFolded
            isSidePanelVisible = newValue.isSidePanelVisible
            isSidePanelVisibleInSplit = newValue.isSidePanelVisibleInSplit
            sidePanelWidth = newValue.sidePanelWidth
            splitFraction = newValue.splitFraction
        }
    }

    func isSidePanelShown(split: Bool) -> Bool {
        split ? isSidePanelVisibleInSplit : isSidePanelVisible
    }

    func toggleSidePanel(split: Bool) {
        if split { isSidePanelVisibleInSplit.toggle() } else { isSidePanelVisible.toggle() }
    }

    /// Opens the popup, or closes it when it is open (its button, Cmd+E, Cmd+K).
    func toggleSessionList(_ scope: SessionListScope) {
        if sessionList == nil, let closed = closedByOutsideClick, closed.scope == scope,
            ContinuousClock.now - closed.time < .milliseconds(500)
        {
            // A click on the popup's own button closed it on the way: the
            // click meant "close", as it did with the popover.
            closedByOutsideClick = nil
            return
        }
        sessionList = sessionList == scope ? nil : scope
    }

    /// The popup lost the focus to a click outside it.
    func sessionListClosedByOutsideClick() {
        if let sessionList { closedByOutsideClick = (sessionList, .now) }
        sessionList = nil
    }
}
