import AIDeskCore
import AIDeskTestSupport
import Darwin
import Foundation
import Synchronization
import Testing

/// Every Git command a service ran, for the tests that check AIDesk never
/// changes a repository.
private final class CommandLog: Sendable {
    private let commands = Mutex<[[String]]>([])

    var all: [[String]] { commands.withLock { $0 } }
    var subcommands: [String] { all.map { $0.first ?? "" } }

    func observer() -> @Sendable ([String], String) -> Void {
        { [self] arguments, _ in commands.withLock { $0.append(arguments) } }
    }
}

// MARK: 07.1 Location

struct GitLocationTests {
    @Test func aFolderOutsideAnyRepositoryHasNoLocationAndStartsNoProcess() async throws {
        let folder = try FixturePaths.makeTemporaryDirectory(named: "no git")
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = CommandLog()
        let fixture = try await GitFixture()
        let location = try await fixture.service(observer: log.observer()).location(of: folder.path)
        #expect(location == nil)
        #expect(log.all.isEmpty)
    }

    @Test func theMainWorkTreeAndItsSubfolderHaveOneLocation() async throws {
        let fixture = try await GitFixture(name: "main repo é")
        try fixture.write("src/a.txt", "a\n")
        try await fixture.commit()
        let service = fixture.service()
        let top = try #require(try await service.location(of: fixture.root))
        let inner = try #require(try await service.location(of: fixture.root + "/src"))
        #expect(top == inner)
        #expect(top.kind == .mainWorkTree)
        #expect(top.topLevel == GitPaths.canonical(fixture.root))
        #expect(top.gitDirectory == GitPaths.canonical(fixture.root + "/.git"))
        #expect(top.worktreeName == nil)
        #expect(GitDotEntry.nearest(from: fixture.root + "/src")?.entry == .directory(fixture.root + "/.git"))
    }

    /// A linked worktree's `.git` is a file that points into the common directory.
    @Test func aLinkedWorktreeHasAGitFileAndTheSameCommonDirectory() async throws {
        let fixture = try await GitFixture()
        try fixture.write("a.txt", "a\n")
        try await fixture.commit()
        let path = fixture.sibling("wt ünï 名")
        try await fixture.run("worktree", "add", "-q", "-b", "feature/x", path)
        guard case .file(let gitdir)? = GitDotEntry.nearest(from: path)?.entry else {
            Issue.record("the worktree's .git is not a file")
            return
        }
        #expect(gitdir.hasSuffix("/.git/worktrees/wt ünï 名") || gitdir.contains("/.git/worktrees/"))
        let service = fixture.service()
        let linked = try #require(try await service.location(of: path))
        let main = try #require(try await service.location(of: fixture.root))
        #expect(linked.kind == .linkedWorktree)
        #expect(linked.topLevel == GitPaths.canonical(path))
        #expect(linked.sameRepository(as: main))
        #expect(linked.commonDirectory == main.gitDirectory)
        #expect(linked.worktreeName != nil)
        #expect(linked.readHead() == .branch("feature/x"))
        #expect(main.readHead() == .branch("main"))
    }

    /// F25 (phase 20): the file system alone gives the common directory Git
    /// gives, from the main work tree, a subfolder and a linked worktree, and
    /// says when the repository has a linked worktree; no process runs.
    @Test func theRecordsWithoutGitMatchWhatGitSays() async throws {
        let none = try FixturePaths.makeTemporaryDirectory(named: "no git records")
        defer { try? FileManager.default.removeItem(at: none) }
        #expect(GitRecords.look(from: none.path) == nil)
        let fixture = try await GitFixture(name: "records é")
        try fixture.write("src/a.txt", "a\n")
        try await fixture.commit()
        let service = fixture.service()
        let main = try #require(try await service.location(of: fixture.root))
        #expect(
            GitRecords.look(from: fixture.root + "/src")
                == GitRecords(commonDirectory: main.commonDirectory, hasLinkedWorktrees: false))
        let path = fixture.sibling("records wt ü")
        try await fixture.run("worktree", "add", "-q", "-b", "records", path)
        let linked = try #require(try await service.location(of: path))
        let expected = GitRecords(commonDirectory: main.commonDirectory, hasLinkedWorktrees: true)
        #expect(GitRecords.look(from: path) == expected)
        #expect(GitRecords.look(from: fixture.root) == expected)
        #expect(linked.commonDirectory == main.commonDirectory)
        try await fixture.run("worktree", "remove", path)
        #expect(GitRecords.look(from: fixture.root)?.hasLinkedWorktrees == false)
    }

    @Test func aMissingFolderIsAProblemNotANewRepository() async throws {
        let fixture = try await GitFixture()
        let missing = fixture.sibling("gone")
        await #expect(throws: GitProblem.folderMissing(missing)) {
            try await fixture.service().location(of: missing)
        }
        #expect(!FileManager.default.fileExists(atPath: missing))
    }

    @Test func theHeadFileTellsBranchDetachedAndUnborn() async throws {
        let fixture = try await GitFixture(branch: "trunk")
        let service = fixture.service()
        let unborn = try #require(try await service.location(of: fixture.root))
        #expect(unborn.readHead() == .branch("trunk"))
        try fixture.write("a.txt", "a\n")
        try await fixture.commit()
        let commit = try await fixture.run("rev-parse", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines)
        try await fixture.run("checkout", "-q", "--detach")
        #expect(unborn.readHead() == .detached(String(commit.prefix(7))))
        #expect(GitHead.detached("abc1234").title == "detached at abc1234")
    }
}

