import AIDeskCore
import Foundation

/// Tab Overview (phase 22, F44): the sheet's data and actions.
extension AppModel {
    /// ⇧⌘\, the strip's button and its menu: opens or closes the sheet.
    func toggleTabOverview() {
        guard selectedProjectID != nil else { return }
        shell.isTabOverviewShown.toggle()
    }

    /// The project's open tabs in the strip's order, with their groups.
    func tabOverview(of project: ProjectID, query: String) -> TabOverview.Layout {
        let grouping = tabGrouping(of: project)
        let entries = tabs(of: project).map { item in
            let attention = attentionItem(of: item)
            return TabOverview.Entry(
                id: item.id, title: item.title, group: grouping.group(of: item.id)?.id,
                worktree: worktreeName(of: item.session.workspaceID) ?? "", urgency: attention?.reason.urgency,
                needsSince: attention?.since)
        }
        return TabOverview.layout(
            entries: entries, groups: tabGroups(of: project), query: query, needsFirst: shell.overviewNeedsFirst)
    }

    /// ⌥Return: the tab's group expanded in the strip; the shown tab stays.
    func showGroupExpanded(of item: SessionItem) {
        guard let group = tabGrouping(of: item.projectID).group(of: item.id), group.isCollapsed else { return }
        toggleTabGroup(group.id, in: item.projectID)
    }
}
