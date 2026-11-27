import AIDeskCore
import Foundation

/// Tab groups as in Chrome (phase 21, F29; the user's decision of
/// 2026-11-05, without "move the group to a new window"). A group is a name
/// and a colour; its tabs stand together after its chip; collapsed, only the
/// chip shows, with the most urgent state of its sessions. Kept per project
/// in the `tabGroups` setting row.
extension AppModel {
    func tabGrouping(of project: ProjectID) -> TabGrouping {
        _ = navigationRevision
        return tabGroupsByProject[project] ?? TabGrouping()
    }

    /// What the tab strip shows: chips and tabs, in order.
    func tabStrip(of project: ProjectID) -> [TabGrouping.StripItem] {
        tabGrouping(of: project).strip(tabs(of: project).map(\.id))
    }

    func tabGroups(of project: ProjectID) -> [TabGroup] {
        tabStrip(of: project).compactMap {
            if case .chip(let group, _) = $0 { return group }
            return nil
        }
    }

    /// The group's tabs, in the strip's order.
    func members(of group: TabGroup.ID, in project: ProjectID) -> [SessionItem] {
        tabGrouping(of: project).members(of: group, in: tabs(of: project).map(\.id)).compactMap { session($0) }
    }

    // MARK: Changes

    /// Add Tab to Group ▸ New Group (⌥⇧⌘G): "Group N" in the next colour,
    /// its panel open to name it.
    @discardableResult
    func addTabToNewGroup(_ item: SessionItem) -> TabGroup.ID {
        let project = item.projectID
        var grouping = tabGroupsByProject[project] ?? TabGrouping()
        // The groups with a chip: a closed group kept for History (F42) shows
        // nowhere, and does not hold its name.
        let names = Set(tabGroups(of: project).map(\.name))
        let number = (1...).first { !names.contains("Group \($0)") } ?? 1
        let made = grouping.newGroup(with: [item.id], name: "Group \(number)", in: tabs(of: project).map(\.id))
        apply(grouping, order: made.order, in: project)
        shell.editingTabGroup = made.group
        return made.group
    }

    func addTab(_ item: SessionItem, to group: TabGroup.ID) {
        let isActive = activeSession(of: item.projectID) === item
        change(item.projectID) { grouping, order in
            let result = grouping.add(item.id, to: group, in: order)
            // The shown tab is never inside a collapsed group: a new session
            // started in it, or the active tab dropped on its chip, opens it.
            if isActive { grouping.reveal(item.id) }
            return result
        }
    }

    func removeFromGroup(_ item: SessionItem) {
        change(item.projectID) { grouping, order in grouping.remove(item.id, in: order) }
    }

    func ungroup(_ group: TabGroup.ID, in project: ProjectID) {
        if shell.editingTabGroup == group { shell.editingTabGroup = nil }
        change(project) { grouping, order in
            grouping.ungroup(group)
            return order
        }
    }

    func renameTabGroup(_ group: TabGroup.ID, in project: ProjectID, to name: String) {
        change(project) { grouping, order in
            grouping.rename(group, to: name)
            return order
        }
    }

    func recolorTabGroup(_ group: TabGroup.ID, in project: ProjectID, to color: TabGroupColor) {
        change(project) { grouping, order in
            grouping.recolor(group, to: color)
            return order
        }
    }

    /// A click on the chip, or ⌥⌘G on the active tab's group. The active tab
    /// is never hidden in a collapsed group: the nearest tab outside it
    /// becomes active; with none, the group stays open.
    func toggleTabGroup(_ group: TabGroup.ID, in project: ProjectID) {
        guard let current = tabGroupsByProject[project]?.groups[group] else { return }
        if !current.isCollapsed, let active = activeSession(of: project),
            tabGroupsByProject[project]?.group(of: active.id)?.id == group
        {
            guard let outside = nearestTab(outside: group, from: active, in: project) else { return }
            change(project) { grouping, order in
                grouping.setCollapsed(group, true)
                return order
            }
            activate(outside)
            return
        }
        change(project) { grouping, order in
            grouping.setCollapsed(group, !current.isCollapsed)
            return order
        }
    }