// MARK: 07.2 Status and worktree list

struct GitStatusParserTests {
    @Test func everyRecordKindIsParsedWithPathsAsTheyAre() {
        let output =
            [
                "# branch.oid c02d44ee93e7407f1ab87db80d6cf820bff37564", "# branch.head main",
                "# branch.upstream origin/main", "# branch.ab +2 -1",
                "1 .D N... 100644 100644 000000 88768efdf77ec78c9a995f94881793be6a41752b 88768efdf77ec78c9a995f94881793be6a41752b bin.dat",
                "1 A. N... 000000 100644 100644 0000000000000000000000000000000000000000 e69de29bb2d1d6434b8b29ae775ad8c2e48c5391 empty2.txt",
                "2 R. N... 100644 100644 100644 814f4a422927b82f5f8a43f8fab6d3839e3983f2 4cb29ea38f70d7c61b2a3a25b02e3bdf44905402 R57 new name.txt",
                "old name.txt",
                "1 MM N... 100644 100644 100644 b77b4eb1d946f923f61785536da9ca5af6909f06 b77b4eb1d946f923f61785536da9ca5af6909f07 sp ace é.txt",
                "u UU N... 100644 100644 100644 100644 1111111111111111111111111111111111111111 2222222222222222222222222222222222222222 3333333333333333333333333333333333333333 conflict.txt",
                "1 .M S.M. 160000 160000 160000 4444444444444444444444444444444444444444 4444444444444444444444444444444444444444 vendor/lib",
                "? untr \"q\"\nline.txt", "! ignored.log",
            ].joined(separator: "\0") + "\0"
        let status = GitStatus.parse(porcelainV2: output)
        #expect(status.head == .branch("main"))
        #expect(!status.isUnborn)
        #expect(status.upstream == "origin/main")
        #expect(status.ahead == 2 && status.behind == 1)
        #expect(
            status.changes.map(\.path) == [
                "bin.dat", "empty2.txt", "new name.txt", "sp ace é.txt", "conflict.txt", "vendor/lib",
                "untr \"q\"\nline.txt",
            ])
        let rename = status.changes[2]
        #expect(rename.staged == .renamed && rename.unstaged == nil && rename.originalPath == "old name.txt")
        let both = status.changes[3]
        #expect(both.staged == .modified && both.unstaged == .modified)
        #expect(status.changes[0].unstaged == .deleted && status.changes[0].staged == nil)
        #expect(status.changes[1].headObject == nil && status.changes[1].indexObject != nil)
        #expect(status.changes[4].indexObject == String(repeating: "2", count: 40), "a conflict keeps our side")
        #expect(status.changes[5].isSubmodule)
        #expect(status.changes(in: .staged).map(\.path) == ["empty2.txt", "new name.txt", "sp ace é.txt"])
        #expect(status.changes(in: .unstaged).map(\.path) == ["bin.dat", "sp ace é.txt", "vendor/lib"])
        #expect(status.changes(in: .untracked).map(\.path) == ["untr \"q\"\nline.txt"])
        #expect(status.changes(in: .conflicts).map(\.path) == ["conflict.txt"])
    }

    @Test func anUnbornBranchAndADetachedHeadAreTold() {
        let unborn = GitStatus.parse(porcelainV2: "# branch.oid (initial)\0# branch.head main\0")
        #expect(unborn.isUnborn && unborn.head == .branch("main") && unborn.isClean)
        let detached = GitStatus.parse(
            porcelainV2: "# branch.oid c02d44ee93e7407f1ab87db80d6cf820bff37564\0# branch.head (detached)\0")
        #expect(detached.head == .detached("c02d44e"))
    }

    @Test func changesAboveTheLimitAreCountedNotKept() {
        let output = (0..<50).map { "? file\($0).txt" }.joined(separator: "\0") + "\0"
        let status = GitStatus.parse(porcelainV2: output, limit: 20)
        #expect(status.changes.count == 20)
        #expect(status.omittedChanges == 30)
        #expect(!status.isClean)
    }

    @Test func theWorktreeListIsParsedRecordByRecord() {
        let output = [
            "worktree /r/repo", "HEAD c02d", "branch refs/heads/main", "",
            "worktree /r/wt one ü", "HEAD c02d", "branch refs/heads/feature/x", "",
            "worktree /r/wt2", "HEAD c02d", "detached", "locked busy", "",
            "worktree /r/gone", "HEAD c02d", "branch refs/heads/old",
            "prunable gitdir file points to non-existent location",
            "", "",
        ].joined(separator: "\0")
        let list = GitWorktree.parse(porcelainZ: output)
        #expect(list.map(\.path) == ["/r/repo", "/r/wt one ü", "/r/wt2", "/r/gone"])
        #expect(list.map(\.isMain) == [true, false, false, false])
        #expect(list.map(\.branch) == ["main", "feature/x", nil, "old"])
        #expect(list[2].isDetached && list[2].isLocked && list[2].lockReason == "busy")
        #expect(list[3].isPrunable)
    }
}

