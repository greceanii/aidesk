import AIDeskCore
import Foundation
import OSLog
import Observation

/// The projects of the sidebar and their saving (03.1, 03.12).
///
/// Changes apply here at once and are written to the store in the order they
/// were made, through the app's one write queue (`StoreWriter`, phase 05), so
/// a quick rename and pin cannot reach the database in the wrong order, and a
/// session is never written before its project. A failed load or write is
/// shown in the sidebar, never hidden.
@MainActor
@Observable
final class ProjectList {
    /// In stored order (`Project.inListOrder`).
    private(set) var projects: [Project] = []
    private(set) var isLoaded = false
    /// The groups in the user's order, empty ones included (phase 22, F40).
    /// Every change is passed to `saveGroupOrder`.
    private(set) var groupOrder: [String] = []
    /// Saves the group order (the app's store, `SessionPersistence`).
    @ObservationIgnored var saveGroupOrder: ([String]) -> Void = { _ in }
    /// The day's projects in the user's order, and whether the In Work tab
    /// is shown (phase 22, F43). Every change is passed to `saveInWork`.
    private(set) var inWork: [ProjectID] = []
    private(set) var showsInWork = false
    @ObservationIgnored var saveInWork: (SavedInWork) -> Void = { _ in }
    /// The last load or save problem, as shown to the user.
    var problem: String?

