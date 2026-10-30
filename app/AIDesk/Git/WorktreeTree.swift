import AIDeskCore
import Foundation
import Observation

/// The worktrees of each project's repository for the projects island's
/// tree (phase 15, `UX.md`, "Git"): every worktree Git lists, also those
/// made outside AIDesk (an IDE, `git worktree add` in a terminal).
///
/// Only the shown project is read: when it is selected, and again when the
/// repository's worktree records change (`WorktreeRecords`). Another project
/// keeps the list of its last read and runs nothing, so a closed project
/// costs nothing. Reading a list attaches, starts, removes or prunes nothing.
@MainActor
@Observable
final class WorktreeLists {
    /// The last list read for each project, without a bare repository's entry.
    private(set) var lists: [ProjectID: [GitWorktree]] = [:]
    /// Lists read since launch, for the measurements.
    private(set) var reads = 0
    /// Worktree folders being removed (`git worktree remove`): their rows
    /// say so until it is done (gate 3), and no session starts in them.
    var removing: Set<String> = []
    /// The project whose repository is watched.
    @ObservationIgnored private(set) var watchedProject: ProjectID?
    @ObservationIgnored private var watcher: FileWatcher?
    @ObservationIgnored private var reading: Task<Void, Never>?

    /// Reads the shown project's list and watches its repository; the
    /// project shown before stops being watched.
    func show(_ project: Project?, git: (any GitService)?) {
        guard project?.id != watchedProject else { return }
        watcher = nil
        reading?.cancel()
        watchedProject = project?.id
        guard let project, let git else { return }
        read(project, git: git)
    }

    /// Reads the shown project's list again (a worktree was attached or created).
    func reload(_ project: Project, git: (any GitService)?) {
        guard project.id == watchedProject, let git else { return }
        read(project, git: git)
    }

    /// A read cancels the one before it, so whichever read finishes starts
    /// the watching: a reload right after `show` must not leave the project
    /// unwatched.
    private func read(_ project: Project, git: any GitService) {
        reading?.cancel()
        reading = Task { [weak self] in
            var location: GitLocation?
            var list: [GitWorktree]?
            do throws(GitProblem) {
                location = try await git.location(of: project.rootPath)
                if let location { list = try await git.worktrees(of: location) }
            } catch {
                location = nil
                list = nil
            }
            guard let self, !Task.isCancelled, self.watchedProject == project.id else { return }
            self.reads += 1
            // No repository, or Git failed: no tree, nothing watched.
            self.lists[project.id] = list?.filter { !$0.isBare } ?? []
            if self.watcher == nil, let location {
                self.watcher = WorktreeRecords.watch(location.commonDirectory) { [weak self] in
                    self?.read(project, git: git)
                }
            }
        }
    }
}

/// What Git keeps about a repository's worktrees, in its common directory:
/// `worktrees/<name>/` for each linked one (`git worktree add` and `remove`
/// create and delete it) and a `HEAD` for each (a branch switch rewrites
/// it), the main work tree's `HEAD` beside `worktrees/`. One FSEvents
/// stream follows the whole directory, also while `worktrees/` does not
/// exist yet or after Git deleted it with the last worktree; the many other
/// writes there (the index, objects, refs) are left out by their paths.
enum WorktreeRecords {
    static func watch(_ commonDirectory: String, onChange: @escaping @MainActor @Sendable () -> Void) -> FileWatcher {
        let watcher = FileWatcher { report in
            if report.mustRescan || report.paths.contains(where: { matters($0, in: commonDirectory) }) {
                onChange()
            }
        }
        watcher.watch([commonDirectory])
        return watcher
    }

    /// Whether a changed path is one of the records the tree shows: `HEAD`,
    /// `worktrees`, `worktrees/<name>` or `worktrees/<name>/HEAD`. Git
    /// writes `HEAD` through `HEAD.lock` renamed over it, and the stream
    /// names both.
    static func matters(_ path: String, in commonDirectory: String) -> Bool {
        let folder = commonDirectory.hasSuffix("/") ? commonDirectory : commonDirectory + "/"
        guard path.hasPrefix(folder) else { return GitPaths.same(path, commonDirectory) }
        let parts = path.dropFirst(folder.count).split(separator: "/", omittingEmptySubsequences: true)
        switch parts.count {
        case 1: return parts[0] == "HEAD" || parts[0] == "worktrees"
        case 2: return parts[0] == "worktrees"
        case 3: return parts[0] == "worktrees" && parts[2] == "HEAD"
        default: return false
        }
    }
}