struct GitStatusTests {
    /// A shared folder with staged, unstaged, untracked, renamed, deleted and
    /// binary changes, read through the service.
    @Test func theServiceTellsEveryGroupApart() async throws {
        let fixture = try await GitFixture(name: "shared folder")
        try fixture.write("keep.txt", "1\n2\n")
        try fixture.write("old.txt", "one\ntwo\n")
        try fixture.write("gone.txt", "bye\n")
        try fixture.write("bin.dat", Data([0, 1, 2, 3]))
        try fixture.write("both.txt", "a\n")
        try await fixture.commit()
        try await fixture.run("mv", "old.txt", "renamed é.txt")
        try fixture.write("both.txt", "a\nstaged\n")
        try await fixture.run("add", "both.txt")
        try fixture.write("both.txt", "a\nstaged\nunstaged\n")
        try fixture.write("keep.txt", "1\nTWO\n")
        try fixture.remove("gone.txt")
        try fixture.write("bin.dat", Data([0, 9, 9, 9]))
        try fixture.write("new dir/neu ü.txt", "x\n")
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        let status = try await service.status(of: location, limit: 1000)
        #expect(status.head == .branch("main"))
        #expect(status.changes(in: .staged).map(\.path).sorted() == ["both.txt", "renamed é.txt"])
        #expect(status.changes(in: .unstaged).map(\.path).sorted() == ["bin.dat", "both.txt", "gone.txt", "keep.txt"])
        #expect(status.changes(in: .untracked).map(\.path) == ["new dir/neu ü.txt"])
        let rename = try #require(status.changes.first { $0.path == "renamed é.txt" })
        #expect(rename.staged == .renamed && rename.originalPath == "old.txt")
        #expect(status.changes.first { $0.path == "gone.txt" }?.unstaged == .deleted)
    }

    @Test func aRepositoryWithoutCommitsHasAStatus() async throws {
        let fixture = try await GitFixture()
        try fixture.write("first.txt", "hello\n")
        try await fixture.run("add", "first.txt")
        try fixture.write("later.txt", "x\n")
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        let status = try await service.status(of: location, limit: 100)
        #expect(status.isUnborn)
        #expect(status.head == .branch("main"))
        #expect(status.changes(in: .staged).map(\.path) == ["first.txt"])
        #expect(status.changes(in: .untracked).map(\.path) == ["later.txt"])
    }

    /// An agent holds `index.lock` (its `git add` is running): the status
    /// still answers, and it neither takes the lock nor rewrites the index
    /// although the work tree's files are newer than the index (a status
    /// with optional locks would refresh it).
    @Test func aStatusTakesNoLockAndNeverRewritesTheIndex() async throws {
        let fixture = try await GitFixture()
        for index in 0..<20 { try fixture.write("f\(index).txt", "\(index)\n") }
        try await fixture.commit()
        // Same contents, newer times: the index's cached stat data is stale.
        try await Task.sleep(for: .milliseconds(1100))
        for index in 0..<20 { try fixture.write("f\(index).txt", "\(index)\n") }
        let indexPath = fixture.root + "/.git/index"
        let before = try Data(contentsOf: URL(filePath: indexPath))
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        let status = try await service.status(of: location, limit: 100)
        #expect(status.isClean)
        #expect(try Data(contentsOf: URL(filePath: indexPath)) == before, "the index was rewritten")

        let lock = fixture.root + "/.git/index.lock"
        FileManager.default.createFile(atPath: lock, contents: Data())
        let locked = try await service.status(of: location, limit: 100)
        #expect(locked.isClean)
        #expect(FileManager.default.fileExists(atPath: lock), "the agent's lock is still its own")
        try FileManager.default.removeItem(atPath: lock)

        // The control: Git with optional locks does refresh this index.
        try await fixture.run("status", "--porcelain")
        #expect(try Data(contentsOf: URL(filePath: indexPath)) != before, "the test's stale index was not stale")
    }

    @Test func theEnvironmentIsBuiltNotInherited() {
        let environment = GitTool.makeEnvironment(home: "/Users/someone")
        #expect(environment["GIT_OPTIONAL_LOCKS"] == "0")
        #expect(environment["GIT_TERMINAL_PROMPT"] == "0")
        #expect(environment["HOME"] == "/Users/someone")
        // The filters and hooks Git starts (git-lfs, a hook's node) are found in Homebrew.
        #expect(environment["PATH"]?.hasPrefix("/opt/homebrew/bin:/usr/local/bin:") == true)
        for name in [
            "GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_COMMON_DIR",
            "GIT_CEILING_DIRECTORIES", "GIT_NAMESPACE", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS",
        ] {
            #expect(environment[name] == nil, "\(name) must never reach a Git command")
        }
        #expect(GitTool.globalOptions.first == "--no-optional-locks")
        #expect(GitTool.globalOptions.contains("--literal-pathspecs"))
        #expect(GitTool.locate()?.executable.hasPrefix("/") == true)
    }
}

struct GitWorktreeListTests {
    @Test func theListHasTheMainAndEveryLinkedWorktree() async throws {
        let fixture = try await GitFixture()
        try fixture.write("a.txt", "a\n")
        try await fixture.commit()
        let first = fixture.sibling("wt one ü")
        let second = fixture.sibling("wt2")
        let gone = fixture.sibling("gone")
        try await fixture.run("worktree", "add", "-q", "-b", "feat", first)
        try await fixture.run("worktree", "add", "-q", "--detach", second)
        try await fixture.run("worktree", "lock", "--reason", "busy", second)
        try await fixture.run("worktree", "add", "-q", "-b", "old", gone)
        try FileManager.default.removeItem(atPath: gone)
        let service = fixture.service()
        let location = try #require(try await service.location(of: first))
        let list = try await service.worktrees(of: location)
        #expect(list.count == 4)
        #expect(list[0].isMain && list[0].path == GitPaths.canonical(fixture.root) && list[0].branch == "main")
        func entry(_ path: String) throws -> GitWorktree {
            try #require(list.first { GitPaths.same($0.path, GitPaths.canonical(path)) || $0.path.hasSuffix(path) })
        }
        #expect(try entry(first).branch == "feat")
        let locked = try entry(second)
        #expect(locked.isDetached && locked.isLocked && locked.lockReason == "busy")
        let missing = try #require(list.first { $0.branch == "old" })
        #expect(missing.isPrunable)
    }
}

