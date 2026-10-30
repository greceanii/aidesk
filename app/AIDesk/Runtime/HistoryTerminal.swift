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
/// same order, at the grid size they were printed at. The run is shown a page
/// at a time (`pageLimit`, `TranscriptReader.page`), the newest first, so the
/// terminal's 5000 lines of scrollback hold the whole page. Its limits: a page
/// that starts in the middle of a program's screen may begin with the screen's
/// colours or modes missing, and a page of very long wrapped lines can still
/// pass the scrollback. SwiftTerm 1.99.0 cannot save or restore its state, so
/// there are no checkpoints: the recording is the only source.
@MainActor
@Observable
final class HistoryTerminal {
    let run: RunIdentity
    /// The terminal of the page shown. Each page is replayed into a new one
    /// that is in no window, then takes its place: the window never resizes
    /// it in the middle of a replay, and a page never mixes with another.
    private(set) var view: TerminalView
    private(set) var surface: TerminalSurface
    /// The page shown: where it is in the run's output and what it lacks.
    /// Its records are in the terminal, not kept here.
    private(set) var page: TranscriptReader.Loaded?
    /// A page is being read or replayed.
    private(set) var isLoading = false
    /// The timeline moment the page ends at, when it was opened at one
    /// (phase 08); nil for a page chosen by Earlier / Later or the newest.
    var moment: Date?
    var palette: TerminalPalette {
        didSet { palette.install(in: view, notify: false) }
    }
    /// The terminal font size (phase 15); a change keeps the replayed output.
    var fontSize: CGFloat {
        didSet {
            guard fontSize != oldValue else { return }
            TerminalFontSetting.change(view, to: fontSize)
        }
    }
    /// A page: half the scrollback in lines, so wrapped lines still fit,
    /// and at most 4 MiB of output.
    static let pageLimit = TranscriptReader.PageLimit(lines: RunTerminal.scrollbackLines / 2, bytes: 4 << 20)
    /// A link clicked in the replay, as in a live terminal (F1, F15).
    var onOpenLink: ((String) -> Void)? {
        get { delegateProxy.onOpenLink }
        set { delegateProxy.onOpenLink = newValue }
    }
    /// Takes the clicks on links; it has no process to pass anything else to.
    private let delegateProxy = TerminalDelegateProxy()
    /// The cell size measured at a font size, kept for the next resize.
    @ObservationIgnored private var geometry: (fontSize: CGFloat, cell: NSSize, reserved: CGFloat)?

    init(run: RunIdentity, palette: TerminalPalette, fontSize: CGFloat = DesignTokens.terminalFontSize) {
        self.run = run
        self.palette = palette
        self.fontSize = fontSize
        let view = Self.makeView(palette: palette, fontSize: fontSize)
        self.view = view
        surface = TerminalSurface(view: view)
        view.terminalDelegate = delegateProxy
    }

    private static func makeView(palette: TerminalPalette, fontSize: CGFloat) -> TerminalView {
        var options = TerminalOptions.default
        options.scrollback = RunTerminal.scrollbackLines
        let view = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 640, height: 400), font: DesignTokens.terminalFont(size: fontSize),
            options: options)
        palette.install(in: view, notify: false)
        // The replay's marked addresses open with a click, as the live ones.
        view.linkHighlightMode = .always
        return view
    }

    /// Starts loading a page; false while another one loads.
    func beginLoading() -> Bool {
        guard !isLoading else { return false }
        isLoading = true
        return true
    }

    func endLoading() {
        isLoading = false
    }

    /// Replays the records into a new terminal, yielding to the main actor
    /// every `batchBytes` so the window stays responsive, then shows it. A
    /// window shows it at the pane's size, as it would a live terminal.
    ///
    /// The whole page is replayed at the font size it started with, so each
    /// recorded grid size gives the same frame; a size chosen meanwhile is
    /// applied once it is done, as a change of a shown terminal is.
    func replay(_ loaded: TranscriptReader.Loaded, batchBytes: Int = 64 << 10) async {
        let replaySize = fontSize
        let replayed = Self.makeView(palette: palette, fontSize: replaySize)
        replayed.terminalDelegate = delegateProxy
        var sinceYield = 0
        // The recording keeps the program's bytes; its addresses are marked
        // as the live terminal marked them (F15).
        var links = PlainLinkMarker()
        for record in loaded.records {
            switch record {
            case .output(let data, _):
                let bytes = [UInt8](data)
                replayed.feed(byteArray: links.mark(bytes[...])?[...] ?? bytes[...])
                sinceYield += data.count
                if sinceYield >= batchBytes {
                    sinceYield = 0
                    await Task.yield()
                }
            case .size(let size, _):
                resize(replayed, to: size, fontSize: replaySize)
            case .gap:
                // Shown above the terminal (`HistoryPane`), never written into
                // the recorded screen.
                break
            }
        }
        // The theme and the font size may have changed meanwhile.
        palette.install(in: replayed, notify: false)
        TerminalFontSetting.change(replayed, to: fontSize)
        view = replayed
        surface = TerminalSurface(view: replayed)
        var shown = loaded
        shown.records = []
        page = shown
    }

    /// The grid the output was printed at: the frame that gives it, as a
    /// live terminal's frame gives its grid.
    private func resize(_ view: TerminalView, to size: TerminalSize, fontSize: CGFloat) {
        guard size.columns > 0, size.rows > 0 else { return }
        let geometry = self.geometry.flatMap { $0.fontSize == fontSize ? $0 : nil } ?? measure(fontSize: fontSize)
        view.setFrameSize(
            NSSize(
                width: geometry.cell.width * CGFloat(size.columns) + geometry.reserved + 0.5,
                height: geometry.cell.height * CGFloat(size.rows) + 0.5))
    }

    /// The cell size, as `RunTerminal` measures it, on a terminal of its
    /// own: measuring resets a terminal's modes.
    private func measure(fontSize: CGFloat) -> (fontSize: CGFloat, cell: NSSize, reserved: CGFloat) {
        let view = Self.makeView(palette: palette, fontSize: fontSize)
        let dimensions = view.terminalDimensions
        view.resize(cols: dimensions.cols + 10, rows: dimensions.rows)
        let wide = view.getOptimalFrameSize().size
        view.resize(cols: dimensions.cols, rows: dimensions.rows)
        let exact = view.getOptimalFrameSize().size
        let cellWidth = (wide.width - exact.width) / 10
        let measured = (
            fontSize: fontSize,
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
