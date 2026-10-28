import AIDeskCore
import AIDeskTestSupport
import Foundation
import Synchronization
import Testing

/// The arguments of every Git command a service ran.
private final class SwitchLog: Sendable {
    private let commands = Mutex<[String]>([])
    var arguments: [String] { commands.withLock { $0 } }
    func add(_ arguments: [String]) { commands.withLock { $0 += arguments } }
}

/// The branch popup's Git (phase 11, P3.A), on fixture repositories only:
/// the lists, the recent branches, and `git switch` that Git may refuse.
struct BranchesTests {
    /// main, f1 and f2 with different README files; origin/main and
    /// origin/f3 as remote-tracking refs (no network: the remote is a name).
    private func setUp() async throws -> (GitFixture, CommandLineGit, GitLocation, SwitchLog) {
        let fixture = try await GitFixture(name: "branches é")
        try fixture.write("README.md", "main\n")
        try await fixture.commit()
        try await fixture.run("branch", "f1")
        try await fixture.run("switch", "-q", "-c", "f2")
        try fixture.write("README.md", "f2\n")
        try await fixture.commit("f2")
        try await fixture.run("switch", "-q", "f1")
        try await fixture.run("switch", "-q", "main")
        try await fixture.run("tag", "v1")
        try await fixture.run("remote", "add", "origin", fixture.sibling("nowhere.git"))
        try await fixture.run("update-ref", "refs/remotes/origin/main", "HEAD")
        try await fixture.run("update-ref", "refs/remotes/origin/f3", "f2")
        try await fixture.run("symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main")
        try await fixture.run("config", "branch.main.remote", "origin")
        try await fixture.run("config", "branch.main.merge", "refs/heads/main")
        let commands = SwitchLog()
        let service = fixture.service { arguments, _ in commands.add(arguments) }
        let location = try #require(try await service.location(of: fixture.root))
        return (fixture, service, location, commands)
    }

    @Test func localRemoteAndRecentBranchesAreListed() async throws {
        let (fixture, service, location, _) = try await setUp()
        // The fixture's folder lives as long as the fixture.
        defer { withExtendedLifetime(fixture) {} }
        let list = try await service.branches(of: location)
        #expect(list.local.map(\.name) == ["f1", "f2", "main"])
        #expect(list.remote.map(\.name) == ["origin/f3", "origin/main"], "origin/HEAD is left out")
        #expect(list.local.first { $0.isCurrent }?.name == "main")
        #expect(list.local.first { $0.name == "main" }?.upstream == "origin/main")
        #expect(list.local.allSatisfy { $0.date != nil })
        #expect(list.recent == ["f1", "f2"], "newest first, the current one left out")
        #expect(list.remote.first?.localName == "f3")
    }

    @Test func switchingIsNeverForcedAndGitsRefusalIsTold() async throws {
        let (fixture, service, location, commands) = try await setUp()
        try await service.checkout(.branch("f1"), at: location)
        #expect(location.readHead() == .branch("f1"))
        // A change f2 would overwrite: Git refuses, the file and HEAD stay.
        try fixture.write("README.md", "mine\n")
        await #expect(throws: GitProblem.self) { try await service.checkout(.branch("f2"), at: location) }
        do {
            try await service.checkout(.branch("f2"), at: location)
        } catch {
            #expect(error.description.contains("would be overwritten"), "\(error.description)")
        }
        #expect(location.readHead() == .branch("f1"))
        #expect(try String(contentsOfFile: fixture.root + "/README.md", encoding: .utf8) == "mine\n")
        try await fixture.run("checkout", "--", "README.md")
        // A remote branch becomes a local one tracking it.
        try await service.checkout(.remote("origin/f3"), at: location)
        #expect(location.readHead() == .branch("f3"))
        #expect(try await fixture.run("rev-parse", "--abbrev-ref", "f3@{upstream}").hasPrefix("origin/f3"))
        // A tag or commit: detached.
        try await service.checkout(.revision("v1"), at: location)
        guard case .detached = location.readHead() else {
            Issue.record("not detached")
            return
        }
        await #expect(throws: GitProblem.self) { try await service.checkout(.revision("no-such"), at: location) }
        await #expect(throws: GitProblem.self) { try await service.checkout(.branch("-f"), at: location) }
        // A branch name is not guessed from a remote one.
        await #expect(throws: GitProblem.self) { try await service.checkout(.branch("nothing"), at: location) }
        let all = commands.arguments
        #expect(!all.contains("--force") && !all.contains("-f") && !all.contains("--discard-changes"))
    }

    @Test func theReflogGivesRecentBranchesOnceEach() {
        let reflog = """
            checkout: moving from f2 to main
            commit: work
            checkout: moving from main to f2
            checkout: moving from gone to main
            checkout: moving from f1 to gone
            checkout: moving from main to f1
            """
        #expect(
            GitBranches.recentBranches(fromReflog: reflog, current: "main", local: ["main", "f1", "f2"]) == [
                "f2", "f1",
            ])
    }
}
