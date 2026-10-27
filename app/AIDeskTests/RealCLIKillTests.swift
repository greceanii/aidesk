import AIDeskCore
import AIDeskStore
import AppKit
import Darwin
import Foundation
import Testing

@testable import AIDesk

/// Phase 10 (10.3) with the real Claude Code and Codex: the app is killed
/// while the agent is live, then started again and the conversation is
/// resumed in its original folder. One short paid turn per CLI; the resume
/// sends no request. Off unless `AIDESK_REAL_CLI_KILL=1` reaches the test
/// process (`Scripts/test.sh cli-kill`).
///
/// The kill is played inside the test process, as a crash leaves things: the
/// store stops taking writes at that moment (`CrashableStore`, the dead app
/// writes nothing more), and the agent gets what the kernel sends when the
/// app's end closes its terminal — SIGHUP to the session's leader. What is
/// left of its process tree after 5 s is recorded (ADR-002 named this
/// unknown) and then ended by the test. The next launch on the same database
/// must show the run interrupted, start nothing, and resume the
/// conversation through the CLI with its hooks attached to the new launch
/// (Claude's resume report reaching it; Codex reports only with a prompt).
///
/// The data is in a temporary directory; the CLIs run in the fixture project
/// of `AIDESK_CLI_FIXTURE` (default: the phase 00 fixture). The global
/// configuration is not changed. Screens go to `validation/10-recovery/raw/cli/`.
@MainActor
@Suite(.serialized, .enabled(if: RealCLIKill.enabled, "set AIDESK_REAL_CLI_KILL=1"))
struct RealCLIKillTests {
    @Test func claudeIsResumedAfterTheAppWasKilled() async throws {
        try await RealCLIKill.killRestartAndResume(.claude, kittyFlags: 5, arguments: [])
    }

    @Test func codexIsResumedAfterTheAppWasKilled() async throws {
        try await RealCLIKill.killRestartAndResume(
            .codex, kittyFlags: 7, arguments: ["-c", "projects={\"\(RealCLI.fixture)\"={trust_level=\"trusted\"}}"])
    }
}

