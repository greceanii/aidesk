import AIDeskCore
import Foundation
import Observation

/// A repository inside a project's folder (phase 11, P2.A): the one the
/// folder is in, and those found in its first two levels.
struct ProjectRepository: Identifiable, Hashable {
    /// The repository's work tree folder (canonical).
    let id: String
    let name: String
    /// Its place in the project, for its mark colour (`DesignTokens.markColor`).
    let index: Int
    /// The repository the project's folder itself is in (its root, or a folder above it).
    let holdsProjectFolder: Bool
    var location: GitLocation?
    var head: GitHead?
    /// Changed files from the last status; nil before one was read.
    var changes: Int?
    /// The repository's other work trees (Git's main one and its linked
    /// worktrees, wherever they are), nested under its row (the user,
    /// 2026-10-28). Read for a repository inside the folder; the one the
    /// folder is in has the project's worktree tree (`WorktreeLists`).
    var worktrees: [GitWorktree] = []
}

/// The repositories of each project, for the projects island and the
/// Changes tab (phase 11, the user's list before the beta day).
///
/// As `WorktreeLists`, only the shown project is read: its folder is
/// searched without Git (`RepositoryScan`), then each repository found
/// gets a `rev-parse` and a status for its count. The counts are read again
/// at most every `minimumInterval` while files of the project change, and a
/// repository whose status the Changes tab read takes that count at once.
/// Another project keeps its last list and runs nothing.
@MainActor
@Observable
final class ProjectRepositories {
    /// The last list read for each project.
    private(set) var lists: [ProjectID: [ProjectRepository]] = [:]
    /// Lists read since launch, for the tests and the measurements.
    private(set) var reads = 0
    @ObservationIgnored private(set) var shownProject: ProjectID?
    @ObservationIgnored private var shownRoot: String?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var lastRead: ContinuousClock.Instant?
    @ObservationIgnored var minimumInterval: Duration = .seconds(10)
    /// A list was read: a repository chosen before may have left it.
    @ObservationIgnored var onListRead: ((ProjectID) -> Void)?
    /// More repositories than this are listed without a status each.
    nonisolated static let statusLimit = 12

    /// Reads the shown project's list; the project shown before is left as it was.
    func show(_ project: Project?, git: (any GitService)?) {
        guard project?.id != shownProject else { return }
        reading?.cancel()
        scheduled?.cancel()
        scheduled = nil
        shownProject = project?.id
        shownRoot = project.map { GitPaths.canonical($0.rootPath) }
        guard let project, let git else { return }
        read(project.id, root: GitPaths.canonical(project.rootPath), git: git)
    }

    /// The shown project's repositories when there are two or more; the
    /// projects island then lists them under the project.
    func shownRepositories(of project: ProjectID) -> [ProjectRepository] {
        let list = lists[project] ?? []
        return list.count > 1 ? list : []
    }

    /// The repository whose work tree is `folder`.
    func repository(at folder: String, in project: ProjectID) -> ProjectRepository? {
        lists[project]?.first { GitPaths.same($0.id, folder) }
    }