// MARK: 07.6, 07.7 Diff

struct GitDiffParserTests {
    @Test func linesHaveTheirNumbersAndKinds() {
        let output = """
            diff --git a/x.php b/x.php
            index 1..2 100644
            --- a/x.php
            +++ b/x.php
            @@ -3,4 +3,5 @@ function total()
             a
            -b
            +B
            +C
             c

            @@ -20 +21,0 @@
            -gone
            """
        let (files, truncated) = GitDiffParser.parse(output)
        #expect(!truncated)
        let file = try! #require(files.first)
        #expect(file.oldPath == "x.php" && file.newPath == "x.php")
        #expect(file.hunks.count == 2)
        let lines = file.hunks[0].lines
        #expect(file.hunks[0].section == "function total()")
        #expect(lines.map(\.kind) == [.context, .removed, .added, .added, .context, .context])
        #expect(lines.map(\.oldNumber) == [3, 4, nil, nil, 5, 6])
        #expect(lines.map(\.newNumber) == [3, nil, 4, 5, 6, 7])
        #expect(file.hunks[1].oldStart == 20 && file.hunks[1].oldCount == 1 && file.hunks[1].newCount == 0)
        #expect(file.hunks[1].lines.map(\.text) == ["gone"])
    }

    @Test func renameDeleteBinaryEmptyAndModeChangesAreTold() {
        let output = """
            diff --git a/old.txt b/new.txt
            similarity index 57%
            rename from old.txt
            rename to new.txt
            index 814f4a4..4cb29ea 100644
            --- a/old.txt
            +++ b/new.txt
            @@ -1,2 +1,3 @@
             one
             two
            +three
            diff --git a/empty2.txt b/empty2.txt
            new file mode 100644
            index 0000000..e69de29
            diff --git a/bin.dat b/bin.dat
            deleted file mode 100644
            index 88768ef..0000000
            Binary files a/bin.dat and /dev/null differ
            diff --git a/run.sh b/run.sh
            old mode 100644
            new mode 100755
            """
        let files = GitDiffParser.parse(output).files
        #expect(files.count == 4)
        #expect(files[0].renamedFrom == "old.txt" && files[0].renamedTo == "new.txt" && files[0].similarity == 57)
        #expect(files[0].hunks[0].lines.last?.kind == .added)
        #expect(files[1].isNewFile && files[1].hasNoText)
        #expect(files[2].isDeletedFile && files[2].isBinary && !files[2].hasNoText)
        #expect(files[3].oldMode == "100644" && files[3].newMode == "100755" && files[3].hasNoText)
    }

    @Test func quotedAndTabbedNamesNoNewlineAndCRLF() {
        let output =
            "diff --git \"a/untr \\\"q\\\".txt\" \"b/untr \\\"q\\\".txt\"\n"
            + "new file mode 100644\n--- /dev/null\n+++ \"b/untr \\\"q\\\" \\303\\251.txt\"\t\n@@ -0,0 +1,2 @@\n"
            + "+crlf\r\n+nonl\n\\ No newline at end of file\n"
            + "diff --git a/sp ace.txt b/sp ace.txt\n--- a/sp ace.txt\t\n+++ b/sp ace.txt\t\n@@ -1 +1 @@\n-y\n+Y\n"
        let files = GitDiffParser.parse(output).files
        #expect(files.count == 2)
        #expect(files[0].oldPath == nil)
        #expect(files[0].newPath == "untr \"q\" é.txt")
        #expect(files[0].hunks[0].lines.map(\.text) == ["crlf", "nonl", "No newline at end of file"])
        #expect(files[0].hunks[0].lines.last?.kind == .noNewline)
        #expect(files[1].oldPath == "sp ace.txt" && files[1].newPath == "sp ace.txt")
        #expect(GitDiffParser.unquote("\"tab\\there\\\\\"") == "tab\there\\")
    }

    @Test func linesAboveTheLimitAreLeftOut() {
        let body = (1...100).map { "+line \($0)" }.joined(separator: "\n")
        let output = "diff --git a/a b/a\n--- /dev/null\n+++ b/a\n@@ -0,0 +1,100 @@\n" + body
        let (files, truncated) = GitDiffParser.parse(output, maxLines: 10)
        #expect(truncated)
        #expect(files[0].lineCount == 10)
    }
}

struct GitDiffTests {
    private func setUp() async throws -> (GitFixture, CommandLineGit, GitLocation) {
        let fixture = try await GitFixture(name: "diff repo")
        try fixture.write("a.txt", "one\ntwo\nthree\n")
        try fixture.write("old.txt", "1\n2\n3\n4\n")
        try fixture.write("bin.dat", Data([0, 1, 2]))
        try fixture.write("gone.txt", "bye\n")
        try fixture.write("a*.txt", "star\n")
        try fixture.write("ab.txt", "ab\n")
        try await fixture.commit()
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        return (fixture, service, location)
    }

    private func files(_ result: GitDiffResult) -> [GitFileDiff] {
        if case .files(let files, _) = result { return files }
        return []
    }

