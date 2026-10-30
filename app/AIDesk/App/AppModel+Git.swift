import AIDeskCore
import Foundation
import Synchronization

/// Counts the Git commands the app runs (phase 07): the side panel shows the
/// number, the measurements check that a closed project runs none.
final class GitCommandCounter: Sendable {
    private let state = Mutex<(total: Int, bySubcommand: [String: Int])>((0, [:]))

    func count(_ arguments: [String]) {
        state.withLock { state in
            state.total += 1
            state.bySubcommand[arguments.first ?? "", default: 0] += 1
        }
    }

    var total: Int { state.withLock { $0.total } }
    var bySubcommand: [String: Int] { state.withLock { $0.bySubcommand } }
}

/// Git, worktrees and diffs of the shown workspace (phase 07).
///
/// The shown workspace — the one the tree, the editor and the header show
/// (`FilesContext`) — is the only one whose Git state follows the watcher.
/// Its status runs only while the Changes tab or one of its diffs is shown.
/// AIDesk changes the Git state only for what the user asks: `git worktree
/// add` for a new worktree (user decision 2026-10-20) and the branch popup's
/// `git switch` (2026-10-28, `PRODUCT.md`).
extension AppModel {
    /// The Git state of the shown workspace's folder: the top bar's branch.
    var workspaceGit: WorkspaceGit? { files.flatMap { gitStates[$0.workspace] } }

    /// The Git state the Changes tab and the diffs show: the workspace's
    /// folder, or a repository inside it chosen in the projects island.
    var shownGit: WorkspaceGit? {
        guard let workspace = files?.workspace else { return nil }
        if let folder = changesRepositoryByWorkspace[workspace],
            let nested = nestedGitStates[NestedGitKey(workspace: workspace, folder: folder)]
        {
            return nested
        }
        return gitStates[workspace]
    }

    /// The side panel shows the Changes tab.
    var isChangesPanelShown: Bool {
        shell.sidePanelTab == .changes && shell.isSidePanelShown(split: isSplitOpen)
    }

    /// Follows the shown workspace (called by `updateFiles`): the one shown
    /// before stops, the shown one is probed when it is new or shown again.
    func updateGit(previous: WorkspaceID?) {
        let shown = files?.workspace
        if let previous, previous != shown {
            for old in [gitStates[previous]] + nestedGitStates.filter({ $0.key.workspace == previous }).map(\.value) {
                old?.wantsStatus = false
                old?.hidden()
            }
        }
        guard let context = files else { return }
        let state: WorkspaceGit
        if let known = gitStates[context.workspace] {
            state = known
            if previous != shown {
                state.probe()
                if let nested = shownGit, nested !== state { nested.probe() }
            }
        } else {
            state = WorkspaceGit(
                workspace: context.workspace, folder: context.root, git: git,
                expectedCommonDirectory: workspaces[context.workspace]?.gitCommonDirectory)
            state.onChange = { [weak self] state in self?.gitChanged(state) }
            gitStates[context.workspace] = state
            state.probe()
        }
        updateGitInterest()
    }

    /// The status is wanted while the Changes tab or a diff on screen shows
    /// it: not for a diff behind a file's tab or in a hidden editor.
    func updateGitInterest() {
        guard let state = shownGit else { return }
        let wanted = isChangesPanelShown || documents.isDiffShown(for: state.workspace)
        if state.wantsStatus != wanted {
            state.wantsStatus = wanted
            updateWatchedFolders()
        }
    }

    /// A probe or a status finished: the workspace record follows its
    /// branch and repository, an open diff follows its change.
    func gitChanged(_ state: WorkspaceGit) {
        if let status = state.status, let location = state.location {
            projectRepositories.statusRead(status, at: location.topLevel)
        }
        // A repository inside the folder says nothing about the workspace's record.
        if gitStates[state.workspace] === state, var workspace = workspaces[state.workspace] {
            var changed = false
            let availability: Workspace.Availability = state.state == .folderMissing ? .unavailable : .available
            if workspace.availability != availability {
                workspace.availability = availability
                changed = true
            }
            if workspace.kind == .worktree, let branch = state.head?.branchName, workspace.worktreeBranch != branch {
                workspace.worktreeBranch = branch
                changed = true
            }
            if workspace.gitCommonDirectory == nil, let common = state.location?.commonDirectory {
                workspace.gitCommonDirectory = common
                changed = true
            }
            if changed {
                workspaces[workspace.id] = workspace
                persistence.save(workspace)
            }
        }
        if state === shownGit, let status = state.status, let diff = documents.diffs[state.workspace],
            diff.seenStatusGeneration != state.statusGeneration
        {
            diff.seenStatusGeneration = state.statusGeneration
            diff.statusChanged(status)
        }
        updateWatchedFolders()
    }