    @ObservationIgnored private let writer: StoreWriter
    @ObservationIgnored private let ids: any IDSource
    @ObservationIgnored private let time: any TimeSource
    /// The project opened last, while its queued write has not run yet.
    @ObservationIgnored private var openedToSave: ProjectID?
    @ObservationIgnored private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "projects")

    init(writer: StoreWriter, ids: any IDSource, time: any TimeSource) {
        self.writer = writer
        self.ids = ids
        self.time = time
    }

    var sections: [ProjectSection] { ProjectSection.sections(of: projects, groupOrder: groupOrder) }

    /// Every project in the sidebar's order, for "previous / next project".
    var sidebarOrder: [ProjectID] { ProjectSection.sidebarOrder(of: projects, groupOrder: groupOrder) }

    /// The groups in the sidebar's order, for "Move to Group" and the
    /// group's menu: the saved ones, then those only projects name.
    var groups: [String] { ProjectGroupOrder.names(saved: groupOrder, projects: projects) }

    // MARK: Groups (phase 22, F40)

    /// The saved order, at the launch.
    func restoreGroups(_ saved: [String]) {
        groupOrder = ProjectGroupOrder.names(saved: saved, projects: [])
    }

    /// A new group, first among the groups; an existing name is that group.
    /// Nil for a blank name.
    @discardableResult
    func createGroup(_ name: String) -> String? {
        guard let name = ProjectGroupOrder.clean(name) else { return nil }
        let names = groups
        guard !names.contains(name) else { return name }
        setGroupOrder([name] + names)
        return name
    }

    /// Renames a group and moves its projects, pinned ones too. A name
    /// another group has merges the two, in that group's place.
    func renameGroup(_ old: String, to new: String) {
        guard let new = ProjectGroupOrder.clean(new), new != old else { return }
        let names = groups
        let merged = names.contains(new)
        for project in projects where project.groupName == old { setGroup(project.id, new) }
        setGroupOrder(merged ? names.filter { $0 != old } : names.map { $0 == old ? new : $0 })
    }

    /// Deletes a group: its projects stay, without a group ("Projects").
    func deleteGroup(_ name: String) {
        let names = groups
        for project in projects where project.groupName == name { setGroup(project.id, nil) }
        setGroupOrder(names.filter { $0 != name })
    }

    /// The projects listed in a group; its pinned ones are listed among the
    /// pinned (deleting the group takes it from them too, unseen).
    func projectCount(ofGroup name: String) -> Int {
        projects.count { $0.groupName == name && !$0.isFavorite }
    }

    func moveGroup(_ name: String, before target: String?) {
        setGroupOrder(ProjectGroupOrder.moved(name, before: target, in: groups))
    }

    func stepGroup(_ name: String, up: Bool) {
        setGroupOrder(ProjectGroupOrder.stepped(name, up: up, in: groups))
    }

    /// Moves a project into a section (a drag between sections, F40): into
    /// Pinned pins it, into a group or Projects unpins it and sets its group;
    /// then it stands before `target` there (nil: the section's end).
    func move(_ id: ProjectID, to section: ProjectSection.Kind, before target: ProjectID?) {
        guard let project = project(id) else { return }
        switch section {
        case .pinned:
            if !project.isFavorite { setPinned(id, true) }
        case .group(let name):
            if project.isFavorite { setPinned(id, false) }
            if project.groupName != name { setGroup(id, name) }
        case .ungrouped:
            if project.isFavorite { setPinned(id, false) }
            if project.groupName != nil { setGroup(id, nil) }
        case .inWork:
            setInWorkList(Reorder.moved(inWork, moving: id, before: target))
            return
        }
        move(id, before: target)
    }

    /// The In Work list and tab (F43); `ProjectList+InWork`.
    func setInWork(_ ids: [ProjectID], shows: Bool, saving: Bool) {
        var seen = Set<ProjectID>()
        let unique = ids.filter { seen.insert($0).inserted }
        guard unique != inWork || shows != showsInWork else { return }
        inWork = unique
        showsInWork = shows
        if saving { saveInWork(SavedInWork(projects: unique, isShown: shows)) }
    }

    private func setGroupOrder(_ names: [String]) {
        guard names != groupOrder else { return }
        groupOrder = names
        saveGroupOrder(names)
    }

    func project(_ id: ProjectID?) -> Project? {
        guard let id else { return nil }
        return projects.first { $0.id == id }
    }

    func load() async {
        do {
            projects = try await writer.store.projects()
        } catch {
            problem = "\(error)"
            logger.error("project list not loaded: \(String(describing: error), privacy: .public)")
        }
        isLoaded = true
    }

    /// The projects read with the rest of the saved state (phase 05).
    func restore(_ saved: [Project]) {
        projects = Project.inListOrder(saved)
        isLoaded = true
    }

    /// Adds a directory as a project, named after it. A directory that is
    /// already a project is not added twice: that project is returned.
    @discardableResult
    func add(directory path: String) -> Project {
        let path = URL(filePath: path).standardizedFileURL.path(percentEncoded: false)
        let normalized = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        if let existing = projects.first(where: { $0.rootPath == normalized }) { return existing }
        let project = Project(
            id: ids.makeID(), name: Project.defaultName(forPath: normalized), rootPath: normalized,
            sortOrder: (projects.map(\.sortOrder).max() ?? -1) + 1, createdAt: time.now().wall)
        update(project)
        return project
    }

    func rename(_ id: ProjectID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        change(id) { $0.name = trimmed }
    }

    func setPinned(_ id: ProjectID, _ pinned: Bool) {
        change(id) { $0.isFavorite = pinned }
    }

    /// Nil or a blank name removes the project from its group.
    func setGroup(_ id: ProjectID, _ group: String?) {
        let trimmed = group?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        change(id) { $0.group = trimmed.isEmpty ? nil : trimmed }
    }

    /// Moves a project within its section (F9) and saves the rows whose place
    /// changed. Nil moves it to the section's end.
    func move(_ id: ProjectID, before target: ProjectID?) {
        let moved = Project.moved(id, before: target, in: projects)
        let changed = moved.filter { project($0.id)?.sortOrder != $0.sortOrder }.map(\.id)
        guard !changed.isEmpty else { return }
        projects = moved
        enqueue { [weak self] store in
            for id in changed {
                guard let current = await self?.project(id) else { continue }
                try await store.save(current)
            }
        }
    }

    /// Remembers when the project was opened, for selecting it at the next
    /// launch (`AppModel.loadProjects`). The list order does not depend on
    /// it, so nothing is sorted. Switching through projects faster than the
    /// file is written saves only the one opened last: the next launch looks
    /// for the latest time, and that one is saved with it.
    func markOpened(_ id: ProjectID) {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[index].lastOpenedAt = time.now().wall
        let isQueued = openedToSave != nil
        openedToSave = id
        guard !isQueued else { return }
        enqueue { [weak self] store in
            guard let project = await self?.takeOpenedToSave() else { return }
            try await store.save(project)
        }
    }

    private func takeOpenedToSave() -> Project? {
        defer { openedToSave = nil }
        return project(openedToSave)
    }

    /// Removes the record only; the directory and its files stay as they are.
    func remove(_ id: ProjectID) {
        projects.removeAll { $0.id == id }
        if inWork.contains(id) { setInWorkList(inWork.filter { $0 != id }) }
        enqueue { store in try await store.deleteProject(id) }
    }

    /// Any write of the store is queued (tests, Quit).
    var isWriting: Bool { writer.isWriting }

    /// Waits until every change made so far is written (tests, Quit).
    func flush() async {
        await writer.flush()
    }

    // MARK: Writing

    private func change(_ id: ProjectID, _ edit: (inout Project) -> Void) {
        guard var project = project(id) else { return }
        edit(&project)
        update(project)
    }

    private func update(_ project: Project) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
        } else {
            projects.append(project)
        }
        projects = Project.inListOrder(projects)
        let id = project.id
        enqueue { [weak self] store in
            // The project as it is when the write runs, so a snapshot queued
            // earlier never overwrites a later change (the time it was opened).
            // Removed meanwhile: its removal is queued after this.
            guard let current = await self?.project(id) else { return }
            try await store.save(current)
        }
    }

    private func enqueue(_ write: @escaping @Sendable (any ProjectStore) async throws -> Void) {
        writer.enqueue("the project list") { store in try await write(store) }
    }
}
