import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// Sessions as the window drives them: launch, Stop, Close and Quit around
/// the runtime (phase 02 review fixes).
@MainActor
@Suite(.serialized)
struct AppModelTests {
    /// A home with startup files made for the test (ZDOTDIR); the user's own
    /// files are not read.
    private final class Home {
        let directory: URL

        init(zshrc: String = "") throws {
            directory = try FixturePaths.makeTemporaryDirectory(named: "model-home")
            try zshrc.write(to: directory.appending(path: ".zshrc"), atomically: true, encoding: .utf8)
        }

        deinit { try? FileManager.default.removeItem(at: directory) }

        @MainActor func model() -> AppModel {
            AppModel(
                host: LoginShellLaunchProfileResolver.Host(
                    loginShell: LoginShell(path: "/bin/zsh"), homeDirectory: directory.path,
                    appEnvironment: [
                        "HOME": directory.path, "ZDOTDIR": directory.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
                    ],
                    lang: "en_US.UTF-8"))
        }
    }

    /// Stop while the login shell is probed: the launch never starts, and
    /// Quit counts the session while it is being resolved.
    @Test func stopWhileResolvingCancelsTheLaunch() async throws {
        let home = try Home(zshrc: "sleep 1\n")
        let model = home.model()
        let item = model.newSession(.shell, arguments: ["-f"])
        #expect(item.isResolving)
        #expect(model.liveRunCount == 1)

        model.stop(item)
        #expect(!item.isLive)
        #expect(item.stateDescription == "stopped before it started")
        #expect(model.liveRunCount == 0)
        // Longer than the probe: the resolved launch must not start now.
        try await Task.sleep(for: .seconds(2.5))
        #expect(model.runtime.lifecycle(of: item.run) == nil)
        #expect(model.runtime.liveRuns.isEmpty)
        model.close(item)
        #expect(model.sessions.isEmpty)
    }

    /// Right after the start the session already shows the runtime's state,
    /// so Close cannot drop a run that is running.
    @Test func closeRightAfterTheStartKeepsTheRunningSession() async throws {
        let home = try Home()
        let model = home.model()
        let item = try model.addResolvedSession(title: "silent") { run in
            FixtureLaunch.zsh("silent.sh", run: run)
        }
        #expect(item.isLive)
        model.close(item)
        #expect(model.sessions.contains { $0 === item })
        #expect(model.runtime.terminal(for: item.run) != nil)
        await model.stopAll(mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        #expect(await eventually { !item.isLive })
        model.close(item)
        #expect(model.sessions.isEmpty)
    }

    @Test func aFailedStartIsShownAndCanBeClosed() async throws {
        let home = try Home()
        let model = home.model()
        let missing = home.directory.appending(path: "gone").path
        #expect(throws: LaunchProblem.workingDirectoryMissing(path: missing)) {
            try model.addResolvedSession(title: "missing") { run in
                FixtureLaunch.zsh("silent.sh", in: missing, run: run)
            }
        }
        let item = try #require(model.sessions.last)
        #expect(!item.isLive)
        #expect(item.stateDescription.hasPrefix("failed: "))
        model.close(item)
        #expect(model.sessions.isEmpty)
    }
}
