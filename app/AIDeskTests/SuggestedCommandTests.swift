import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

/// The ▶ of a command an agent suggests with `!` (phase 21, F26), on the
/// real output of Claude Code 2.1.319 and Codex 0.166.0
/// (`Fixtures/suggested-commands/`).
@MainActor
struct SuggestedCommandTests {
    private func recording(_ name: String) throws -> [UInt8] {
        Array(try Data(contentsOf: URL(filePath: FixturePaths.fixture("suggested-commands/\(name)"))))
    }

    /// The recording parsed by a view as the session shows it, and its scanner.
    private func shown(_ name: String, columns: Int = 100, rows: Int = 30) throws -> (
        TerminalView, SuggestedCommandScanner
    ) {
        let view = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600), font: DesignTokens.terminalFont(size: 13))
        view.resize(cols: columns, rows: rows)
        let scanner = SuggestedCommandScanner(view: view)
        let bytes = try recording(name)
        view.feed(byteArray: bytes[...])
        scanner.screen.feed(bytes[...])
        scanner.scan()
        return (view, scanner)
    }

    @Test(arguments: [("claude-2.1.319.ans", "! ls -la"), ("codex-0.166.0.ans", "!ls -la")])
    func theCommandOfARealReplyIsFoundOnItsRow(name: String, command: String) throws {
        let (view, scanner) = try shown(name)
        #expect(scanner.placed.map(\.command.text) == [command])
        let placed = try #require(scanner.placed.first)
        let shownRow = view.visibleRowsText(placed.row..<(placed.row + 1)).first ?? ""
        #expect(shownRow.contains(command))
        #expect(scanner.rowHeight > 0)
    }

    @Test func aLowTerminalStillPlacesTheCommand() throws {
        // Twelve rows: the reply's cursor moves are clamped to the screen.
        let (_, scanner) = try shown("claude-2.1.319.ans", columns: 100, rows: 12)
        #expect(scanner.placed.map(\.command.text) == ["! ls -la"])
    }

    @Test func plainOutputHasNoButton() throws {
        let view = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600), font: DesignTokens.terminalFont(size: 13))
        let scanner = SuggestedCommandScanner(view: view)
        let bytes = Array("$ echo '! ls -la'\r\n! ls -la\r\n\u{1B}[1m!bold\u{1B}[0m\r\n".utf8)
        view.feed(byteArray: bytes[...])
        scanner.screen.feed(bytes[...])
        scanner.scan()
        #expect(scanner.placed.isEmpty)
    }

    /// Claude Code's recap (the user's screen, 2026-11-06): grey words
    /// placed with cursor moves, the spaces never written; `!221` and
    /// `!222` name merge requests.
    @Test func aRecapNamingMergeRequestsHasNoButton() {
        let view = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600), font: DesignTokens.terminalFont(size: 13))
        let scanner = SuggestedCommandScanner(view: view)
        let grey = "\u{1B}[3m\u{1B}[38;2;153;153;153m"
        let bytes = Array(
            ("\(grey)recap:\u{1B}[8GMR\u{1B}[11G!221\u{1B}[16Gis\u{1B}[19Gmerged\u{1B}[39m\u{1B}[23m\r\n"
                + "\(grey)шаг:\u{1B}[6Gваше\u{1B}[11G«мержди»\u{1B}[20Gдля\u{1B}[24G!222.\u{1B}[39m\u{1B}[23m\r\n"
                + "Run \u{1B}[38;2;87;105;247m! ls -la\u{1B}[39m here.\r\n").utf8)
        view.feed(byteArray: bytes[...])
        scanner.screen.feed(bytes[...])
        scanner.scan()
        #expect(scanner.placed.map(\.command.text) == ["! ls -la"])
    }

    /// Claude Code 2.1.319 in its shell mode (21.3's and 21.8's recordings):
    /// the hint "! for shell mode" below the input is drawn in the mode's
    /// pink like a command; nothing at or below the input is a suggestion.
    @Test func theShellModesHintBelowTheInputHasNoButton() {
        let view = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600), font: DesignTokens.terminalFont(size: 13))
        view.resize(cols: 60, rows: 12)
        let scanner = SuggestedCommandScanner(view: view)
        let pink = "\u{1B}[38;2;255;0;135m"
        let rule = String(repeating: "─", count: 60)
        let bytes = Array(
            ("Run \u{1B}[38;2;87;105;247m! ls -la\u{1B}[39m here.\r\n"
                + "\(pink)\(rule)\u{1B}[39m\r\n"
                + "\(pink)!\u{A0}\u{1B}[39m ls -la\r\n"
                + "\(pink)\(rule)\r\n  ! for shell mode\u{1B}[39m\u{1B}[2A\u{1B}[10G").utf8)
        view.feed(byteArray: bytes[...])
        scanner.screen.feed(bytes[...])
        scanner.scan()
        #expect(scanner.placed.map(\.command.text) == ["! ls -la"])
    }

    @Test func theAgentsInputLineIsNotASuggestion() {
        let view = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600), font: DesignTokens.terminalFont(size: 13))
        let scanner = SuggestedCommandScanner(view: view)
        // The user typed `! ls` in the prompt, drawn in the shell mode's colour; the cursor is there.
        let bytes = Array("reply\r\n\u{1B}[38;2;253;93;177m! ls\u{1B}[0m".utf8)
        view.feed(byteArray: bytes[...])
        scanner.screen.feed(bytes[...])
        scanner.scan()
        #expect(scanner.placed.isEmpty)
    }

    // MARK: The click

    /// A prompt that enters the shell mode on a typed `!` at its start, as
    /// both CLIs do, and draws it as Claude Code 2.1.319 does: `!` in the
    /// prompt's column, the hint "! for shell mode" below; with
    /// `completesPaths` a completion list in the hint's place.
    private final class FakePrompt {
        var typed: [UInt8] = []
        var draft: String
        var entersShellMode: Bool
        var shellModeBefore = false
        var completesPaths = false
        /// Return closes the completion list first; the next one runs.
        var firstReturnClosesCompletion = false
        private(set) var ran: [String] = []

        init(draft: String = "", entersShellMode: Bool = true) {
            self.draft = draft
            self.entersShellMode = entersShellMode
        }

        /// What was typed since the last run.
        private var pending: [UInt8] = []

        func write(_ bytes: [UInt8]) {
            typed += bytes
            for byte in bytes {
                if byte == 0x0D, inShellMode {
                    if firstReturnClosesCompletion, completesPaths {
                        firstReturnClosesCompletion = false
                        completesPaths = false
                        continue
                    }
                    ran.append(String(decoding: pending, as: UTF8.self))
                    pending = []
                } else if byte == 0x7F {
                    if !pending.isEmpty { pending.removeLast() }
                } else {
                    pending.append(byte)
                }
            }
        }

        private var text: String { draft + String(decoding: pending, as: UTF8.self) }
        private var inShellMode: Bool {
            shellModeBefore || (entersShellMode && draft.isEmpty && text.hasPrefix("!"))
        }

        var screen: SuggestedCommands.PromptScreen {
            let rule = String(repeating: "─", count: 20)
            let input = inShellMode ? "!\u{A0}" + text.dropFirst() : "❯ " + text
            let hint =
                inShellMode ? (completesPaths ? "  ❯ /private/tmp/x.sh" : "  ! for shell mode") : "  ? for shortcuts"
            return SuggestedCommands.PromptScreen(rows: [rule, input, rule, hint], cursorRow: 1)
        }
    }

    private func click(_ prompt: FakePrompt, _ text: String, flags: KittyKeyboardFlags = []) async
        -> SuggestedCommandRun.Outcome
    {
        await SuggestedCommandRun.run(
            text, write: { prompt.write($0) }, prompt: { prompt.screen }, keyFlags: { flags }, wait: { _ in })
    }

    @Test func theClickTypesTheCommandAndPressesReturnInShellMode() async {
        let prompt = FakePrompt()
        #expect(await click(prompt, "! ls -la") == .ran)
        #expect(prompt.typed == Array("! ls -la\r".utf8))
        let kitty = FakePrompt()
        #expect(await click(kitty, "!ls", flags: [.disambiguate, .reportAllKeys]) == .ran)
        #expect(kitty.typed == Array("!ls\u{1B}[13u".utf8))
    }

    @Test func withoutTheShellModeNothingIsSentAndTheTextIsTakenBack() async {
        // A draft in the prompt: the `!` is not at its start.
        let prompt = FakePrompt(draft: "fix the tests")
        #expect(await click(prompt, "! ls") == .noShellMode)
        #expect(prompt.typed == Array("! ls".utf8) + Array(repeating: 0x7F, count: 4))
        #expect(!prompt.typed.contains(0x0D))
        // A CLI that has no shell mode.
        let none = FakePrompt(entersShellMode: false)
        #expect(await click(none, "!ls") == .noShellMode)
        #expect(!none.typed.contains(0x0D))
    }

    /// The user's screen (2026-11-06): a command with a path; Claude Code
    /// shows its completion list where the hint was. The `!` in the input's
    /// column still shows the shell mode.
    @Test func aCommandWithAPathRunsThoughTheCompletionHidesTheHint() async {
        let prompt = FakePrompt()
        prompt.completesPaths = true
        #expect(await click(prompt, "! bash /private/tmp/x.sh") == .ran)
        #expect(prompt.ran == ["! bash /private/tmp/x.sh"])
        #expect(!prompt.typed.contains(0x7F))
        // A Return that only closes the completion list: one more runs it.
        let closing = FakePrompt()
        closing.completesPaths = true
        closing.firstReturnClosesCompletion = true
        #expect(await click(closing, "! bash /private/tmp/x.sh") == .ran)
        #expect(closing.typed == Array("! bash /private/tmp/x.sh\r\r".utf8))
        #expect(closing.ran == ["! bash /private/tmp/x.sh"])
    }

    @Test func aPromptAlreadyInShellModeGetsNothing() async {
        let prompt = FakePrompt()
        prompt.shellModeBefore = true
        #expect(await click(prompt, "! ls") == .alreadyInShellMode)
        #expect(prompt.typed.isEmpty)
    }
}
