import AIDeskCore
import AppKit
import SwiftTerm

/// The terminal of one run: the PTY and the terminal state (`PTYTerminalView`,
/// SwiftTerm's `TerminalView` with its own `LocalProcess` since phase 05),
/// inside a `TerminalSurface` that windows attach and detach (phase 02.1).
///
/// SwiftTerm reads the PTY and parses the output on its own IO thread through
/// a ring of four 64 KiB buffers; a full ring blocks the reader, so the child
/// waits instead of the app buffering without limit (phase 02.5, 02.7). That
/// happens whether or not a window shows the view: a hidden terminal keeps its
/// state current but draws nothing, because its display link runs only in a
/// window. Each batch of output is also handed to the run's recorder, when it
/// has one, on the same thread before the parse (phase 05).
@MainActor
final class RunTerminal: TerminalAdapter {
    /// Lines kept above the screen: the starting setting of `PERFORMANCE.md`.
    static let scrollbackLines = 5000

    let run: RunIdentity
    let view: PTYTerminalView
    let surface: TerminalSurface
    /// Where the run's output is recorded (phase 05); nil records nothing.
    let recorder: TranscriptRecorder?

    /// Called once with the exit code SwiftTerm reports, after the last
    /// output was parsed; nil for a signal. The runtime pairs it with the
    /// wait status from `ProcessExitWatcher`.
    var onTerminated: ((Int32?) -> Void)?

    private let delegateProxy = TerminalDelegateProxy()
    private var oscObservation: TerminalOscObservation?
    private var signalStreams: [UUID: AsyncStream<TimedTerminalSignal>.Continuation] = [:]
    private var geometry: Geometry
    /// A link the user clicked in this terminal (F1), for the app to open.
    var onOpenLink: ((String) -> Void)?
    /// Signals the consumers did not take before newer ones replaced them.
    private(set) var droppedSignals = 0

    init(
        run: RunIdentity, size: TerminalSize, optionAsMeta: Bool, palette: TerminalPalette,
        fontSize: CGFloat = DesignTokens.terminalFontSize, recorder: TranscriptRecorder? = nil
    ) {
        self.run = run
        self.recorder = recorder
        var options = TerminalOptions.default
        options.scrollback = Self.scrollbackLines
        view = PTYTerminalView(
            frame: NSRect(x: 0, y: 0, width: 640, height: 400), font: DesignTokens.terminalFont(size: fontSize),
            options: options)
        view.optionAsMetaKey = optionAsMeta
        palette.install(in: view, notify: false)
        surface = TerminalSurface(view: view)
        geometry = Geometry.measure(view, size: size)
        // The grid before the program starts; later changes come through the view.
        recorder?.recordSize(size)
        view.recorder = recorder
        delegateProxy.target = view
        view.terminalDelegate = delegateProxy
        view.onTitle = { [weak self] title in self?.emit(.title(title)) }
        view.onDirectory = { [weak self] directory in self?.emit(.workingDirectory(directory)) }
        view.onTerminated = { [weak self] exitCode in self?.onTerminated?(exitCode) }
        delegateProxy.onBell = { [weak self] in self?.emit(.bell) }
        delegateProxy.onClipboardDenied = { [weak self] in self?.emit(.clipboardAccessDenied) }
        delegateProxy.onOpenLink = { [weak self] link in self?.onOpenLink?(link) }
        surface.keyInterceptors = [ControlKeyNormalizer()]
        surface.fileDropHandler = PathDropHandler()
        oscObservation = view.observeOscEvents { [weak self] event in
            // SwiftTerm calls this on a private queue; signals are delivered on
            // the main actor. The time is taken here, when the sequence was
            // read, so a busy main actor does not reorder an agent status
            // against the hook messages (`AgentStatusMachine`).
            guard let signal = Self.signal(for: event) else { return }
            let read = Date()
            Task { @MainActor in self?.emit(signal, at: read) }
        }
    }

    var size: TerminalSize {
        let dimensions = view.terminalDimensions
        return TerminalSize(columns: dimensions.cols, rows: dimensions.rows)
    }

    func paste(_ text: String) {
        surface.paste(text)
    }

