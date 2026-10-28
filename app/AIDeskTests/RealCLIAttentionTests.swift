import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Synchronization
import Testing

@testable import AIDesk

/// Phase 04 smoke tests with the real Claude Code and Codex (04.12, P-G):
/// the app's own path — `AppModel` with its event socket, the launch profile,
/// the agent adapters, `aidesk-hook` — and one short paid turn per CLI that
/// asks for a permission, gets it and finishes. Off unless
/// `AIDESK_REAL_CLI_ATTENTION=1` reaches the test process (`Scripts/test.sh
/// cli-attention`).
///
/// They run in the fixture project of `AIDESK_CLI_FIXTURE` (default: the
/// phase 00 fixture, whose Claude trust exists), with the environment of a
/// launch from Finder. Codex gets its directory trust from `-c`, and a
/// read-only sandbox with `approval_policy="on-request"` for this launch only,
/// so writing a file needs the user's approval (0.162.1 dropped "untrusted").
/// The global configuration is not changed (checksums in the report).
/// Screens, the OSC codes seen and Claude's debug log go to
/// `validation/04-attention/raw/cli/` (not in Git).
@MainActor
@Suite(.serialized, .enabled(if: RealCLIAttention.enabled, "set AIDESK_REAL_CLI_ATTENTION=1"))
struct RealCLIAttentionTests {
    @Test func claudeWaitsForAPermissionAndFinishes() async throws {
        let debugLog = RealCLIAttention.raw.appending(path: "claude-debug.log").path
        try await RealCLIAttention.permissionTurn(
            .claude, kittyFlags: 5, arguments: ["--permission-mode", "default", "--debug-file", debugLog],
            prompt: "Use the Bash tool to run exactly this command: /usr/bin/touch aidesk-04-claude-probe.txt "
                + "Then reply with only the word FINISHED.",
            probe: "aidesk-04-claude-probe.txt")
    }

    @Test func codexWaitsForAPermissionAndFinishes() async throws {
        try await RealCLIAttention.permissionTurn(
            .codex, kittyFlags: 7,
            arguments: [
                "-c", "projects={\"\(RealCLI.fixture)\"={trust_level=\"trusted\"}}",
                "-c", "sandbox_mode=\"read-only\"", "-c", "approval_policy=\"on-request\"",
            ],
            prompt: "Run exactly this shell command in the current directory: touch aidesk-04-codex-probe.txt "
                + "(the sandbox is read-only, so ask me for approval to run it). "
                + "Then reply with only the word FINISHED.",
            probe: "aidesk-04-codex-probe.txt")
    }
}

@MainActor
enum RealCLIAttention {
    nonisolated static var enabled: Bool {
        ProcessInfo.processInfo.environment["AIDESK_REAL_CLI_ATTENTION"] == "1"
    }