    /// View → Show Changes: the side panel's Changes tab.
    func showChanges() {
        shell.sidePanelTab = .changes
        if !shell.isSidePanelShown(split: isSplitOpen) { shell.toggleSidePanel(split: isSplitOpen) }
        updateGitInterest()
    }

    // MARK: Diffs

    /// Shows the diff of a change in the editor island, in the workspace's
    /// one diff tab (07.6).
    func openDiff(_ change: GitChange, in group: GitChangeGroup) {
        guard let state = shownGit, let location = state.location, let git else { return }
        let key = DiffDocument.Key(workspace: state.workspace, path: change.path, group: group)
        if let open = documents.diffs[state.workspace], open.key == key {
            documents.selectDiff(of: state.workspace)
            return
        }
        let diff = DiffDocument(workspace: state.workspace, change: change, group: group, location: location, git: git)
        diff.seenStatusGeneration = state.statusGeneration
        documents.showDiff(diff)
        diff.load()
        updateGitInterest()
    }

    func closeDiff() {
        guard let workspace = files?.workspace else { return }
        documents.closeDiff(of: workspace)
        updateGitInterest()
    }

    /// Opens a changed file read-only in the editor (not a deleted one).
    func openChangedFile(_ change: GitChange) {
        guard let location = shownGit?.location else { return }
        let path = LocalFileWorkspace.join(location.topLevel, change.path)
        guard FileManager.default.fileExists(atPath: path) else { return }
        openFile(path)
    }

    // MARK: Worktrees (07.4, 07.5)

    /// The worktrees attached to a project, in the order of their folders.
    func worktrees(of project: ProjectID) -> [Workspace] {
        workspaces.values.filter { $0.projectID == project && $0.kind == .worktree }
            .sorted { $0.workingDirectory.localizedStandardCompare($1.workingDirectory) == .orderedAscending }
    }

    /// The repository of the project's shared folder, or why there is none;
    /// with `nested`, that repository inside the project's folder.
    func repository(of project: Project, nested: String? = nil) async -> Result<GitLocation, GitWorktreeError> {
        guard let git else { return .failure(.message(GitProblem.gitNotFound.description)) }
        if let nested {
            guard GitPaths.contains(GitPaths.canonical(project.rootPath), GitPaths.canonical(nested)) else {
                return .failure(.message("The repository is not inside the project's folder."))
            }
        }
        do throws(GitProblem) {
            guard let location = try await git.location(of: nested ?? project.rootPath) else {
                return .failure(.message("The project folder is not in a Git repository."))
            }
            return .success(location)
        } catch {
            return .failure(.message(error.description))
        }
    }

    /// The repository's worktrees that are not the project's folder, with
    /// whether each is attached already.
    func worktreeCandidates(of project: Project) async -> Result<[GitWorktree], GitWorktreeError> {
        guard let git else { return .failure(.message(GitProblem.gitNotFound.description)) }
        switch await repository(of: project) {
        case .failure(let error): return .failure(error)
        case .success(let location):
            do throws(GitProblem) {
                return .success(try await git.worktrees(of: location).filter { !$0.isMain && !$0.isBare })
            } catch {
                return .failure(.message(error.description))
            }
        }
    }

    /// The attached worktree whose folder is `path`, if any.
    func attachedWorktree(at path: String, of project: ProjectID) -> Workspace? {
        let canonical = GitPaths.canonical(path)
        return worktrees(of: project).first { GitPaths.same(GitPaths.canonical($0.workingDirectory), canonical) }
    }

