import AIDeskCore
import AIDeskStore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// Phase 05 smoke tests with the real Claude Code and Codex (P-G): a saved
/// session survives a restart of the app and its conversation is resumed
/// through the app's own path — the SQLite store, the restore, the history,
/// `startNewRun(resuming:)`, the launch profile and the hooks. One short paid
/// turn per CLI; the resume and Claude's `/clear` send no request. Off unless
/// `AIDESK_REAL_CLI_RESUME=1` reaches the test process (`Scripts/test.sh
/// cli-resume`).
///
/// Phase 08 adds, with no further paid request: the session's timeline from
/// the saved log (the turn as a task with its measured time, the history
/// opened and the resume as different rows, no reattach), and a resume of a
/// conversation that does not exist (a random ID): the CLI's refusal must be
/// said as a failed resume, from the exit code and the time alone.
///
/// The data (database, recordings, event socket) is in a temporary directory;
/// the CLIs run in the fixture project of `AIDESK_CLI_FIXTURE` (default: the
/// phase 00 fixture). The global configuration is not changed. Screens go to
/// `validation/05-persistence-history/raw/cli/` (not in Git).
@MainActor
@Suite(.serialized, .enabled(if: RealCLIResume.enabled, "set AIDESK_REAL_CLI_RESUME=1"))
struct RealCLIResumeTests {
    @Test func claudeIsResumedAfterARestartAndFollowsClear() async throws {
        try await RealCLIResume.saveRestartAndResume(.claude, kittyFlags: 5, arguments: [])
    }

    /// Phase 08, no request to the model: Claude Code started without a
    /// prompt, `/clear` (the reference follows the new session), then a
    /// resume of a conversation that does not exist (refused, said so).
    @Test func claudeFollowsClearAndARefusedResumeIsSaidWithoutARequest() async throws {
        try await RealCLIResume.clearAndRefusedResumeWithoutARequest()
    }

    @Test func codexIsResumedAfterARestart() async throws {
        try await RealCLIResume.saveRestartAndResume(
            .codex, kittyFlags: 7, arguments: ["-c", "projects={\"\(RealCLI.fixture)\"={trust_level=\"trusted\"}}"])
    }
}

