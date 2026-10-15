import AIDeskCore
import Foundation
import OSLog
import Observation

/// The projects of the sidebar and their saving (03.1, 03.12).
///
/// Changes apply here at once and are written to the store in the order they
/// were made: each write waits for the previous one, so a quick rename and
/// pin cannot reach the file in the wrong order. A failed load or write is
/// shown in the sidebar, never hidden.
@MainActor
@Observable
final class ProjectList {
    /// In stored order (`Project.inListOrder`).
    private(set) var projects: [Project] = []
    private(set) var isLoaded = false
    /// The last load or save problem, as shown to the user.
    var problem: String?

    @ObservationIgnored private let store: any ProjectStore
    @ObservationIgnored private let ids: any IDSource
    @ObservationIgnored private let time: any TimeSource
    @ObservationIgnored private var lastWrite: Task<Void, Never>?
    /// The project opened last, while its queued write has not run yet.
    @ObservationIgnored private var openedToSave: ProjectID?
    /// Writes queued or running; Quit waits for them.
    @ObservationIgnored private(set) var pendingWrites = 0
    @ObservationIgnored private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "projects")

    init(store: any ProjectStore, ids: any IDSource, time: any TimeSource) {
        self.store = store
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
            projects = try await store.projects()
        } catch {
            problem = "\(error)"
            logger.error("project list not loaded: \(String(describing: error), privacy: .public)")
        }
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

    var isWriting: Bool { pendingWrites > 0 }

    /// Waits until every change made so far is written (tests, Quit).
    func flush() async {
        await lastWrite?.value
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
        enqueue { store in try await store.save(project) }
    }

    private func enqueue(_ write: @escaping @Sendable (any ProjectStore) async throws -> Void) {
        let previous = lastWrite
        let store = store
        pendingWrites += 1
        lastWrite = Task { [weak self] in
            await previous?.value
            do {
                try await write(store)
            } catch {
                self?.problem = "\(error)"
                self?.logger.error("project list not saved: \(String(describing: error), privacy: .public)")
            }
            self?.pendingWrites -= 1
        }
    }
}
