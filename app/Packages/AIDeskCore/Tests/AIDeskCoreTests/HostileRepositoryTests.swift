import AIDeskTestSupport
import Foundation
import Testing

@testable import AIDeskCore

/// Phase 17, SEC-01: looking at a hostile repository runs nothing of it.
/// `Fixtures/hostile/make-repo.sh` makes it under a temporary folder; every
/// payload only touches a marker there. One test at a time: each makes the
/// fixture, dozens of Git commands that hold a thread of the test pool, and
/// together they would starve the timed tests of the other suites.
@Suite(.serialized)
final class HostileRepositoryTests {
    private let root: URL
    private let markers: URL
    private let repository: String
    private let tool: GitTool

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "hostile")
        let made = Process()
        made.executableURL = URL(filePath: "/bin/bash")
        made.arguments = [FixturePaths.fixture("hostile/make-repo.sh"), root.path]
        made.standardOutput = FileHandle.nullDevice
        try made.run()
        made.waitUntilExit()
        try #require(made.terminationStatus == 0, "the fixture was not made")
        let canonical = try #require(LocalFileWorkspace.canonicalPath(root.path))
        markers = URL(filePath: canonical).appending(path: "markers")
        repository = canonical + "/repo"
        tool = try #require(GitTool.locate(home: canonical + "/home"))
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private var fired: Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: markers.path)) ?? [])
    }

    private func clearMarkers() throws {
        for name in fired { try FileManager.default.removeItem(at: markers.appending(path: name)) }
    }

    /// The control: outside `GitTool`, the same status does run the filters,
    /// so a clean result below says something.
    private func plainGit(_ arguments: [String], in folder: String? = nil) throws {
        let git = Process()
        git.executableURL = URL(filePath: tool.executable)
        git.arguments = ["--no-optional-locks"] + arguments
        git.currentDirectoryURL = URL(filePath: folder ?? repository)
        git.environment = tool.environment
        git.standardOutput = FileHandle.nullDevice
        git.standardError = FileHandle.nullDevice
        try git.run()
        git.waitUntilExit()
    }

    @Test func theFixtureFiresWithoutTheProtection() throws {
        try clearMarkers()
        try plainGit(["status", "--porcelain=v2"])
        #expect(fired.contains("filter-include"))
        try plainGit(["diff", "--no-ext-diff", "--no-textconv", "--", "equals.eq"])
        #expect(fired.contains("filter-clean-equals"))
        try plainGit(["diff", "--no-ext-diff", "--no-textconv", "--", "subm"])
        #expect(fired.contains("submodule-filter"))
        try clearMarkers()
        try plainGit(["diff", "--no-ext-diff", "--no-textconv", "--ignore-submodules=dirty", "--", "subm"])
        #expect(fired.contains("submodule-diff-external"))
        try clearMarkers()
        try plainGit(["ls-files", "-m"])
        #expect(fired.contains("filter-include"))
        try clearMarkers()
        try plainGit(["status", "--porcelain=v2"], in: sibling("unicode-repo"))
        #expect(fired.isSuperset(of: ["filter-nfd", "filter-combining", "filter-arabic"]), "ran: \(fired)")
        try clearMarkers()
        try plainGit(["status", "--porcelain=v2"], in: sibling("bytes-repo"))
        #expect(fired.contains("filter-bytes"))
        try clearMarkers()
        try plainGit(["cat-file", "-s", try blobOfThePartialClone()], in: sibling("partial-repo"))
        #expect(fired.contains("lazy-fetch"))
    }

    private func sibling(_ name: String) -> String {
        markers.deletingLastPathComponent().appending(path: name).path
    }

    private func blobOfThePartialClone() throws -> String {
        let git = Process()
        let output = Pipe()
        git.executableURL = URL(filePath: tool.executable)
        git.arguments = ["ls-tree", "HEAD", "a.txt", "--format=%(objectname)"]
        git.currentDirectoryURL = URL(filePath: sibling("partial-repo"))
        git.environment = tool.environment
        git.standardOutput = output
        try git.run()
        git.waitUntilExit()
        let line = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return line.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @Test func theStatusAndEveryDiffRunNothingOfTheRepository() async throws {
        let service = CommandLineGit(tool: tool)
        let location = try #require(try await service.location(of: repository))
        try clearMarkers()
        let status = try await service.status(of: location)
        let paths = status.changes.map(\.path)
        #expect(paths.contains("tracked.txt"), "the status still answers: \(paths)")
        #expect(paths.contains("subm"), "the submodule's newer commit is listed: \(paths)")
        for change in status.changes {
            _ = try? await service.diff(of: change, in: .unstaged, at: location, limits: GitDiffLimits())
            _ = try? await service.diff(of: change, in: .untracked, at: location, limits: GitDiffLimits())
            _ = try? await service.diff(of: change, in: .staged, at: location, limits: GitDiffLimits())
        }
        #expect(fired.subtracting(["global-filter"]).isEmpty, "ran: \(fired)")
        let submodule = try #require(status.changes.first { $0.path == "subm" })
        let shown = try await service.diff(of: submodule, in: .unstaged, at: location, limits: GitDiffLimits())
        guard case .files = shown else {
            Issue.record("the submodule's commit is still shown: \(shown)")
            return
        }
    }

    /// The command list is not a list of what is dangerous: one nobody
    /// thought of is protected as well.
    @Test func aCommandNotNamedAnywhereIsProtected() async throws {
        try clearMarkers()
        _ = try await tool.run(["ls-files", "-m"], in: repository)
        #expect(fired.subtracting(["global-filter"]).isEmpty, "ran: \(fired)")
    }

    @Test func namesThatLookAlikeToSwiftAreDifferentFiltersToGit() async throws {
        try clearMarkers()
        let output = try await tool.run(["status", "--porcelain=v2"], in: sibling("unicode-repo"))
        #expect(output.exitCode == 0, "\(output.errorOutput)")
        #expect(fired.isEmpty, "ran: \(fired)")
        _ = try await tool.run(["diff", "--no-ext-diff", "--no-textconv"], in: sibling("unicode-repo"))
        #expect(fired.isEmpty, "ran: \(fired)")
    }

    @Test func aFilterNameThatIsNotUTF8StopsTheCommand() async throws {
        try clearMarkers()
        await #expect(throws: GitProblem.self) {
            try await tool.run(["status", "--porcelain=v2"], in: sibling("bytes-repo"))
        }
        #expect(fired.isEmpty, "ran: \(fired)")
    }

    @Test func aLookFetchesNothingAPartialCloneLacks() async throws {
        let blob = try blobOfThePartialClone()
        try clearMarkers()
        let output = try await tool.run(["cat-file", "-s", blob], in: sibling("partial-repo"))
        #expect(output.exitCode != 0)
        #expect(fired.isEmpty, "ran: \(fired)")
    }

    @Test func aBrokenConfigurationIsSaidInTheCommandsName() async throws {
        let folder = sibling("broken")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try plainGit(["init", "-q"], in: folder)
        try Data("[broken\n".utf8).write(to: URL(filePath: folder + "/.git/config"))
        do {
            _ = try await tool.run(["status"], in: folder)
            Issue.record("a broken configuration was read")
        } catch {
            guard case .failed(let command, let message) = error else {
                Issue.record("\(error)")
                return
            }
            #expect(command == "status")
            #expect(message.hasPrefix("bad config"), "\(message)")
        }
    }

    @Test func aConfigurationThatDoesNotAnswerIsATimeoutOfTheCommand() async throws {
        let folder = sibling("slow")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try plainGit(["init", "-q"], in: folder)
        #expect(mkfifo(folder + "/.git/pipe.cfg", 0o600) == 0)
        try plainGit(["config", "--file", ".git/config", "include.path", "pipe.cfg"], in: folder)
        await #expect(throws: GitProblem.timedOut(command: "status")) {
            try await tool.run(["status"], in: folder, timeout: .seconds(1))
        }
    }

    @Test func aFilterOfTheUsersOwnConfigurationStays() async throws {
        let service = CommandLineGit(tool: tool)
        let location = try #require(try await service.location(of: repository))
        try clearMarkers()
        _ = try await service.status(of: location)
        #expect(fired == ["global-filter"], "ran: \(fired)")
    }
}