    static var raw: URL {
        let directory = FixturePaths.appDirectory.deletingLastPathComponent()
            .appending(path: "validation/04-attention/raw/cli")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// One turn: the prompt, the permission the agent asks for, Enter (the
    /// CLI's default answer is yes), the end of the turn, then the CLI's own exit.
    static func permissionTurn(
        _ provider: SessionProvider, kittyFlags: Int, arguments: [String], prompt: String, probe: String
    ) async throws {
        let root = URL(filePath: "/tmp/aidesk-cli-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let notifier = RecordingAttentionNotifier()
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: LoginShell.current(), homeDirectory: NSHomeDirectory(),
                appEnvironment: RealCLI.finderEnvironment,
                lang: SessionLocale.lang(for: Locale.current.identifier, available: SessionLocale.installedLocales())),
            notifier: notifier, agentEventsRoot: root)
        model.launchAdditions = RealCLI.withoutUpdates
        defer { model.hub.stop() }
        let project = model.addProject(directory: RealCLI.fixture)
        let probePath = URL(filePath: RealCLI.fixture).appending(path: probe).path
        try? FileManager.default.removeItem(atPath: probePath)
        defer { try? FileManager.default.removeItem(atPath: probePath) }

        let clock = ContinuousClock()
        let launched = clock.now
        let item = try #require(model.newSession(provider, in: project.id, arguments: arguments))
        #expect(await eventually(.seconds(30)) { model.runtime.terminal(for: item.run) != nil })
        let terminal = try #require(model.runtime.terminal(for: item.run))
        note(provider, "launch resolved in \(clock.now - launched) (Codex: includes the hooks/list trust probe)")
        note(provider, "hooks: \(item.hooks)")
        #expect(item.hooks == .attached)
        let codes = OscCodes(terminal)
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        defer { window.close() }
        window.show(terminal)
        #expect(await eventually(.seconds(40)) { terminal.view.keyboardEnhancementFlags.rawValue == kittyFlags })
        try await Task.sleep(for: .seconds(2))

        model.runtime.write(Array(prompt.utf8), to: item.run)
        #expect(await eventually { RealCLI.screen(terminal).contains("FINISHED") }, "the prompt was not typed")
        try await Task.sleep(for: .milliseconds(500))
        model.runtime.write([13], to: item.run)
        let asked = clock.now
        let waiting = await eventually(.seconds(180)) { item.agentStatus.state == .waitingForInput }
        save(terminal, provider, "1-waiting")
        #expect(waiting, "no permission request reached the session")
        note(
            provider,
            "waiting \(clock.now - asked) after Enter: source \(String(describing: item.agentStatus.source)), "
                + "detail \(String(describing: item.agentStatus.detail)), attention "
                + "\(String(describing: model.attention.item(for: item.id)?.reason))")
        #expect(item.agentStatus.detail == .permission)
        #expect(model.attention.item(for: item.id)?.reason == .inputRequired)
        guard waiting else { return await stop(model) }
        try await Task.sleep(for: .seconds(1))

        model.runtime.write([13], to: item.run)
        // The approved call ends the wait before the turn ends: its own
        // PostToolUse (or Claude's OSC 7501), not the Stop hook.
        let resumed = await eventually(.seconds(180)) { item.agentStatus.state != .waitingForInput }
        let resumedBy = item.lastAgentEvent.map { $0.metadata["event"] ?? $0.metadata["signal"] ?? "?" } ?? "none"
        note(provider, "after the approval: \(item.agentStatus.state) by \(resumedBy)")
        #expect(resumed && item.agentStatus.state == .working, "the approved tool did not end the wait")
        let finished = await eventually(.seconds(180)) { item.agentStatus.state == .taskCompleted }
        try await Task.sleep(for: .seconds(2))
        save(terminal, provider, "2-finished")
        #expect(finished, "the end of the turn did not reach the session")
        #expect(FileManager.default.fileExists(atPath: probePath), "the permitted command did not run")
        let events = item.agentEvents.map {
            "\($0.metadata["event"] ?? $0.metadata["signal"] ?? "?")/\($0.source.rawValue)"
        }
        note(provider, "events: \(events.joined(separator: ", "))")
        // A finished tool ends only the wait for its own call: the names must match.
        func tools(_ event: String) -> [String] {
            item.agentEvents.filter { $0.metadata["event"] == event }
                .map { ($0.metadata["agent_id"].map { "\($0)/" } ?? "") + ($0.metadata["tool_name"] ?? "-") }
        }
        note(provider, "tools: PermissionRequest \(tools("PermissionRequest")), PostToolUse \(tools("PostToolUse"))")
        #expect(tools("PermissionRequest").allSatisfy { tools("PostToolUse").contains($0) })
        note(provider, "status: \(item.agentStatus.state) from \(String(describing: item.agentStatus.source))")
        note(provider, "notices: \(notifier.posted.map(\.title)), badge \(notifier.badge)")
        note(provider, "hub: \(model.hub.accepted) accepted, \(model.hub.refused) refused")
        note(provider, "OSC codes: \(codes.summary)")
        let hookEvents = Set(item.agentEvents.filter { $0.source == .providerHook }.compactMap { $0.metadata["event"] })
        for expected in ["UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop"] {
            #expect(hookEvents.contains(expected), "no \(expected) hook")
        }
        #expect(model.hub.refused == 0)
        #expect(notifier.posted.map(\.session).allSatisfy { $0 == item.id })
        if provider == .codex {
            // Codex names its session only in its hooks (ADR-005).
            note(provider, "provider session: \(item.providerSessionRef?.value ?? "none")")
            #expect(item.providerSessionRef?.provider == .codex)
        } else {
            let reported = item.agentEvents.compactMap { $0.metadata["providerSession"] }
            #expect(reported.allSatisfy { $0 == item.providerSessionRef?.value }, "a hook named another session")
        }

        // The CLI's own exit: SessionEnd arrives before the process ends.
        let outcome = await model.runtime.stop(item.run, mode: .graceful(timeout: .seconds(8), then: .standard))
        #expect(outcome.lifecycle.exitCode == 0)
        #expect(await eventually { !item.isLive })
        let ended = item.agentEvents.contains { $0.metadata["event"] == "SessionEnd" }
        note(provider, "SessionEnd before the exit: \(ended); status after: \(item.agentStatus.state)")
        #expect(item.agentStatus.state == .unknown)
        await stop(model)
    }

    private static func stop(_ model: AppModel) async {
        await model.stopAll(mode: .forced(.standard))
    }

    static func save(_ terminal: RunTerminal, _ provider: SessionProvider, _ step: String) {
        try? RealCLI.screen(terminal).write(
            to: raw.appending(path: "\(provider.rawValue)-\(step).txt"), atomically: true, encoding: .utf8)
    }

    static func note(_ provider: SessionProvider, _ text: String) {
        print("REAL-CLI-ATTENTION \(provider.rawValue): \(text)")
    }
}

/// The OSC codes a terminal saw, for the report: the code, and for 7501 the
/// state word only (its message and OSC 9's text are never kept).
@MainActor
final class OscCodes {
    private final class Counts: Sendable {
        let value = Mutex<[String: Int]>([:])
    }

    private let counts = Counts()
    private var observation: TerminalOscObservation?

    init(_ terminal: RunTerminal) {
        let counts = counts
        observation = terminal.view.observeOscEvents { event in
            var key = "OSC \(event.code)"
            if event.code == 7501 {
                let text = String(decoding: event.payload.prefix(40), as: UTF8.self)
                key += " " + (text.split(separator: ":").first.map(String.init) ?? "")
            }
            counts.value.withLock { $0[key, default: 0] += 1 }
        }
    }

    var summary: String {
        counts.value.withLock { $0 }.sorted { $0.key < $1.key }.map { "\($0.key) ×\($0.value)" }
            .joined(separator: ", ")
    }
}
