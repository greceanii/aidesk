import Foundation

/// A command an agent suggests the user run themselves with `!` (phase 21,
/// F26), found in what the terminal shows.
///
/// Claude Code and Codex print it as inline code, which they draw in a colour
/// of their own: Claude Code 2.1.319 `! ls -la`, Codex 0.166.0 `!ls -la` (no
/// backticks; real recordings in `Fixtures/suggested-commands/`). So a command
/// is a run of cells in one colour that is not the default one, starting with
/// `!`. Claude Code often moves the cursor over a space instead of writing
/// it, so blank cells inside the run do not end it. A run that ends its line
/// and goes on in the same colour at the start of the next one is the agent's
/// own wrap; a line ending in `\` goes on too.
public struct SuggestedCommand: Hashable, Sendable {
    /// What a click types, exactly as shown: one line, no control characters.
    public let text: String
    /// The screen row the command starts on.
    public let row: Int
    /// The rows it covers.
    public let rows: ClosedRange<Int>
    /// The whole text of each of its rows, without the spaces at the end:
    /// the app finds the command on the shown screen by them. Two commands
    /// may share the first row and differ after the wrap.
    public let rowTexts: [String]

    /// The whole text of its first row, without the spaces at the end.
    public var firstRowText: String { rowTexts.first ?? "" }

    public init(text: String, row: Int, rows: ClosedRange<Int>, rowTexts: [String] = []) {
        self.text = text
        self.row = row
        self.rows = rows
        self.rowTexts = rowTexts
    }
}

public enum SuggestedCommands {
    /// One cell of the screen: its character and its foreground colour, nil
    /// for the terminal's default colour.
    public struct Cell: Hashable, Sendable {
        public let character: Character
        public let colour: String?

        public init(_ character: Character, colour: String? = nil) {
            self.character = character
            self.colour = colour
        }
    }

    /// The longest command offered; a longer run is not a suggestion to type.
    public static let maximumLength = 2000

    /// The commands on the screen, top to bottom.
    public static func find(in lines: [[Cell]]) -> [SuggestedCommand] {
        var found: [SuggestedCommand] = []
        var row = 0
        while row < lines.count {
            var consumedTo = row
            for run in runs(in: lines[row]) where run.characters.first == "!" {
                var pieces = [Piece(text: String(run.characters), joinsTight: false)]
                var last = row
                var previous = run
                // The run reaches the line's end: it may go on below. A run
                // that fills the line to its last column was cut inside a
                // word, so the next piece joins it without a space.
                while isBlank(lines[last], from: previous.end), last + 1 < lines.count,
                    let next = runs(in: lines[last + 1]).first,
                    next.colour == run.colour, isBlank(lines[last + 1], before: next.start)
                {
                    pieces.append(
                        Piece(text: String(next.characters), joinsTight: previous.end >= lines[last].count))
                    last += 1
                    previous = next
                }
                if let command = joined(pieces) {
                    found.append(
                        SuggestedCommand(
                            text: command, row: row, rows: row...last,
                            rowTexts: lines[row...last].map(rowText)))
                    consumedTo = max(consumedTo, last)
                }
            }
            row = consumedTo + 1
        }
        return found
    }

    /// Pieces of a command on separate lines, joined with a space.
    public static func cleaned(_ pieces: [String]) -> String? {
        joined(pieces.map { Piece(text: $0, joinsTight: false) })
    }

    struct Piece {
        let text: String
        /// The piece goes on a word cut at the line's end: no space before it.
        let joinsTight: Bool
    }

    /// The pieces as one line: a trailing backslash continuation joined,
    /// control and escape characters dropped, spaces at the ends trimmed. Nil
    /// when nothing is left to run after the `!`, or it is too long.
    static func joined(_ pieces: [Piece]) -> String? {
        var line = ""
        for piece in pieces {
            let part = piece.text.trimmingCharacters(in: .whitespaces)
            guard !part.isEmpty else { continue }
            var tight = piece.joinsTight
            if line.hasSuffix("\\") {
                line.removeLast()
                tight = false
            }
            line = line.trimmingCharacters(in: .whitespaces)
            line += line.isEmpty || tight ? part : " " + part
        }
        if line.hasSuffix("\\") { line.removeLast() }
        let visible = line.unicodeScalars.filter { scalar in
            !(CharacterSet.controlCharacters.contains(scalar) || (0x80...0x9F).contains(scalar.value)
                || scalar.value == 0x7F)
        }
        let text = String(String.UnicodeScalarView(visible)).trimmingCharacters(in: .whitespaces)
        guard text.hasPrefix("!"), text.count <= maximumLength else { return nil }
        let command = text.dropFirst().trimmingCharacters(in: .whitespaces)
        // `!222` names a merge request or a history entry, not a command.
        guard !command.isEmpty, !command.hasPrefix("!"), command.first?.isNumber == false else { return nil }
        return text
    }

    private struct Run {
        let start: Int
        let end: Int
        let colour: String
        let characters: [Character]
    }

