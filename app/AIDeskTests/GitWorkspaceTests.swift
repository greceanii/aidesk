import AIDeskCore
import AIDeskSyntax
import Foundation
import Testing

@testable import AIDesk

/// Phase 07 through the app's model, on temporary repositories only: a
/// shared folder and two worktrees are three environments the header, the
/// tree, the editor, the session's folder and the diff agree on; worktrees
/// are attached and created safely; a worktree deleted outside the app is
/// unavailable and nothing moves elsewhere; Git runs only for the shown
/// workspace and only while its changes are looked at.
@MainActor
@Suite(.serialized)
struct GitWorkspaceTests {
    /// A repository with one commit, two linked worktrees and a project on
    /// its main work tree with one shell session in the shared folder.
    private struct Setup {
        let model: AppModel
        let repo: GitRepoFixture
        let project: Project
        let shared: SessionItem
        let first: String
        let second: String
    }

    private func setUp() async throws -> Setup {
        let repo = try await GitRepoFixture(name: "shop é")
        try repo.write("src/a.php", "<?php\necho 'a';\n")
        try repo.write("src/b.php", "<?php\necho 'b';\n")
        try repo.write("README.md", "# Shop\n")
        try await repo.commitAll()
        let first = repo.sibling("shop.worktrees/fix cart ü")
        let second = repo.sibling("shop.worktrees/review")
        try await repo.run("worktree", "add", "-q", "-b", "fix/cart", first)
        try await repo.run("worktree", "add", "-q", "-b", "review", second)
        let model = AppModel(gitTool: repo.tool)
        await model.loadProjects()
        let project = model.addProject(directory: repo.root)
        let shared = try model.addResolvedSession(title: "shared", in: project.id) {
            FixtureLaunch.zsh("silent.sh", in: repo.root, run: $0)
        }
        return Setup(model: model, repo: repo, project: project, shared: shared, first: first, second: second)
    }

    private func cleanUp(_ setup: Setup) async {
        setup.model.fileWatcher?.stop()
        await setup.model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        setup.repo.remove()
    }

    private func session(in workspace: Workspace, _ setup: Setup) throws -> SessionItem {
        try setup.model.addResolvedSession(
            title: "in \(workspace.workingDirectory)", in: setup.project.id,
            workspace: workspace.id
        ) { FixtureLaunch.zsh("silent.sh", in: workspace.workingDirectory, run: $0) }
    }

    private func attach(_ path: String, _ setup: Setup) async throws -> Workspace {
        try await setup.model.attachWorktree(at: path, to: setup.project).get()
    }

    /// The status of the shown workspace, once read.
    private func shownStatus(_ model: AppModel) async -> GitStatus? {
        _ = await eventually { model.shownGit?.status != nil && model.shownGit?.isRefreshing == false }
        await model.shownGit?.settled()
        return model.shownGit?.status
    }

    // MARK: 07.3, 07.8 One environment everywhere

    @Test func aSharedFolderAndTwoWorktreesAreThreeEnvironments() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let first = try await attach(setup.first, setup)
        let second = try await attach(setup.second, setup)
        #expect(first.kind == .worktree && second.kind == .worktree)
        #expect(first.worktreeBranch == "fix/cart" && second.worktreeBranch == "review")
        #expect(first.gitCommonDirectory == GitPaths.canonical(setup.repo.root + "/.git"))
        #expect(Set(model.worktrees(of: setup.project.id).map(\.id)) == [first.id, second.id])
        // Attaching again is the same workspace.
        #expect(try await attach(setup.first, setup).id == first.id)

        try setup.repo.write("src/a.php", "<?php\necho 'shared';\n")
        try setup.repo.write("src/a.php", "<?php\necho 'first';\n", in: setup.first)
        try setup.repo.write("notes ü.txt", "second\n", in: setup.second)
        let inFirst = try session(in: first, setup)
        let inSecond = try session(in: second, setup)
        model.showChanges()

