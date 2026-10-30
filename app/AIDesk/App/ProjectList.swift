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

    var sections: [ProjectSection] { ProjectSection.sections(of: projects) }

    /// The groups in use, for the "Move to Group" menu.
    var groups: [String] {
        Set(projects.compactMap(\.groupName)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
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