    /// Attaches an existing worktree of the project's repository (07.4):
    /// only its top folder, only of the same repository, never the
    /// project's own folder. Nothing in Git changes. `repository`: the work
    /// tree of a repository inside the project's folder the worktree
    /// belongs to instead (the user, 2026-10-28).
    func attachWorktree(at path: String, to project: Project, repository nested: String? = nil) async
        -> Result<Workspace, GitWorktreeError>
    {
        if let known = attachedWorktree(at: path, of: project.id) { return .success(known) }
        guard let git else { return .failure(.message(GitProblem.gitNotFound.description)) }
        let projectRepository: GitLocation
        switch await repository(of: project, nested: nested) {
        case .failure(let error): return .failure(error)
        case .success(let location): projectRepository = location
        }
        let location: GitLocation?
        do throws(GitProblem) {
            location = try await git.location(of: path)
        } catch {
            if case .folderMissing = error {
                return .failure(.message(WorktreeAttachRefusal.folderMissing.description))
            }
            return .failure(.message(error.description))
        }
        if let refusal = WorktreeAttachRefusal.check(
            folder: path, location: location, projectRepository: projectRepository)
        {
            return .failure(.message(refusal.description))
        }
        guard let location else { return .failure(.message(WorktreeAttachRefusal.notInGit.description)) }
        return .success(register(location, of: project))
    }

    /// Creates a worktree (`git worktree add`, the one Git write AIDesk
    /// does) after the checks of 07.5, then attaches it.
    func createWorktree(_ creation: WorktreeCreation, for project: Project) async
        -> Result<Workspace, GitWorktreeError>
    {
        guard let git else { return .failure(.message(GitProblem.gitNotFound.description)) }
        let projectRepository: GitLocation
        switch await repository(of: project) {
        case .failure(let error): return .failure(error)
        case .success(let location): projectRepository = location
        }
        do throws(WorktreeCreationError) {
            let created = try await git.createWorktree(creation, in: projectRepository)
            return .success(register(created, of: project))
        } catch {
            if case .refused(let refusals) = error { return .failure(.refused(refusals)) }
            return .failure(.message(error.description))
        }
    }

    private func register(_ location: GitLocation, of project: Project) -> Workspace {
        if let known = attachedWorktree(at: location.topLevel, of: project.id) { return known }
        let workspace = Workspace(
            id: ids.makeID(), projectID: project.id, kind: .worktree, workingDirectory: location.topLevel,
            gitCommonDirectory: location.commonDirectory, worktreeBranch: location.readHead()?.branchName)
        workspaces[workspace.id] = workspace
        persistence.save(workspace)
        worktreeLists.reload(project, git: git)
        return workspace
    }

    /// The facts for the live checks of the New Worktree sheet.
    func worktreeRefusals(_ creation: WorktreeCreation, for project: Project) async -> [WorktreeRefusal]? {
        guard let git, case .success(let repository) = await repository(of: project) else { return nil }
        guard let facts = try? await git.facts(for: creation, in: repository) else { return nil }
        return WorktreeChecks.refusals(creation, facts: facts)
    }

    func localBranches(of project: Project) async -> [String] {
        guard let git, case .success(let repository) = await repository(of: project) else { return [] }
        return (try? await git.localBranches(of: repository)) ?? []
    }

    /// A worktree whose folder is gone (removed or moved outside AIDesk):
    /// no session starts in it, and none moves to another folder (07.8).
    func isMissingWorktree(_ id: WorkspaceID?) -> Bool {
        guard let workspace = id.flatMap({ workspaces[$0] }), workspace.kind == .worktree else { return false }
        return !FileManager.default.directoryExists(atPath: workspace.workingDirectory)
    }

    /// "Worktree · fix-cart", the label of a workspace in menus and lists.
    func environmentName(of workspaceID: WorkspaceID) -> String {
        guard let workspace = workspaces[workspaceID], workspace.kind == .worktree else { return "Shared folder" }
        return "Worktree · " + (workspace.workingDirectory as NSString).lastPathComponent
    }

    /// The folder name of a worktree ("fix-cart"); nil for the shared folder.
    func worktreeFolderName(of workspaceID: WorkspaceID) -> String? {
        guard let workspace = workspaces[workspaceID], workspace.kind == .worktree else { return nil }
        return (workspace.workingDirectory as NSString).lastPathComponent
    }

    /// The worktree's name for the session search (`SessionSearchFields`).
    func worktreeName(of workspaceID: WorkspaceID) -> String? {
        guard let workspace = workspaces[workspaceID], workspace.kind == .worktree else { return nil }
        let folder = (workspace.workingDirectory as NSString).lastPathComponent
        return [folder, workspace.worktreeBranch].compactMap { $0 }.joined(separator: " ")
    }
}

/// Why a worktree could not be attached or created.
enum GitWorktreeError: Error, Equatable {
    case refused([WorktreeRefusal])
    case message(String)

    var text: String {
        switch self {
        case .refused(let refusals): refusals.map(\.description).joined(separator: "\n")
        case .message(let message): message
        }
    }
}