        let expectations: [(SessionItem, String, Workspace.Kind, String, String)] = [
            (setup.shared, setup.repo.root, .shared, "src/a.php", "main"),
            (inFirst, setup.first, .worktree, "src/a.php", "fix/cart"),
            (inSecond, setup.second, .worktree, "notes ü.txt", "review"),
        ]
        for (item, folder, kind, changed, branch) in expectations {
            model.activate(item)
            let canonical = LocalFileWorkspace.canonicalPath(folder)
            // The header, the tree and the terminal's folder are the session's environment.
            #expect(model.files?.workspace == item.session.workspaceID)
            #expect(model.files?.root == canonical)
            #expect(model.files?.kind == kind)
            #expect(model.fileTree?.root == canonical)
            #expect(LocalFileWorkspace.canonicalPath(item.workingDirectory) == canonical)
            let status = try #require(await shownStatus(model))
            #expect(status.head == .branch(branch))
            #expect(model.shownGit?.head == .branch(branch))
            #expect(status.changes.map(\.path) == [changed], "\(folder): \(status.changes.map(\.path))")
            // The diff is this environment's.
            let change = try #require(status.changes.first)
            let group: GitChangeGroup = change.isUntracked ? .untracked : .unstaged
            model.openDiff(change, in: group)
            let diff = try #require(model.documents.selectedDiff(of: item.session.workspaceID))
            #expect(diff.location.topLevel == GitPaths.canonical(folder))
            #expect(await eventually { if case .rows = diff.content { true } else { false } })
            if case .rows(let rows) = diff.content {
                let added = rows.rows.filter { $0.kind == .added }.map(\.text)
                #expect(added.count == 1)
                #expect(
                    added.first.map {
                        $0.contains(folder == setup.second ? "second" : folder == setup.first ? "first" : "shared")
                    } == true)
            }
        }
        #expect(model.environmentName(of: first.id) == "Worktree · fix cart ü")
        #expect(model.worktreeName(of: second.id) == "review review")
    }

    /// An unsaved buffer stays with its workspace and file: another
    /// environment with the same relative path has its own (07.8).
    @Test func dirtyBuffersStayWithTheirWorkspace() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        // Unsaved on purpose: save as you type (phase 10) would write it on the switch.
        model.editorSettings.setAutosave(false)
        let first = try await attach(setup.first, setup)
        let inFirst = try session(in: first, setup)
        model.activate(inFirst)
        let document = try #require(model.openFile(LocalFileWorkspace.join(setup.first, "src/a.php")))
        #expect(await eventually { document.content == .text })
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "// mine\n")
        #expect(await eventually { document.isDirty })
        model.activate(setup.shared)
        #expect(model.files?.workspace == setup.shared.session.workspaceID)
        let sharedTabs = model.documents.tabs(of: model.files?.workspace)
        #expect(sharedTabs.isEmpty)
        let shared = try #require(model.openFile(LocalFileWorkspace.join(setup.repo.root, "src/a.php")))
        #expect(shared !== document)
        #expect(await eventually { shared.content == .text })
        #expect(!shared.storage.string.contains("// mine"))
        #expect(document.isDirty && document.key.workspace == first.id)
        let unsaved = model.unsavedDocuments(of: setup.project.id).map(\.key)
        #expect(unsaved == [document.key])
    }

    // MARK: 07.4, 07.5 Create and attach

    @Test func aWorktreeIsCreatedAtAPathWithSpacesAndUnicode() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let path = setup.repo.sibling("shop.worktrees/neu ünï 名")
        let refusals = try #require(
            await model.worktreeRefusals(
                WorktreeCreation(path: path, branch: .new(name: "neu/ünï", base: "main")), for: setup.project))
        #expect(refusals.isEmpty)
        let workspace = try await model.createWorktree(
            WorktreeCreation(path: path, branch: .new(name: "neu/ünï", base: "main")), for: setup.project
        ).get()
        #expect(workspace.kind == .worktree)
        #expect(workspace.workingDirectory == GitPaths.canonical(path))
        #expect(workspace.worktreeBranch == "neu/ünï")
        #expect(FileManager.default.fileExists(atPath: path + "/src/a.php"))
        let item = try session(in: workspace, setup)
        model.activate(item)
        #expect(model.files?.root == LocalFileWorkspace.canonicalPath(path))
        // Saved with the sessions.
        await model.persistence.flush()
        let saved = try await model.persistence.store.workspaces(of: setup.project.id)
        #expect(saved.contains { $0.id == workspace.id && $0.kind == .worktree && $0.worktreeBranch == "neu/ünï" })
    }

    @Test func refusedRequestsCreateNothingAndForceNothing() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let before = setup.repo.gitDirectoryDigest()
        let occupied = WorktreeCreation(path: setup.repo.sibling("n1"), branch: .existing("fix/cart"))
        let result = await model.createWorktree(occupied, for: setup.project)
        #expect(
            result.failure
                == .refused([.branchCheckedOut(branch: "fix/cart", path: GitPaths.canonical(setup.first))]))
        let collision = WorktreeCreation(path: setup.second, branch: .new(name: "x", base: "main"))
        guard case .failure(.refused(let refusals)) = await model.createWorktree(collision, for: setup.project) else {
            Issue.record("a collision was not refused")
            return
        }
        #expect(refusals.contains(.pathNotEmpty(setup.second)))
        #expect(refusals.contains(.pathRegistered(setup.second)))
        #expect(model.worktrees(of: setup.project.id).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: setup.repo.sibling("n1")))
        #expect(setup.repo.gitDirectoryDigest() == before)
    }

    @Test func attachingRefusesAnotherRepositoryAFolderInsideAndTheProjectFolder() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let other = try await GitRepoFixture(name: "other")
        defer { other.remove() }
        let model = setup.model
        #expect(
            await model.attachWorktree(at: other.root, to: setup.project).failure
                == .message(WorktreeAttachRefusal.otherRepository.description))
        #expect(
            await model.attachWorktree(at: setup.first + "/src", to: setup.project).failure
                == .message(WorktreeAttachRefusal.notTheWorktreeRoot(GitPaths.canonical(setup.first)).description))
        #expect(
            await model.attachWorktree(at: setup.repo.root, to: setup.project).failure
                == .message(WorktreeAttachRefusal.isTheProjectFolder.description))
        let plain = setup.repo.sibling("plain")
        try FileManager.default.createDirectory(atPath: plain, withIntermediateDirectories: true)
        #expect(
            await model.attachWorktree(at: plain, to: setup.project).failure
                == .message(WorktreeAttachRefusal.notInGit.description))
        #expect(model.worktrees(of: setup.project.id).isEmpty)
    }

    // MARK: Phase 15 The worktree tree

    /// The projects island's tree lists every worktree of the repository,
    /// also those made outside AIDesk; a new one appears when Git's
    /// `worktrees` folder changes; reading attaches nothing.
    @Test func theTreeListsEveryWorktreeAlsoMadeOutsideAIDesk() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.worktreeEntries(of: project).count == 3 })
        var entries = model.worktreeEntries(of: project)
        #expect(entries.map(\.name) == ["main", "fix/cart", "review"])
        #expect(entries.first?.isMain == true)
        #expect(entries.first?.workspace == setup.shared.session.workspaceID)
        // Listed, not attached: no workspace, no session, nothing in the "+ Session" menu.
        #expect(entries.dropFirst().allSatisfy { $0.workspace == nil })
        #expect(model.worktrees(of: project).isEmpty)
        #expect(model.sessions(of: entries[0], in: project).map(\.id) == [setup.shared.id])

        // Attached and with a session, the row counts it; choosing the row shows it.
        let first = try await attach(setup.first, setup)
        let inFirst = try session(in: first, setup)
        #expect(await eventually { model.worktreeEntries(of: project)[1].workspace == first.id })
        entries = model.worktreeEntries(of: project)
        #expect(model.sessions(of: entries[1], in: project).map(\.id) == [inFirst.id])
        model.activate(setup.shared)
        model.show(entries[1], in: project)
        #expect(model.activeSession?.id == inFirst.id)
        model.show(entries[0], in: project)
        #expect(model.activeSession?.id == setup.shared.id)

        // `git worktree add` in a terminal: the tree follows without a click.
        let third = setup.repo.sibling("shop.worktrees/docs")
        try await setup.repo.run("worktree", "add", "-q", "-b", "docs", third)
        #expect(await eventually { model.worktreeEntries(of: project).map(\.name).contains("docs") })
        #expect(model.worktrees(of: project).map(\.id) == [first.id], "nothing attached by listing")

        // A worktree whose folder was deleted is listed as missing; nothing is pruned.
        try FileManager.default.removeItem(atPath: setup.second)
        model.worktreeLists.reload(setup.project, git: model.git)
        #expect(
            await eventually { model.worktreeEntries(of: project).first { $0.name == "review" }?.isMissing == true })
        #expect(try await setup.repo.run("worktree", "list", "--porcelain").contains("prunable"))
    }

    /// Gate 3 (the user, 2026-10-22): choosing a worktree row switches the
    /// window to it — attached on the way if made outside AIDesk, nothing
    /// started, Git unchanged; the project row stays marked; ⌘T and the
    /// empty pane start in it.
    @Test func choosingATreeRowSwitchesToItsEnvironment() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.worktreeEntries(of: project).count == 3 })
        let before = setup.repo.gitDirectoryDigest()
        let review = try #require(model.worktreeEntries(of: project).first { $0.name == "review" })
        model.show(review, in: project)
        #expect(await eventually { model.worktrees(of: project).count == 1 }, "attached on the way")
        let attached = try #require(model.worktrees(of: project).first)
        #expect(await eventually { model.files?.workspace == attached.id })
        #expect(model.activeSession == nil, "nothing started, no other environment's session shown")
        #expect(model.chosenEnvironment(of: project)?.id == attached.id)
        #expect(model.currentWorkspaceID == attached.id)
        #expect(model.runsStarted == 1)
        #expect(setup.repo.gitDirectoryDigest() == before, "Git was changed")
        // A session started now is in the worktree.
        let started = try #require(model.newSession(.shell, workspace: model.currentWorkspaceID))
        #expect(started.session.workspaceID == attached.id)
        // The main folder's row shows its session again.
        let main = try #require(model.worktreeEntries(of: project).first { $0.isMain })
        model.show(main, in: project)
        #expect(model.activeSession?.id == setup.shared.id)
        #expect(model.files?.workspace == setup.shared.session.workspaceID)
    }

    /// Gate 3 (the user, 2026-10-22): the worktree menu. Hide leaves the
    /// tree and comes back with "Show Hidden Worktrees"; a new branch from a
    /// row is created and switched to in its folder; Remove Worktree waits
    /// for a running session, then `git worktree remove` deletes the clean
    /// worktree, archives its sessions and the row leaves the tree, while a
    /// worktree with changes is refused by Git and stays.
    @Test func theWorktreeMenuHidesBranchesAndRemoves() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.worktreeEntries(of: project).count == 3 })
        func entry(_ name: String) -> WorktreeEntry? { model.worktreeEntries(of: project).first { $0.name == name } }

        // Hide and show again.
        let review = try #require(entry("review"))
        model.sidebarVisibility.setHidden(worktree: review.id, in: project, true)
        #expect(entry("review") == nil)
        #expect(model.hiddenWorktreeCount(of: project) == 1, "the project row shows the hidden one")
        model.sidebarVisibility.showsHiddenWorktrees.insert(project)
        #expect(entry("review") != nil)
        model.sidebarVisibility.showsHiddenWorktrees.remove(project)
        model.sidebarVisibility.setHidden(worktree: review.id, in: project, false)

        // A new branch from "review", switched to in its folder.
        let problem = await model.createBranch(
            "review-next", from: WorktreeTarget(project: project, entry: review), switching: true)
        #expect(problem == nil, "\(problem ?? "")")
        #expect(await eventually { entry("review-next") != nil }, "\(model.worktreeEntries(of: project).map(\.name))")

        // Remove: refused while its session runs, then done.
        let first = try await attach(setup.first, setup)
        let inFirst = try session(in: first, setup)
        #expect(await eventually { entry("fix/cart")?.workspace == first.id })
        let target = WorktreeTarget(project: project, entry: try #require(entry("fix/cart")))
        #expect(model.removalBlocker(of: target) != nil, "a running session blocks the removal")
        #expect(await model.removeWorktree(target) != nil)
        #expect(FileManager.default.fileExists(atPath: setup.first))
        _ = await model.runtime.stop(
            inFirst.run, mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        #expect(await eventually { !inFirst.isLive })
        // While Git removes it, its row says so.
        // The folder is marked before the first wait for Git, so one turn of
        // the main actor shows it; polling can miss a removal faster than a poll.
        let removal = Task { await model.removeWorktree(target) }
        var marked = false
        for _ in 0..<50 where !marked {
            await Task.yield()
            marked = model.worktreeLists.removing.contains(target.entry.id)
        }
        #expect(marked)
        #expect(await removal.value == nil)
        #expect(model.worktreeLists.removing.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: setup.first))
        #expect(inFirst.visibility == .archived, "its session is archived and keeps its history")
        #expect(await eventually { entry("fix/cart") == nil })
        #expect(try await setup.repo.run("branch", "--list", "fix/cart").contains("fix/cart"), "the branch stays")

        // A worktree with changes is refused by Git and stays.
        try setup.repo.write("notes.txt", "draft\n", in: setup.second)
        let changed = WorktreeTarget(project: project, entry: try #require(entry("review-next")))
        #expect(await model.removeWorktree(changed) != nil)
        #expect(FileManager.default.fileExists(atPath: setup.second + "/notes.txt"))
    }

    /// Another project shown: the first one's list is kept, and follows its
    /// repository through the background survey, not the shown read (F25).
    @Test func aProjectNotShownFollowsItsRecordsInTheBackground() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        #expect(await eventually { model.worktreeEntries(of: setup.project.id).count == 3 })
        let other = try FixturePaths.makeTemporaryDirectory(named: "plain")
        defer { try? FileManager.default.removeItem(at: other) }
        _ = model.addProject(directory: other.path)
        #expect(await eventually { model.worktreeLists.reads == 2 })
        let reads = model.worktreeLists.reads
        try await setup.repo.run("worktree", "add", "-q", "-b", "docs", setup.repo.sibling("shop.worktrees/docs"))
        #expect(await eventually { model.worktreeEntries(of: setup.project.id).count == 4 })
        #expect(model.worktreeLists.reads == reads, "the shown read is the other project's")
        #expect(model.worktreeLists.surveyReads == 1)
    }

    // MARK: Phase 15 The worktree tree, after the review of PR 14

    /// A branch switched in a terminal reaches the row, and a branch made
    /// from a row that still showed the old one is refused, not made from it.
    @Test func aBranchSwitchedInATerminalReachesTheRow() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        #expect(await eventually { model.worktreeEntries(of: project).count == 3 })
        let stale = try #require(model.worktreeEntries(of: project).first { $0.name == "review" })
        try await setup.repo.run("switch", "-q", "-c", "renamed", in: setup.second)
        #expect(
            await eventually { model.worktreeEntries(of: project).contains { $0.branch == "renamed" } },
            "\(model.worktreeEntries(of: project).map(\.name))")
        let problem = await model.createBranch(
            "from-stale", from: WorktreeTarget(project: project, entry: stale), switching: true)
        #expect(problem != nil)
        #expect(try await setup.repo.run("branch", "--list", "from-stale").isEmpty, "nothing was created")
    }

    /// The watch follows Git's `worktrees` folder as it comes and goes: the
    /// first worktree, a second, the last one removed, and a new one after.
    @Test func theWatchFollowsTheWorktreesFolderComingAndGoing() async throws {
        let repo = try await GitRepoFixture(name: "watch")
        defer { repo.remove() }
        try repo.write("README.md", "# Watch\n")
        try await repo.commitAll()
        let model = AppModel(gitTool: repo.tool)
        defer { model.fileWatcher?.stop() }
        await model.loadProjects()
        let project = model.addProject(directory: repo.root).id
        #expect(await eventually { model.worktreeLists.reads > 0 })
        func names() -> [String] { model.worktreeEntries(of: project).map(\.name) }
        try await repo.run("worktree", "add", "-q", "-b", "first", repo.sibling("first"))
        #expect(await eventually { names().contains("first") })
        try await repo.run("worktree", "add", "-q", "-b", "second", repo.sibling("second"))
        #expect(await eventually { names().contains("second") }, "\(names())")
        try await repo.run("worktree", "remove", repo.sibling("first"))
        try await repo.run("worktree", "remove", repo.sibling("second"))
        #expect(await eventually { names().isEmpty }, "\(names())")
        try await repo.run("worktree", "add", "-q", "-b", "third", repo.sibling("third"))
        #expect(await eventually { names().contains("third") }, "\(names())")
    }

    /// A reload right after the project is shown (a worktree attached) does
    /// not leave the project unwatched.
    @Test func aReloadRightAfterShowingStillWatches() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        model.worktreeLists.reload(setup.project, git: model.git)
        #expect(await eventually { model.worktreeEntries(of: project).count == 3 })
        try await setup.repo.run("worktree", "add", "-q", "-b", "docs", setup.repo.sibling("shop.worktrees/docs"))
        #expect(await eventually { model.worktreeEntries(of: project).contains { $0.name == "docs" } })
    }

    /// A project added at a linked worktree: its own row is that folder,
    /// with its sessions, and cannot be removed; the repository's main
    /// folder is a row of its own that shows that folder.
    @Test func aProjectAtALinkedWorktreeKnowsItsOwnFolder() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let linked = model.addProject(directory: setup.first)
        let inLinked = try model.addResolvedSession(title: "linked", in: linked.id) {
            FixtureLaunch.zsh("silent.sh", in: setup.first, run: $0)
        }
        model.selectProject(linked.id)
        #expect(await eventually { model.worktreeEntries(of: linked.id).count == 3 })
        let entries = model.worktreeEntries(of: linked.id)
        let own = try #require(entries.first { $0.isProjectFolder })
        #expect(GitPaths.same(own.id, GitPaths.canonical(setup.first)))
        #expect(!own.isMain && !own.isWorktree)
        #expect(model.sessions(of: own, in: linked.id).map(\.id) == [inLinked.id])
        #expect(model.removalBlocker(of: WorktreeTarget(project: linked.id, entry: own)) != nil)
        let main = try #require(entries.first { $0.isMain })
        #expect(main.workspace == nil, "the main folder is not the project's shared folder")
        model.show(main, in: linked.id)
        #expect(await eventually { GitPaths.same(model.files?.root ?? "", main.id) })
        #expect(model.files?.workspace != model.workspaceIDs[linked.id])
    }

    /// A worktree is removed from one project's tree while another project
    /// added at it runs a session there: refused, the folder stays.
    @Test func removalLooksAtEveryProjectInTheFolder() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        let linked = model.addProject(directory: setup.second)
        _ = try model.addResolvedSession(title: "linked", in: linked.id) {
            FixtureLaunch.zsh("silent.sh", in: setup.second, run: $0)
        }
        model.selectProject(project)
        #expect(await eventually { model.worktreeEntries(of: project).count == 3 })
        let review = try #require(model.worktreeEntries(of: project).first { $0.name == "review" })
        let target = WorktreeTarget(project: project, entry: review)
        #expect(model.removalBlocker(of: target) != nil)
        #expect(await model.removeWorktree(target) != nil)
        #expect(FileManager.default.fileExists(atPath: setup.second))
    }

    /// No session starts in a worktree while Git removes it; a removed
    /// worktree is not remembered as hidden.
    @Test func aWorktreeBeingRemovedStartsNothingAndIsForgotten() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let project = setup.project.id
        let first = try await attach(setup.first, setup)
        model.worktreeLists.removing.insert(GitPaths.canonical(setup.first))
        #expect(model.newSession(.shell, in: project, workspace: first.id) == nil)
        model.worktreeLists.removing.removeAll()

        #expect(await eventually { model.worktreeEntries(of: project).count == 3 })
        let review = try #require(model.worktreeEntries(of: project).first { $0.name == "review" })
        model.sidebarVisibility.setHidden(worktree: review.id, in: project, true)
        #expect(await model.removeWorktree(WorktreeTarget(project: project, entry: review)) == nil)
        #expect(!model.sidebarVisibility.isHidden(worktree: review.id, in: project))
        #expect(model.hiddenWorktreeCount(of: project) == 0)
    }

    // MARK: Deleted outside the app

    /// The folder of an open worktree is deleted by another program: the
    /// workspace is unavailable, the session, its folder and its open file
    /// stay where they were, and nothing is recreated.
    @Test func aWorktreeDeletedOutsideIsUnavailableAndNothingIsRebound() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        let first = try await attach(setup.first, setup)
        let item = try session(in: first, setup)
        model.activate(item)
        let document = try #require(model.openFile(LocalFileWorkspace.join(setup.first, "README.md")))
        #expect(await eventually { document.content == .text })
        model.showChanges()
        _ = await shownStatus(model)

        try FileManager.default.removeItem(atPath: setup.first)
        model.shownGit?.refreshNow()
        #expect(await eventually { model.shownGit?.state == .folderMissing })
        #expect(await eventually { model.workspaces[first.id]?.availability == .unavailable })
        #expect(model.files?.workspace == first.id, "the window still shows the worktree's session")
        #expect(model.files?.root == GitPaths.canonical(setup.first) || model.files?.root == setup.first)
        #expect(item.session.workspaceID == first.id)
        #expect(item.workingDirectory == setup.first || GitPaths.canonical(item.workingDirectory) == setup.first)
        #expect(model.documents.document(document.key) === document)
        #expect(!FileManager.default.fileExists(atPath: setup.first), "nothing recreated the folder")
        #expect(model.shownGit?.status == nil)
        #expect(model.shownGit?.head == nil, "no branch is shown for a folder that is gone")
        #expect(model.isMissingWorktree(first.id))
        #expect(
            model.newSession(.shell, in: setup.project.id, workspace: first.id) == nil,
            "a new session (⌘T) does not start in a folder that is gone")

        // The folder comes back (the user restored it): the workspace is available again.
        try FileManager.default.createDirectory(atPath: setup.first, withIntermediateDirectories: true)
        model.shownGit?.probe()
        #expect(await eventually { model.shownGit?.state != .folderMissing && model.shownGit?.state != .checking })
        #expect(await eventually { model.workspaces[first.id]?.availability == .available })
    }

    // MARK: 07.9 Refresh

    /// Changes keep coming (an agent writing): the status is debounced and
    /// throttled; without the Changes tab or a diff no status runs at all;
    /// a workspace that is not shown runs no Git.
    @Test func refreshesAreThrottledAndOnlyForTheShownWorkspaceThatIsLookedAt() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        model.activate(setup.shared)
        model.shell.sidePanelTab = .files
        model.updateGitInterest()
        await model.shownGit?.settled()
        let git = try #require(model.shownGit)
        #expect(git.statusRuns == 0, "no status while nobody looks at the changes")
        let path = LocalFileWorkspace.join(GitPaths.canonical(setup.repo.root), "src/a.php")
        for index in 0..<10 {
            try setup.repo.write("src/a.php", "<?php\necho \(index);\n")
            model.filesChanged(FileWatcher.Report(paths: [path], namesChanged: [], mustRescan: false))
        }
        try await Task.sleep(for: .milliseconds(600))
        #expect(git.statusRuns == 0)
        #expect(git.isStale)

        model.showChanges()
        #expect(await eventually { git.statusRuns == 1 && git.status != nil })
        await git.settled()
        let start = ContinuousClock.now
        // Twenty reports over about two seconds.
        for index in 0..<20 {
            try setup.repo.write("src/a.php", "<?php\necho 'x\(index)';\n")
            model.filesChanged(FileWatcher.Report(paths: [path], namesChanged: [], mustRescan: false))
            try await Task.sleep(for: .milliseconds(100))
        }
        await git.settled()
        let elapsed = ContinuousClock.now - start
        let runs = git.statusRuns - 1
        // At most one per two seconds (plus the trailing one), never one per report.
        let allowed = Int(elapsed / .seconds(2)) + 2
        #expect(runs >= 1 && runs <= allowed, "\(runs) statuses in \(elapsed) for 20 reports")

        // Another project: the first one's Git runs no more.
        let other = try await GitRepoFixture(name: "other")
        defer { other.remove() }
        let otherProject = model.addProject(directory: other.root)
        model.selectProject(otherProject.id)
        await model.shownGit?.settled()
        let commandsBefore = model.gitCommands.total
        let firstRuns = git.statusRuns
        for _ in 0..<5 {
            model.filesChanged(FileWatcher.Report(paths: [path], namesChanged: [], mustRescan: false))
        }
        try await Task.sleep(for: .milliseconds(1500))
        #expect(git.statusRuns == firstRuns, "a workspace that is not shown ran a status")
        #expect(model.gitCommands.total - commandsBefore <= 1, "only the shown project's own status may run")
    }

    // MARK: 07.6 The diff follows its change; reading changes nothing

    @Test func theDiffFollowsTheChangeAndReadingNeverWritesTheRepository() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        model.activate(setup.shared)
        try setup.repo.write("src/a.php", "<?php\necho 'one';\n")
        try setup.repo.write("staged.txt", "s\n")
        try await setup.repo.run("add", "staged.txt")
        let before = setup.repo.gitDirectoryDigest()
        model.showChanges()
        let status = try #require(await shownStatus(model))
        #expect(status.changes(in: .staged).map(\.path) == ["staged.txt"])
        #expect(status.changes(in: .unstaged).map(\.path) == ["src/a.php"])
        let change = try #require(status.changes(in: .unstaged).first)
        model.openDiff(change, in: .unstaged)
        let diff = try #require(model.documents.selectedDiff(of: setup.shared.session.workspaceID))
        #expect(await eventually { if case .rows = diff.content { true } else { false } })
        #expect(model.documents.isEditorShown(for: setup.shared.session.workspaceID))
        #expect(await eventually { !diff.spans.isEmpty }, "the PHP diff is highlighted")

        // The agent edits the file again: the diff shows the new text.
        try setup.repo.write("src/a.php", "<?php\necho 'two';\n")
        let path = LocalFileWorkspace.join(GitPaths.canonical(setup.repo.root), "src/a.php")
        model.filesChanged(FileWatcher.Report(paths: [path], namesChanged: [], mustRescan: false))
        #expect(
            await eventually {
                if case .rows(let rows) = diff.content { rows.rows.contains { $0.text.contains("two") } } else { false }
            })
        // Another file changes: a new status, but this diff's change and
        // file are as they were, and it is not read again.
        let git = try #require(model.shownGit)
        await git.settled()
        let loads = diff.loads
        let generation = git.statusGeneration
        try setup.repo.write("src/b.php", "<?php\necho 'other';\n")
        let other = LocalFileWorkspace.join(GitPaths.canonical(setup.repo.root), "src/b.php")
        model.filesChanged(FileWatcher.Report(paths: [other], namesChanged: [], mustRescan: false))
        #expect(await eventually { git.statusGeneration > generation })
        #expect(diff.loads == loads, "an unrelated status read the diff again")
        // The change is undone: the diff says so.
        try setup.repo.write("src/a.php", "<?php\necho 'a';\n")
        model.filesChanged(FileWatcher.Report(paths: [path], namesChanged: [], mustRescan: false))
        #expect(await eventually { diff.content == .noDifference })
        await model.shownGit?.settled()
        #expect(setup.repo.gitDirectoryDigest() == before, "viewing changes wrote into .git")
        model.closeDiff()
        #expect(model.documents.diffs[setup.shared.session.workspaceID] == nil)
    }

    /// A diff behind a file's tab or in a hidden editor is not looked at:
    /// the agent's changes then run no status (07.9).
    @Test func aDiffOutOfSightRunsNoStatus() async throws {
        let setup = try await setUp()
        defer { Task { await cleanUp(setup) } }
        let model = setup.model
        model.activate(setup.shared)
        try setup.repo.write("src/a.php", "<?php\necho 'one';\n")
        model.showChanges()
        let status = try #require(await shownStatus(model))
        let change = try #require(status.changes(in: .unstaged).first)
        model.openDiff(change, in: .unstaged)
        model.shell.sidePanelTab = .files
        model.updateGitInterest()
        let git = try #require(model.shownGit)
        let workspace = git.workspace
        #expect(git.wantsStatus, "the diff is on screen")

        model.toggleEditor()
        #expect(!git.wantsStatus, "the editor is hidden")
        await git.settled()
        let runs = git.statusRuns
        let path = LocalFileWorkspace.join(GitPaths.canonical(setup.repo.root), "src/a.php")
        try setup.repo.write("src/a.php", "<?php\necho 'two';\n")
        model.filesChanged(FileWatcher.Report(paths: [path], namesChanged: [], mustRescan: false))
        try await Task.sleep(for: .milliseconds(800))
        #expect(git.statusRuns == runs, "a hidden diff ran a status")

        model.toggleEditor()
        #expect(git.wantsStatus)
        #expect(await eventually { git.statusRuns > runs }, "shown again, the stale status is read")
        _ = try #require(model.openFile(LocalFileWorkspace.join(setup.repo.root, "README.md")))
        #expect(!git.wantsStatus, "a file's tab is over the diff")
        model.documents.selectDiff(of: workspace)
        #expect(git.wantsStatus)
    }

    @Test func aFolderWithoutGitHasNoChangesAndRunsNoGit() async throws {
        let folder = try FileFixtures.project(named: "No Git")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let model = AppModel()
        await model.loadProjects()
        let project = model.addProject(directory: folder.path)
        model.selectProject(project.id)
        model.showChanges()
        #expect(await eventually { model.shownGit?.state == .noRepository })
        // Ordinary changes in a folder without Git start no new probe (perf-smoke).
        let probes = model.shownGit?.probes ?? -1
        let path = LocalFileWorkspace.join(model.files?.root ?? "", "README.md")
        for _ in 0..<20 {
            model.filesChanged(FileWatcher.Report(paths: [path], namesChanged: [], mustRescan: false))
        }
        #expect(model.shownGit?.probes == probes)
        #expect(model.gitCommands.total == 0)
        model.fileWatcher?.stop()
    }
}