    func signals() -> AsyncStream<TimedTerminalSignal> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: TimedTerminalSignal.self, bufferingPolicy: .bufferingNewest(512))
        let id = UUID()
        signalStreams[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.signalStreams[id] = nil }
        }
        return stream
    }

    /// Changes the grid of a terminal that no window shows. An attached
    /// terminal follows its container, and its next layout would undo this.
    /// The grid changes through the frame, like a window resize: SwiftTerm's
    /// `resize(cols:rows:)` also soft-resets the terminal, which would break
    /// a running TUI.
    func resize(to size: TerminalSize) {
        guard view.window == nil else { return }
        view.setFrameSize(geometry.frameSize(for: size))
    }

    /// The terminal font size changed (phase 15): the same process, modes
    /// and output; the grid follows the frame and the program gets the new size.
    func setFontSize(_ size: CGFloat) {
        guard view.font.pointSize != size else { return }
        // Measured on a terminal of its own: measuring resets a terminal's modes.
        var options = TerminalOptions.default
        options.scrollback = 0
        let scratch = TerminalView(
            frame: NSRect(x: 0, y: 0, width: 640, height: 400), font: DesignTokens.terminalFont(size: size),
            options: options)
        geometry = Geometry.measure(scratch, size: self.size)
        TerminalFontSetting.change(view, to: size)
    }

    /// Ctrl+C as the terminal would send it for the key: the kitty encoding
    /// when the program enabled the protocol, the C0 byte otherwise.
    func sendInterrupt() {
        view.send(
            ControlKeyNormalizer.encoding(letter: "c", shift: false, alt: false, flags: view.keyboardEnhancementFlags))
    }

    /// - Parameter time: when the terminal read the signal; now for the ones
    ///   SwiftTerm reports through its delegate on the main actor.
    func emit(_ signal: TerminalSignal, at time: Date = Date()) {
        for continuation in signalStreams.values {
            if case .dropped = continuation.yield(TimedTerminalSignal(signal, at: time)) {
                droppedSignals += 1
            }
        }
    }

    func finishSignals() {
        for continuation in signalStreams.values {
            continuation.finish()
        }
        signalStreams = [:]
    }

    /// OSC sequences the delegate does not already report. Titles (0, 1, 2)
    /// and the directory (7) come through the delegate, OSC 52 through the
    /// proxy. Payloads are cut short: OSC 9 from Codex carries the agent's
    /// reply, which is not kept (ADR-005).
    nonisolated static func signal(for event: TerminalOscEvent) -> TerminalSignal? {
        switch event.code {
        case 9, 99, 777:
            return .notification(code: event.code)
        case 7501:
            return .programStatus(String(decoding: event.payload.prefix(200), as: UTF8.self))
        case 133:
            return .promptMark(String(decoding: event.payload.prefix(64), as: UTF8.self))
        default:
            return nil
        }
    }

    /// The cell size, measured once before the program starts, when changing
    /// the grid directly is still safe.
    private struct Geometry {
        let cell: NSSize
        let reservedWidth: CGFloat

        @MainActor
        static func measure(_ view: TerminalView, size: TerminalSize) -> Geometry {
            let wider = TerminalSize(columns: size.columns + 10, rows: size.rows)
            view.resize(cols: wider.columns, rows: wider.rows)
            let wide = view.getOptimalFrameSize().size
            view.resize(cols: size.columns, rows: size.rows)
            let exact = view.getOptimalFrameSize().size
            let cellWidth = (wide.width - exact.width) / 10
            let geometry = Geometry(
                cell: NSSize(width: cellWidth, height: exact.height / CGFloat(max(size.rows, 1))),
                reservedWidth: exact.width - cellWidth * CGFloat(size.columns))
            view.setFrameSize(geometry.frameSize(for: size))
            return geometry
        }

        /// Half a point more than the cells need, so rounding never loses a cell.
        func frameSize(for size: TerminalSize) -> NSSize {
            NSSize(
                width: cell.width * CGFloat(size.columns) + reservedWidth + 0.5,
                height: cell.height * CGFloat(size.rows) + 0.5)
        }
    }
}
