import AIDeskCore
import Observation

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
    var isSidebarVisible = true
    /// The right panel (session details and diagnostics; the file tree in phase 06).
    var isSidePanelVisible = true
    /// The open popup; nil when it is closed.
    var sessionList: SessionListScope?
    var focusedPane: TerminalPaneRole = .primary
    /// Increased when the main pane's terminal should take the keyboard
    /// focus (a tab chosen, Cmd+J, the popup closed with a choice).
    var terminalFocusRequest = 0

    // Dialogs: the session or project each one asks about.
    var renaming: SessionItem?
    var stopping: StopRequest?
    var archivingLive: SessionItem?
    var deleting: SessionItem?
    var renamingProject: ProjectID?
    var groupingProject: ProjectID?
    var removingProject: ProjectID?

    struct StopRequest {
        let item: SessionItem
        let forced: Bool
    }

    /// The side panel while a split is open: hidden unless shown with Cmd+B,
    /// as the mockup hides the tree while two terminals share the width.
    var isSidePanelVisibleInSplit = false

    func isSidePanelShown(split: Bool) -> Bool {
        split ? isSidePanelVisibleInSplit : isSidePanelVisible
    }

    func toggleSidePanel(split: Bool) {
        if split { isSidePanelVisibleInSplit.toggle() } else { isSidePanelVisible.toggle() }
    }
}