    /// ⌥⌘G: the active tab's group, or the group of the chip last edited.
    func toggleActiveTabGroup() {
        guard let project = selectedProjectID, let active = activeSession(of: project),
            let group = tabGroupsByProject[project]?.group(of: active.id)
        else { return }
        toggleTabGroup(group.id, in: project)
    }

    /// A tab dropped on a collapsed chip joins its group at the end.
    func dropTab(_ item: SessionItem, into group: TabGroup.ID) {
        addTab(item, to: group)
    }

    /// New Session in Group ▸ an agent: it starts in the project's folder as
    /// "+ Session" would, then joins the group.
    func newSession(_ provider: SessionProvider, inGroup group: TabGroup.ID, of project: ProjectID) {
        shell.editingTabGroup = nil
        guard let item = newSession(provider, in: project) else { return }
        addTab(item, to: group)
    }

    /// Close Group…: as closing sessions does, a finished one goes to History
    /// at once; while some run, the user is asked first (`closingTabGroup`).
    func closeTabGroup(_ group: TabGroup.ID, in project: ProjectID) {
        shell.editingTabGroup = nil
        let members = members(of: group, in: project)
        let running = members.filter(\.isLive).count
        guard running > 0 else {
            closeTabGroupNow(group, in: project)
            return
        }
        let name = tabGroupsByProject[project]?.groups[group]?.name ?? ""
        shell.closingTabGroup = ShellState.ClosingTabGroup(
            project: project, group: group, name: name, running: running)
    }

    /// The group's sessions stop and move to History, still in the group
    /// (F42): no chip shows it while none of its tabs is open, and a session
    /// resumed from History brings it back with its tab.
    func closeTabGroupNow(_ group: TabGroup.ID, in project: ProjectID) {
        let members = members(of: group, in: project)
        change(project) { grouping, order in
            grouping.setCollapsed(group, false)
            return order
        }
        for item in members where !archive(item) {
            stopAndArchive(item)
        }
    }

    /// The group a closed or archived session was in, while that group
    /// exists (F42): the History row shows it, and resuming the session puts
    /// its tab back into it.
    func historyGroup(of item: SessionItem) -> TabGroup? {
        _ = navigationRevision
        return tabGroupsByProject[item.projectID]?.group(of: item.id)
    }

    // MARK: Saving

    /// Every project's groups, saved with the next batch. A deleted session
    /// leaves its group, and a group left without one is gone.
    func persistTabGroups() {
        var saved: [SavedTabGroup] = []
        for project in tabGroupsByProject.keys.sorted(by: { $0.description < $1.description }) {
            guard var grouping = tabGroupsByProject[project] else { continue }
            let all = sessions(of: project).map(\.id)
            grouping.keep(only: Set(all))
            tabGroupsByProject[project] = grouping.isEmpty ? nil : grouping
            // Closed tabs keep their group: they come back into it.
            let order = Reorder.arranged(all, by: { $0 }, order: tabOrderByProject[project] ?? [])
            saved += grouping.saved(project: project, order: order)
        }
        persistence.save(saved)
    }

    private func change(_ project: ProjectID, _ body: (inout TabGrouping, [SessionID]) -> [SessionID]) {
        var grouping = tabGroupsByProject[project] ?? TabGrouping()
        let order = body(&grouping, tabs(of: project).map(\.id))
        apply(grouping, order: order, in: project)
    }

    private func apply(_ grouping: TabGrouping, order: [SessionID], in project: ProjectID) {
        tabGroupsByProject[project] = grouping.isEmpty ? nil : grouping
        if order != tabs(of: project).map(\.id) || tabOrderByProject[project] != nil {
            tabOrderByProject[project] = order
            persistTabOrder()
        }
        persistTabGroups()
        navigationChanged()
    }

    private func nearestTab(outside group: TabGroup.ID, from item: SessionItem, in project: ProjectID)
        -> SessionItem?
    {
        let tabs = tabs(of: project)
        let grouping = tabGroupsByProject[project]
        guard let index = tabs.firstIndex(where: { $0 === item }) else { return nil }
        let after = tabs[(index + 1)...].first { grouping?.group(of: $0.id)?.id != group }
        let before = tabs[..<index].last { grouping?.group(of: $0.id)?.id != group }
        return after ?? before
    }
}
