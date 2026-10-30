import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// The repositories inside a project's folder (phase 11, P2.A), on
/// temporary repositories only: a project whose folder is a repository and
/// holds another repository and a linked worktree of a third. The island
/// lists the three, a row shows that repository's changes, the top bar and
/// the workspace's record keep the folder's own, and no repository is
/// changed.
@MainActor
@Suite(.serialized)
struct ProjectRepositoriesTests {
    private struct Setup {
        let model: AppModel
        let suite: GitRepoFixture
        let app: String
        let landing: String
        let project: Project
    }

    private func setUp() async throws -> Setup {
        let suite = try await GitRepoFixture(name: "suite é")
        try suite.write(".gitignore", "app/\nlanding site/\n")
        try suite.write("README.md", "# Suite\n")
        try await suite.commitAll()
        // A repository of its own inside the folder.
        let app = LocalFileWorkspace.join(suite.root, "app")
        try FileManager.default.createDirectory(atPath: app, withIntermediateDirectories: true)
        try await suite.run("init", "-q", "-b", "f30c-site-icons", in: app)
        try suite.write("index.php", "<?php\n", in: app)
        try await suite.run("add", "-A", in: app)
        try await suite.run("commit", "-q", "-m", "app", in: app)
        try await suite.run("switch", "-q", "-c", "f30a-icons-meta", in: app)
        try suite.write("index.php", "<?php // meta\n", in: app)
        try await suite.run("commit", "-q", "-am", "meta", in: app)
        try await suite.run("switch", "-q", "f30c-site-icons", in: app)
        // A linked worktree of a repository that lives elsewhere.
        let source = suite.sibling("landing source")
        try FileManager.default.createDirectory(atPath: source, withIntermediateDirectories: true)
        try await suite.run("init", "-q", "-b", "main", in: source)
        try suite.write("routes.php", "<?php\n", in: source)
        try await suite.run("add", "-A", in: source)
        try await suite.run("commit", "-q", "-m", "landing", in: source)
        let landing = LocalFileWorkspace.join(suite.root, "landing site")
        try await suite.run("worktree", "add", "-q", "-b", "f30b-locale-urls", landing, in: source)
        let model = AppModel(gitTool: suite.tool)
        await model.loadProjects()
        let project = model.addProject(directory: suite.root)
        return Setup(model: model, suite: suite, app: app, landing: landing, project: project)
    }

    private func cleanUp(_ setup: Setup) async {
        setup.model.fileWatcher?.stop()
        await setup.model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        setup.suite.remove()
    }