    /// Files of the shown project changed: the counts are read again later.
    func filesChanged(_ paths: [String], rescan: Bool, git: (any GitService)?) {
        guard let project = shownProject, let root = shownRoot, let git,
            (lists[project]?.count ?? 0) > 1, scheduled == nil
        else { return }
        guard rescan || paths.contains(where: { GitPaths.contains(root, $0) }) else { return }
        var wait = Duration.seconds(2)
        if let lastRead {
            let earliest = lastRead + minimumInterval
            let now = ContinuousClock.now
            if earliest > now + wait { wait = earliest - now }
        }
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard let self, !Task.isCancelled, self.shownProject == project else { return }
            self.scheduled = nil
            self.read(project, root: root, git: git)
        }
    }

    /// The Changes tab read a status of one of the shown project's repositories.
    func statusRead(_ status: GitStatus, at topLevel: String) {
        guard let project = shownProject, var list = lists[project],
            let index = list.firstIndex(where: { GitPaths.same($0.id, topLevel) })
        else { return }
        let count = status.changes.count + status.omittedChanges
        guard list[index].changes != count || list[index].head != status.head else { return }
        list[index].changes = count
        list[index].head = status.head
        lists[project] = list
    }

    /// Reads the shown project's list again now (a checkout, a refresh).
    func reload(git: (any GitService)?) {
        guard let project = shownProject, let root = shownRoot, let git else { return }
        read(project, root: root, git: git)
    }

    /// A branch was switched in `folder` from a row of a project not shown:
    /// that row alone reads its head and count again.
    func repositoryChanged(at folder: String, git: (any GitService)?) {
        guard let git else { return }
        for (project, list) in lists where project != shownProject {
            guard let entry = list.first(where: { GitPaths.same($0.id, folder) }), let location = entry.location
            else { continue }
            Task { [weak self] in
                let status = try? await git.status(of: location, limit: 10_000)
                guard let self, var list = self.lists[project],
                    let index = list.firstIndex(where: { $0.id == entry.id })
                else { return }
                list[index].head = status?.head ?? location.readHead()
                list[index].changes = status.map { $0.changes.count + $0.omittedChanges }
                if self.lists[project] != list { self.lists[project] = list }
            }
        }
    }

    private func read(_ project: ProjectID, root: String, git: any GitService) {
        reading?.cancel()
        lastRead = .now
        reading = Task { [weak self] in
            let list = await Self.list(in: root, git: git)
            guard let self, !Task.isCancelled, self.shownProject == project else { return }
            self.reads += 1
            if self.lists[project] != list { self.lists[project] = list }
            self.onListRead?(project)
        }
    }

    /// The repositories of `root`: the one it is in first, then those found inside it.
    nonisolated static func list(in root: String, git: any GitService) async -> [ProjectRepository] {
        let found = await Task.detached(priority: .utility) { RepositoryScan.folders(in: root) }.value
        var folders = found
        // A project folder inside a repository (not its root) has no `.git` of its own.
        let rootLocation = try? await git.location(of: root)
        if let rootLocation, !folders.contains(where: { GitPaths.same($0, rootLocation.topLevel) }) {
            folders.insert(rootLocation.topLevel, at: 0)
        }
        var list: [ProjectRepository] = []
        for folder in folders {
            if Task.isCancelled { return [] }
            let location =
                rootLocation.map({ GitPaths.same($0.topLevel, folder) }) == true
                ? rootLocation : try? await git.location(of: folder)
            // A folder whose `.git` Git does not take (a broken worktree file) is left out.
            guard let location, GitPaths.same(location.topLevel, folder) else { continue }
            var repository = ProjectRepository(
                id: GitPaths.canonical(location.topLevel),
                name: GitPaths.same(location.topLevel, root) || !GitPaths.contains(root, location.topLevel)
                    ? (root as NSString).lastPathComponent : (location.topLevel as NSString).lastPathComponent,
                index: list.count,
                holdsProjectFolder: GitPaths.contains(location.topLevel, root),
                location: location, head: location.readHead())
            // A worktree of a repository listed already is nested under its row.
            guard !list.contains(where: { $0.id == repository.id || $0.location?.sameRepository(as: location) == true })
            else { continue }
            if list.count < statusLimit, let status = try? await git.status(of: location, limit: 10_000) {
                repository.changes = status.changes.count + status.omittedChanges
                repository.head = status.head
                if !repository.holdsProjectFolder, let worktrees = try? await git.worktrees(of: location) {
                    repository.worktrees = worktrees.filter { !GitPaths.same($0.path, location.topLevel) && !$0.isBare }
                }
            }
            list.append(repository)
        }
        return list
    }

    // MARK: Test support

    /// Waits until no read runs.
    func settled() async {
        while let reading {
            await reading.value
            if self.reading == reading { break }
        }
    }
}
