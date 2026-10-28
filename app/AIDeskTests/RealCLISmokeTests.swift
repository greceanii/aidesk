import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

/// Short smoke tests with the real Claude Code and Codex CLIs (phase 02
/// checks, P-G). They are off unless `AIDESK_REAL_CLI=1` reaches the test
/// process (`Scripts/test.sh cli` sets it): they run the user's login shell
/// startup files, start the installed CLIs and send one short paid request
/// per CLI.
///
/// They run in `AIDESK_CLI_FIXTURE` (default: the phase 00 fixture project,
/// whose Claude directory trust the user already allowed), with the app's
/// real launch profile and the environment of a launch from Finder. The
/// global CLI configuration is not touched: Codex directory trust comes from
/// `-c` for this launch only.
@MainActor
@Suite(.serialized, .enabled(if: RealCLI.enabled, "set AIDESK_REAL_CLI=1 (Scripts/test.sh cli)"))
struct RealCLISmokeTests {
    @Test func claudeInputMatrix() async throws {
        try await RealCLI.inputMatrix(.claude, kittyFlags: 5)
    }

    @Test func codexInputMatrix() async throws {
        try await RealCLI.inputMatrix(.codex, kittyFlags: 7)
    }

    @Test func claudeAnswersAndExitsOnCtrlC() async throws {
        try await RealCLI.requestAndGracefulStop(.claude, kittyFlags: 5)
    }

    @Test func codexAnswersAndExitsOnCtrlC() async throws {
        try await RealCLI.requestAndGracefulStop(.codex, kittyFlags: 7)
    }

    /// ADR-002: a forced stop of Codex leaves none of its MCP servers behind.
    @Test func forcedStopOfCodexLeavesNoOrphans() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try await RealCLI.start(.codex, harness: harness)
        #expect(await eventually(.seconds(30)) { terminal.view.keyboardEnhancementFlags.rawValue == 7 })
        let leader = try #require(harness.runtime.lifecycle(of: run)?.leader)
        let controller = DarwinProcessTreeController()
        // Codex starts its MCP servers and helpers shortly after the TUI.
        _ = await eventually(.seconds(15)) { ((try? controller.snapshot(leader: leader))?.descendants.count ?? 0) >= 2 }
        let before = try controller.snapshot(leader: leader)
        RealCLI.record(
            "Codex tree before the forced stop: \(before.descendants.count) descendants, groups \(before.processGroups.sorted())"
        )

        let outcome = await harness.runtime.stop(run, mode: .forced(.standard))
        #expect(outcome.survivors.isEmpty)
        #expect(outcome.lifecycle.state == .interrupted)
        for member in before.descendants {
            #expect(await eventually(.seconds(3)) { !ProcessInspector.isAlive(member) }, "pid \(member.pid) survived")
        }
        #expect(ProcessInspector.allProcesses().allSatisfy { $0.session != leader.pid })
        await harness.finish()
    }
}

