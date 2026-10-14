/// The project list: the directories the user added, with their names,
/// favorites and groups (phase 03).
///
/// It is the part of `SessionStore` the app needs before phase 05: the app
/// talks to this protocol only, so phase 05 can replace the JSON file of
/// phase 03 (`JSONProjectStore`) with SQLite and import its data.
///
/// Removing a project removes the record only: the directory, its files and
/// its worktrees are never touched (`DATA-MODEL.md`, "Deletion and quotas").
public protocol ProjectStore: Sendable {
    /// Every saved project, by `sortOrder`, then by creation time.
    func projects() async throws -> [Project]

    /// Adds the project, or replaces the saved one with the same ID.
    func save(_ project: Project) async throws

    /// Removes the record of the project; nothing on disk besides the list changes.
    func deleteProject(_ id: ProjectID) async throws
}

/// A project list that lives only as long as the process: for tests and for
/// perf-smoke, which must not change the user's list.
public actor InMemoryProjectStore: ProjectStore {
    private var saved: [ProjectID: Project]

    public init(_ projects: [Project] = []) {
        saved = Dictionary(projects.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    public func projects() -> [Project] {
        Project.inListOrder(Array(saved.values))
    }

    public func save(_ project: Project) {
        saved[project.id] = project
    }

    public func deleteProject(_ id: ProjectID) {
        saved[id] = nil
    }
}

extension Project {
    /// The stored order: `sortOrder`, then creation time, then the ID, so
    /// equal values still give one order.
    public static func inListOrder(_ projects: [Project]) -> [Project] {
        projects.sorted {
            ($0.sortOrder, $0.createdAt, $0.id.description) < ($1.sortOrder, $1.createdAt, $1.id.description)
        }
    }
}
