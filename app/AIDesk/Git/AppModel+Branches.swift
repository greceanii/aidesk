import AIDeskCore
import Foundation

/// A repository the branch popup lists (phase 11, P3.A).
struct BranchRepository: Identifiable, Hashable {
    /// Its work tree folder.
    let id: String
    let name: String
    /// Its mark colour's number when the project has several repositories.
    let index: Int?
    let location: GitLocation
    let head: GitHead?
}

/// A branch action waiting for the user (phase 11, P3.A).
struct BranchRequest: Identifiable, Equatable {
    enum Kind: Equatable {
        /// Sessions run in the folder: switch anyway?
        case confirmCheckout(GitCheckout, running: Int)
        /// A name for a new branch from `base`, switched to; `running`
        /// sessions see the files change when `base` is another commit.
        case newBranch(base: String, running: Int)
        /// A tag or a commit to check out.
        case revision
    }

    let kind: Kind
    let repository: BranchRepository
    var id: String { "\(kind)|\(repository.id)" }
}

/// One repository's branches at the pointer: a repository row's right click
/// (the user, 2026-10-28: the same look as the top bar's popup).
struct RepositoryPopupRequest: Equatable {
    let repository: BranchRepository
    let project: ProjectID
    /// The row's own actions (Show Changes, Show in Finder, Copy Path) under the branches.
    let row: ProjectRepository?
    /// Where the pointer was, on the screen.
    let point: CGPoint
    /// Another row or another place is another request: the popup is made again.
    var id: String { "\(repository.id)|\(point)" }
}

/// The branch popup (phase 11, the user's list before the beta day; the
/// prototype's P3.A; the user's decision of 2026-10-28, `PRODUCT.md`):
/// `git switch` to a branch, a remote branch or a revision, and New
/// Branch… with `git switch -c`. Never forced: Git refuses when
/// uncommitted changes would be overwritten, and its words are shown.
extension AppModel {
    /// The repositories of the shown environment: the project's when its
    /// folder holds several (`ProjectRepositories`), else the folder's own.
    var branchRepositories: [BranchRepository] {
        if let project = currentProjectID, let workspace = files?.workspace, workspaceIDs[project] == workspace {
            let list = projectRepositories.shownRepositories(of: project)
            if !list.isEmpty {
                return list.compactMap { repository in
                    repository.location.map {
                        BranchRepository(
                            id: repository.id, name: repository.name,
                            index: markIndex(of: repository, in: project), location: $0,
                            head: repository.head)
                    }
                }
            }
        }
        guard let state = workspaceGit, let location = state.location else { return [] }
        return [
            BranchRepository(
                id: location.topLevel, name: (location.topLevel as NSString).lastPathComponent, index: nil,
                location: location, head: state.head)
        ]
    }

    /// The repository the popup opens with: the one the Changes tab shows.
    var currentBranchRepository: BranchRepository? {
        let list = branchRepositories
        if let shown = changesRepository, let match = list.first(where: { $0.id == shown.id }) { return match }
        return list.first
    }

    /// A repository of the projects island as the branch actions take it.
    func branchRepository(_ repository: ProjectRepository, in project: ProjectID) -> BranchRepository? {
        repository.location.map {
            BranchRepository(
                id: repository.id, name: repository.name, index: markIndex(of: repository, in: project), location: $0,
                head: repository.head)
        }
    }

    /// ⌥⌘B or a click on the top bar's branch; `opening`, a repository whose
    /// branches open beside the list at once (Branches… on its folder in Files).
    func showBranches(opening: String? = nil) {
        guard !branchRepositories.isEmpty else { return }
        shell.islandMenu = nil
        shell.repositoryPopup = nil
        shell.branchPopupOpening = opening
        shell.isBranchPopupShown = true
    }

    /// A repository row's right click: its branches and the row's actions at the pointer.
    func showRepositoryPopup(_ repository: ProjectRepository, in project: ProjectID, at point: CGPoint) {
        guard let target = branchRepository(repository, in: project) else { return }
        shell.islandMenu = nil
        shell.isBranchPopupShown = false
        shell.repositoryPopup = RepositoryPopupRequest(
            repository: target, project: project, row: repository, point: point)
    }