/// A row of a project's worktree tree: its main folder or a worktree.
struct WorktreeEntry: Identifiable, Hashable {
    /// The folder.
    let id: String
    /// The branch, or the folder's name when detached.
    let name: String
    /// The checked-out branch; nil when detached or not known yet.
    let branch: String?
    /// Git's main work tree of the repository.
    let isMain: Bool
    /// The project's own folder: Git's main work tree, or the linked
    /// worktree the project was added at.
    var isProjectFolder = false
    /// The attached workspace whose sessions the row counts; nil for a
    /// worktree AIDesk has not attached.
    let workspace: WorkspaceID?
    /// The folder is gone (also what Git calls prunable).
    let isMissing: Bool
    /// The work tree of the repository inside the project's folder this
    /// one belongs to (the user, 2026-10-28); nil for the project's own
    /// repository. Its Git actions run in that repository.
    var repository: String?

    /// The main folder and the project's own folder are never hidden or removed.
    var isWorktree: Bool { !isMain && !isProjectFolder }
}

extension AppModel {
    /// The tree under a project's row: its main folder first, then each
    /// worktree. Empty when the project has no other worktree (no tree).
    ///
    /// A row's workspace is the one at its folder: the project's shared
    /// one for the project's own folder — Git's main work tree, or a
    /// linked worktree the project was added at (or a folder inside
    /// either) — and an attached worktree otherwise. A project added at a linked worktree lists the
    /// repository's main folder as a row of its own, attached when chosen.
    func worktreeEntries(of project: ProjectID) -> [WorktreeEntry] {
        let shared = workspaceIDs[project].flatMap { workspaces[$0] }
        // A worktree of a repository inside the folder is under that repository's row.
        let attached = worktrees(of: project).filter { workspace in
            guard let own = workspace.gitCommonDirectory, let common = shared?.gitCommonDirectory else { return true }
            return GitPaths.same(own, common)
        }
        var entries: [WorktreeEntry]
        if let list = worktreeLists.lists[project] {
            // The project's folder may also be a folder inside a worktree:
            // the deepest worktree holding it is the project's.
            let projectFolder = shared.map { GitPaths.canonical($0.workingDirectory) }
            let projectWorktree = projectFolder.flatMap { folder in
                list.filter { GitPaths.contains($0.path, folder) }.max { $0.path.count < $1.path.count }?.path
            }
            // Each record's folder as Git writes it: two records of one folder
            // (an older attach, a path written another way) are one row.
            let folders = attached.map { GitPaths.canonical($0.workingDirectory) }
            entries = list.map { worktree in
                let isProjectFolder = worktree.path == projectWorktree
                let workspace =
                    isProjectFolder
                    ? shared : folders.firstIndex { GitPaths.same($0, worktree.path) }.map { attached[$0] }
                return WorktreeEntry(
                    id: worktree.path,
                    name: worktree.branch ?? (worktree.path as NSString).lastPathComponent, branch: worktree.branch,
                    isMain: worktree.isMain, isProjectFolder: isProjectFolder, workspace: workspace?.id,
                    isMissing: worktree.isPrunable || workspace?.availability == .unavailable)
            }
            // A worktree attached in AIDesk but no longer listed by Git keeps
            // its row while its folder is there; removed, it leaves the tree.
            var appended: [String] = []
            for (workspace, folder) in zip(attached, folders)
            where !list.contains(where: { GitPaths.same($0.path, folder) }) && workspace.availability == .available
                && !appended.contains(where: { GitPaths.same($0, folder) })
            {
                appended.append(folder)
                entries.append(entry(for: workspace))
            }
        } else {
            // Not read yet in this launch: the worktrees AIDesk attached.
            guard !attached.isEmpty, let shared else { return [] }
            entries =
                [
                    WorktreeEntry(
                        id: shared.workingDirectory, name: (shared.workingDirectory as NSString).lastPathComponent,
                        branch: nil, isMain: true, isProjectFolder: true, workspace: shared.id, isMissing: false)
                ] + attached.filter { $0.availability == .available }.map(entry(for:))
        }
        // Hidden rows (gate 3; a main folder too, the user, 2026-10-28) leave
        // the tree unless the project shows them for now.
        if !sidebarVisibility.showsHiddenWorktrees.contains(project) {
            entries.removeAll { !$0.isProjectFolder && sidebarVisibility.isHidden(worktree: $0.id, in: project) }
        }
        return entries.count > 1 ? entries : []
    }

