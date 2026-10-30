import AIDeskCore
import Foundation

/// A repository inside a workspace's folder whose Git state the Changes tab
/// shows (phase 11, P2.A).
struct NestedGitKey: Hashable {
    let workspace: WorkspaceID
    let folder: String
}

/// The repositories inside a project's folder (phase 11, the user's list
/// before the beta day; the prototype's P2.A): the projects island lists
/// them under a project with two or more, each row shows that repository's
/// changes. Nothing here changes Git.
extension AppModel {
    /// The selected project's list follows the navigation (`navigationChanged`).
    func updateRepositoryList() {
        projectRepositories.show(projects.project(selectedProjectID), git: git)
    }

    /// The repository the Changes tab shows for the shown workspace: the
    /// one chosen, or the one its folder is in.
    var changesRepository: ProjectRepository? {
        guard let project = currentProjectID else { return nil }
        let list = projectRepositories.shownRepositories(of: project)
        guard let workspace = files?.workspace, workspaceIDs[project] == workspace else { return nil }
        if let folder = changesRepositoryByWorkspace[workspace] {
            return list.first { GitPaths.same($0.id, folder) }
        }
        return list.first(where: \.holdsProjectFolder)
    }

    /// A repository's mark colour: the project's colour for the first, the
    /// next colours for the others (phase 11, P4.A).
    func markIndex(of repository: ProjectRepository, in project: ProjectID) -> Int {
        projectColors.index(of: project) + repository.index
    }

    /// The repository whose work tree is `folder`, inside the shown
    /// project's folder: the Files tree marks it.
    func nestedRepository(at folder: String) -> ProjectRepository? {
        guard let project = currentProjectID,
            let repository = projectRepositories.repository(at: folder, in: project),
            !repository.holdsProjectFolder, projectRepositories.shownRepositories(of: project).count > 1
        else { return nil }
        return repository
    }

    /// A repository row was chosen: the project's folder is shown with
    /// that repository's changes. Nothing starts.
    func showRepository(_ repository: ProjectRepository, in project: ProjectID) {
        guard let shared = workspaceIDs[project] else { return }
        if currentProjectID != project || currentWorkspaceID != shared {
            switchEnvironment(to: shared, in: project)
        }
        chooseChangesRepository(repository.holdsProjectFolder ? nil : repository.id, for: shared)
        showChanges()
    }

    /// Which repository the workspace's Changes tab shows: nil for the
    /// one its folder is in. An open diff of the one before closes.
    func chooseChangesRepository(_ folder: String?, for workspace: WorkspaceID) {
        let current = changesRepositoryByWorkspace[workspace]
        guard current.map({ folder.map(GitPaths.canonical) != $0 }) ?? (folder != nil) else { return }
        let isShown = files?.workspace == workspace
        if isShown, let before = shownGit {
            before.wantsStatus = false
            before.hidden()
        }
        if documents.diffs[workspace] != nil { documents.closeDiff(of: workspace) }
        let canonical = folder.map(GitPaths.canonical)
        changesRepositoryByWorkspace[workspace] = canonical
        if let canonical {
            let key = NestedGitKey(workspace: workspace, folder: canonical)
            if let known = nestedGitStates[key] {
                if isShown { known.probe() }
            } else {
                let state = WorkspaceGit(
                    workspace: workspace, folder: canonical, git: git, expectedCommonDirectory: nil)
                state.onChange = { [weak self] state in self?.gitChanged(state) }
                nestedGitStates[key] = state
                if isShown { state.probe() }
            }
        }
        if isShown {
            updateGitInterest()
            updateWatchedFolders()
        }
    }

    /// A chosen repository that is gone (its folder was deleted, its `.git`
    /// removed): the Changes tab goes back to the folder's own, as the picker
    /// that could do it is gone when one repository is left. Leaving the list
    /// is not enough: a Git command that failed once leaves a repository out
    /// of one read, and the choice stays for the next.
    func dropMissingChangesRepositories(of project: ProjectID) {
        for workspace in workspaces.values where workspace.projectID == project {
            guard let folder = changesRepositoryByWorkspace[workspace.id],
                projectRepositories.repository(at: folder, in: project) == nil,
                !FileManager.default.fileExists(atPath: LocalFileWorkspace.join(folder, ".git"))
            else { continue }
            chooseChangesRepository(nil, for: workspace.id)
        }
    }

    /// The Git states that hear the watcher's reports: the workspace's
    /// folder (the top bar's branch) and the repository the Changes tab shows.
    var listeningGitStates: [WorkspaceGit] {
        guard let root = workspaceGit else { return shownGit.map { [$0] } ?? [] }
        guard let shown = shownGit, shown !== root else { return [root] }
        return [root, shown]
    }
}