    func closeBranchPopups() {
        shell.isBranchPopupShown = false
        shell.repositoryPopup = nil
    }

    func branches(of repository: BranchRepository) async -> Result<GitBranches, GitProblem> {
        guard let git else { return .failure(.gitNotFound) }
        do throws(GitProblem) {
            return .success(try await git.branches(of: repository.location))
        } catch {
            return .failure(error)
        }
    }

    /// What a click on a branch checks out: a remote one whose local branch
    /// exists switches to that local branch.
    static func checkout(for branch: GitBranch, in list: GitBranches) -> GitCheckout {
        guard branch.kind == .remote else { return .branch(branch.name) }
        return list.local.contains { $0.name == branch.localName } ? .branch(branch.localName) : .remote(branch.name)
    }

    /// Checks out at once, or asks first when sessions run in that folder.
    func requestCheckout(_ checkout: GitCheckout, in repository: BranchRepository) {
        closeBranchPopups()
        let running = runningSessions(touching: repository.id)
        if running > 0 {
            shell.branchRequest = BranchRequest(
                kind: .confirmCheckout(checkout, running: running), repository: repository)
        } else {
            performCheckout(checkout, in: repository)
        }
    }

    func requestNewBranch(from base: String, in repository: BranchRepository) {
        closeBranchPopups()
        // From the current commit no file changes: nothing to warn the sessions' users of.
        // Read now: the list's head can be behind an agent's own switch.
        let isCurrent = base == "HEAD" || base == repository.location.readHead()?.branchName
        let running = isCurrent ? 0 : runningSessions(touching: repository.id)
        shell.branchRequest = BranchRequest(kind: .newBranch(base: base, running: running), repository: repository)
    }

    func requestRevision(in repository: BranchRepository) {
        closeBranchPopups()
        shell.branchRequest = BranchRequest(kind: .revision, repository: repository)
    }

    func performCheckout(_ checkout: GitCheckout, in repository: BranchRepository) {
        guard let git else { return }
        Task {
            do throws(GitProblem) {
                try await git.checkout(checkout, at: repository.location)
            } catch {
                shell.branchProblem = Self.problemText(error, switchingTo: checkout.target, in: repository)
            }
            branchesChanged(in: repository)
        }
    }

    /// `git switch -c <name> <base>`, with the checks of the worktree menu's New Branch.
    func createBranch(_ name: String, from base: String, in repository: BranchRepository) {
        guard let git else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do throws(WorktreeCreationError) {
                try await git.createBranch(trimmed, from: base, switching: true, at: repository.location)
            } catch {
                shell.branchProblem = error.description
            }
            branchesChanged(in: repository)
        }
    }

    /// The sessions running in the repository's folder, in a folder inside
    /// it, or in a folder that holds it: they see its files change.
    func runningSessions(touching folder: String) -> Int {
        projects.projects.reduce(0) { total, project in
            total
                + sessions(of: project.id).filter { item in
                    guard item.isLive else { return false }
                    let directory = GitPaths.canonical(item.workingDirectory)
                    return GitPaths.contains(folder, directory) || GitPaths.contains(directory, folder)
                }.count
        }
    }

    /// After a switch (done or refused): the top bar, the Changes tab, the
    /// repository rows and the worktree tree read the repository again.
    private func branchesChanged(in repository: BranchRepository) {
        for state in listeningGitStates { state.probe() }
        for (key, state) in nestedGitStates where GitPaths.same(key.folder, repository.id) { state.probe() }
        projectRepositories.reload(git: git)
        projectRepositories.repositoryChanged(at: repository.id, git: git)
        if let project = projects.project(currentProjectID) { worktreeLists.reload(project, git: git) }
    }

    private static func problemText(_ problem: GitProblem, switchingTo target: String, in repository: BranchRepository)
        -> String
    {
        let words: String =
            switch problem {
            case .failed(_, let message): message
            default: problem.description
            }
        return "“\(target)” was not checked out in \(repository.name). Git said:\n\n\(words)"
    }
}
