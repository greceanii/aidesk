import AIDeskCore
import Foundation
import Observation

/// The worktrees of each project's repository for the projects island's
/// tree (phase 15, `UX.md`, "Git"): every worktree Git lists, also those
/// made outside AIDesk (an IDE, `git worktree add` in a terminal).
///
/// Only the shown project is read: when it is selected, and again when its
/// `.git/worktrees` folder changes. Another project keeps the list of its
/// last read and runs nothing, so a closed project costs nothing. Reading a
/// list attaches, starts, removes or prunes nothing.
@MainActor
@Observable
final class WorktreeLists {
    /// The last list read for each project, without a bare repository's entry.
    private(set) var lists: [ProjectID: [GitWorktree]] = [:]
    /// Lists read since launch, for the measurements.
    private(set) var reads = 0
    /// Worktree folders being removed (`git worktree remove`): their rows
    /// say so until it is done (gate 3).
    var removing: Set<String> = []
    /// The project whose repository is watched.
    @ObservationIgnored private(set) var watchedProject: ProjectID?
    @ObservationIgnored private var watcher: FolderChangeWatcher?
    @ObservationIgnored private var reading: Task<Void, Never>?

    /// Reads the shown project's list and watches its repository; the
    /// project shown before stops being watched.
    func show(_ project: Project?, git: (any GitService)?) {
        guard project?.id != watchedProject else { return }
        watcher = nil
        reading?.cancel()
        watchedProject = project?.id
        guard let project, let git else { return }
        read(project, git: git, watch: true)
    }

    /// Reads the shown project's list again (a worktree was attached or created).
    func reload(_ project: Project, git: (any GitService)?) {
        guard project.id == watchedProject, let git else { return }
        read(project, git: git, watch: false)
    }

    private func read(_ project: Project, git: any GitService, watch: Bool) {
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
            if watch, let location {
                self.watcher = FolderChangeWatcher(repository: location.commonDirectory) { [weak self] in
                    self?.read(project, git: git, watch: false)
                }
            }
        }
    }
}

/// Watches a repository's `worktrees` folder (`git worktree add` and
/// `remove` change it), or the repository folder while it has none yet.
/// Changes within a moment give one call.
@MainActor
final class FolderChangeWatcher {
    private var source: (any DispatchSourceFileSystemObject)?
    private var pending: Task<Void, Never>?

    init?(repository: String, delay: Duration = .milliseconds(300), onChange: @escaping @MainActor () -> Void) {
        let folder = (repository as NSString).appendingPathComponent("worktrees")
        let path = FileManager.default.directoryExists(atPath: folder) ? folder : repository
        let descriptor = open(path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pending?.cancel()
                self.pending = Task {
                    try? await Task.sleep(for: delay)
                    if !Task.isCancelled { onChange() }
                }
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    isolated deinit {
        pending?.cancel()
        source?.cancel()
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
    let isMain: Bool
    /// The attached workspace whose sessions the row counts; nil for a
    /// worktree AIDesk has not attached.
    let workspace: WorkspaceID?
    /// The folder is gone (also what Git calls prunable).
    let isMissing: Bool
}

extension AppModel {
    /// The tree under a project's row: its main folder first, then each
    /// worktree. Empty when the project has no other worktree (no tree).
    func worktreeEntries(of project: ProjectID) -> [WorktreeEntry] {
        let shared = workspaces.values.first { $0.projectID == project && $0.kind == .shared }
        let attached = worktrees(of: project)
        var entries: [WorktreeEntry]
        if let list = worktreeLists.lists[project] {
            entries = list.map { worktree in
                let workspace =
                    worktree.isMain
                    ? shared : attached.first { GitPaths.same($0.workingDirectory, worktree.path) }
                return WorktreeEntry(
                    id: worktree.path,
                    name: worktree.branch ?? (worktree.path as NSString).lastPathComponent, branch: worktree.branch,
                    isMain: worktree.isMain, workspace: workspace?.id,
                    isMissing: worktree.isPrunable || workspace?.availability == .unavailable)
            }
            // A worktree attached in AIDesk but no longer listed by Git keeps
            // its row while its folder is there; removed, it leaves the tree.
            for workspace in attached
            where !list.contains(where: { GitPaths.same($0.path, workspace.workingDirectory) })
                && workspace.availability == .available
            {
                entries.append(entry(for: workspace))
            }
        } else {
            // Not read yet in this launch: the worktrees AIDesk attached.
            guard !attached.isEmpty, let shared else { return [] }
            entries =
                [
                    WorktreeEntry(
                        id: shared.workingDirectory, name: (shared.workingDirectory as NSString).lastPathComponent,
                        branch: nil, isMain: true, workspace: shared.id, isMissing: false)
                ] + attached.filter { $0.availability == .available }.map(entry(for:))
        }
        // Hidden worktrees (gate 3) leave the tree unless the project shows them for now.
        if !sidebarVisibility.showsHiddenWorktrees.contains(project) {
            entries.removeAll { !$0.isMain && sidebarVisibility.isHidden(worktree: $0.id, in: project) }
        }
        return entries.count > 1 ? entries : []
    }

    private func entry(for workspace: Workspace) -> WorktreeEntry {
        WorktreeEntry(
            id: workspace.workingDirectory,
            name: workspace.worktreeBranch ?? (workspace.workingDirectory as NSString).lastPathComponent,
            branch: workspace.worktreeBranch, isMain: false, workspace: workspace.id,
            isMissing: workspace.availability == .unavailable)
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
            if case .success(let workspace) = await attachWorktree(at: entry.id, to: owner) {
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