extension Result {
    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}

/// The rows of a diff and the colours of its two sides (07.6, ADR-011).
struct DiffRowsTests {
    private let diff = """
        diff --git a/x.php b/x.php
        --- a/x.php
        +++ b/x.php
        @@ -10,4 +10,5 @@ final class Billing
             public const PAGE = 20;
        -    $old = 'gone';
        +    $new = 'here';
        +    $more = 42;
             // done
        """

    @Test func rowsKnowTheirKindsNumbersAndModificationBlocks() {
        let rows = DiffRows(GitDiffParser.parse(diff).files)
        #expect(rows.rows.map(\.kind) == [.hunk, .context, .removed, .added, .added, .context])
        #expect(rows.rows.map(\.isModification) == [false, false, true, true, true, false])
        #expect(rows.rows[2].oldNumber == 11 && rows.rows[3].newNumber == 11)
        #expect(rows.text.components(separatedBy: "\n").count == rows.rows.count)
        #expect(rows.row(at: rows.starts[3] + 2) == 3)
        let old = rows.side(old: true)
        #expect(old.text == "    public const PAGE = 20;\n    $old = 'gone';\n    // done")
        let new = rows.side(old: false)
        #expect(new.text.contains("$more = 42;") && !new.text.contains("gone"))
    }