    @Test func theFolderAndTheRepositoriesInsideItAreListed() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 3 })
        let list = model.projectRepositories.shownRepositories(of: project)
        #expect(list.map(\.name) == ["suite é", "app", "landing site"])
        #expect(list.map(\.index) == [0, 1, 2])
        #expect(list.map(\.holdsProjectFolder) == [true, false, false])
        #expect(list.map(\.head) == [.branch("main"), .branch("f30c-site-icons"), .branch("f30b-locale-urls")])
        #expect(list.map(\.changes) == [0, 0, 0])
        #expect(RepositoryRow.detail(of: list[1]) == "f30c-site-icons")
        // The Files tree marks the two inside; the folder itself is the tree's root.
        #expect(model.nestedRepository(at: setup.app)?.name == "app")
        #expect(model.nestedRepository(at: setup.landing)?.name == "landing site")
        #expect(model.nestedRepository(at: setup.suite.root) == nil)
        // The Changes tab shows the folder's repository until another is chosen.
        #expect(model.changesRepository?.id == list[0].id)
    }

    @Test func aRepositoryRowShowsItsChangesAndChangesNoRepository() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 3 })
        let before = setup.suite.gitDirectoryDigest()
        try setup.suite.write("SiteIcons.php", "<?php\n", in: setup.app)
        let app = try #require(model.projectRepositories.shownRepositories(of: project).first { $0.name == "app" })
        model.showRepository(app, in: project)
        #expect(model.isChangesPanelShown)
        #expect(model.changesRepository?.id == app.id)
        #expect(await eventually { model.shownGit?.status?.changes.map(\.path) == ["SiteIcons.php"] })
        #expect(model.shownGit?.folder == app.id)
        // The count of the row follows the status the tab read.
        #expect(
            await eventually {
                model.projectRepositories.repository(at: app.id, in: project)?.changes == 1
            })
        // The top bar and the workspace's record keep the folder's own repository.
        #expect(model.workspaceGit?.head == .branch("main"))
        let workspace = try #require(model.workspaceIDs[project].flatMap { model.workspaces[$0] })
        #expect(workspace.worktreeBranch == nil)
        #expect(workspace.gitCommonDirectory.map { GitPaths.same($0, setup.suite.root + "/.git") } ?? true)
        // A diff of the repository inside opens with its paths.
        let change = try #require(model.shownGit?.status?.changes.first)
        model.openDiff(change, in: .untracked)
        #expect(model.documents.diffs[workspace.id]?.key.path == "SiteIcons.php")
        // Back to the folder's repository: the diff of the other one closes.
        let suite = try #require(model.projectRepositories.shownRepositories(of: project).first)
        model.showRepository(suite, in: project)
        #expect(model.documents.diffs[workspace.id] == nil)
        #expect(model.shownGit === model.workspaceGit)
        #expect(await eventually { model.shownGit?.status?.changes.isEmpty == true })
        #expect(setup.suite.gitDirectoryDigest() == before, "Git was changed")
    }

    @Test func countsFollowFilesWrittenOutsideAndAnotherProjectReadsNothing() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        model.projectRepositories.minimumInterval = .zero
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 3 })
        model.showChanges()
        try setup.suite.write("config/routes.php", "<?php\n", in: setup.landing)
        #expect(
            await eventually(.seconds(15)) {
                model.projectRepositories.repository(at: setup.landing, in: project)?.changes == 1
            })
        // Another project shown: the list of this one stays, nothing is read for it.
        let other = try await GitRepoFixture(name: "other")
        defer { other.remove() }
        _ = model.addProject(directory: other.root)
        await model.projectRepositories.settled()
        let reads = model.projectRepositories.reads
        try setup.suite.write("more.php", "<?php\n", in: setup.app)
        try await Task.sleep(for: .seconds(3))
        #expect(model.projectRepositories.reads == reads)
        #expect(model.projectRepositories.shownRepositories(of: project).count == 3)
    }

    // MARK: P3.A The branch popup

    @Test func aBranchIsCheckedOutAfterAskingWhileSessionsRun() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.branchRepositories.count == 3 })
        let app = try #require(model.branchRepositories.first { $0.name == "app" })
        model.showRepository(try #require(model.projectRepositories.repository(at: app.id, in: project)), in: project)
        #expect(model.currentBranchRepository?.id == app.id)
        let list = try await model.branches(of: app).get()
        #expect(list.local.map(\.name) == ["f30a-icons-meta", "f30c-site-icons"])
        #expect(list.recent == ["f30a-icons-meta"])
        // No session: switched at once.
        model.requestCheckout(.branch("f30a-icons-meta"), in: app)
        #expect(model.shell.branchRequest == nil)
        #expect(await eventually { app.location.readHead() == .branch("f30a-icons-meta") })
        #expect(
            await eventually {
                model.projectRepositories.repository(at: app.id, in: project)?.head == .branch("f30a-icons-meta")
            })
        // A session runs in the project's folder, which holds the repository: asked first.
        _ = try model.addResolvedSession(title: "shell", in: project) {
            FixtureLaunch.zsh("silent.sh", in: setup.suite.root, run: $0)
        }
        #expect(await eventually { model.runningSessions(touching: app.id) == 1 })
        model.requestCheckout(.branch("f30c-site-icons"), in: app)
        #expect(model.shell.branchRequest?.kind == .confirmCheckout(.branch("f30c-site-icons"), running: 1))
        #expect(app.location.readHead() == .branch("f30a-icons-meta"), "nothing switched before the answer")
        model.shell.branchRequest = nil
        model.performCheckout(.branch("f30c-site-icons"), in: app)
        #expect(await eventually { app.location.readHead() == .branch("f30c-site-icons") })
        // The top bar keeps the folder's own branch.
        #expect(model.workspaceGit?.head == .branch("main"))
    }

    /// PR 17 review: a chosen repository that left the list does not keep
    /// the Changes tab, and with one repository left no picker could undo it.
    @Test func aChosenRepositoryThatIsGoneGivesTheFoldersOwnBack() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 3 })
        let app = try #require(model.projectRepositories.shownRepositories(of: project).first { $0.name == "app" })
        model.showRepository(app, in: project)
        #expect(await eventually { model.shownGit?.folder == app.id })
        try FileManager.default.removeItem(atPath: setup.app)
        model.projectRepositories.reload(git: model.git)
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 2 })
        #expect(await eventually { model.shownGit === model.workspaceGit })
        let workspace = try #require(model.workspaceIDs[project])
        #expect(model.changesRepositoryByWorkspace[workspace] == nil)
    }

    /// PR 17 review: the choice stays while its repository is there, also
    /// when it is the last one listed or a read left it out.
    @Test func aChosenRepositoryStaysWhileItIsThere() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 3 })
        let app = try #require(model.projectRepositories.shownRepositories(of: project).first { $0.name == "app" })
        model.showRepository(app, in: project)
        #expect(await eventually { model.shownGit?.folder == app.id })
        // The only one left: no list is shown, the repository is still there.
        try FileManager.default.removeItem(atPath: setup.landing)
        try FileManager.default.removeItem(atPath: setup.suite.root + "/.git")
        model.projectRepositories.reload(git: model.git)
        #expect(await eventually { model.projectRepositories.lists[project]?.map(\.id) == [app.id] })
        #expect(model.shownGit?.folder == app.id)
        // Git does not take its `.git` in this read: left out of the list, not gone.
        let git = setup.app + "/.git"
        try FileManager.default.moveItem(atPath: git, toPath: git + ".saved")
        try Data("gitdir: /nowhere\n".utf8).write(to: URL(filePath: git))
        model.projectRepositories.reload(git: model.git)
        #expect(await eventually { model.projectRepositories.lists[project]?.isEmpty == true })
        #expect(model.shownGit?.folder == app.id)
    }

    /// PR 17 review: a new branch from another commit changes the files of
    /// the sessions running there, as a checkout does; the dialog says so.
    @Test func aNewBranchFromAnotherCommitWarnsOfRunningSessions() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        #expect(await eventually { model.branchRepositories.count == 3 })
        let app = try #require(model.branchRepositories.first { $0.name == "app" })
        _ = try model.addResolvedSession(title: "shell", in: setup.project.id) {
            FixtureLaunch.zsh("silent.sh", in: setup.suite.root, run: $0)
        }
        #expect(await eventually { model.runningSessions(touching: app.id) == 1 })
        model.requestNewBranch(from: "f30a-icons-meta", in: app)
        #expect(model.shell.branchRequest?.kind == .newBranch(base: "f30a-icons-meta", running: 1))
        model.requestNewBranch(from: "f30c-site-icons", in: app)
        #expect(model.shell.branchRequest?.kind == .newBranch(base: "f30c-site-icons", running: 0))
        // An agent switched meanwhile; the list's head is behind, the warning is not.
        try await setup.suite.run("switch", "-q", "f30a-icons-meta", in: setup.app)
        model.requestNewBranch(from: "f30c-site-icons", in: app)
        #expect(model.shell.branchRequest?.kind == .newBranch(base: "f30c-site-icons", running: 1))
    }

    @Test func gitsRefusalIsShownAndANewBranchIsSwitchedTo() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        #expect(await eventually { model.branchRepositories.count == 3 })
        let app = try #require(model.branchRepositories.first { $0.name == "app" })
        // A change the other branch would overwrite: Git refuses, nothing moves.
        try setup.suite.write("index.php", "<?php // mine\n", in: setup.app)
        model.performCheckout(.branch("f30a-icons-meta"), in: app)
        #expect(await eventually { model.shell.branchProblem != nil })
        #expect(
            model.shell.branchProblem?.contains("would be overwritten") == true, "\(model.shell.branchProblem ?? "")")
        #expect(app.location.readHead() == .branch("f30c-site-icons"))
        #expect(
            try String(contentsOfFile: setup.app + "/index.php", encoding: .utf8) == "<?php // mine\n",
            "the user's change stays")
        // New Branch… from the current branch keeps the change in the folder.
        model.shell.branchProblem = nil
        model.createBranch(" f31-icons ", from: "f30c-site-icons", in: app)
        #expect(await eventually { app.location.readHead() == .branch("f31-icons") })
        #expect(try String(contentsOfFile: setup.app + "/index.php", encoding: .utf8) == "<?php // mine\n")
        // A name Git does not take is refused.
        model.createBranch("bad..name", from: "f31-icons", in: app)
        #expect(await eventually { model.shell.branchProblem != nil })
        // A remote branch whose local one exists switches to the local one.
        let list = GitBranches(
            branches: [GitBranch(name: "f31-icons", kind: .local), GitBranch(name: "origin/f31-icons", kind: .remote)],
            recent: [])
        #expect(AppModel.checkout(for: list.remote[0], in: list) == .branch("f31-icons"))
        #expect(
            AppModel.checkout(for: GitBranch(name: "origin/new", kind: .remote), in: list) == .remote("origin/new"))
    }

    @Test func aRepositoryRowsMenuIsTheBranchPopupAndSwitchesWhileAnotherProjectIsShown() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 3 })
        let row = try #require(model.projectRepositories.repository(at: setup.app, in: project))
        let app = try #require(model.branchRepository(row, in: project))
        #expect(
            GitPaths.same(app.id, setup.app) && app.index == model.markIndex(of: row, in: project)
                && app.head == .branch("f30c-site-icons"))
        // A right click: that repository's box at the pointer, with the row's actions.
        model.showRepositoryPopup(row, in: project, at: CGPoint(x: 120, y: 640))
        #expect(model.shell.repositoryPopup?.repository == app)
        #expect(model.shell.repositoryPopup?.row == row)
        #expect(model.shell.repositoryPopup?.point == CGPoint(x: 120, y: 640))
        // Branches… on its folder in Files: the top bar's popup with its list open.
        model.showBranches(opening: app.id)
        #expect(model.shell.repositoryPopup == nil)
        #expect(model.shell.isBranchPopupShown && model.shell.branchPopupOpening == app.id)
        model.showRepositoryPopup(row, in: project, at: .zero)
        #expect(!model.shell.isBranchPopupShown)
        // A session runs in this project; another project is shown: still asked first.
        _ = try model.addResolvedSession(title: "shell", in: project) {
            FixtureLaunch.zsh("silent.sh", in: setup.app, run: $0)
        }
        let other = try await GitRepoFixture(name: "other")
        defer { other.remove() }
        _ = model.addProject(directory: other.root)
        #expect(model.currentProjectID != project)
        #expect(await eventually { model.runningSessions(touching: app.id) == 1 })
        model.requestCheckout(.branch("f30a-icons-meta"), in: app)
        #expect(model.shell.repositoryPopup == nil, "the popup closes for the question")
        #expect(model.shell.branchRequest?.kind == .confirmCheckout(.branch("f30a-icons-meta"), running: 1))
        model.shell.branchRequest = nil
        model.performCheckout(.branch("f30a-icons-meta"), in: app)
        #expect(await eventually { app.location.readHead() == .branch("f30a-icons-meta") })
        // The row of the project not shown reads its branch again.
        #expect(
            await eventually {
                model.projectRepositories.repository(at: setup.app, in: project)?.head == .branch("f30a-icons-meta")
            })
    }

    // MARK: The tree: a repository and its worktrees (the user, 2026-10-28)

    /// One folder in two projects' trees (worktrees of one repository) has a
    /// row in each and under each parent: the rows are keyed by both (the
    /// user, 2026-10-28: a row was drawn at the wrong depth, others not at all).
    @Test func oneFolderInSeveralTreesHasARowInEach() {
        let repository = ProjectRepository(id: "/r/combined", name: "combined", index: 0, holdsProjectFolder: true)
        let first = TreeItem.keyed([repository], under: "project 1")
        let second = TreeItem.keyed([repository], under: "project 2")
        let nested = TreeItem.keyed([repository], under: first[0].id)
        let ids = (first + second + nested).map(\.id)
        #expect(Set(ids).count == 3)
        #expect(!ids.contains(repository.id))
        #expect((first + second + nested).allSatisfy { $0.value == repository })
    }

    @Test func eachRepositoryHoldsItsWorktreesAndTheirGitActionsRunInIt() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        let suite = setup.suite
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 3 })
        // A worktree of the inside repository, elsewhere; one of the folder's
        // own repository inside the folder (ignored by it) and one elsewhere.
        let appWorktree = suite.sibling("app f31")
        try await suite.run("worktree", "add", "-q", "-b", "f31-icons", appWorktree, in: setup.app)
        try suite.write(".gitignore", "app/\nlanding site/\nwt/\n")
        try await suite.commitAll()
        let inside = LocalFileWorkspace.join(suite.root, "wt/f32")
        try await suite.run("worktree", "add", "-q", "-b", "f32-inside", inside)
        let outside = suite.sibling("suite f33")
        try await suite.run("worktree", "add", "-q", "-b", "f33-outside", outside)
        model.projectRepositories.reload(git: model.git)
        let projectRecord = try #require(model.projects.project(project))
        model.worktreeLists.reload(projectRecord, git: model.git)
        #expect(
            await eventually {
                model.projectRepositories.repository(at: setup.app, in: project)?.worktrees.count == 1
                    && model.worktreeEntries(of: project).count == 3
            })
        // The worktree inside the folder is no repository row of its own.
        let list = model.projectRepositories.shownRepositories(of: project)
        #expect(list.map(\.name) == ["suite é", "app", "landing site"])
        // As the IDE: Git's work trees elsewhere are not listed under a
        // repository's row until made or opened in this project.
        #expect(list.allSatisfy { model.worktreeEntries(of: $0, in: project).isEmpty })
        // Opened here: one of the folder's repository and one of the inside one.
        guard case .success = await model.attachWorktree(at: outside, to: projectRecord),
            case .success(let attached) = await model.attachWorktree(
                at: appWorktree, to: projectRecord, repository: list[1].id)
        else {
            Issue.record("not attached")
            return
        }
        let root = model.worktreeEntries(of: list[0], in: project)
        #expect(root.map(\.name) == ["f33-outside"])
        #expect(root.allSatisfy { $0.repository == nil })
        // The inside repository: its own worktree, its Git actions in it.
        let app = model.worktreeEntries(of: list[1], in: project)
        #expect(app.map(\.name) == ["f31-icons"])
        #expect(app.first.map { GitPaths.same($0.id, appWorktree) } == true)
        #expect(app.first?.repository == list[1].id)
        #expect(app.first?.workspace == attached.id)
        #expect(model.worktreeEntries(of: list[2], in: project).isEmpty)
        // Chosen: shown; not in the folder's tree.
        let entry = try #require(app.first)
        model.show(entry, in: project)
        #expect(await eventually { model.currentWorkspaceID == attached.id })
        #expect(model.worktreeEntries(of: project).allSatisfy { !GitPaths.same($0.id, appWorktree) })
        // Removed with `git worktree remove` in the inside repository.
        model.selectProject(project)
        let target = WorktreeTarget(
            project: project, entry: try #require(model.worktreeEntries(of: list[1], in: project).first))
        #expect(await model.removeWorktree(target) == nil)
        #expect(!FileManager.default.fileExists(atPath: appWorktree))
        #expect(
            await eventually {
                model.projectRepositories.repository(at: setup.app, in: project)?.worktrees.isEmpty == true
            })
        #expect(
            try await suite.run("branch", "--list", "f31-icons", in: setup.app).contains("f31-icons"),
            "the branch stays")
    }

    @Test func theMainFolderOfAProjectAddedAtALinkedWorktreeIsSelectedWhenShown() async throws {
        // As the user's airadar: the project's folder is a linked worktree of a
        // repository whose main folder is elsewhere, and holds a repository.
        let combined = try await GitRepoFixture(name: "combined")
        defer { combined.remove() }
        try combined.write(".gitignore", "app/\n")
        try combined.write("README.md", "# Combined\n")
        try await combined.commitAll()
        let folder = combined.sibling("airadar")
        try await combined.run("worktree", "add", "-q", "--detach", folder)
        let app = LocalFileWorkspace.join(folder, "app")
        try FileManager.default.createDirectory(atPath: app, withIntermediateDirectories: true)
        try await combined.run("init", "-q", "-b", "f30c", in: app)
        try combined.write("index.php", "<?php\n", in: app)
        try await combined.run("add", "-A", in: app)
        try await combined.run("commit", "-q", "-m", "app", in: app)
        let model = AppModel(gitTool: combined.tool)
        defer { model.fileWatcher?.stop() }
        await model.loadProjects()
        let project = model.addProject(directory: folder).id
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project).count == 2 })
        let root = try #require(model.projectRepositories.shownRepositories(of: project).first)
        // Not listed until opened in the project (as the IDE); opened, it is.
        #expect(await eventually { model.worktreeEntries(of: project).count == 2 })
        #expect(model.worktreeEntries(of: root, in: project).isEmpty)
        let record = try #require(model.projects.project(project))
        guard case .success(let attached) = await model.attachWorktree(at: combined.root, to: record) else {
            Issue.record("not attached")
            return
        }
        let main = try #require(model.worktreeEntries(of: root, in: project).first)
        #expect(main.isMain && GitPaths.same(main.id, combined.root))
        // Chosen: shown, and its row is the one selected.
        model.show(main, in: project)
        #expect(await eventually { model.currentWorkspaceID == attached.id })
        #expect(
            await eventually { model.worktreeEntries(of: root, in: project).first?.workspace == attached.id },
            "the row's workspace: \(String(describing: model.worktreeEntries(of: root, in: project).first?.workspace)), shown \(String(describing: model.currentWorkspaceID))"
        )
        // A session started there keeps it selected.
        _ = try model.addResolvedSession(title: "shell", in: project, workspace: attached.id) {
            FixtureLaunch.zsh("silent.sh", in: combined.root, run: $0)
        }
        #expect(model.currentWorkspaceID == attached.id)
        #expect(model.worktreeEntries(of: root, in: project).first?.workspace == model.currentWorkspaceID)
        #expect(model.isShown(try #require(model.worktreeEntries(of: root, in: project).first), in: project))
        // Another record of the same folder, its path written another way (an
        // older attach): the session shown there selects the row all the same.
        let other = Workspace(
            id: WorkspaceID(UUID()), projectID: project, kind: .worktree, workingDirectory: combined.root + "/",
            gitCommonDirectory: attached.gitCommonDirectory, worktreeBranch: "main")
        model.workspaces[other.id] = other
        let older = try model.addResolvedSession(title: "older", in: project, workspace: other.id) {
            FixtureLaunch.zsh("silent.sh", in: combined.root, run: $0)
        }
        model.activate(older)
        #expect(model.currentWorkspaceID == other.id)
        let row = try #require(model.worktreeEntries(of: root, in: project).first)
        #expect(row.workspace != other.id)
        #expect(model.isShown(row, in: project))
        // The project's own folder shown: the row is not selected.
        model.switchEnvironment(to: try #require(model.workspaceIDs[project]), in: project)
        #expect(!model.isShown(row, in: project))
        // A main folder elsewhere can be hidden from its menu, as a worktree.
        model.sidebarVisibility.setHidden(worktree: row.id, in: project, true)
        #expect(model.worktreeEntries(of: root, in: project).isEmpty)
        model.sidebarVisibility.setHidden(worktree: row.id, in: project, false)
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
    }

    // MARK: P4.A Colour in the marks

    @Test func aProjectKeepsItsColourAndTheChoiceIsKept() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "colours-\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: url) }
        let first = ProjectID(try #require(UUID(uuidString: "6B1D3F0E-1C2B-4A5D-9E8F-0123456789AB")))
        let colors = ProjectColors(store: FilePreferenceStore(url: url))
        let automatic = ProjectColors.automatic(for: first)
        #expect((0..<8).contains(automatic))
        #expect(colors.index(of: first) == automatic, "the same in every launch, whatever the order")
        #expect(!colors.isChosen(first))
        colors.setIndex(10, for: first)
        #expect(colors.index(of: first) == 2)
        #expect(ProjectColors(store: FilePreferenceStore(url: url)).index(of: first) == 2, "kept for the next launch")
        colors.setIndex(nil, for: first)
        #expect(ProjectColors(store: FilePreferenceStore(url: url)).index(of: first) == automatic)
        #expect(ProjectColors.names.count == DesignTokens.markColors.count)
    }

    @Test func filesAndAgentsTakeTheirMarkColours() {
        #expect(DesignTokens.fileTypeColor(of: "SiteIcons.php").name == "mark7")
        #expect(DesignTokens.fileTypeColor(of: "vite.config.TS").name == "mark6")
        #expect(DesignTokens.fileTypeColor(of: "composer.json").name == "mark2")
        #expect(DesignTokens.fileTypeColor(of: "task.sh").name == "mark5")
        #expect(DesignTokens.fileTypeColor(of: "Makefile").name == "textMuted")
        #expect(DesignTokens.markColor(9).name == "mark2")
        #expect(DesignTokens.markColor(-1).name == "mark8")
        #expect(SessionProvider.claude.markColor.name == "mark2")
        #expect(SessionProvider.codex.markColor.name == "mark5")
        #expect(SessionProvider.shell.markColor.name == "mark4")
    }
}
