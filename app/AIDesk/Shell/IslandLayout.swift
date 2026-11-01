import CoreGraphics

/// The widths of the islands in a window of a given width (14.6).
///
/// Projects, the workspace and the side panel sit side by side with an
/// `islandGap` between them and to the window edges. The side islands keep
/// the width the user dragged them to, within their range; when the window
/// is too narrow for that, the side panel and then the sidebar give way, so
/// the workspace never gets narrower than its minimum. At the minimum window
/// (1000 pt) every island fits at its minimum width (03.10).
struct IslandLayout: Equatable {
    static let sidebarRange: ClosedRange<CGFloat> = 200...360
    static let sidePanelRange: ClosedRange<CGFloat> = 220...420
    static let workspaceMinimum: CGFloat = 480
    /// The narrowest pane of a split.
    static let paneMinimum: CGFloat = 240

    /// Nil when hidden: a hidden island leaves no gap behind.
    let sidebar: CGFloat?
    let sidePanel: CGFloat?
    let workspace: CGFloat

    /// - Parameters:
    ///   - width: the window's width.
    ///   - sidebar, sidePanel: the widths the user chose; nil for a hidden island.
    init(width: CGFloat, sidebar preferredSidebar: CGFloat?, sidePanel preferredPanel: CGFloat?) {
        let gap = DesignTokens.islandGap
        let islands = 1 + (preferredSidebar == nil ? 0 : 1) + (preferredPanel == nil ? 0 : 1)
        let room = width - gap * CGFloat(islands + 1)
        var sidebar = preferredSidebar.map { $0.clamped(to: Self.sidebarRange) }
        var panel = preferredPanel.map { $0.clamped(to: Self.sidePanelRange) }
        var excess = (sidebar ?? 0) + (panel ?? 0) + Self.workspaceMinimum - room
        if excess > 0, let current = panel {
            let given = min(excess, current - Self.sidePanelRange.lowerBound)
            panel = current - given
            excess -= given
        }
        if excess > 0, let current = sidebar {
            sidebar = current - min(excess, current - Self.sidebarRange.lowerBound)
        }
        self.sidebar = sidebar
        sidePanel = panel
        workspace = room - (sidebar ?? 0) - (panel ?? 0)
    }

    /// The sidebar's width after its gap was dragged `delta` points from
    /// where the drag began (`start`): within its range, and never taking
    /// the workspace below its minimum.
    func sidebarWidth(from start: CGFloat, by delta: CGFloat) -> CGFloat {
        let range = Self.sidebarRange
        let limit = (sidebar ?? start) + max(0, workspace - Self.workspaceMinimum)
        return (start + delta).clamped(to: range.lowerBound...max(range.lowerBound, min(limit, range.upperBound)))
    }

    /// The side panel's width after its gap was dragged: to the left widens it.
    func sidePanelWidth(from start: CGFloat, by delta: CGFloat) -> CGFloat {
        let range = Self.sidePanelRange
        let limit = (sidePanel ?? start) + max(0, workspace - Self.workspaceMinimum)
        return (start - delta).clamped(to: range.lowerBound...max(range.lowerBound, min(limit, range.upperBound)))
    }

    /// The widths of the two panes of a split in a workspace of `width`;
    /// `fraction` is the left pane's share.
    static func splitPanes(width: CGFloat, fraction: CGFloat) -> (left: CGFloat, right: CGFloat) {
        let room = width - DesignTokens.islandGap
        let left = (room * fraction).clamped(to: paneMinimum...max(paneMinimum, room - paneMinimum))
        return (left, room - left)
    }

    /// The left pane's share after the split's gap was dragged.
    static func splitFraction(width: CGFloat, from start: CGFloat, by delta: CGFloat) -> CGFloat {
        let room = width - DesignTokens.islandGap
        guard room > 0 else { return 0.5 }
        let left = (room * start + delta).clamped(to: paneMinimum...max(paneMinimum, room - paneMinimum))
        return left / room
    }
}

extension IslandLayout {
    /// The shortest editor and terminal islands while both are shown (phase 06).
    static let editorMinimum: CGFloat = 160
    static let terminalMinimum: CGFloat = 140

    /// The heights of the editor island and the terminals below it in a
    /// centre of `height`; `fraction` is the editor's share.
    static func editorHeights(height: CGFloat, fraction: CGFloat) -> (editor: CGFloat, terminal: CGFloat) {
        let room = height - DesignTokens.islandGap
        let editor = (room * fraction).clamped(to: editorMinimum...max(editorMinimum, room - terminalMinimum))
        return (editor, max(0, room - editor))
    }

    /// The editor's share after the gap below it was dragged `delta` points.
    static func editorFraction(height: CGFloat, from start: CGFloat, by delta: CGFloat) -> CGFloat {
        let room = height - DesignTokens.islandGap
        guard room > 0 else { return 0.55 }
        let editor = (room * start + delta).clamped(to: editorMinimum...max(editorMinimum, room - terminalMinimum))
        return editor / room
    }
}

extension IslandLayout {
    /// The shortest projects island and the shortest Attention island
    /// (its header and one row) in the left column (phase 15).
    static let projectsMinimum: CGFloat = 160
    static let attentionMinimum: CGFloat = 72

    /// The heights of the projects island and the Attention island under it
    /// in a left column of `height`; `attention` is the height the user chose.
    static func leftColumnHeights(height: CGFloat, attention: CGFloat) -> (projects: CGFloat, attention: CGFloat) {
        let room = height - DesignTokens.islandGap
        let attention = attention.clamped(to: attentionMinimum...max(attentionMinimum, room - projectsMinimum))
        return (max(0, room - attention), attention)
    }

    /// The Attention island's height after the gap above it was dragged
    /// `delta` points (down makes it shorter).
    static func attentionHeight(height: CGFloat, from start: CGFloat, by delta: CGFloat) -> CGFloat {
        leftColumnHeights(height: height, attention: start - delta).attention
    }

    /// The shortest side panel and the shortest open Usage island in the side
    /// column (phase 16).
    static let sidePanelMinimum: CGFloat = 160
    static let usageMinimum: CGFloat = 72

    /// The heights of the side panel and the Usage island under it; a folded
    /// island is its header.
    static func sideColumnHeights(height: CGFloat, usage: CGFloat, isFolded: Bool) -> (panel: CGFloat, usage: CGFloat) {
        let room = height - DesignTokens.islandGap
        let usage =
            isFolded
            ? DesignTokens.barHeight : usage.clamped(to: usageMinimum...max(usageMinimum, room - sidePanelMinimum))
        return (max(0, room - usage), usage)
    }

    /// The Usage island's height after the gap above it was dragged `delta`
    /// points (down makes it shorter).
    static func usageHeight(height: CGFloat, from start: CGFloat, by delta: CGFloat) -> CGFloat {
        sideColumnHeights(height: height, usage: start - delta, isFolded: false).usage
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
