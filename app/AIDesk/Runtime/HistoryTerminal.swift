import AIDeskCore
import AppKit
import Observation
import SwiftTerm

/// A run's saved output, shown read-only (phase 05, 05.6–05.7).
///
/// The recording is replayed into a terminal of its own that has no
/// process: what the user types goes nowhere, and the program's queries
/// (cursor reports, clipboard) get no answer. It is a view of past output,
/// never a live run, a reattach or the agent's context (`ARCHITECTURE.md`,
/// "Recovery levels").
///
/// The replay is exact for what it contains, checked against the live
/// terminal (`RecordingTests`): the bytes go through the same engine in the
/// same order, at the grid size they were printed at. Its limits: only the
/// newest part is loaded at first (earlier output on request), a part that
/// starts in the middle of a program's screen may begin with the screen's
/// colours or modes missing, and the engine keeps 5000 lines of scrollback.
/// SwiftTerm 1.99.0 cannot save or restore its state, so there are no
/// checkpoints: the recording is the only source.
@MainActor
@Observable
final class HistoryTerminal {
    let run: RunIdentity
    @ObservationIgnored let view: TerminalView
    @ObservationIgnored let surface: TerminalSurface
    /// What was loaded: the problems and whether earlier output exists.
    private(set) var loaded: TranscriptReader.Loaded?
    private(set) var isReplaying = false
    /// The output loaded when the history opens: the newest whole segments
    /// holding at least this much; earlier output on request.
    static let firstPart: Int64 = 4 << 20
    @ObservationIgnored private var geometry: (cell: NSSize, reserved: CGFloat)?

    init(run: RunIdentity, palette: TerminalPalette) {
        self.run = run
        var options = TerminalOptions.default
        options.scrollback = RunTerminal.scrollbackLines
        view = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 640, height: 400), font: DesignTokens.terminalFont, options: options)
        palette.install(in: view, notify: false)
        surface = TerminalSurface(view: view)
    }

    /// Replays the records into a fresh screen, yielding to the main actor
    /// every `batchBytes` so the window stays responsive.
    func replay(_ loaded: TranscriptReader.Loaded, batchBytes: Int = 64 << 10) async {
        self.loaded = loaded
        isReplaying = true
        defer { isReplaying = false }
        view.resetToInitialState()
        var sinceYield = 0
        for record in loaded.records {
            switch record {
            case .output(let data, _):
                view.feed(byteArray: [UInt8](data)[...])
                sinceYield += data.count
                if sinceYield >= batchBytes {
                    sinceYield = 0
                    await Task.yield()
                }
            case .size(let size, _):
                resize(to: size)
            case .gap:
                // Shown above the terminal (`HistoryPane`), never written into
                // the recorded screen.
                break
            }
        }
    }

    /// The grid the output was printed at. A window that shows the view later
    /// sizes it to the pane, as it would a live terminal.
    private func resize(to size: TerminalSize) {
        guard size.columns > 0, size.rows > 0 else { return }
        if view.window == nil {
            let geometry = self.geometry ?? measure()
            view.setFrameSize(
                NSSize(
                    width: geometry.cell.width * CGFloat(size.columns) + geometry.reserved + 0.5,
                    height: geometry.cell.height * CGFloat(size.rows) + 0.5))
        }
    }

    /// The cell size, as `RunTerminal` measures it.
    private func measure() -> (cell: NSSize, reserved: CGFloat) {
        let dimensions = view.terminalDimensions
        view.resize(cols: dimensions.cols + 10, rows: dimensions.rows)
        let wide = view.getOptimalFrameSize().size
        view.resize(cols: dimensions.cols, rows: dimensions.rows)
        let exact = view.getOptimalFrameSize().size
        let cellWidth = (wide.width - exact.width) / 10
        let measured = (
            cell: NSSize(width: cellWidth, height: exact.height / CGFloat(max(dimensions.rows, 1))),
            reserved: exact.width - cellWidth * CGFloat(dimensions.cols)
        )
        geometry = measured
        return measured
    }

    /// The whole buffer as text (tests, copy of the whole history).
    var text: String {
        String(decoding: view.getBufferAsData(kind: .active), as: UTF8.self)
    }
}