@MainActor
enum RealCLI {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.environment["AIDESK_REAL_CLI"] == "1" }

    static var fixture: String {
        let given = ProcessInfo.processInfo.environment["AIDESK_CLI_FIXTURE"] ?? ""
        return given.isEmpty ? "/private/tmp/aidesk-fixtures/phase-00/proj-a" : given
    }

    /// What an app launched from Finder has (phase 00, 00.11): the launchd
    /// variables, the Finder PATH, no LANG and no terminal or agent markers.
    static var finderEnvironment: [String: String] {
        let own = ProcessInfo.processInfo.environment
        var environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": NSHomeDirectory(), "SHELL": "/bin/zsh"]
        for name in ["USER", "LOGNAME", "TMPDIR", "SSH_AUTH_SOCK", "__CF_USER_TEXT_ENCODING", "COMMAND_MODE"] {
            environment[name] = own[name]
        }
        return environment
    }

    /// The CLIs' own updates off for one launch, nothing global changed: a
    /// Codex that finds a newer version asks "Update now" first, and a
    /// test's Return chose it and upgraded the user's Codex with Homebrew
    /// (phase 11, 2026-10-28); Claude Code updates itself in the background.
    static let withoutUpdates: [SessionProvider: ProviderLaunchAdditions] = [
        .codex: ProviderLaunchAdditions(arguments: ["-c", "check_for_update_on_startup=false"]),
        .claude: ProviderLaunchAdditions(environment: ["DISABLE_AUTOUPDATER": "1"]),
    ]

    static let probe = LoginShellPathProbe(
        shell: LoginShell.current()?.commandWrapper ?? "/bin/zsh",
        environment: ChildEnvironment.make(
            appEnvironment: finderEnvironment, path: "/usr/bin:/bin:/usr/sbin:/sbin", lang: "en_US.UTF-8", run: nil))

    static func start(_ provider: SessionProvider, harness: RuntimeHarness) async throws -> (RunIdentity, RunTerminal) {
        let (run, terminal, _) = try await startWithReference(provider, harness: harness)
        return (run, terminal)
    }

    static func startWithReference(_ provider: SessionProvider, harness: RuntimeHarness) async throws -> (
        RunIdentity, RunTerminal, ProviderSessionRef?
    ) {
        var isDirectory: ObjCBool = false
        try #require(
            FileManager.default.fileExists(atPath: fixture, isDirectory: &isDirectory) && isDirectory.boolValue,
            "the fixture project \(fixture) is missing; create it and accept the Claude trust dialog there by hand")
        let host = LoginShellLaunchProfileResolver.Host(
            loginShell: LoginShell.current(), homeDirectory: NSHomeDirectory(), appEnvironment: finderEnvironment,
            lang: SessionLocale.lang(for: Locale.current.identifier, available: SessionLocale.installedLocales()))
        let resolver = LoginShellLaunchProfileResolver(host: host, pathSource: probe)
        let quiet = withoutUpdates[provider]
        let arguments =
            (quiet?.arguments ?? [])
            + (provider == .codex ? ["-c", "projects={\"\(fixture)\"={trust_level=\"trusted\"}}"] : [])
        let run = RunIdentity.make()
        let launch = try await resolver.resolve(
            LaunchRequest(
                provider: provider, workingDirectory: fixture, arguments: arguments,
                environmentOverrides: quiet?.environment ?? [:]),
            for: run)
        record("\(provider.rawValue): \(launch.executable) \(launch.arguments.joined(separator: " "))")
        if provider == .claude {
            #expect(launch.providerSessionRef?.provider == .claude)
        }
        try harness.runtime.start(launch, as: run, size: TerminalSize(columns: 120, rows: 40))
        let terminal = try #require(harness.runtime.terminal(for: run))
        let leader = try #require(harness.runtime.lifecycle(of: run)?.leader)
        // The shell exec'd the CLI: the PTY's leader is the CLI, in the fixture directory.
        #expect(
            await eventually(.seconds(10)) { ProcessInspector.workingDirectory(of: leader.pid) == realPath(fixture) })
        return (run, terminal, launch.providerSessionRef)
    }

    /// Input, line breaks, Option as Meta, Ctrl+C, image paste and path
    /// drop, without a request. Each step's screen goes to the raw
    /// validation directory (outside Git).
    static func inputMatrix(_ provider: SessionProvider, kittyFlags: Int) async throws {
        let pasteboard = SavedPasteboard()
        defer { pasteboard.restore() }
        let harness = RuntimeHarness()
        let (run, terminal) = try await start(provider, harness: harness)
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        defer { window.close() }
        window.show(terminal)
        #expect(await eventually(.seconds(30)) { terminal.view.keyboardEnhancementFlags.rawValue == kittyFlags })
        try await Task.sleep(for: .seconds(2))
        save(terminal, provider, "1-started")

        // Typing and the two line breaks of 00.7.
        harness.runtime.write(Array("hello aidesk".utf8), to: run)
        #expect(await eventually { screen(terminal).contains("hello aidesk") }, "typed text missing")
        try window.press(keyCode: 36, characters: "\r", ignoringModifiers: "\r", modifiers: .shift)
        harness.runtime.write(Array("second line".utf8), to: run)
        try window.press(keyCode: 36, characters: "\r", ignoringModifiers: "\r", modifiers: .option)
        harness.runtime.write(Array("third line".utf8), to: run)
        let breaks = await eventually {
            let rows = rows(terminal)
            guard let first = rows.firstIndex(where: { $0.contains("hello aidesk") }),
                let second = rows.firstIndex(where: { $0.contains("second line") }),
                let third = rows.firstIndex(where: { $0.contains("third line") })
            else { return false }
            return first < second && second < third
        }
        #expect(breaks, "Shift+Enter / Option+Enter did not break the line")
        // Option+B moves a word back (Meta), so the next letter lands before "line".
        try window.press(keyCode: 11, characters: "\u{222B}", ignoringModifiers: "b", modifiers: .option)
        harness.runtime.write(Array("X".utf8), to: run)
        #expect(await eventually { screen(terminal).contains("third Xline") }, "Option+B is not Meta")
        save(terminal, provider, "2-typed")

        // Ctrl+C clears the input. Through the normalizer with the Russian
        // layout, as a user with that layout presses it (ADR-003).
        terminal.surface.keyInterceptors = [ControlKeyNormalizer(layouts: CyrillicCLayout())]
        try window.press(keyCode: 8, characters: "\u{3}", ignoringModifiers: "\u{0441}", modifiers: .control)
        #expect(await eventually { !screen(terminal).contains("hello aidesk") }, "Ctrl+C did not clear")
        terminal.surface.keyInterceptors = [ControlKeyNormalizer()]
        save(terminal, provider, "3-cleared")
        try await Task.sleep(for: .seconds(2))

        // Image paste with Ctrl+V and a dropped image path.
        try pasteboard.putImage(FixturePaths.fixture("red-square.png"))
        try window.press(keyCode: 9, characters: "\u{16}", ignoringModifiers: "v", modifiers: .control)
        #expect(await eventually(.seconds(10)) { screen(terminal).contains("[Image #1]") }, "no pasted image")
        save(terminal, provider, "4-pasted")
        let dropped = URL(filePath: fixture).deletingLastPathComponent()
            .appending(path: "drop dir/\u{043A}\u{0430}\u{0434}\u{0440} 1.png")
        if FileManager.default.fileExists(atPath: dropped.path) {
            #expect(terminal.surface.handleDroppedFiles([dropped]))
            #expect(await eventually(.seconds(10)) { screen(terminal).contains("[Image #2]") }, "no dropped image")
            save(terminal, provider, "5-dropped")
        } else {
            record("drop check skipped: \(dropped.path) is missing")
        }
        // Leave without a request: the forced stop also ends the tree.
        let outcome = await harness.runtime.stop(run, mode: .forced(.standard))
        #expect(outcome.survivors.isEmpty)
        await harness.finish()
    }

    /// One short request, then the CLI's own exit (Ctrl+C twice, code 0).
    static func requestAndGracefulStop(_ provider: SessionProvider, kittyFlags: Int) async throws {
        let harness = RuntimeHarness()
        let (run, terminal, reference) = try await startWithReference(provider, harness: harness)
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        defer { window.close() }
        window.show(terminal)
        #expect(await eventually(.seconds(30)) { terminal.view.keyboardEnhancementFlags.rawValue == kittyFlags })
        try await Task.sleep(for: .seconds(2))
        // The answer is not in the prompt.
        harness.runtime.write(
            Array("Reply with only the word OK, a hyphen and the number forty-two in digits.".utf8), to: run)
        #expect(await eventually { screen(terminal).contains("forty-two") }, "the prompt was not typed")
        try await Task.sleep(for: .milliseconds(500))
        harness.runtime.write([13], to: run)
        let replied = await eventually(.seconds(120)) { terminal.text.contains("OK-42") }
        save(terminal, provider, "6-replied")
        #expect(replied, "no reply")
        // Let the turn finish before asking the CLI to exit.
        try await Task.sleep(for: .seconds(3))

        let leader = try #require(harness.runtime.lifecycle(of: run)?.leader)
        let tree = try DarwinProcessTreeController().snapshot(leader: leader)
        let outcome = await harness.runtime.stop(run, mode: .graceful(timeout: .seconds(8), then: .standard))
        save(terminal, provider, "7-stopped")
        #expect(outcome.lifecycle.state == .exited, "ended as \(String(describing: outcome.lifecycle))")
        #expect(outcome.lifecycle.exitCode == 0)
        #expect(outcome.survivors.isEmpty)
        for member in tree.descendants {
            #expect(await eventually(.seconds(3)) { !ProcessInspector.isAlive(member) }, "pid \(member.pid) survived")
        }
        if let reference {
            // Claude names the session to resume on exit: the ID the app set in advance (02.4).
            #expect(
                terminal.text.contains("claude --resume \(reference.value)"), "the resume hint names another session")
            record("claude resume hint matches the preset --session-id \(reference.value)")
        }
        await harness.finish()
    }

    /// The screen of a step, for the report: `validation/02-terminal-runtime/raw/` (not in Git).
    static func save(_ terminal: RunTerminal, _ provider: SessionProvider, _ step: String) {
        let directory = FixturePaths.appDirectory.deletingLastPathComponent()
            .appending(path: "validation/02-terminal-runtime/raw/cli-screens")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? screen(terminal).write(
            to: directory.appending(path: "\(provider.rawValue)-\(step).txt"), atomically: true, encoding: .utf8)
    }

    static func rows(_ terminal: RunTerminal) -> [String] {
        terminal.view.visibleRowsText(0..<terminal.view.terminalDimensions.rows)
    }

    static func screen(_ terminal: RunTerminal) -> String {
        rows(terminal).joined(separator: "\n")
    }

    static func record(_ note: String) {
        print("REAL-CLI: \(note)")
    }

    static func realPath(_ path: String) -> String {
        guard let resolved = Darwin.realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}

/// Ctrl+C on the Russian layout: key code 8 types U+0441 there.
@MainActor
private struct CyrillicCLayout: KeyboardLayoutSource {
    func currentCharacter(forKeyCode keyCode: UInt16) -> Character? { keyCode == 8 ? "\u{0441}" : nil }
    func asciiCharacter(forKeyCode keyCode: UInt16) -> Character? { keyCode == 8 ? "c" : nil }
}

/// The general pasteboard of the user, put back after the test.
@MainActor
private final class SavedPasteboard {
    private let items: [[NSPasteboard.PasteboardType: Data]]

    init() {
        items = (NSPasteboard.general.pasteboardItems ?? []).map { item in
            var copy: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { copy[type] = data }
            }
            return copy
        }
    }

    func putImage(_ path: String) throws {
        let data = try Data(contentsOf: URL(filePath: path))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(data, forType: .png)
    }

    func restore() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(
            items.map { entries in
                let item = NSPasteboardItem()
                for (type, data) in entries { item.setData(data, forType: type) }
                return item
            })
    }
}