    @Test func stagedUnstagedAndUntrackedDiffsAreSeparate() async throws {
        let (fixture, service, location) = try await setUp()
        try fixture.write("a.txt", "one\nTWO\nthree\n")
        try await fixture.run("add", "a.txt")
        try fixture.write("a.txt", "one\nTWO\nthree\nfour\n")
        try fixture.write("neu é.txt", "new\n")
        let status = try await service.status(of: location, limit: 100)
        let change = try #require(status.changes.first { $0.path == "a.txt" })
        let staged = files(try await service.diff(of: change, in: .staged, at: location, limits: GitDiffLimits()))
        #expect(staged.first?.hunks.first?.lines.filter { $0.kind == .added }.map(\.text) == ["TWO"])
        let unstaged = files(try await service.diff(of: change, in: .unstaged, at: location, limits: GitDiffLimits()))
        #expect(unstaged.first?.hunks.first?.lines.filter { $0.kind == .added }.map(\.text) == ["four"])
        let untracked = try #require(status.changes.first { $0.isUntracked })
        let new = files(try await service.diff(of: untracked, in: .untracked, at: location, limits: GitDiffLimits()))
        #expect(new.first?.isNewFile == true)
        #expect(new.first?.hunks.first?.lines.map(\.text) == ["new"])
    }

    @Test func renameDeleteBinaryAndEmptyFiles() async throws {
        let (fixture, service, location) = try await setUp()
        try await fixture.run("mv", "old.txt", "moved.txt")
        try fixture.write("moved.txt", "1\n2\n3\n4\n5\n")
        try await fixture.run("add", "moved.txt")
        try fixture.remove("gone.txt")
        try fixture.write("bin.dat", Data([0, 7, 7]))
        try fixture.write("empty.txt", "")
        try await fixture.run("add", "empty.txt")
        let status = try await service.status(of: location, limit: 100)
        func change(_ path: String) throws -> GitChange { try #require(status.changes.first { $0.path == path }) }
        let limits = GitDiffLimits()

        let rename = files(
            try await service.diff(of: try change("moved.txt"), in: .staged, at: location, limits: limits))
        #expect(rename.count == 1)
        #expect(rename.first?.renamedFrom == "old.txt" && rename.first?.renamedTo == "moved.txt")
        #expect(rename.first?.hunks.first?.lines.last?.text == "5")

        let deleted = files(
            try await service.diff(of: try change("gone.txt"), in: .unstaged, at: location, limits: limits))
        #expect(deleted.first?.isDeletedFile == true)
        #expect(deleted.first?.hunks.first?.lines.map(\.kind) == [.removed])

        let binary = files(
            try await service.diff(of: try change("bin.dat"), in: .unstaged, at: location, limits: limits))
        #expect(binary.first?.isBinary == true)

        let empty = files(
            try await service.diff(of: try change("empty.txt"), in: .staged, at: location, limits: limits))
        #expect(empty.first?.isNewFile == true && empty.first?.hasNoText == true)
    }

    /// `*` in a file name is a file name: the diff of `a*.txt` is not `ab.txt`'s.
    @Test func pathspecsAreLiteral() async throws {
        let (fixture, service, location) = try await setUp()
        try fixture.write("a*.txt", "STAR\n")
        try fixture.write("ab.txt", "AB\n")
        let status = try await service.status(of: location, limit: 100)
        let star = try #require(status.changes.first { $0.path == "a*.txt" })
        let diff = files(try await service.diff(of: star, in: .unstaged, at: location, limits: GitDiffLimits()))
        #expect(diff.count == 1)
        #expect(diff.first?.newPath == "a*.txt")
    }

    @Test func aRepositoryWithoutCommitsHasAStagedDiff() async throws {
        let fixture = try await GitFixture()
        try fixture.write("first.txt", "hello\n")
        try await fixture.run("add", "first.txt")
        try fixture.write("empty untracked.txt", "")
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        let status = try await service.status(of: location, limit: 100)
        let change = try #require(status.changes.first { $0.path == "first.txt" })
        let diff = files(try await service.diff(of: change, in: .staged, at: location, limits: GitDiffLimits()))
        #expect(diff.first?.isNewFile == true)
        #expect(diff.first?.hunks.first?.lines.map(\.text) == ["hello"])
        let empty = try #require(status.changes.first { $0.isUntracked })
        let result = files(try await service.diff(of: empty, in: .untracked, at: location, limits: GitDiffLimits()))
        #expect(result.first?.isNewFile == true && result.first?.hasNoText == true)
    }

    @Test func largeSidesAreNotDiffedAndLongDiffsAreCut() async throws {
        let (fixture, service, location) = try await setUp()
        let big = String(repeating: "0123456789abcdef\n", count: 70_000)  // 1.2 MB
        try fixture.write("big.txt", big)
        try fixture.write("a.txt", (1...500).map { "line \($0)" }.joined(separator: "\n") + "\n")
        let status = try await service.status(of: location, limit: 100)
        let bigChange = try #require(status.changes.first { $0.path == "big.txt" })
        let small = GitDiffLimits(maxFileBytes: 1 << 20, maxOutputBytes: 1 << 20, maxLines: 100)
        let result = try await service.diff(of: bigChange, in: .untracked, at: location, limits: small)
        #expect(result == .tooLarge(bytes: Int64(big.utf8.count)))
        let long = try #require(status.changes.first { $0.path == "a.txt" })
        guard
            case .files(let diff, let truncated) = try await service.diff(
                of: long, in: .unstaged, at: location, limits: small)
        else {
            Issue.record("no diff")
            return
        }
        #expect(truncated)
        #expect(diff.first?.lineCount == 100)
    }

    /// `main` and `theirs` both change `file` from `base`, and the merge of
    /// `theirs` into `main` stops on the conflict.
    private func conflict(base: String, ours: String?, theirs: String) async throws -> (
        GitFixture, CommandLineGit, GitLocation, GitChange
    ) {
        let fixture = try await GitFixture(name: "conflict repo")
        try fixture.write("file.txt", base)
        try await fixture.commit("base")
        try await fixture.run("checkout", "-q", "-b", "theirs")
        try fixture.write("file.txt", theirs)
        try await fixture.commit("theirs")
        try await fixture.run("checkout", "-q", "main")
        if let ours { try fixture.write("file.txt", ours) } else { try fixture.remove("file.txt") }
        try await fixture.commit("ours")
        // The fixture's `run` throws on the merge's exit 1: the conflict.
        _ = try? await fixture.run("merge", "-q", "theirs")
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        let status = try await service.status(of: location, limit: 100)
        let change = try #require(status.changes(in: .conflicts).first)
        return (fixture, service, location, change)
    }

    /// Our side deleted the file, theirs changed it: there is no stage 2,
    /// and the diff is the work tree's file, all new.
    @Test func aConflictWhoseOurSideDeletedTheFileShowsItAsNew() async throws {
        let (fixture, service, location, change) = try await conflict(
            base: "one\n", ours: nil, theirs: "one\ntheirs\n")
        #expect(change.indexObject == nil)
        let diff = files(try await service.diff(of: change, in: .conflicts, at: location, limits: GitDiffLimits()))
        #expect(diff.first?.isNewFile == true)
        #expect(diff.first?.hunks.first?.lines.map(\.text) == ["one", "theirs"])

        // Resolved by deleting it too: nothing on either side.
        try fixture.remove("file.txt")
        let resolved = try await service.diff(of: change, in: .conflicts, at: location, limits: GitDiffLimits())
        #expect(resolved == .noDifference)
    }

    /// Our side is above the limit and the work tree holds a short
    /// resolution: our side's size decides, the diff is not made.
    @Test func aConflictsOurSideCountsForTheSizeLimit() async throws {
        let large = String(repeating: "0123456789abcdef\n", count: 70_000)  // 1.2 MB
        let (fixture, service, location, change) = try await conflict(
            base: "base\n" + large, ours: "ours\n" + large, theirs: "theirs\n" + large)
        try fixture.write("file.txt", "resolved\n")
        let limits = GitDiffLimits(maxFileBytes: 1 << 20, maxOutputBytes: 1 << 20, maxLines: 100)
        let result = try await service.diff(of: change, in: .conflicts, at: location, limits: limits)
        #expect(result == .tooLarge(bytes: Int64(("ours\n" + large).utf8.count)))
    }
}

// MARK: 07.4, 07.5 Worktrees

struct WorktreeChecksTests {
    private let facts = WorktreeFacts(
        localBranches: ["main", "feat", "free"],
        worktrees: [
            GitWorktree(path: "/r/repo", branch: "main", isMain: true),
            GitWorktree(path: "/r/wt-feat", branch: "feat"),
            GitWorktree(path: "/r/gone", branch: nil, isDetached: true, isPrunable: true),
        ], branchNameIsValid: true, baseResolves: true)