@MainActor
enum RealCLIResume {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.environment["AIDESK_REAL_CLI_RESUME"] == "1" }

    static var raw: URL {
        let directory = FixturePaths.appDirectory.deletingLastPathComponent()
            .appending(path: "validation/05-persistence-history/raw/cli")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// A launch of the app on `root`: the store, the recordings and the hooks there.
    private static func launch(_ root: URL) throws -> AppModel {
        let paths = AppPaths(root: root.appending(path: "data"), caches: root.appending(path: "caches"))
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: LoginShell.current(), homeDirectory: NSHomeDirectory(),
                appEnvironment: RealCLI.finderEnvironment,
                lang: SessionLocale.lang(for: Locale.current.identifier, available: SessionLocale.installedLocales())),
            store: try SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths, agentEventsRoot: root)
        model.launchAdditions = RealCLI.withoutUpdates
        model.shell.isWindowOpen = true
        return model
    }

    static func saveRestartAndResume(_ provider: SessionProvider, kittyFlags: Int, arguments: [String]) async throws {
        let root = URL(filePath: "/tmp/aidesk-resume-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let word = "PERSISTED\(provider == .claude ? "C" : "X")\(Int.random(in: 100...999))"

        // The first launch: one turn, then the CLI's own exit and Quit.
        let first = try launch(root)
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
        save(terminal, provider, "1-first-turn")
        #expect(finished, "the turn did not finish")
        let reference = try #require(item.providerSessionRef, "no conversation reference")
        note(provider, "reference after the turn: \(reference.value)")
        let outcome = await first.runtime.stop(item.run, mode: .graceful(timeout: .seconds(8), then: .standard))
        #expect(outcome.lifecycle.exitCode == 0)
        #expect(await eventually { !item.isLive })
        window.close()
        await first.finishSavingForQuit()
        first.hub.stop()

        // The restart: the session, its reference and its history are back; nothing runs.
        let second = try launch(root)
        defer { second.hub.stop() }
        await second.loadProjects()
        let restored = try #require(second.session(item.id))
        #expect(second.runsStarted == 0)
        #expect(restored.providerSessionRef == reference)
        #expect(second.canResume(restored))
        let history = second.history(for: restored)
        await second.loadHistory(history, of: restored)
        try history.text.write(
            to: raw.appending(path: "\(provider.rawValue)-2-history.txt"), atomically: true, encoding: .utf8)
        #expect(history.text.contains(word), "the history does not show the reply")
        note(
            provider,
            "history: \(restored.recording.recordedBytes) bytes recorded, "
                + "page \(history.page?.startOffset ?? 0)..<\(history.page?.endOffset ?? 0)"
        )

        // The resume: a new run of the CLI's own resume, the conversation shown again.
        let oldRun = restored.run
        second.startNewRun(restored, resuming: true)
        #expect(restored.run != oldRun)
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
        save(resumed, provider, "3-resumed")
        #expect(shown, "the resumed CLI does not show the earlier conversation")
        let started = await eventually(.seconds(30)) {
            restored.agentEvents.contains { $0.metadata["event"] == "SessionStart" }
        }
        let reported = restored.agentEvents.compactMap { $0.metadata["providerSession"] }
        note(
            provider,
            "hooks of the resumed run: \(started ? "SessionStart" : "no SessionStart"), sessions \(Set(reported))")
        #expect(restored.providerSessionRef?.provider == provider)
        note(provider, "reference after the resume: \(restored.providerSessionRef?.value ?? "none")")

        if provider == .claude {
            // `/clear` starts a new Claude session: the reference follows it
            // (the user's decision, phase 05). No request is sent.
            let before = restored.providerSessionRef
            // Typed once Claude reported it is ready (SessionStart of the resume).
            #expect(await eventually(.seconds(30)) { restored.agentStatus.state == .idle })
            try await Task.sleep(for: .seconds(1))
            second.runtime.write(Array("/clear".utf8), to: restored.run)
            try await Task.sleep(for: .milliseconds(700))
            second.runtime.write([13], to: restored.run)
            let changed = await eventually(.seconds(30)) { restored.providerSessionRef != before }
            save(resumed, provider, "4-after-clear")
            for event in restored.agentEvents where event.source == .providerHook {
                note(
                    provider,
                    "hook \(event.metadata["event"] ?? "?") source=\(event.metadata["source"] ?? "-") "
                        + "reason=\(event.metadata["reason"] ?? "-") session=\(event.metadata["providerSession"] ?? "-") "
                        + "at \(event.occurredAt.timeIntervalSince1970)")
            }
            note(
                provider,
                "reference after /clear: \(restored.providerSessionRef?.value ?? "none") (changed: \(changed))")
            #expect(changed, "the reference did not follow /clear")
        }
        let stopped = await second.runtime.stop(restored.run, mode: .graceful(timeout: .seconds(8), then: .standard))
        #expect(stopped.lifecycle.exitCode == 0)
        #expect(await eventually { !restored.isLive })
        await second.finishSavingForQuit()

        let runs = try await second.persistence.store.runs(of: item.id)
        #expect(runs.count == 2)
        #expect(runs.last?.resumed == reference)
        let events = try await second.persistence.store.events(of: item.id, after: nil, limit: 500)
        let kinds = Set(events.map(\.kind))
        for kind in [SessionEvent.Kind.sessionCreated, .runStarted, .runExited, .historyOpened, .providerResumed] {
            #expect(kinds.contains(kind), "no \(kind) in the log")
        }
        if provider == .claude {
            let change = events.last { $0.kind == .providerSessionChanged }
            note(provider, "logged change: \(change?.metadata ?? [:])")
            #expect(change != nil)
        }
        note(provider, "log: \(events.count) events, kinds \(kinds.map(\.rawValue).sorted())")

        // Phase 08: the timeline of the saved log.
        let timeline = SessionTimeline.build(
            events: events, notes: try await second.persistence.store.notes(of: item.id))
        for task in timeline.tasks {
            note(provider, "task: \(task.result.rawValue), \(DurationText.text(task.duration)), \(task.reliability)")
        }
        #expect(timeline.tasks.first?.result == .completed, "the turn is not a finished task")
        if case .measured = timeline.tasks.first?.duration {} else { Issue.record("the turn's time is not measured") }
        let categories = timeline.entries.map(\.category)
        #expect(categories.contains(.history) && categories.contains(.resume))
        #expect(!categories.contains(.reattach), "a resume is never a reattach")
        #expect(timeline.runs.last?.resumed == reference.value)
        #expect(timeline.runs.last?.isFailedResume == false)
        try timeline.entries.map { "\($0.date) \($0.title) · \($0.detail ?? "") · \($0.source.displayName)" }
            .joined(separator: "\n")
            .write(to: raw08.appending(path: "\(provider.rawValue)-timeline.txt"), atomically: true, encoding: .utf8)

        // Phase 08: a conversation that does not exist. No request is sent.
        try await refusedResume(provider, in: second, project: project.id)
        await second.stopAll(mode: .forced(.standard))
    }

    /// A resume of a random conversation ID: the CLI refuses it (no request
    /// to the model) and the app says it is a failed resume.
    static func refusedResume(_ provider: SessionProvider, in second: AppModel, project: ProjectID) async throws {
        let missing = try #require(
            second.addRecord(title: "Missing conversation", provider: provider, in: project, visibility: .visible))
        let bogus = ProviderSessionRef(provider: provider, value: UUID().uuidString.lowercased())
        missing.providerSessionRef = bogus
        second.startNewRun(missing, resuming: true)
        let ended = await eventually(.seconds(45)) { !missing.isLive && !missing.isResolving }
        if let refused = second.runtime.terminal(for: missing.run) {
            try RealCLI.screen(refused).write(
                to: raw08.appending(path: "\(provider.rawValue)-refused-resume.txt"), atomically: true,
                encoding: .utf8)
        }
        note(
            provider,
            "resume of \(bogus.value): ended \(ended), \(missing.stateDescription), "
                + "after \(missing.runLength.map(DurationText.text) ?? "?"), failed resume \(missing.isFailedResume)")
        for line in missing.resumeProblems(afterEndedRun: true, folderIsGone: false) {
            note(provider, "banner: \(line)")
        }
        if !ended {
            _ = await second.runtime.stop(missing.run, mode: .graceful(timeout: .seconds(8), then: .standard))
        }
        #expect(ended, "the CLI did not end on a conversation that does not exist")
        #expect(missing.isFailedResume, "the refusal is not said as a failed resume")
        await second.persistence.flush()
        let missingLog = try await second.persistence.store.events(of: missing.id, after: nil, limit: 100)
        let refusedRun = SessionTimeline.build(events: missingLog).runs.last
        #expect(refusedRun?.isFailedResume == true)
        note(provider, "timeline: \(SessionTimeline.build(events: missingLog).entries.map(\.title))")
    }

    static func clearAndRefusedResumeWithoutARequest() async throws {
        let root = URL(filePath: "/tmp/aidesk-clear-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try launch(root)
        defer { model.hub.stop() }
        await model.loadProjects()
        let project = model.addProject(directory: RealCLI.fixture)
        let item = try #require(model.newSession(.claude, in: project.id))
        #expect(await eventually(.seconds(30)) { model.runtime.terminal(for: item.run) != nil })
        let terminal = try #require(model.runtime.terminal(for: item.run))
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        defer { window.close() }
        window.show(terminal)
        #expect(await eventually(.seconds(40)) { item.agentStatus.state == .idle }, "Claude did not report it is ready")
        let before = try #require(item.providerSessionRef)
        try await Task.sleep(for: .seconds(1))
        model.runtime.write(Array("/clear".utf8), to: item.run)
        try await Task.sleep(for: .milliseconds(700))
        model.runtime.write([13], to: item.run)
        let changed = await eventually(.seconds(30)) { item.providerSessionRef != before }
        save(terminal, .claude, "08-after-clear")
        for event in item.agentEvents where event.source == .providerHook {
            note(
                .claude,
                "08 hook \(event.metadata["event"] ?? "?") source=\(event.metadata["source"] ?? "-") "
                    + "session=\(event.metadata["providerSession"] ?? "-") ignored=\(event.metadata["ignored"] ?? "-")")
        }
        note(
            .claude, "08 reference \(before.value) → \(item.providerSessionRef?.value ?? "none") (changed: \(changed))")
        #expect(changed, "the reference did not follow /clear")
        let stopped = await model.runtime.stop(item.run, mode: .graceful(timeout: .seconds(8), then: .standard))
        #expect(stopped.lifecycle.exitCode == 0)
        #expect(await eventually { !item.isLive })
        await model.persistence.flush()
        let events = try await model.persistence.store.events(of: item.id, after: nil, limit: 200)
        #expect(events.contains { $0.kind == .providerSessionChanged && $0.metadata["previous"] == before.value })
        try await refusedResume(.claude, in: model, project: project.id)
        await model.stopAll(mode: .forced(.standard))
    }

    static var raw08: URL {
        let directory = FixturePaths.appDirectory.deletingLastPathComponent()
            .appending(path: "validation/08-timeline-history/raw/cli")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func save(_ terminal: RunTerminal, _ provider: SessionProvider, _ step: String) {
        try? RealCLI.screen(terminal).write(
            to: raw.appending(path: "\(provider.rawValue)-\(step).txt"), atomically: true, encoding: .utf8)
    }

    static func note(_ provider: SessionProvider, _ text: String) {
        print("REAL-CLI-RESUME \(provider.rawValue): \(text)")
    }
}
