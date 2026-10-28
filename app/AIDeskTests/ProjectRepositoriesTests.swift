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
}
