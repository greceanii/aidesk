import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// F25 (the user, 2026-11-05): at launch the project list did not show a
/// project's worktrees until the project was clicked, and a folded tree
/// opened again after a restart. Now every project's worktrees are known at
/// launch — Git runs only for a repository whose records have a linked
/// worktree, never for one without — they follow changes made outside
/// AIDesk without a click, and a folded tree stays folded in the store.
@MainActor
@Suite(.serialized)
struct WorktreeLaunchTests {
    private struct Setup {
        let shop: GitRepoFixture
        let plain: GitRepoFixture
        let none: URL
        let database: URL

        func remove() {
            shop.remove()
            plain.remove()
            try? FileManager.default.removeItem(at: none)
            try? FileManager.default.removeItem(at: database.deletingLastPathComponent())
        }
    }

    /// A repository with two worktrees made outside AIDesk, one without,
    /// and a folder in no repository; the last one added is shown.
    private func setUp() async throws -> Setup {
        let shop = try await GitRepoFixture(name: "f25 shop")
        try shop.write("README.md", "# Shop\n")
        try await shop.commitAll()
        try await shop.run("worktree", "add", "-q", "-b", "fix", shop.sibling("shop.worktrees/fix"))
        try await shop.run("worktree", "add", "-q", "-b", "review", shop.sibling("shop.worktrees/review"))
        let plain = try await GitRepoFixture(name: "f25 plain")
        try plain.write("README.md", "# Plain\n")
        try await plain.commitAll()
        let none = try FixturePaths.makeTemporaryDirectory(named: "f25-none")
        let database = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-tests-\(UUID())-f25/metadata.sqlite")
        return Setup(shop: shop, plain: plain, none: none, database: database)
    }

    /// The last project opened is shown at launch; the clock keeps the order exact.
    private let clock = TestClock()

    private func launch(_ setup: Setup) throws -> AppModel {
        AppModel(store: try SQLiteSessionStore(url: setup.database), time: clock, gitTool: setup.shop.tool)
    }

    private func add(_ folder: String, to model: AppModel) -> ProjectID {
        clock.advance(by: .seconds(1))
        return model.addProject(directory: folder).id
    }

    private func close(_ model: AppModel) async {
        await model.projects.flush()
        await model.persistence.flush()
    }

    @Test func everyProjectsWorktreesAreKnownAtLaunchWithoutAClick() async throws {
        let setup = try await setUp()
        defer { setup.remove() }
        let first = try launch(setup)
        await first.loadProjects()
        let shop = add(setup.shop.root, to: first)
        _ = add(setup.none.path, to: first)
        let plain = add(setup.plain.root, to: first)
        await close(first)

        // Launched again with "plain" shown: the tree of "shop" is there with no click.
        let model = try launch(setup)
        await model.loadProjects()
        #expect(model.selectedProjectID == plain)
        #expect(
            await eventually { model.worktreeEntries(of: shop).map(\.name) == ["main", "fix", "review"] },
            "\(model.worktreeEntries(of: shop).map(\.name))")
        // Git listed "shop" once (it has worktrees) and the shown "plain" once; the folder in no repository, nothing.
        try await Task.sleep(for: .milliseconds(500))
        #expect(model.worktreeLists.surveyReads == 1)
        #expect(model.gitCommands.bySubcommand["worktree"] == 2)

        // `git worktree add` in a terminal reaches the project not shown.
        try await setup.shop.run("worktree", "add", "-q", "-b", "docs", setup.shop.sibling("shop.worktrees/docs"))
        #expect(
            await eventually { model.worktreeEntries(of: shop).map(\.name).contains("docs") },
            "\(model.worktreeEntries(of: shop).map(\.name))")
        // A change in a repository without worktrees runs no Git for it.
        let reads = model.worktreeLists.surveyReads
        model.selectProject(shop)
        try await setup.plain.run("switch", "-q", "-c", "other")
        try await Task.sleep(for: .milliseconds(1200))
        #expect(model.worktreeLists.surveyReads == reads)
        await close(model)
    }

    @Test func aFoldedTreeStaysFoldedAfterARestart() async throws {
        let setup = try await setUp()
        defer { setup.remove() }
        let first = try launch(setup)
        await first.loadProjects()
        let shop = add(setup.shop.root, to: first)
        let plain = add(setup.plain.root, to: first)
        #expect(!first.isFolded(shop))
        first.toggleFolded(shop)
        first.toggleFolded(plain, repository: setup.plain.root)
        #expect(first.isFolded(shop))
        await close(first)

        let second = try launch(setup)
        await second.loadProjects()
        #expect(second.isFolded(shop))
        #expect(second.isFolded(plain, repository: setup.plain.root))
        #expect(!second.isFolded(plain))
        // Opened again, it stays open; a removed project's folds are forgotten.
        second.toggleFolded(shop)
        #expect(second.removeProject(plain))
        await close(second)

        let third = try launch(setup)
        await third.loadProjects()
        #expect(third.foldedTrees.isEmpty)
        await close(third)
    }
}
