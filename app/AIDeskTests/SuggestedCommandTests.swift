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

    /// Claude Code 2.1.319 drawing fenced code blocks (the user's screen,
    /// 2026-11-07): a short command, and a long one it wraps before a path.
    @Test func commandsInFencedBlocksAreFoundAlsoWhenWrapped() throws {
        let (_, scanner) = try shown("claude-2.1.319-fenced.ans", columns: 120, rows: 40)
        #expect(
            scanner.placed.map(\.command.text) == [
                "! ls -la /tmp",
                "! ssh root@example.invalid 'php' < /private/tmp/aidesk-fixtures/phase-00/proj-a/a/rather/long/folder/for/the/wrap/0-precheck.php",
            ])
    }

    /// Claude Code 2.1.319 at 146 columns, three steps whose commands differ
    /// only after the wrap (the user's session, 2026-11-07): each ▶ runs the
    /// command of its own row, not the first one with the same first row.
    @Test func commandsWithTheSameFirstRowKeepTheirOwnButtons() throws {
        let (view, scanner) = try shown("claude-2.1.319-steps.ans", columns: 146, rows: 40)
        let launch =
            "/private/tmp/claude-502/-private-tmp-aidesk-fixtures-phase-00-proj-ab/"
            + "00000000-0000-4000-8000-000000000021/scratchpad/launch/"
        // The prompt echoed above the reply shows steps 1, 2 and the rollback.
        #expect(
            scanner.placed.map { $0.command.text.split(separator: "/").last ?? "" } == [
                "1-app-on.sh", "2-landings-on.sh", "9.sh",
                "0-precheck.php", "1-app-on.sh", "2-landings-on.sh", "9.sh",
            ])
        let reply = scanner.placed.suffix(4)
        #expect(
            reply.map(\.command.text) == [
                "! ssh root@host.inv 'php' < \(launch)0-precheck.php",
                "! ssh root@host.inv 'bash -s' < \(launch)1-app-on.sh",
                "! ssh root@host.inv 'bash -s' < \(launch)2-landings-on.sh",
                "! ssh root@host.inv 'bash -s' < ~/pl/9.sh",
            ])
        for placed in scanner.placed {
            let shown = view.visibleRowsText(placed.row..<(placed.row + placed.command.rows.count)).joined()
            #expect(shown.contains(placed.command.text.split(separator: "/").last ?? ""))
        }
    }

    /// Claude Code 2.1.319 in a long session (the user's screen, 2026-11-08):
    /// the spaces of a code block and of inline code are cursor moves, never
    /// written, so each word of the command is a run of its own.
    @Test func aCommandWhoseSpacesAreCursorMovesIsFound() {
        let view = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600), font: DesignTokens.terminalFont(size: 13))
        let scanner = SuggestedCommandScanner(view: view)
        let blue = "\u{1B}[38;2;87;105;247m"
        let bytes = Array(
            ("Run it:\r\n\r\n"
                + "\u{1B}[3G\(blue)!\u{1B}[5Gssh\u{1B}[9Groot@example.invalid\u{1B}[30G'php'\u{1B}[36G<"
                + "\u{1B}[38G~/pl/check.php\u{1B}[39m\r\n\r\n"
                + "\u{1B}[3GRollback:\u{1B}[13G\(blue)!\u{1B}[15Gls\u{1B}[18G-la\u{1B}[39m.\r\n> ").utf8)
        view.feed(byteArray: bytes[...])
        scanner.screen.feed(bytes[...])
        scanner.scan()
        #expect(
            scanner.placed.map(\.command.text) == ["! ssh root@example.invalid 'php' < ~/pl/check.php", "! ls -la"])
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
        /// The input wraps at this width, its next rows indented by the
        /// prompt's two columns, as Claude Code draws a long input.
        var columns = Int.max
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
            var rows = [String(input.prefix(columns))]
            var rest = input.dropFirst(rows[0].count)
            while !rest.isEmpty {
                let part = rest.prefix(columns - 2)
                rows.append("  " + part)
                rest = rest.dropFirst(part.count)
            }
            return SuggestedCommands.PromptScreen(rows: [rule] + rows + [rule, hint], cursorRow: rows.count)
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

    /// The hint alone is not enough: Return goes only to exactly the
    /// clicked command, and the text the click typed is taken back.
    @Test func aChangedInputIsNeverRun() async {
        var writes: [[UInt8]] = []
        var looked = false
        let outcome = await SuggestedCommandRun.run(
            "! echo safe",
            write: { writes.append($0) },
            prompt: {
                SuggestedCommands.PromptScreen(
                    rows: looked ? ["! echo safe; echo CHANGED", "  ! for shell mode"] : ["❯ ", "  ? for shortcuts"],
                    cursorRow: 0)
            },
            keyFlags: { [] },
            wait: { _ in looked = true })
        #expect(outcome == .noShellMode)
        #expect(!writes.flatMap { $0 }.contains(0x0D))
    }

    /// The prompt is read from the program's live screen, also while the
    /// view is scrolled back to an older command.
    @Test func thePromptIsTheLiveScreenWhereverTheViewIsScrolled() {
        let screen = ShadowScreen(columns: 30, rows: 6)
        let reply = (1...20).map { "old output \($0)" }.joined(separator: "\r\n")
        screen.feed(Array((reply + "\r\n──────\r\n! ls\r\n──────\r\n  ! for shell mode\u{1B}[2A\u{1B}[5G").utf8)[...])
        let prompt = screen.promptScreen(above: 2)
        let rows = prompt.rows.map { $0.trimmingCharacters(in: .whitespaces) }
        #expect(rows == ["old output 20", "──────", "! ls", "──────", "! for shell mode"])
        #expect(prompt.cursorRow == 2)
        #expect(SuggestedCommands.inputHolds("! ls", inShellMode: prompt))
    }

    /// F39 (the user's report of 2026-11-26): a long command wraps over many
    /// rows of the input; its `!` is on the first one, far above the cursor.
    @Test func aLongCommandWrappedOverManyRowsRuns() async {
        let long =
            "! cd /private/tmp/aidesk-fixtures/proj-a && "
            + (1...24).map { "php artisan tenants:run migrate --tenant=\($0) --force" }.joined(separator: " && ")
        let prompt = FakePrompt()
        prompt.columns = 60
        #expect(await click(prompt, long) == .ran)
        #expect(prompt.ran == [long])
        #expect(!prompt.typed.contains(0x7F))
    }

    /// The `!` goes alone, then the rest in small pieces: a long text that
    /// arrives at once is taken for a paste by Claude Code.
    @Test func aCommandIsTypedInSmallPiecesAfterItsBang() {
        let long = "! echo " + String(repeating: "ä", count: 100) + " done"
        let pieces = SuggestedCommandRun.typingPieces(of: long)
        #expect(pieces.first == "!")
        #expect(pieces.joined() == long)
        #expect(pieces.allSatisfy { $0.utf8.count <= SuggestedCommandRun.typingPiece })
        #expect(SuggestedCommandRun.typingPieces(of: "").isEmpty)
    }

    /// On the live screen: the rows read above the cursor reach the first
    /// row of a long input; the agent's reply naming the shell mode further
    /// up does not count as the hint.
    @Test func theLiveScreenReachesTheStartOfALongInput() {
        let screen = ShadowScreen(columns: 40, rows: 30)
        let reply = "Use the shell mode: type ! then the command."
        let input = "!\u{A0}" + String(repeating: "x", count: 300)
        var rows = [String(input.prefix(40))]
        var rest = input.dropFirst(40)
        while !rest.isEmpty {
            rows.append("  " + rest.prefix(38))
            rest = rest.dropFirst(38)
        }
        let text = ([reply, "", "────"] + rows).joined(separator: "\r\n")
        screen.feed(Array(text.utf8)[...])
        let prompt = screen.promptScreen(above: SuggestedCommandRun.rowsAbovePrompt)
        #expect(SuggestedCommands.inputHolds("! " + String(repeating: "x", count: 300), inShellMode: prompt))
        // Before typing: the reply alone, six rows up, is not the hint.
        let empty = ShadowScreen(columns: 40, rows: 30)
        empty.feed(Array(([reply, "", "", "", "", "", "────", "❯ "].joined(separator: "\r\n")).utf8)[...])
        #expect(!SuggestedCommands.showsShellMode(empty.promptScreen(above: SuggestedCommandRun.rowsAbovePrompt)))
    }

    /// F39 in a low pane: a 409-character input wraps over more rows than
    /// the pane has, its `!` scrolled off the screen; it is read all the same.
    @Test func aLongInputTallerThanTheScreenIsReadFromTheScrollback() {
        let input = "!\u{A0}" + String(repeating: "y", count: 407)
        var rows = [String(input.prefix(40))]
        var rest = input.dropFirst(40)
        while !rest.isEmpty {
            rows.append("  " + rest.prefix(38))
            rest = rest.dropFirst(38)
        }
        for height in [20, 8] {
            let screen = ShadowScreen(columns: 40, rows: height)
            screen.feed(Array((["Run this:", "", "────"] + rows).joined(separator: "\r\n").utf8)[...])
            let prompt = screen.promptScreen(above: SuggestedCommandRun.rowsAbovePrompt)
            #expect(
                SuggestedCommands.inputHolds("! " + String(repeating: "y", count: 407), inShellMode: prompt),
                "\(height) rows")
        }
    }

    @Test func aPromptAlreadyInShellModeGetsNothing() async {
        let prompt = FakePrompt()
        prompt.shellModeBefore = true
        #expect(await click(prompt, "! ls") == .alreadyInShellMode)
        #expect(prompt.typed.isEmpty)
    }
}