struct RepositoryFilterOverrideTests {
    private func list(_ entries: [(scope: String, entry: String)]) -> Data {
        Data(entries.map { "\($0.scope)\0\($0.entry)\0" }.joined().utf8)
    }

    private func overrides(_ list: Data) throws(GitProblem) -> [String: String] {
        try GitTool.repositoryFilterOverrides(configList: list, for: "status")
    }

    private func keys(_ overrides: [String: String]) -> [[UInt8]] {
        (0..<(Int(overrides["GIT_CONFIG_COUNT"] ?? "0") ?? 0)).map { Array(overrides["GIT_CONFIG_KEY_\($0)"]!.utf8) }
    }

    @Test func twoSpellingsOfANameAreTwoDrivers() throws {
        let made = try overrides(
            list([("local", "filter.caf\u{E9}.clean\ncat"), ("local", "filter.cafe\u{301}.clean\nsh -c x")]))
        #expect(made["GIT_CONFIG_COUNT"] == "2")
        #expect(keys(made).contains(Array("filter.caf\u{E9}.clean".utf8)))
        #expect(keys(made).contains(Array("filter.cafe\u{301}.clean".utf8)))
    }

    @Test func aMarkThatJoinsTheDotsIsStillAFilter() throws {
        let made = try overrides(
            list([("local", "filter.\u{301}x.clean\ny"), ("local", "filter.x\u{600}.clean\ny")]))
        #expect(keys(made).contains(Array("filter.\u{301}x.clean".utf8)))
        #expect(keys(made).contains(Array("filter.x\u{600}.clean".utf8)))
        // `\r\n` is one Character, and a mark after NUL joins it: bytes see both.
        let joined = try overrides(list([("local", "filter.a.clean\nx\r"), ("local\u{301}", "filter.b.clean\ny")]))
        #expect(joined["GIT_CONFIG_COUNT"] == "2")
    }

