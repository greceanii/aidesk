import AIDeskCore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// F12 with the real CLIs (phase 16): the app's own path and one short paid
/// turn per CLI, then the CLI's own screen of its limits (`/usage`, `/status`:
/// no model request) at the same moment. Off unless `AIDESK_REAL_CLI_USAGE=1`
/// reaches the test process (`Scripts/test.sh cli-usage`). Runs in the fixture
/// project; the screens go to `validation/16-beta-requests/raw/cli/` (not in
/// Git), for a person to compare.
@MainActor
@Suite(.serialized, .enabled(if: RealCLIUsage.enabled, "set AIDESK_REAL_CLI_USAGE=1"))
struct RealCLIUsageTests {
    @Test func claudeReportsItsLimits() async throws {
        try await RealCLIUsage.turn(.claude, kittyFlags: 5, arguments: ["--permission-mode", "default"], own: "/usage")
    }

    @Test func codexReportsItsLimits() async throws {
        try await RealCLIUsage.turn(
            .codex, kittyFlags: 7,
            arguments: [
                "-c", "projects={\"\(RealCLI.fixture)\"={trust_level=\"trusted\"}}",
                "-c", "sandbox_mode=\"read-only\"", "-c", "approval_policy=\"on-request\"",
            ],
            own: "/status")
    }
}

@MainActor
enum RealCLIUsage {
    nonisolated static var enabled: Bool {
        ProcessInfo.processInfo.environment["AIDESK_REAL_CLI_USAGE"] == "1"
    }

    static var raw: URL {
        let directory = FixturePaths.appDirectory.deletingLastPathComponent()
            .appending(path: "validation/16-beta-requests/raw/cli")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func turn(
        _ provider: SessionProvider, kittyFlags: Int, arguments: [String], own: String
    ) async throws {
        let root = URL(filePath: "/tmp/aidesk-cli-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: LoginShell.current(), homeDirectory: NSHomeDirectory(),
                appEnvironment: RealCLI.finderEnvironment,
                lang: SessionLocale.lang(for: Locale.current.identifier, available: SessionLocale.installedLocales())),
            notifier: RecordingAttentionNotifier(), agentEventsRoot: root)
        model.launchAdditions = RealCLI.withoutUpdates
        defer { model.hub.stop() }
        let project = model.addProject(directory: RealCLI.fixture)
        let item = try #require(model.newSession(provider, in: project.id, arguments: arguments))
        #expect(await eventually(.seconds(30)) { model.runtime.terminal(for: item.run) != nil })
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(item.hooks == .attached)
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        defer { window.close() }
        window.show(terminal)
        #expect(await eventually(.seconds(40)) { terminal.view.keyboardEnhancementFlags.rawValue == kittyFlags })
        try await Task.sleep(for: .seconds(2))
        save(terminal, provider, "1-started")

        model.runtime.write(Array("Reply with only the word DONE.".utf8), to: item.run)
        #expect(await eventually { RealCLI.screen(terminal).contains("DONE") }, "the prompt was not typed")
        try await Task.sleep(for: .milliseconds(500))
        model.runtime.write([13], to: item.run)
        let finished = await eventually(.seconds(180)) { item.agentStatus.state == .taskCompleted }
        #expect(finished, "the end of the turn did not reach the session")
        let reported = await eventually(.seconds(60)) { model.usage.reports[provider] != nil }
        save(terminal, provider, "2-finished")
        #expect(reported, "no report of the limits")
        print("REAL-CLI-USAGE \(provider.rawValue): \(describe(model.usage.reports[provider]))")
        #expect(model.hub.refused == 0)

        // The CLI's own screen, at the same moment.
        model.runtime.write(Array(own.utf8), to: item.run)
        try await Task.sleep(for: .seconds(1))
        model.runtime.write([13], to: item.run)
        try await Task.sleep(for: .seconds(6))
        save(terminal, provider, "3-own-screen")
        print("REAL-CLI-USAGE \(provider.rawValue) after: \(describe(model.usage.reports[provider]))")
        await model.stopAll(mode: .forced(.standard))
    }

    private static func describe(_ usage: ProviderUsage?) -> String {
        guard let usage else { return "none" }
        func window(_ window: UsageWindow?) -> String {
            window.map { "\($0.usedPercent)% resets \($0.resetsAt.map { $0.description } ?? "?")" } ?? "none"
        }
        return "5h \(window(usage.fiveHour)); week \(window(usage.week)); reported \(usage.reportedAt)"
    }

    private static func save(_ terminal: RunTerminal, _ provider: SessionProvider, _ step: String) {
        try? RealCLI.screen(terminal).write(
            to: raw.appending(path: "\(provider.rawValue)-\(step).txt"), atomically: true, encoding: .utf8)
    }
}
