import AIDeskCore
import AppKit
import Foundation
import Observation
import SwiftTerm

/// A second, unseen terminal that parses the same output as an agent
/// session's view (phase 21, F26).
///
/// SwiftTerm 1.99.0 keeps the colours of the view's cells to itself: its
/// public snapshots carry text only. Finding a command the agent suggests
/// needs them (`SuggestedCommands`), so an agent session also feeds its
/// output to this terminal, which only keeps state: it draws nothing,
/// answers nothing and holds `scrollbackLines` lines above the screen. It
/// works only while output comes; an idle session costs nothing.
///
/// Fed on SwiftTerm's IO thread and read on the main actor, behind a lock.
final class ShadowScreen: @unchecked Sendable {
    /// Lines kept above the screen: enough for a command the user scrolled
    /// back to, far fewer than the view's.
    static let scrollbackLines = 300

    private let lock = NSLock()
    private let terminal: Terminal
    private let delegate = Delegate()

    init(columns: Int, rows: Int) {
        var options = TerminalOptions.default
        options.cols = max(columns, 1)
        options.rows = max(rows, 1)
        options.scrollback = Self.scrollbackLines
        terminal = Terminal(delegate: delegate, options: options)
    }

    func feed(_ bytes: ArraySlice<UInt8>) {
        lock.withLock { terminal.feed(byteArray: Array(bytes)) }
    }

    func resize(columns: Int, rows: Int) {
        lock.withLock {
            guard columns > 0, rows > 0, columns != terminal.cols || rows != terminal.rows else { return }
            terminal.resize(cols: columns, rows: rows)
        }
    }

    /// The lines kept, scrollback and screen, as cells with their colours;
    /// and the row of the cursor among them (the agent's own input line).
    func cells() -> (lines: [[SuggestedCommands.Cell]], cursorRow: Int) {
        lock.withLock {
            let screenTop = terminal.buffer.yDisp
            let first = terminal.buffer.totalLinesTrimmed
            var lines: [[SuggestedCommands.Cell]] = []
            lines.reserveCapacity(screenTop + terminal.rows)
            for row in first..<(first + screenTop + terminal.rows) {
                guard let line = terminal.getScrollInvariantLine(row: row) else { continue }
                lines.append(Self.cells(of: line, columns: terminal.cols))
            }
            return (lines, lines.count - terminal.rows + terminal.buffer.y)
        }
    }

    /// The rows around the agent's prompt: from `above` rows over the
    /// cursor to the bottom of the screen. Read from this terminal, not the
    /// view: the view shows where the user scrolled, this one always the
    /// program's live screen. The rows over the cursor go up into the
    /// scrollback: in a low pane a long input is taller than the screen,
    /// and its first row, with the `!`, has scrolled off it (F39).
    func promptScreen(above: Int) -> SuggestedCommands.PromptScreen {
        lock.withLock {
            let cursor = min(max(terminal.buffer.y, 0), max(terminal.rows - 1, 0))
            // Negative: rows of the scrollback, as many as are kept.
            let first = max(-terminal.buffer.yDisp, cursor - above)
            // The screen's top row among the lines kept, as `cells()` counts them.
            let screenTop = terminal.buffer.totalLinesTrimmed + terminal.buffer.yDisp
            let rows = (first..<terminal.rows).map { row -> String in
                guard let line = terminal.getScrollInvariantLine(row: screenTop + row) else { return "" }
                return String(Self.cells(of: line, columns: terminal.cols).map(\.character))
            }
            return SuggestedCommands.PromptScreen(rows: rows, cursorRow: cursor - first)
        }
    }

    private static func cells(of line: BufferLine, columns: Int) -> [SuggestedCommands.Cell] {
        var cells: [SuggestedCommands.Cell] = []
        cells.reserveCapacity(columns)
        for column in 0..<min(columns, line.count) {
            let data = line[column]
            // The second cell of a wide character holds nothing.
            if data.width == 0 { continue }
            // A cell nothing was written to holds NUL; the screen shows a space.
            let character = data.getCharacter()
            cells.append(
                SuggestedCommands.Cell(character == "\0" ? " " : character, colour: colourKey(data.attribute.fg)))
        }
        return cells
    }