    @Test func eachCollisionIsRefusedWithoutForce() throws {
        let folder = try FixturePaths.makeTemporaryDirectory(named: "busy")
        defer { try? FileManager.default.removeItem(at: folder) }
        FileManager.default.createFile(atPath: folder.path + "/x", contents: Data())
        func refusals(_ path: String, _ branch: WorktreeCreation.Branch, facts: WorktreeFacts? = nil)
            -> [WorktreeRefusal]
        {
            WorktreeChecks.refusals(WorktreeCreation(path: path, branch: branch), facts: facts ?? self.facts)
        }
        #expect(refusals("/r/new", .existing("free")).isEmpty)
        #expect(refusals("/r/new", .existing("feat")) == [.branchCheckedOut(branch: "feat", path: "/r/wt-feat")])
        #expect(refusals("/r/new", .existing("main")) == [.branchCheckedOut(branch: "main", path: "/r/repo")])
        #expect(refusals("/r/new", .existing("nope")) == [.branchMissing("nope")])
        #expect(refusals("/r/new", .new(name: "feat", base: "main")) == [.branchExists("feat")])
        #expect(refusals("/r/gone", .existing("free")) == [.pathRegistered("/r/gone")])
        #expect(refusals(folder.path, .existing("free")) == [.pathNotEmpty(folder.path)])
        #expect(refusals(folder.path + "/x", .existing("free")) == [.pathIsAFile(folder.path + "/x")])
        #expect(refusals("relative/path", .existing("free")) == [.pathNotAbsolute])
        #expect(refusals("/r/new", .new(name: " ", base: "main")) == [.noBranch])
        var invalid = facts
        invalid.branchNameIsValid = false
        invalid.baseResolves = false
        #expect(
            refusals("/r/new", .new(name: "a..b", base: "nowhere"), facts: invalid) == [
                .invalidBranchName("a..b"), .baseMissing("nowhere"),
            ])
    }