    /// A hunk from the middle of a PHP file is coloured as PHP on both
    /// sides, each span on its own row.
    @Test func bothSidesAreHighlightedAsCodeOfTheirOwnVersion() async {
        let rows = DiffRows(GitDiffParser.parse(diff).files)
        let spans = await DiffDocument.highlight(rows, language: .php)
        func tokens(onRow index: Int) -> Set<SyntaxToken> {
            let start = rows.starts[index]
            let end = start + (rows.rows[index].text as NSString).length
            return Set(spans.filter { $0.range.location >= start && NSMaxRange($0.range) <= end }.map(\.token))
        }
        #expect(tokens(onRow: 2).contains(.string), "the removed line's string")
        #expect(tokens(onRow: 3).contains(.string), "the added line's string")
        #expect(tokens(onRow: 4).contains(.number))
        #expect(tokens(onRow: 5).contains(.comment))
        #expect(tokens(onRow: 0).isEmpty, "the @@ row is not code")
        for span in spans {
            let row = rows.row(at: span.range.location)
            let end = rows.starts[row] + (rows.rows[row].text as NSString).length
            #expect(NSMaxRange(span.range) <= end, "a span crosses a row")
        }
    }
}

/// The real watcher drives the refresh (07.9): files written by another
/// program while the Changes tab is shown bring new statuses, throttled.
@MainActor
@Suite(.serialized)
struct GitWatcherTests {
    /// A project that is one folder of a larger repository: a `git add`
    /// and a change outside the project's folder refresh its status too.
    @Test func aProjectInsideALargerRepositoryFollowsTheWholeRepository() async throws {
        let repo = try await GitRepoFixture(name: "mono")
        try repo.write("app/a.txt", "a\n")
        try repo.write("lib/b.txt", "b\n")
        try await repo.commitAll()
        let model = AppModel(gitTool: repo.tool)
        defer {
            model.fileWatcher?.stop()
            repo.remove()
        }
        await model.loadProjects()
        let project = model.addProject(directory: LocalFileWorkspace.join(repo.root, "app"))
        model.selectProject(project.id)
        let git = try #require(model.shownGit)
        // This test failed twice in full runs, never alone (RISKS Q47): a failure
        // says which step of the way from the write to the status stopped.
        let state = { @MainActor in
            let watcher = model.fileWatcher
            return "reports \(model.fileChangeReports), events \(watcher?.counters.events ?? -1), "
                + "watched \(watcher?.watchedPaths ?? []), status runs \(git.statusRuns), stale \(git.isStale), "
                + "changes \(git.status?.changes(in: .unstaged).map(\.path) ?? []), problem \(git.statusProblem ?? "none")"
        }
        #expect(await eventually { git.location != nil }, "\(state())")
        let location = try #require(git.location)
        #expect(git.watchedGitFolders == [location.gitDirectory], "only `.git` while nobody looks at the changes")
        model.showChanges()
        #expect(git.watchedGitFolders == [location.gitDirectory, location.topLevel])
        #expect(await eventually { git.status?.isClean == true }, "\(state())")

        try repo.write("lib/b.txt", "changed\n")
        #expect(
            await eventually { git.status?.changes(in: .unstaged).map(\.path) == ["lib/b.txt"] }, "\(state())")
        try await repo.run("add", "lib/b.txt")
        #expect(await eventually { git.status?.changes(in: .staged).map(\.path) == ["lib/b.txt"] }, "\(state())")
    }

    /// `.git` removed: the status cannot be read, and the folder is found
    /// to be in no repository rather than failing on every refresh.
    @Test func aRepositoryRemovedUnderTheFolderIsNoRepository() async throws {
        let repo = try await GitRepoFixture(name: "gone git")
        try repo.write("a.txt", "a\n")
        try await repo.commitAll()
        let model = AppModel(gitTool: repo.tool)
        defer {
            model.fileWatcher?.stop()
            repo.remove()
        }
        await model.loadProjects()
        let project = model.addProject(directory: repo.root)
        model.selectProject(project.id)
        model.showChanges()
        let git = try #require(model.shownGit)
        #expect(await eventually { git.status != nil })
        try FileManager.default.removeItem(atPath: LocalFileWorkspace.join(repo.root, ".git"))
        git.refreshNow()
        #expect(await eventually { git.state == .noRepository })
        #expect(git.statusProblem == nil && git.status == nil && git.head == nil)
    }

    @Test func filesWrittenOutsideRefreshTheStatusThroughTheWatcher() async throws {
        let repo = try await GitRepoFixture(name: "watched")
        try repo.write("a.txt", "a\n")
        try await repo.commitAll()
        let model = AppModel(gitTool: repo.tool)
        defer {
            model.fileWatcher?.stop()
            repo.remove()
        }
        await model.loadProjects()
        let project = model.addProject(directory: repo.root)
        model.selectProject(project.id)
        model.showChanges()
        let git = try #require(model.shownGit)
        #expect(await eventually { git.status != nil })
        // As perf-git does first: refreshes by hand, a diff opened and closed.
        try repo.write("a.txt", "changed\n")
        for _ in 0..<3 {
            let runs = git.statusRuns
            git.refreshNow()
            #expect(await eventually { git.statusRuns > runs && !git.isRefreshing })
        }
        let change = try #require(git.status?.changes.first)
        model.openDiff(change, in: .unstaged)
        let diff = try #require(model.documents.selectedDiff(of: git.workspace))
        #expect(await eventually { diff.content != .loading })
        model.closeDiff()
        let first = git.statusRuns
        let start = ContinuousClock.now
        var index = 0
        while ContinuousClock.now - start < .seconds(4) {
            try repo.write("a.txt", "a\n\(index)\n")
            index += 1
            try await Task.sleep(for: .milliseconds(100))
        }
        await git.settled()
        let runs = git.statusRuns - first
        // The watcher brings the status up to date, at most one status per two
        // seconds (and the trailing one), never one per write. How many land
        // inside the 4 s depends on the Mac's load (RISKS Q40), so the lower
        // bound is the one status the user waits for.
        #expect(runs >= 1 && runs <= 7, "\(runs) statuses for 4 s of writes, \(model.fileChangeReports) reports")
        #expect(git.status?.changes.map(\.path) == ["a.txt"])
    }
}

