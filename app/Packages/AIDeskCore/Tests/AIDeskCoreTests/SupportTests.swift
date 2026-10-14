import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

struct TimeTests {
    @Test func monotonicDurationIgnoresWallClockJumps() {
        let clock = ManualTimeSource()
        let start = clock.now()
        clock.advance(by: .seconds(90))
        // The user moves the clock back by a day.
        clock.setWallClock(start.wall.addingTimeInterval(-86_400))
        let end = clock.now()
        #expect(end.monotonic.duration(since: start.monotonic) == .seconds(90))
        #expect(end.wall < start.wall)
    }

    @Test func durationIsNeverNegative() {
        let later = MonotonicInstant(nanoseconds: 2_000)
        let earlier = MonotonicInstant(nanoseconds: 1_000)
        #expect(earlier.duration(since: later) == .zero)
        #expect(later.duration(since: earlier) == .nanoseconds(1_000))
        #expect(earlier.advanced(by: .milliseconds(1)) == MonotonicInstant(nanoseconds: 1_001_000))
    }

    @Test func systemMonotonicClockDoesNotGoBack() {
        let clock = SystemTimeSource()
        let first = clock.now().monotonic
        let second = clock.now().monotonic
        #expect(second >= first)
        #expect(first.nanoseconds > 0)
    }
}

struct AppPathsTests {
    @Test func everythingLivesUnderTheInjectedRoots() throws {
        let root = URL(filePath: "/private/tmp/aidesk-paths-test/support", directoryHint: .isDirectory)
        let caches = URL(filePath: "/private/tmp/aidesk-paths-test/caches", directoryHint: .isDirectory)
        let paths = AppPaths(root: root, caches: caches)
        #expect(paths.metadataDatabase.path == "/private/tmp/aidesk-paths-test/support/metadata.sqlite")
        #expect(paths.transcripts.path == "/private/tmp/aidesk-paths-test/support/transcripts")
        #expect(paths.checkpoints.path.hasPrefix(root.path))
        #expect(paths.diagnostics.path.hasPrefix(root.path))

        let ids = SequentialIDSource()
        let run = RunIdentity(session: ids.makeID(), run: ids.makeID())
        #expect(
            paths.transcriptDirectory(for: run).path
                == "/private/tmp/aidesk-paths-test/support/transcripts/\(run.session)/\(run.run)")
    }

    @Test func standardPathsUseApplicationSupportAndCaches() throws {
        let paths = try AppPaths.standard(bundleIdentifier: "dev.aidesk.AIDesk")
        #expect(paths.root.path.hasSuffix("/Library/Application Support/AIDesk"))
        #expect(paths.caches.path.hasSuffix("/Library/Caches/dev.aidesk.AIDesk"))
    }
}

struct LaunchDiagnosticsTests {
    private let finderLike = [
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        "HOME": "/Users/someone",
        "ANTHROPIC_API_KEY": "sk-ant-not-a-real-key",
        "GITHUB_TOKEN": "ghp_not_a_real_token",
    ]

    @Test func showsOnlyAllowListedVariables() {
        let diagnostics = LaunchDiagnostics(
            environment: finderLike, loginShell: "/bin/zsh", loginShellIsExecutable: true, workingDirectory: "/")
        let text = diagnostics.items.map { "\($0.name)=\($0.value)" }.joined(separator: "\n")
        #expect(!text.contains("sk-ant"))
        #expect(!text.contains("ghp_"))
        #expect(!text.contains("ANTHROPIC_API_KEY"))
        #expect(!text.contains("/Users/someone"))
        #expect(value(diagnostics, "other variables") == "3 (not shown)")
    }

    @Test func reportsAFinderLaunchAsItIs() {
        let diagnostics = LaunchDiagnostics(
            environment: finderLike, loginShell: "/bin/zsh", loginShellIsExecutable: true, workingDirectory: "/")
        #expect(value(diagnostics, "PATH") == "/usr/bin:/bin:/usr/sbin:/sbin")
        #expect(value(diagnostics, "LANG") == "not set")
        #expect(value(diagnostics, "working directory") == "/")
        #expect(value(diagnostics, "login shell") == "/bin/zsh")
    }

    @Test func reportsAMissingOrBrokenShell() {
        let missing = LaunchDiagnostics(
            environment: [:], loginShell: nil, loginShellIsExecutable: false, workingDirectory: "/")
        #expect(value(missing, "login shell") == "not found")
        let broken = LaunchDiagnostics(
            environment: [:], loginShell: "/opt/none/zsh", loginShellIsExecutable: false, workingDirectory: "/")
        #expect(value(broken, "login shell") == "/opt/none/zsh (not executable)")
    }

    @Test func currentProcessHasAShellAndSystemFacts() {
        let diagnostics = LaunchDiagnostics.current(extra: [.init(name: "app", value: "test")])
        #expect(value(diagnostics, "app") == "test")
        #expect(value(diagnostics, "CPU architecture") == "arm64")
        #expect(value(diagnostics, "macOS")?.isEmpty == false)
    }

    private func value(_ diagnostics: LaunchDiagnostics, _ name: String) -> String? {
        diagnostics.items.first { $0.name == name }?.value
    }
}
