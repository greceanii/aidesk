import AIDeskTestSupport
import Darwin
import Foundation
import Testing

struct FixtureProcessRunnerTests {
    @Test func reportsTheExitCodeAndOutput() async throws {
        let result = try await FixtureProcessRunner.run(FixturePaths.fixture("exit-with.sh"), ["3"])
        #expect(result.termination == .exited(code: 3))
        #expect(result.output == "EXIT 3\n")
        #expect(!result.timedOut)
    }

    @Test func passesExactlyTheGivenDirectoryAndEnvironment() async throws {
        // A path with a space and Cyrillic letters (escaped, so the source stays ASCII).
        let name = "proj \u{043F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}"
        let directory = try FixturePaths.makeTemporaryDirectory(named: name)
        defer { try? FileManager.default.removeItem(at: directory) }
        var environment = FixtureProcessRunner.finderEnvironment
        environment["FIXTURE_VALUE"] = "a b \"c\""
        let result = try await FixtureProcessRunner.run(
            FixturePaths.fixture("print-context.sh"), workingDirectory: directory.path, environment: environment)
        #expect(result.termination == .exited(code: 0))
        #expect(result.output.contains("CWD \(Self.realPath(directory))\n"))
        #expect(result.output.contains("PATH /usr/bin:/bin:/usr/sbin:/sbin\n"))
        #expect(result.output.contains("VALUE a b \"c\"\n"))
        // Nothing of the test process environment leaks into the fixture.
        #expect(ProcessInfo.processInfo.environment["TMPDIR"] != nil)
        #expect(result.output.contains("TMPDIR unset\n"))
    }

    /// zsh reads `$ZDOTDIR/.zshenv` even with an empty environment unless it
    /// runs with `-f`. A startup file made for this test must not reach the
    /// fixtures or the zsh that `spawn-tree.sh` starts inside.
    @Test func fixturesIgnoreShellStartupFiles() async throws {
        let startupDirectory = try FixturePaths.makeTemporaryDirectory(named: "zdotdir")
        defer { try? FileManager.default.removeItem(at: startupDirectory) }
        try "echo STARTUP-FILE-READ\nexport FIXTURE_VALUE=changed-by-startup\n".write(
            to: startupDirectory.appending(path: ".zshenv"), atomically: true, encoding: .utf8)
        var environment = FixtureProcessRunner.finderEnvironment
        environment["ZDOTDIR"] = startupDirectory.path
        environment["FIXTURE_VALUE"] = "requested-by-test"

        let context = try await FixtureProcessRunner.run(
            FixturePaths.fixture("print-context.sh"), environment: environment)
        #expect(context.output.contains("VALUE requested-by-test\n"))
        #expect(!context.output.contains("STARTUP-FILE-READ"))
        let tree = try await FixtureProcessRunner.run(FixturePaths.fixture("spawn-tree.sh"), environment: environment)
        #expect(tree.output.contains("TREE-READY\n"))
        #expect(!tree.output.contains("STARTUP-FILE-READ"))
    }

    @Test func killsChildrenTheFixtureLeftBehind() async throws {
        let result = try await FixtureProcessRunner.run(FixturePaths.fixture("spawn-tree.sh"))
        #expect(result.termination == .exited(code: 0))
        let pids = Self.pids(in: result.output)
        #expect(pids.count == 2)
        for pid in pids {
            #expect(await Self.isGone(pid), "process \(pid) survived")
        }
    }

    @Test func timeoutKillsTheWholeGroup() async throws {
        let result = try await FixtureProcessRunner.run(
            FixturePaths.fixture("spawn-tree.sh"), ["--wait"], timeout: .milliseconds(1500))
        #expect(result.timedOut)
        #expect(result.termination == .signaled(SIGKILL))
        let pids = Self.pids(in: result.output)
        #expect(pids.count == 2)
        for pid in pids {
            #expect(await Self.isGone(pid), "process \(pid) survived")
        }
    }

    @Test func missingExecutableThrows() async {
        await #expect(throws: FixtureLaunchError.self) {
            try await FixtureProcessRunner.run("/nonexistent/aidesk-fixture")
        }
    }

    /// A working directory the fixture cannot get is an error, not a run in
    /// the test process's directory.
    @Test func unusableWorkingDirectoryThrows() async {
        let tooLong = "/" + String(repeating: "a", count: Int(PATH_MAX) + 1)
        let error = await #expect(throws: FixtureLaunchError.self) {
            try await FixtureProcessRunner.run(FixturePaths.fixture("print-context.sh"), workingDirectory: tooLong)
        }
        #expect(error?.code == ENAMETOOLONG)
    }

    /// The path as `pwd -P` prints it. Foundation's `resolvingSymlinksInPath`
    /// drops the `/private` of `/private/var`, so the C call is used.
    private static func realPath(_ url: URL) -> String {
        guard let resolved = realpath(url.path, nil) else { return url.path }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// PIDs from the `CHILD <pid>` and `GRANDCHILD <pid>` lines.
    private static func pids(in output: String) -> [pid_t] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ")
            guard parts.count == 2, parts[0] == "CHILD" || parts[0] == "GRANDCHILD" else { return nil }
            return pid_t(parts[1])
        }
    }

    /// Killed orphans are reaped by launchd shortly after they die.
    private static func isGone(_ pid: pid_t) async -> Bool {
        for _ in 0..<50 {
            if kill(pid, 0) == -1 && errno == ESRCH { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }
}