    /// Runs of cells in one colour that is not the default, from a character
    /// to a character. Blank cells between two characters of the run's colour
    /// belong to it: Claude Code moves the cursor over a space as often as it
    /// writes one, in code and in its grey recap alike. So a word of prose
    /// drawn in a colour joins the words around it (`recap: MR !221 is`)
    /// and never starts a run with its `!`.
    private static func runs(in line: [Cell]) -> [Run] {
        var result: [Run] = []
        var index = 0
        while index < line.count {
            guard let colour = line[index].colour, !line[index].character.isWhitespace else {
                index += 1
                continue
            }
            let start = index
            var end = index
            while index < line.count {
                let cell = line[index]
                if cell.colour == colour, !cell.character.isWhitespace {
                    end = index + 1
                } else if !cell.character.isWhitespace {
                    break
                }
                index += 1
            }
            index = end
            let characters = line[start..<end].map { $0.colour == colour ? $0.character : " " }
            result.append(Run(start: start, end: end, colour: colour, characters: characters))
        }
        return result
    }

    /// A row's text as the screen shows it, without the spaces at the end.
    public static func rowText(_ line: [Cell]) -> String {
        var text = String(line.map(\.character))
        while text.last?.isWhitespace == true { text.removeLast() }
        return text
    }

    private static func isBlank(_ line: [Cell], from index: Int) -> Bool {
        line[min(index, line.count)...].allSatisfy { $0.character.isWhitespace }
    }

    private static func isBlank(_ line: [Cell], before index: Int) -> Bool {
        line[..<min(index, line.count)].allSatisfy { $0.character.isWhitespace }
    }

    /// Why a click cannot run a command now, or nil when it can: only while
    /// the agent waits for the user's input at its prompt (the user's
    /// decision of 2026-11-05). A permission or a question takes the prompt;
    /// a working agent would get the text in the middle of its turn.
    public static func reasonNotNow(agent: String, status: AgentStatus) -> String? {
        switch status.state {
        case .idle, .taskCompleted, .error:
            return status.detail == .ended ? "\(agent) has ended its session." : nil
        case .waitingForInput:
            switch status.detail {
            case .permission: return "\(agent) waits for a permission. Answer it first."
            case .question: return "\(agent) waits for an answer to its question. Answer it first."
            default: return nil
            }
        case .working:
            return "\(agent) is working. The command can run when it waits for your input."
        case .unknown:
            return "AIDesk does not know yet whether \(agent) waits for your input."
        }
    }

    /// The agent CLI's hint of its shell mode: Claude Code's "! for shell
    /// mode" (2.1.319; "bash mode" before), Codex's "Shell mode" (0.166.0).
    /// Claude Code shows its completion list in the hint's place when the
    /// command holds a path, so the hint alone is not enough.
    public static func showsShellMode(_ screen: [String]) -> Bool {
        screen.contains { line in
            line.range(of: "shell mode", options: .caseInsensitive) != nil
                || line.range(of: "bash mode", options: .caseInsensitive) != nil
        }
    }

    /// The rows around the agent's prompt as the screen shows them, and
    /// which of them holds the cursor (the end of what is typed).
    public struct PromptScreen: Equatable, Sendable {
        public let rows: [String]
        public let cursorRow: Int

        public init(rows: [String], cursorRow: Int) {
            self.rows = rows
            self.cursorRow = cursorRow
        }
    }

    /// Rows above the cursor where the shell mode's hint is looked for: the
    /// prompt's frame. The agent's reply above it may well name the mode.
    public static let hintRowsAbove = 4
    /// The most rows an input is read up through (F39): a long command wraps
    /// over many rows of the prompt, its `!` on the first one.
    public static let maximumInputRows = 80

    /// The agent CLI is in its shell mode: its hint shows, or its input
    /// starts with the shell mode's `!` in the prompt's own column, where
    /// the prompt otherwise draws its mark (Claude Code `❯`, Codex `›`).
    public static func showsShellMode(_ screen: PromptScreen) -> Bool {
        let near = screen.rows.indices.contains(screen.cursorRow) ? max(0, screen.cursorRow - hintRowsAbove) : 0
        return showsShellMode(Array(screen.rows[near...])) || shellModeInput(screen) != nil
    }

    /// The input is in the shell mode and holds exactly `command` (a
    /// suggestion starting with `!`): the click typed it and the CLI took
    /// the `!` as its switch. Spaces are not compared: the input wraps them
    /// away. A completion that changed the text does not count.
    public static func inputHolds(_ command: String, inShellMode screen: PromptScreen) -> Bool {
        guard command.hasPrefix("!"), let input = shellModeInput(screen) else { return false }
        let wanted = withoutSpaces(command.dropFirst())
        return !wanted.isEmpty && withoutSpaces(input) == wanted
    }

    /// What follows the shell mode's `!` in the input: from the cursor's row
    /// up through the input's wrapped rows (indented by the prompt's width)
    /// to its first row, which must start with `!` in the first column.
    private static func shellModeInput(_ screen: PromptScreen) -> String? {
        guard screen.rows.indices.contains(screen.cursorRow) else { return nil }
        var first = screen.cursorRow
        while first > 0, first > screen.cursorRow - maximumInputRows, isWrappedInput(screen.rows[first]) {
            first -= 1
        }
        let head = screen.rows[first]
        guard head.first == "!" else { return nil }
        return String(head.dropFirst()) + screen.rows[(first + 1)..<(screen.cursorRow + 1)].joined()
    }

    private static func isWrappedInput(_ row: String) -> Bool {
        row.hasPrefix("  ") && row.contains { !$0.isWhitespace && $0 != "\0" }
    }

    private static func withoutSpaces<S: StringProtocol>(_ text: S) -> String {
        String(text.filter { !$0.isWhitespace && $0 != "\0" })
    }
}