    @Test func theArgumentsNeverForce() {
        let new = WorktreeCreation(path: "/r/x y", branch: .new(name: "feature/a", base: "main"))
        #expect(new.arguments == ["worktree", "add", "-b", "feature/a", "/r/x y", "main"])
        let existing = WorktreeCreation(path: "/r/x", branch: .existing("free"))
        #expect(existing.arguments == ["worktree", "add", "/r/x", "free"])
        for arguments in [new.arguments, existing.arguments] {
            #expect(!arguments.contains { ["-f", "--force", "-B", "--detach"].contains($0) })
        }
        #expect(
            WorktreeCreation.suggestedPath(repositoryTop: "/Users/me/Sites/shop", branch: "fix/cart")
                == "/Users/me/Sites/shop.worktrees/fix-cart")
    }

    @Test func attachingAcceptsOnlyAWorktreeOfTheSameRepository() {
        let project = GitLocation(
            kind: .mainWorkTree, topLevel: "/r/repo", gitDirectory: "/r/repo/.git", commonDirectory: "/r/repo/.git")
        let linked = GitLocation(
            kind: .linkedWorktree, topLevel: "/r/wt", gitDirectory: "/r/repo/.git/worktrees/wt",
            commonDirectory: "/r/repo/.git")
        let other = GitLocation(
            kind: .mainWorkTree, topLevel: "/o/other", gitDirectory: "/o/other/.git",
            commonDirectory: "/o/other/.git")
        #expect(WorktreeAttachRefusal.check(folder: "/r/wt", location: linked, projectRepository: project) == nil)
        #expect(
            WorktreeAttachRefusal.check(folder: "/r/wt/src", location: linked, projectRepository: project)
                == .notTheWorktreeRoot("/r/wt"))
        #expect(
            WorktreeAttachRefusal.check(folder: "/o/other", location: other, projectRepository: project)
                == .otherRepository)
        #expect(
            WorktreeAttachRefusal.check(folder: "/r/repo", location: project, projectRepository: project)
                == .isTheProjectFolder)
        #expect(WorktreeAttachRefusal.check(folder: "/x", location: nil, projectRepository: project) == .notInGit)
    }
}

struct WorktreeCreationTests {
    @Test func aNewBranchWorktreeIsMadeAtAPathWithSpacesAndUnicode() async throws {
        let fixture = try await GitFixture(name: "shop é")
        try fixture.write("a.txt", "a\n")
        try await fixture.commit()
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        let path = fixture.sibling("shop é.worktrees/fix ünï 名")
        let created = try await service.createWorktree(
            WorktreeCreation(path: path, branch: .new(name: "fix/ünï", base: "main")), in: location)
        #expect(created.kind == .linkedWorktree)
        #expect(created.topLevel == GitPaths.canonical(path))
        #expect(created.sameRepository(as: location))
        #expect(created.readHead() == .branch("fix/ünï"))
        #expect(FileManager.default.fileExists(atPath: path + "/a.txt"))
    }

    @Test func anExistingFreeBranchIsCheckedOutInANewWorktree() async throws {
        let fixture = try await GitFixture()
        try fixture.write("a.txt", "a\n")
        try await fixture.commit()
        try await fixture.run("branch", "free")
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        let created = try await service.createWorktree(
            WorktreeCreation(path: fixture.sibling("free wt"), branch: .existing("free")), in: location)
        #expect(created.readHead() == .branch("free"))
    }

    /// A refused request changes nothing: no folder, no branch, no worktree record.
    @Test func refusalsLeaveTheRepositoryAsItWas() async throws {
        let fixture = try await GitFixture()
        try fixture.write("a.txt", "a\n")
        try await fixture.commit()
        let busy = fixture.sibling("busy")
        try await fixture.run("worktree", "add", "-q", "-b", "taken", busy)
        let gone = fixture.sibling("gone")
        try await fixture.run("worktree", "add", "-q", "-b", "lost", gone)
        try FileManager.default.removeItem(atPath: gone)
        let nonEmpty = fixture.sibling("full")
        try FileManager.default.createDirectory(atPath: nonEmpty, withIntermediateDirectories: true)
        try fixture.write("x.txt", "x", in: nonEmpty)
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))
        let before = try fixture.gitDirectoryDigest()
        let requests: [(WorktreeCreation, WorktreeRefusal)] = [
            (
                WorktreeCreation(path: fixture.sibling("n1"), branch: .existing("taken")),
                .branchCheckedOut(branch: "taken", path: GitPaths.canonical(busy))
            ),
            (WorktreeCreation(path: fixture.sibling("n2"), branch: .existing("missing")), .branchMissing("missing")),
            (WorktreeCreation(path: gone, branch: .new(name: "n3", base: "main")), .pathRegistered(gone)),
            (WorktreeCreation(path: nonEmpty, branch: .new(name: "n4", base: "main")), .pathNotEmpty(nonEmpty)),
            (
                WorktreeCreation(path: fixture.sibling("n5"), branch: .new(name: "bad..name", base: "main")),
                .invalidBranchName("bad..name")
            ),
            (
                WorktreeCreation(path: fixture.sibling("n6"), branch: .new(name: "n6", base: "no-such-base")),
                .baseMissing("no-such-base")
            ),
        ]
        for (request, refusal) in requests {
            await #expect(throws: WorktreeCreationError.refused([refusal])) {
                try await service.createWorktree(request, in: location)
            }
        }
        #expect(try fixture.gitDirectoryDigest() == before)
        for name in ["n1", "n2", "n5", "n6"] {
            #expect(!FileManager.default.fileExists(atPath: fixture.sibling(name)))
        }
    }
}

