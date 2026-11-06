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

    /// A prompt that enters the shell mode on a typed `!` at its start, as both CLIs do.
    private final class FakePrompt {
        var typed: [UInt8] = []
        var draft: String
        var entersShellMode: Bool
        var shellModeBefore = false

        init(draft: String = "", entersShellMode: Bool = true) {
            self.draft = draft
            self.entersShellMode = entersShellMode
        }

        var rows: [String] {
            let text = draft + String(decoding: typed, as: UTF8.self)
            let inShellMode = shellModeBefore || (entersShellMode && draft.isEmpty && text.hasPrefix("!"))
            return ["> " + text, inShellMode ? "! for shell mode" : "? for shortcuts"]
        }
    }

    private func click(_ prompt: FakePrompt, _ text: String, flags: KittyKeyboardFlags = []) async
        -> SuggestedCommandRun.Outcome
    {
        await SuggestedCommandRun.run(
            text, write: { prompt.typed += $0 }, promptRows: { prompt.rows }, keyFlags: { flags }, wait: { _ in })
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

    @Test func aPromptAlreadyInShellModeGetsNothing() async {
        let prompt = FakePrompt()
        prompt.shellModeBefore = true
        #expect(await click(prompt, "! ls") == .alreadyInShellMode)
        #expect(prompt.typed.isEmpty)
    }
}