    /// The rows under a repository's row when the project's folder holds
    /// several: the repository's worktrees made or opened in this project
    /// (attached). As the IDE, the repositories are the project's own
    /// folders; Git's other work trees elsewhere are not listed, their
    /// branches are in the branch popup (the user, 2026-10-28, after the
    /// repositories of airadar listed every worktree of theirs).
    func worktreeEntries(of repository: ProjectRepository, in project: ProjectID) -> [WorktreeEntry] {
        if repository.holdsProjectFolder {
            return worktreeEntries(of: project).filter { !$0.isProjectFolder && $0.workspace != nil }
        }
        let showsHidden = sidebarVisibility.showsHiddenWorktrees.contains(project)
        return repository.worktrees.compactMap { worktree in
            guard let workspace = attachedWorktree(at: worktree.path, of: project) else { return nil }
            let entry = WorktreeEntry(
                id: worktree.path, name: worktree.branch ?? (worktree.path as NSString).lastPathComponent,
                branch: worktree.branch, isMain: worktree.isMain, workspace: workspace.id,
                isMissing: worktree.isPrunable || workspace.availability == .unavailable, repository: repository.id)
            let isHidden = sidebarVisibility.isHidden(worktree: entry.id, in: project)
            return isHidden && !showsHidden ? nil : entry
        }
    }

    private func entry(for workspace: Workspace) -> WorktreeEntry {
        WorktreeEntry(
            id: workspace.workingDirectory,
            name: workspace.worktreeBranch ?? (workspace.workingDirectory as NSString).lastPathComponent,
            branch: workspace.worktreeBranch, isMain: false, workspace: workspace.id,
            isMissing: workspace.availability == .unavailable)
    }

    /// Whether the window shows the row's folder (its row is selected): its
    /// workspace, or another record of the same folder (an older attach, a
    /// path written another way; the user's look, 2026-10-28).
    func isShown(_ entry: WorktreeEntry, in project: ProjectID) -> Bool {
        guard project == currentProjectID, let files else { return false }
        if let workspace = entry.workspace, workspace == files.workspace { return true }
        guard files.kind == .worktree, !entry.isMissing else { return false }
        return GitPaths.same(GitPaths.canonical(entry.id), files.root)
    }

    /// The sessions a tree row counts: those of its workspace.
    func sessions(of entry: WorktreeEntry, in project: ProjectID) -> [SessionItem] {
        guard let workspace = entry.workspace else { return [] }
        return sessions(of: project).filter { $0.session.workspaceID == workspace }
    }

    /// A tree row was chosen: the window switches to that environment —
    /// its most recent session, or, with none, the environment itself with
    /// the offer to start one there. A worktree made outside AIDesk is
    /// attached first (AIDesk's record only; Git is not changed). Nothing starts.
    func show(_ entry: WorktreeEntry, in project: ProjectID) {
        guard !entry.isMissing else {
            selectProject(project)
            return
        }
        if let workspace = entry.workspace {
            switchEnvironment(to: workspace, in: project)
            return
        }
        guard let owner = projects.project(project) else { return }
        Task {
            if case .success(let workspace) = await attachWorktree(
                at: entry.id, to: owner, repository: entry.repository)
            {
                switchEnvironment(to: workspace.id, in: project)
            }
        }
    }

    /// Shows the environment's most recent session, or the environment alone.
    func switchEnvironment(to workspace: WorkspaceID, in project: ProjectID) {
        let candidates = sessions(of: project).filter { $0.session.workspaceID == workspace && $0.hasTab }
        if let latest = candidates.max(by: { $0.lastActivity.date < $1.lastActivity.date }) {
            activate(latest)
            return
        }
        defer { navigationChanged() }
        chosenWorkspaceByProject[project] = workspace
        activeSessionByProject[project] = nil
        if selectedProjectID != project {
            selectedProjectID = project
            projects.markOpened(project)
        }
        shell.focusedPane = .primary
    }

    /// The environment the window shows for the selected project.
    var currentWorkspaceID: WorkspaceID? { files?.workspace }

    /// The environment chosen in the tree while no session of the project
    /// is shown: the main folder or a worktree.
    func chosenEnvironment(of project: ProjectID) -> Workspace? {
        guard activeSession(of: project) == nil,
            let workspace = chosenWorkspaceByProject[project].flatMap({ workspaces[$0] }),
            workspace.projectID == project
        else { return nil }
        return workspace
    }

    /// The selected project's list follows the navigation (`navigationChanged`).
    func updateWorktreeList() {
        worktreeLists.show(projects.project(selectedProjectID), git: git)
    }
}