// MARK: Phase 15 (gate 3) Removing a worktree and creating a branch

struct WorktreeRemovalAndBranchTests {
    /// A clean worktree is removed with its folder and record; its branch
    /// stays. One with changes is refused by Git and stays as it was.
    @Test func aCleanWorktreeIsRemovedAndAChangedOneIsRefused() async throws {
        let fixture = try await GitFixture()
        _ = try fixture.write("a.txt", "a\n")
        try await fixture.commit()
        let clean = fixture.sibling("clean wt")
        let changed = fixture.sibling("changed wt")
        try await fixture.run("worktree", "add", "-q", "-b", "clean", clean)
        try await fixture.run("worktree", "add", "-q", "-b", "changed", changed)
        _ = try fixture.write("a.txt", "edited\n", in: changed)
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))

        try await service.removeWorktree(at: clean, in: location)
        #expect(!FileManager.default.fileExists(atPath: clean))
        var paths = try await service.worktrees(of: location).map(\.path)
        #expect(paths.count == 2)
        #expect(try await service.localBranches(of: location).contains("clean"), "the branch stays")

        await #expect(throws: GitProblem.self) { try await service.removeWorktree(at: changed, in: location) }
        #expect(FileManager.default.fileExists(atPath: changed + "/a.txt"))
        paths = try await service.worktrees(of: location).map(\.path)
        #expect(paths.count == 2)
        // The main work tree is never removed.
        await #expect(throws: GitProblem.self) { try await service.removeWorktree(at: fixture.root, in: location) }
        #expect(FileManager.default.fileExists(atPath: fixture.root + "/a.txt"))
    }

    @Test func aBranchIsCreatedSwitchedToOrNotAndBadNamesAreRefused() async throws {
        let fixture = try await GitFixture()
        try fixture.write("a.txt", "a\n")
        try await fixture.commit()
        let service = fixture.service()
        let location = try #require(try await service.location(of: fixture.root))

        try await service.createBranch("feature/kept", from: "main", switching: false, at: location)
        #expect(location.readHead() == .branch("main"), "not switched")
        try await service.createBranch("feature/ünï", from: "main", switching: true, at: location)
        #expect(location.readHead() == .branch("feature/ünï"))
        #expect(try await service.localBranches(of: location).contains("feature/kept"))

        let before = try fixture.gitDirectoryDigest()
        let refused: [(String, String, WorktreeRefusal)] = [
            ("feature/kept", "main", .branchExists("feature/kept")),
            ("bad..name", "main", .invalidBranchName("bad..name")),
            ("-x", "main", .invalidBranchName("-x")), ("", "main", .noBranch),
            ("fine", "nowhere", .baseMissing("nowhere")),
        ]
        for (name, base, refusal) in refused {
            await #expect(throws: WorktreeCreationError.refused([refusal])) {
                try await service.createBranch(name, from: base, switching: true, at: location)
            }
        }
        #expect(try fixture.gitDirectoryDigest() == before)
    }
}

// MARK: 07.10 Reading never changes the repository

struct GitReadOnlyTests {
    /// Every read the app does, on a repository with every kind of change:
    /// the `.git` folder is byte for byte the same afterwards, and no command
    /// outside the read-only list ran.
    @Test func readingChangesNothingAndRunsOnlyReadCommands() async throws {
        let fixture = try await GitFixture()
        try fixture.write("a.txt", "1\n")
        try fixture.write("b.txt", "b\n")
        try await fixture.commit()
        try await fixture.run("worktree", "add", "-q", "-b", "side", fixture.sibling("side"))
        try fixture.write("a.txt", "2\n")
        try await fixture.run("add", "a.txt")
        try fixture.write("a.txt", "3\n")
        try fixture.remove("b.txt")
        try fixture.write("c.txt", "c\n")
        let log = CommandLog()
        let service = fixture.service(observer: log.observer())
        let before = try fixture.gitDirectoryDigest()
        let location = try #require(try await service.location(of: fixture.root))
        let status = try await service.status(of: location, limit: 100)
        for group in GitChangeGroup.allCases {
            for change in status.changes(in: group) {
                _ = try await service.diff(of: change, in: group, at: location, limits: GitDiffLimits())
            }
        }
        _ = try await service.worktrees(of: location)
        _ = try await service.localBranches(of: location)
        _ = try await service.facts(
            for: WorktreeCreation(path: fixture.sibling("x"), branch: .new(name: "x", base: "main")), in: location)
        #expect(try fixture.gitDirectoryDigest() == before, "a read changed .git")
        let allowed: Set<String> = [
            "rev-parse", "status", "diff", "cat-file", "worktree", "for-each-ref", "check-ref-format", "config",
        ]
        #expect(Set(log.subcommands).isSubset(of: allowed), "\(Set(log.subcommands))")
        #expect(log.all.filter { $0.first == "worktree" }.allSatisfy { $0.dropFirst().first == "list" })
        #expect(log.all.filter { $0.first == "config" }.allSatisfy { $0.dropFirst().first == "--list" })
        let forbidden: Set<String> = [
            "add", "commit", "push", "checkout", "switch", "reset", "stash", "fetch", "pull", "gc", "clean", "rm",
            "prune", "remove", "merge", "rebase", "restore", "--force", "-f",
        ]
        for arguments in log.all {
            #expect(arguments.first.map { !forbidden.contains($0) } ?? true, "\(arguments)")
        }
    }
}
