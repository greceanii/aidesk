import AIDeskCore
import Foundation

/// A tab moved by Move Tab Left / Right. `serial` tells two moves of one tab
/// apart, so the row follows each of them.
struct KeyboardTabMove: Equatable {
    let tab: SessionID
    let serial: Int
}

/// Projects, tabs and the split (03.2–03.9).
///
/// Everything here only chooses what the window shows. Switching a project,
/// a tab or the split never starts, stops or restarts a run: the terminals
/// stay in the runtime and only their views move (`ARCHITECTURE.md`,
/// "Lifetime").
extension AppModel {
    /// The selected project's ID for views: reading it also watches
    /// `navigationRevision`.
    var currentProjectID: ProjectID? {
        _ = navigationRevision
        return selectedProjectID
    }

    var selectedProject: Project? { projects.project(currentProjectID) }

    /// The project's sessions in creation order, archived ones included.
    /// From the index (phase 09); reading `sessions` keeps a view watching
    /// the list, and only this project's sessions are read.
    func sessions(of project: ProjectID) -> [SessionItem] {
        _ = sessions
        return sessionIndex.byProject[project] ?? []
    }

    /// The tab row of a project: its visible sessions, in the order the user
    /// put them (F17) and new ones after them in creation order.
    func tabs(of project: ProjectID?) -> [SessionItem] {
        _ = navigationRevision
        guard let project else { return [] }
        let arranged = Reorder.arranged(
            sessions(of: project).filter(\.hasTab), by: \.id, order: tabOrderByProject[project] ?? [])
        // A group's tabs stand together (F29).
        guard let grouping = tabGroupsByProject[project], !grouping.isEmpty else { return arranged }
        let byID = Dictionary(arranged.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return grouping.normalized(arranged.map(\.id)).compactMap { byID[$0] }
    }

    /// Moves a tab in its row and saves the order; never touches a run or the selection.
    func moveTab(_ item: SessionItem, before target: SessionID?) {
        let project = item.session.projectID
        let current = tabs(of: project).map(\.id)
        // In a project with groups the tab joins or leaves one where it lands (F29).
        if var grouping = tabGroupsByProject[project], !grouping.isEmpty {
            let before = grouping
            let moved = grouping.drop(item.id, before: target, in: current)
            guard moved != current || grouping != before else { return }
            tabGroupsByProject[project] = grouping
            tabOrderByProject[project] = moved
            persistTabOrder()
            persistTabGroups()
            navigationChanged()
            return
        }
        let moved = Reorder.moved(current, moving: item.id, before: target)
        guard moved != current else { return }
        tabOrderByProject[project] = moved
        persistTabOrder()
        navigationChanged()
    }

    func persistTabOrder() {
        persistence.save(
            tabOrderByProject.map { SavedTabOrder(project: $0.key, sessions: $0.value) }
                .sorted { $0.project.description < $1.project.description })
    }

    /// Where Move Tab Left / Right puts the tab; nil at the row's end.
    func tabStep(of item: SessionItem, left: Bool) -> SessionID?? {
        let current = tabs(of: item.session.projectID).map(\.id)
        guard let index = current.firstIndex(of: item.id) else { return nil }
        if left { return index > 0 ? .some(current[index - 1]) : nil }
        guard index + 1 < current.count else { return nil }
        return .some(index + 2 < current.count ? current[index + 2] : nil)
    }

    /// Move Tab Left / Right; the tab stays in view.
    func moveTab(_ item: SessionItem, left: Bool) {
        guard let step = tabStep(of: item, left: left) else { return }
        moveTab(item, before: step)
        keyboardTabMove = KeyboardTabMove(tab: item.id, serial: (keyboardTabMove?.serial ?? 0) + 1)
    }

    /// Where Move Up / Move Down puts the project; nil at its section's ends.
    func projectStep(of id: ProjectID, up: Bool) -> ReorderStep? {
        ProjectSection.step(of: id, up: up, in: projects.shownSections, hidden: sidebarVisibility.hiddenProjects)
    }

    /// Move Up / Move Down.
    func moveProject(_ id: ProjectID, up: Bool) {
        guard let step = projectStep(of: id, up: up) else { return }
        if projects.showsInWork {
            projects.move(id, to: .inWork, before: step.before)
        } else {
            projects.move(id, before: step.before)
        }
    }

    func session(_ id: SessionID?) -> SessionItem? {
        guard let id else { return nil }
        _ = sessions
        return sessionIndex.byID[id]
    }

    /// The session in the main pane of the selected project.
    var activeSession: SessionItem? { activeSession(of: selectedProjectID) }

    func activeSession(of project: ProjectID?) -> SessionItem? {
        _ = navigationRevision
        guard let project, let item = session(activeSessionByProject[project]), item.hasTab else { return nil }
        return item
    }

    var isSplitOpen: Bool { currentProjectID.map { splitProjects.contains($0) } ?? false }

    /// The session in the second pane of the selected project; nil while
    /// the pane is empty or the split is closed.
    var secondarySession: SessionItem? {
        guard let project = currentProjectID, splitProjects.contains(project),
            let item = session(secondarySessionByProject[project]), item.hasTab
        else { return nil }
        return item
    }

    /// The session the menu commands act on: the one in the focused pane.
    var currentSession: SessionItem? {
        shell.focusedPane == .secondary ? secondarySession ?? activeSession : activeSession
    }

    /// Sessions of a project that run something; the sidebar shows the number.
    func liveSessionCount(of project: ProjectID) -> Int {
        sessions(of: project).reduce(0) { $0 + ($1.isLive ? 1 : 0) }
    }

    // MARK: Projects

    func selectProject(_ id: ProjectID) {
        defer { navigationChanged() }
        guard projects.project(id) != nil, selectedProjectID != id else { return }
        selectedProjectID = id
        shell.focusedPane = .primary
        projects.markOpened(id)
    }

    /// The previous or next project in sidebar order, wrapping around.
    func selectNeighbourProject(forward: Bool) {
        let order = projects.shownOrder
        guard !order.isEmpty else { return }
        let index = selectedProjectID.flatMap { order.firstIndex(of: $0) }
        let next = index.map { ($0 + (forward ? 1 : -1) + order.count) % order.count } ?? 0
        selectProject(order[next])
    }

    /// Adds a directory as a project (or finds it) and selects it.
    @discardableResult
    func addProject(directory: String) -> Project {
        let project = projects.add(directory: directory)
        selectProject(project.id)
        return project
    }

    // MARK: Tabs

    /// Shows the session in the main pane of its project and selects the
    /// project. A closed or archived session gets its tab back (03.3,
    /// `UX.md`: choosing it from the popup brings the tab back). If the
    /// second pane showed it, the panes swap, so one terminal is never in
    /// two places (03.9).
    func activate(_ item: SessionItem) {
        defer { navigationChanged() }
        let project = item.projectID
        // A shown tab is never inside a collapsed group (F29).
        if tabGroupsByProject[project]?.reveal(item.id) == true { persistTabGroups() }
        if item.visibility != .visible { item.setVisibility(.visible, at: time.now().wall) }
        let previous = activeSessionByProject[project]
        if secondarySessionByProject[project] == item.id {
            secondarySessionByProject[project] = previous != item.id ? previous : nil
        }
        activeSessionByProject[project] = item.id
        chosenWorkspaceByProject[project] = item.session.workspaceID
        if selectedProjectID != project {
            selectedProjectID = project
            projects.markOpened(project)
        }
        shell.focusedPane = .primary
        shell.terminalFocusRequest += 1
    }

    func activateTab(number: Int) {
        let tabs = shownTabs(of: selectedProjectID)
        if let id = TabNavigation.tab(number: number, in: tabs), let item = session(id) { activate(item) }
    }

    /// The tabs the strip shows: those behind a collapsed group's chip are
    /// passed by, as in Chrome (F29).
    private func shownTabs(of project: ProjectID?) -> [SessionID] {
        guard let project else { return [] }
        let order = tabs(of: project).map(\.id)
        return tabGroupsByProject[project]?.shownTabs(order) ?? order
    }

    func activateNeighbourTab(forward: Bool) {
        let tabs = shownTabs(of: selectedProjectID)
        if let id = TabNavigation.neighbour(of: activeSession?.id, in: tabs, forward: forward), let item = session(id) {
            activate(item)
        }
    }

    /// Cmd+W: the tab leaves the row, the process keeps running; the session
    /// stays in "All N" (`UX.md`, "Closing, archiving, stopping").
    func closeTab(_ item: SessionItem) {
        defer { navigationChanged() }
        guard item.hasTab else { return }
        leaveNavigation(item)
        item.setVisibility(.hidden, at: time.now().wall)
        releaseTerminalIfUnshown(item)
    }

    /// The tab's close button and Cmd+W (the user after the first beta day,
    /// F6): a finished session goes to History at once; a live one asks
    /// first, then is stopped (`stopAndArchive`) and goes to History, where
    /// Resume continues the agent's conversation.
    func closeSession(_ item: SessionItem) {
        if !archive(item) { shell.closingLive = item }
    }

    /// Archives a session without a live process: it leaves "Open" and is
    /// listed under "History", and leaves the attention queue (badges, the
    /// banner, ⇧⌘U), as the user is done with it. Returns false for a live
    /// one, which has to be stopped first.
    @discardableResult
    func archive(_ item: SessionItem) -> Bool {
        defer { navigationChanged() }
        guard !item.isLive else { return false }
        leaveNavigation(item)
        item.setVisibility(.archived, at: time.now().wall)
        markRead(item.id)
        releaseTerminalIfUnshown(item)
        return true
    }

    /// A finished run whose session left the tab row (closed or archived)
    /// gives up its terminal, the grid and up to 5000 lines of scrollback,
    /// once its output is recorded in full: the session then shows its
    /// history from the recording, as after a restart (phase 09: a launch
    /// kept every finished session's terminal, +6 MB each, until deleted).
    /// A run not recorded in full keeps its terminal: it is the only copy.
    func releaseTerminalIfUnshown(_ item: SessionItem) {
        guard !item.hasTab, !item.isLive, item.recording.state == .complete, runtime.canDiscard(item.run) else {
            return
        }
        runtime.discard(item.run)
    }

    /// Takes a session out of the panes it is shown in, choosing the next
    /// tab for the main pane. The process is not touched.
    func leaveNavigation(_ item: SessionItem) {
        let project = item.projectID
        if activeSessionByProject[project] == item.id {
            // The second pane's session is skipped only while the split shows
            // it; with the split closed it is an ordinary tab.
            let shownInSplit = splitProjects.contains(project) ? secondarySessionByProject[project] : nil
            let tabs = tabs(of: project).map(\.id).filter { $0 != shownInSplit || $0 == item.id }
            activeSessionByProject[project] = TabNavigation.successor(closing: item.id, in: tabs)
        }
        // One terminal has one place (03.9): the session that became the
        // main one leaves the closed split's second pane.
        let secondary = secondarySessionByProject[project]
        if secondary == item.id || secondary == activeSessionByProject[project] {
            secondarySessionByProject[project] = nil
        }
        // The main pane is never empty while the second pane shows a session.
        if activeSessionByProject[project] == nil, let secondary = secondarySessionByProject[project] {
            activeSessionByProject[project] = secondary
            secondarySessionByProject[project] = nil
        }
        // The keyboard focus leaves a second pane that became empty for the
        // main pane's terminal, so Cmd+J and typing reach a terminal.
        if project == selectedProjectID, shell.focusedPane == .secondary, secondarySession == nil {
            shell.focusedPane = .primary
            shell.terminalFocusRequest += 1
        }
    }

    func rename(_ item: SessionItem, to title: String) {
        defer { navigationChanged() }
        item.rename(to: title)
    }

    // MARK: Split

    /// Cmd+D: opens the second pane with the next tab after the active one.
    /// With no other session the pane stays empty and offers new sessions;
    /// nothing is started by the split itself.
    func openSplit() {
        defer { navigationChanged() }
        guard let project = selectedProjectID else { return }
        splitProjects.insert(project)
        if secondarySession == nil {
            let active = activeSession?.id
            let others = tabs(of: project).map(\.id).filter { $0 != active }
            let next = active.flatMap {
                TabNavigation.neighbour(of: $0, in: tabs(of: project).map(\.id), forward: true)
            }
            secondarySessionByProject[project] = next.flatMap { others.contains($0) ? $0 : nil } ?? others.first
        }
    }

    /// Cmd+Shift+D: the second pane goes away; its session keeps running and
    /// keeps its tab.
    func closeSplit() {
        defer { navigationChanged() }
        guard let project = selectedProjectID, splitProjects.contains(project) else { return }
        splitProjects.remove(project)
        shell.focusedPane = .primary
        shell.terminalFocusRequest += 1
    }

    /// Shows a session in the second pane (its picker, "Show in Split").
    /// The session in the main pane cannot be chosen: one terminal view has
    /// one place (03.9).
    func showInSecondPane(_ item: SessionItem) {
        defer { navigationChanged() }
        let project = item.projectID
        if selectedProjectID != project { selectProject(project) }
        if activeSessionByProject[project] == item.id {
            // The main pane takes the next tab, the second pane this one.
            let tabs = tabs(of: project).map(\.id)
            activeSessionByProject[project] = TabNavigation.successor(closing: item.id, in: tabs)
        }
        if item.visibility != .visible { item.setVisibility(.visible, at: time.now().wall) }
        if activeSessionByProject[project] == nil {
            activeSessionByProject[project] = item.id
        } else {
            secondarySessionByProject[project] = item.id
        }
        splitProjects.insert(project)
        shell.focusedPane = .secondary
    }
}