    /// A colour as a key that only compares; nil for the default colour.
    private static func colourKey(_ colour: Attribute.Color) -> String? {
        switch colour {
        case .defaultColor, .defaultInvertedColor: return nil
        case .ansi256(let code): return "a\(code)"
        case .trueColor(let red, let green, let blue): return "t\(red),\(green),\(blue)"
        }
    }

    /// Answers nothing: the session's view already answers the program.
    private final class Delegate: TerminalDelegate {
        func send(source: Terminal, data: ArraySlice<UInt8>) {}
    }
}

/// The commands an agent suggested that the terminal shows now, with the
/// row of the shown screen each one starts on (F26). Owned by the session's
/// view; read by the pane's overlay of ▶ buttons.
@MainActor
@Observable
final class SuggestedCommandScanner {
    struct Placed: Hashable, Identifiable {
        let command: SuggestedCommand
        /// The row of the shown screen, from the top.
        let row: Int
        var id: String { "\(row):\(command.text)" }
    }

    /// The commands on the shown screen, top to bottom.
    private(set) var placed: [Placed] = []
    /// The height of a row in points.
    private(set) var rowHeight: CGFloat = 16
    /// What the last click did, for the button it was on; cleared by the next scan
    /// that no longer shows that command.
    var outcome: (command: String, message: String)?
    /// A click's command is being typed and run; the ▶ buttons wait for it.
    var isRunning = false

    @ObservationIgnored let screen: ShadowScreen
    @ObservationIgnored private var found: [SuggestedCommand] = []
    @ObservationIgnored private weak var view: TerminalView?

    init(view: TerminalView) {
        let dimensions = view.terminalDimensions
        screen = ShadowScreen(columns: dimensions.cols, rows: dimensions.rows)
        self.view = view
    }

    /// The output changed: find the commands again, then place them.
    func scan() {
        let (lines, cursorRow) = screen.cells()
        // Only the agent's reply above its input: what the user types after
        // `!` is drawn in the shell mode's colour too, and so is Claude
        // Code's hint "! for shell mode" below the input.
        found = SuggestedCommands.find(in: lines).filter { $0.rows.upperBound < cursorRow }
        place()
    }

    /// The shown screen moved (a scroll, a resize): place the commands again.
    func place() {
        guard let view else { return }
        let dimensions = view.terminalDimensions
        if dimensions.rows > 0 {
            rowHeight = view.getOptimalFrameSize().height / CGFloat(dimensions.rows)
        }
        guard !found.isEmpty else {
            if !placed.isEmpty { placed = [] }
            return
        }
        let shown = view.visibleRowsText(0..<dimensions.rows).map(Self.trimmedEnd)
        var result: [Placed] = []
        for command in found {
            for (row, text) in shown.enumerated() where text == command.firstRowText {
                // Its rows below, as far as the screen shows them: a command
                // that shares its first row with another differs after it.
                let below = command.rowTexts.dropFirst().prefix(max(0, shown.count - row - 1))
                if below.elementsEqual(shown[(row + 1)...].prefix(below.count)) {
                    result.append(Placed(command: command, row: row))
                }
            }
        }
        // A row shown twice (the same command printed twice) keeps one button per row.
        var seen: Set<Int> = []
        result = result.sorted { $0.row < $1.row }.filter { seen.insert($0.row).inserted }
        if result != placed { placed = result }
        if let outcome, !result.contains(where: { $0.command.text == outcome.command }) { self.outcome = nil }
    }

    private static func trimmedEnd(_ text: String) -> String {
        var text = text
        while text.last?.isWhitespace == true { text.removeLast() }
        return text
    }
}
