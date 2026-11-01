import AIDeskTestSupport
import Foundation
import Testing

@testable import AIDeskCore

/// Phase 17, SEC-01: looking at a hostile repository runs nothing of it.
/// `Fixtures/hostile/make-repo.sh` makes it under a temporary folder; every
/// payload only touches a marker there.
struct HostileRepositoryTests {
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

    private var fired: Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: markers.path)) ?? [])
    }

    private func clearMarkers() throws {
        for name in fired { try FileManager.default.removeItem(at: markers.appending(path: name)) }
    }

    /// The control: outside `GitTool`, the same status does run the filters,
    /// so a clean result below says something.
    private func plainGit(_ arguments: [String]) throws {
        let git = Process()
        git.executableURL = URL(filePath: tool.executable)
        git.arguments = ["--no-optional-locks"] + arguments
        git.currentDirectoryURL = URL(filePath: repository)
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

    @Test func aFilterOfTheUsersOwnConfigurationStays() async throws {
        let service = CommandLineGit(tool: tool)
        let location = try #require(try await service.location(of: repository))
        try clearMarkers()
        _ = try await service.status(of: location)
        #expect(fired == ["global-filter"], "ran: \(fired)")
    }
}

struct RepositoryFilterOverrideTests {
    private func list(_ entries: [(scope: String, entry: String)]) -> String {
        entries.map { "\($0.scope)\0\($0.entry)\0" }.joined()
    }

    @Test func aLocalFilterIsTurnedOffAndOthersAreNotNamed() {
        let overrides = GitTool.repositoryFilterOverrides(
            configList: list([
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

    @Test func aDriverRedefinedLocallyGoesBackToTheUsersValue() {
        let overrides = GitTool.repositoryFilterOverrides(
            configList: list([
                ("global", "filter.lfs.clean\ngit-lfs clean -- %f"), ("local", "filter.lfs.clean\nsh -c evil"),
                ("worktree", "filter.lfs.smudge\nsh -c evil"),
            ]))
        #expect(overrides["GIT_CONFIG_COUNT"] == "2")
        #expect(overrides["GIT_CONFIG_KEY_0"] == "filter.lfs.clean")
        #expect(overrides["GIT_CONFIG_VALUE_0"] == "git-lfs clean -- %f")
        #expect(overrides["GIT_CONFIG_KEY_1"] == "filter.lfs.smudge")
        #expect(overrides["GIT_CONFIG_VALUE_1"] == "")
    }

    @Test func nothingLocalNeedsNoOverride() {
        #expect(GitTool.repositoryFilterOverrides(configList: list([("global", "filter.lfs.clean\ngit-lfs")])).isEmpty)
        #expect(GitTool.repositoryFilterOverrides(configList: "").isEmpty)
    }
}