/// A diff whose load is slower than the status that removes its change.
@MainActor
struct DiffDocumentTests {
    /// Answers every diff after `delay` with one changed line.
    private struct SlowDiffGit: GitService {
        let delay: Duration

        func location(of folder: String) async throws(GitProblem) -> GitLocation? { nil }
        func status(of location: GitLocation, limit: Int) async throws(GitProblem) -> GitStatus {
            throw .notARepository
        }
        func diff(
            of change: GitChange, in group: GitChangeGroup, at location: GitLocation, limits: GitDiffLimits
        ) async throws(GitProblem) -> GitDiffResult {
            try? await Task.sleep(for: delay)
            let text = "diff --git a/a.txt b/a.txt\n--- a/a.txt\n+++ b/a.txt\n@@ -1 +1 @@\n-a\n+b\n"
            return .files(GitDiffParser.parse(text, maxLines: 100).files, truncated: false)
        }
        func worktrees(of location: GitLocation) async throws(GitProblem) -> [GitWorktree] { [] }
        func localBranches(of location: GitLocation) async throws(GitProblem) -> [String] { [] }
        func facts(for creation: WorktreeCreation, in location: GitLocation) async throws(GitProblem)
            -> WorktreeFacts
        {
            throw .notARepository
        }
        func createWorktree(_ creation: WorktreeCreation, in location: GitLocation)
            async throws(WorktreeCreationError) -> GitLocation
        {
            throw .git(.notARepository)
        }
    }

    @Test func aLoadStillRunningDoesNotBringBackAChangeThatIsGone() async throws {
        let location = GitLocation(
            kind: .mainWorkTree, topLevel: "/nonexistent/repo", gitDirectory: "/nonexistent/repo/.git",
            commonDirectory: "/nonexistent/repo/.git")
        let change = GitChange(path: "a.txt", staged: nil, unstaged: .modified)
        let diff = DiffDocument(
            workspace: WorkspaceID(UUID()), change: change, group: .unstaged, location: location,
            git: SlowDiffGit(delay: .milliseconds(300)))
        diff.load()
        diff.statusChanged(GitStatus(head: .branch("main"), changes: []))
        #expect(diff.content == .noDifference)
        try await Task.sleep(for: .milliseconds(700))
        #expect(diff.content == .noDifference, "the late answer showed the change again")
    }
}