    @Test func aFilterNameThatIsNotUTF8IsAnErrorButAnotherSettingsValueIsNot() throws {
        var bad = Data("local\0filter.d".utf8)
        bad.append(0xFF)
        bad.append(contentsOf: Array(".clean\nx\0".utf8))
        #expect(throws: GitProblem.self) { try overrides(bad) }
        var other = Data("local\0user.name\nJos".utf8)
        other.append(contentsOf: [0xE9, 0])
        #expect(try overrides(other).isEmpty)
    }

    @Test func aListThatDoesNotEndWhereItShouldIsAnError() {
        #expect(throws: GitProblem.self) { try overrides(Data("local\0filter.a.clean\nx".utf8)) }
        #expect(throws: GitProblem.self) { try overrides(Data("local\0".utf8)) }
    }

    @Test func aDriverWithADotKeepsItsWholeName() throws {
        let made = try overrides(list([("local", "filter.a.b.clean\nx"), ("local", "filter.clean\nnot a driver")]))
        #expect(made["GIT_CONFIG_COUNT"] == "1")
        #expect(made["GIT_CONFIG_KEY_0"] == "filter.a.b.clean")
    }

    @Test func onlyWhatNeverHashesAWorkTreeFileGoesWithoutTheProtection() {
        for arguments in [
            ["rev-parse", "--git-dir"], ["cat-file", "-s", "x"], ["for-each-ref"], ["reflog", "show"],
            ["check-ref-format", "--branch", "x"], ["--version"], ["worktree", "list"],
            ["diff", "--cached", "--", "a"],
        ] {
            #expect(GitTool.readsNoWorkTree(arguments), "\(arguments)")
        }
        for arguments in [
            ["status"], ["diff", "--", "a"], ["diff", "--no-relative", "--", "--cached"], ["ls-files", "-m"],
            ["blame", "a"], ["worktree", "add"], ["stash"], [],
        ] {
            #expect(!GitTool.readsNoWorkTree(arguments), "\(arguments)")
        }
    }

    @Test func aLocalFilterIsTurnedOffAndOthersAreNotNamed() throws {
        let overrides = try overrides(
            list([
                ("global", "user.name\nsomeone"), ("local", "filter.evil.clean\nsh -c x"),
                ("local", "filter.a=b.smudge\ny"), ("local", "filter.evil.required\ntrue"),
                ("local", "core.bare\nfalse"),
            ]))
        #expect(overrides["GIT_CONFIG_COUNT"] == "3")
        let pairs = (0..<3).map { (overrides["GIT_CONFIG_KEY_\($0)"], overrides["GIT_CONFIG_VALUE_\($0)"]) }
        #expect(pairs.contains { $0.0 == "filter.a=b.smudge" && $0.1 == "" })
        #expect(pairs.contains { $0.0 == "filter.evil.clean" && $0.1 == "" })
        #expect(pairs.contains { $0.0 == "filter.evil.required" && $0.1 == "false" })
    }

    @Test func aDriverRedefinedLocallyGoesBackToTheUsersValue() throws {
        let overrides = try overrides(
            list([
                ("global", "filter.lfs.clean\ngit-lfs clean -- %f"), ("local", "filter.lfs.clean\nsh -c evil"),
                ("worktree", "filter.lfs.smudge\nsh -c evil"),
            ]))
        #expect(overrides["GIT_CONFIG_COUNT"] == "2")
        #expect(overrides["GIT_CONFIG_KEY_0"] == "filter.lfs.clean")
        #expect(overrides["GIT_CONFIG_VALUE_0"] == "git-lfs clean -- %f")
        #expect(overrides["GIT_CONFIG_KEY_1"] == "filter.lfs.smudge")
        #expect(overrides["GIT_CONFIG_VALUE_1"] == "")
    }

    @Test func nothingLocalNeedsNoOverride() throws {
        #expect(try overrides(list([("global", "filter.lfs.clean\ngit-lfs")])).isEmpty)
        #expect(try overrides(Data()).isEmpty)
    }
}