@MainActor
enum RealCLIKill {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.environment["AIDESK_REAL_CLI_KILL"] == "1" }

    static var raw: URL {
        let directory = FixturePaths.appDirectory.deletingLastPathComponent()
            .appending(path: "validation/10-recovery/raw/cli")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func launch(_ root: URL, store: any SessionStore) -> AppModel {
        let paths = AppPaths(root: root.appending(path: "data"), caches: root.appending(path: "caches"))
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: LoginShell.current(), homeDirectory: NSHomeDirectory(),
                appEnvironment: RealCLI.finderEnvironment,
                lang: SessionLocale.lang(for: Locale.current.identifier, available: SessionLocale.installedLocales())),
            store: store, recordings: paths, agentEventsRoot: root)
        model.shell.isWindowOpen = true
        return model
    }

    /// Every process whose parent chain reaches `leader`, with the leader.
    private static func tree(of leader: Int32) -> [ProcessRecord] {
        let all = ProcessInspector.allProcesses()
        var members: Set<Int32> = [leader]
        var grew = true
        while grew {
            grew = false
            for record in all where !members.contains(record.identity.pid) && members.contains(record.parent) {
                members.insert(record.identity.pid)
                grew = true
            }
        }
        return all.filter { members.contains($0.identity.pid) }
    }

    static func killRestartAndResume(_ provider: SessionProvider, kittyFlags: Int, arguments: [String]) async throws {
        let root = URL(filePath: "/tmp/aidesk-kill-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let database = root.appending(path: "data/metadata.sqlite")
        try FileManager.default.createDirectory(
            at: database.deletingLastPathComponent(), withIntermediateDirectories: true)
        let word = "KILLED\(provider == .claude ? "C" : "X")\(Int.random(in: 100...999))"

        // The first launch: one paid turn.
        let crashable = CrashableStore(try SQLiteSessionStore(url: database))
        let first = launch(root, store: crashable)
        await first.loadProjects()
        let project = first.addProject(directory: RealCLI.fixture)
        let item = try #require(first.newSession(provider, in: project.id, arguments: arguments))
        #expect(await eventually(.seconds(30)) { first.runtime.terminal(for: item.run) != nil })
        let terminal = try #require(first.runtime.terminal(for: item.run))
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        window.show(terminal)
        #expect(await eventually(.seconds(40)) { terminal.view.keyboardEnhancementFlags.rawValue == kittyFlags })
        try await Task.sleep(for: .seconds(2))
        first.runtime.write(Array("Reply with only the word \(word) and nothing else.".utf8), to: item.run)
        try await Task.sleep(for: .milliseconds(700))
        first.runtime.write([13], to: item.run)
        let finished = await eventually(.seconds(180)) { item.agentStatus.state == .taskCompleted }
        try await Task.sleep(for: .seconds(2))
        RealCLIResume.save(terminal, provider, "kill-1-turn")
        #expect(finished, "the turn did not finish")
        let reference = try #require(item.providerSessionRef, "no conversation reference")
        let leader = try #require(item.lifecycle.leader?.pid)
        await first.persistence.flush()

        // The kill: the store takes nothing more; the kernel's SIGHUP to the leader.
        let before = tree(of: leader)
        await crashable.crash()
        first.hub.stop()
        kill(leader, SIGHUP)
        try await Task.sleep(for: .seconds(5))
        let survivors = before.filter { ProcessInspector.isAlive($0.identity) }
        note(
            provider,
            "kill: \(before.count) processes in the tree, \(survivors.count) alive 5 s after SIGHUP to the leader"
                + (survivors.isEmpty ? "" : " (groups \(Set(survivors.map(\.processGroup)).sorted()))"))
        for survivor in survivors { kill(survivor.identity.pid, SIGKILL) }
        window.close()

        // The restart on the same database: interrupted, nothing started, resume offered.
        let second = launch(root, store: try SQLiteSessionStore(url: database))
        defer { second.hub.stop() }
        await second.loadProjects()
        let restored = try #require(second.session(item.id))
        #expect(second.runsStarted == 0)
        #expect(restored.lifecycle.state == .unknown, "the killed run is not interrupted: \(restored.lifecycle.state)")
        #expect(restored.providerSessionRef == reference)
        #expect(second.canResume(restored))

        // The resume: a new run in the original folder, the conversation shown again.
        second.startNewRun(restored, resuming: true)
        #expect(await eventually(.seconds(30)) { second.runtime.terminal(for: restored.run) != nil })
        let resumed = try #require(second.runtime.terminal(for: restored.run))
        let window2 = TestWindow(size: NSSize(width: 1100, height: 700))
        defer { window2.close() }
        window2.show(resumed)
        #expect(await eventually(.seconds(40)) { resumed.view.keyboardEnhancementFlags.rawValue == kittyFlags })
        let shown = await eventually(.seconds(30)) {
            RealCLI.screen(resumed).contains(word) || resumed.text.contains(word)
        }
        try await Task.sleep(for: .seconds(2))
        RealCLIResume.save(resumed, provider, "kill-2-resumed")
        #expect(shown, "the resumed CLI does not show the earlier conversation")
        #expect(restored.hooks == .attached, "the resumed run's hooks: \(restored.hooks)")
        if provider == .claude {
            // Claude reports its resume (SessionStart, source=resume). Codex
            // sends SessionStart with the first prompt only (phases 00, 04, 05),
            // so its hooks reaching the new launch would take a paid turn; the
            // transport after a restart is T06's check.
            let started = await eventually(.seconds(30)) {
                restored.agentEvents.contains { $0.metadata["event"] == "SessionStart" }
            }
            #expect(started, "the resumed run's hooks did not reach the new launch")
        }
        let folder = restored.resumedLeaderFolder
        note(provider, "resumed run's folder: \(folder ?? "unknown"), fixture \(RealCLI.realPath(RealCLI.fixture))")
        #expect(folder == RealCLI.realPath(RealCLI.fixture), "the resume did not run in the original folder")
        let stopped = await second.runtime.stop(restored.run, mode: .graceful(timeout: .seconds(8), then: .standard))
        #expect(stopped.lifecycle.exitCode == 0)
        await second.finishSavingForQuit()
        let runs = try await second.persistence.store.runs(of: item.id)
        #expect(runs.count == 2)
        #expect(runs.last?.resumed == reference)
        await second.stopAll(mode: .forced(.standard))
    }

    static func note(_ provider: SessionProvider, _ text: String) {
        print("REAL-CLI-KILL \(provider.rawValue): \(text)")
        let line = "\(provider.rawValue): \(text)\n"
        if let handle = FileHandle(forWritingAtPath: raw.appending(path: "notes.txt").path) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(to: raw.appending(path: "notes.txt"), atomically: true, encoding: .utf8)
        }
    }
}

extension SessionItem {
    /// The working directory of the live run's leader, from the kernel.
    fileprivate var resumedLeaderFolder: String? {
        lifecycle.leader.flatMap { ProcessInspector.workingDirectory(of: $0.pid) }.map(RealCLI.realPath)
    }
}
