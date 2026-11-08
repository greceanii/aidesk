import AIDeskCore
import AppKit
import SwiftTerm
import Synchronization

/// The terminal view of one run, wired to its PTY process here instead of by
/// SwiftTerm's `LocalProcessTerminalView` (phase 05).
///
/// `LocalProcessTerminalView` hands the PTY output straight to its parser
/// and offers no way to see the bytes; recording a run's output
/// (`TranscriptRecorder`) needs them. So this view owns a `LocalProcess` whose
/// delegate (`OutputTap`) passes each batch to the recorder and then to the
/// view's parser, on SwiftTerm's IO thread, in order, before the next batch
/// is read. The parse stays synchronous, so the PTY keeps its backpressure:
/// a busy parser or disk slows the program, memory does not grow. The rest is
/// what `LocalProcessTerminalView` does: the window size for the PTY, input
/// to the process, the title and the directory to the host.
@MainActor
final class PTYTerminalView: TerminalView, TerminalViewDelegate {
    let process: LocalProcess
    /// The title a program set (OSC 0 / 2).
    var onTitle: ((String) -> Void)?
    /// The directory a shell reported (OSC 7).
    var onDirectory: ((String) -> Void)?
    /// Once, after the last output was parsed: the exit code, nil for a signal.
    var onTerminated: ((Int32?) -> Void)?
    /// Cmd+V with only an image on the clipboard sends Ctrl+V, which makes
    /// Claude Code and Codex attach the clipboard's image (F2); with image
    /// files copied in Finder it pastes their paths (F27). Agent sessions only.
    var pastesImagesWithControlV = false
    /// The clipboard Cmd+V looks at for an image; tests use one of their own.
    var imagePasteboard = NSPasteboard.general
    private let tap: OutputTap
    /// The commands the agent suggests to run with `!` (F26); agent sessions only.
    private(set) var suggestedCommands: SuggestedCommandScanner?

    init(frame: NSRect, font: NSFont, options: TerminalOptions) {
        let tap = OutputTap()
        self.tap = tap
        // Output is parsed on the IO thread (direct delivery); the exit is
        // reported on the main queue after the last output was parsed.
        process = LocalProcess(delegate: tap, dispatchQueue: .main, directDelivery: true)
        super.init(frame: frame, font: font, options: options)
        tap.attach(self)
        tap.onTerminated = { [weak self] exitCode in self?.processTerminated(exitCode: exitCode) }
        terminalDelegate = self
        tap.windowSize.withLock { $0 = currentWindowSize() }
        linkHighlightMode = .always
        CommandKeyLinks.register(self)
    }

    /// True while a click without Command is handled (F15): SwiftTerm then
    /// also looks at the plain-text links under the pointer.
    private(set) var isPlainClick = false
    private var didOpenLink = false

    /// An address in plain text, such as one in the user's own prompt (the
    /// agent prints its own as OSC 8 links), opens on a click as those do
    /// (the second beta day, F15). SwiftTerm finds plain-text links for a
    /// click only in a hover mode, so the click is handled in one; the agent's
    /// links stay underlined in `.always` before and after.
    override func mouseUp(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            commandClickEnded(event)
            return
        }
        guard linkHighlightMode == .always else {
            super.mouseUp(with: event)
            return
        }
        // A program that reports the mouse (vim, htop) owns the click: SwiftTerm
        // opens a link instead of sending the release, which would leave the
        // program in a drag.
        if currentMouseMode != .off {
            endClickWithoutLinks(event)
            return
        }
        isPlainClick = true
        linkHighlightMode = .hover
        defer {
            linkHighlightMode = .always
            isPlainClick = false
        }
        super.mouseUp(with: event)
    }

    /// A Command-click opens the link under it. SwiftTerm then does not send
    /// the release a program that reports the mouse waits for: it goes after.
    private func commandClickEnded(_ event: NSEvent) {
        didOpenLink = false
        super.mouseUp(with: event)
        guard didOpenLink, currentMouseMode != .off else { return }
        let release = NSEvent.mouseEvent(
            with: .leftMouseUp, location: event.locationInWindow,
            modifierFlags: event.modifierFlags.subtracting(.command), timestamp: event.timestamp,
            windowNumber: event.windowNumber, context: nil, eventNumber: event.eventNumber,
            clickCount: event.clickCount, pressure: event.pressure)
        if let release { endClickWithoutLinks(release) }
    }

    /// In this mode a click without Command opens no link: SwiftTerm goes on
    /// to the mouse report.
    private func endClickWithoutLinks(_ event: NSEvent) {
        let mode = linkHighlightMode
        linkHighlightMode = .hoverWithModifier
        defer { linkHighlightMode = mode }
        super.mouseUp(with: event)
    }

    /// The delegate passed a clicked link on (`TerminalDelegateProxy`).
    func noteLinkOpened() {
        didOpenLink = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    /// Finds the commands the agent suggests (F26): its output is parsed a
    /// second time for their colours. Set before the start.
    func findSuggestedCommands() {
        guard suggestedCommands == nil else { return }
        let scanner = SuggestedCommandScanner(view: self)
        suggestedCommands = scanner
        tap.onShadowChanged = { [weak scanner] in scanner?.scan() }
        tap.shadow.withLock { $0 = scanner.screen }
    }

    /// Where the run's output goes besides the terminal; set before the start.
    var recorder: TranscriptRecorder? {
        get { tap.recorder.withLock { $0 } }
        set { tap.recorder.withLock { $0 = newValue } }
    }

    override func paste(_ sender: Any) {
        // Image files copied in Finder: their paths, as a drop (F27).
        if pastesImagesWithControlV, let files = ClipboardImage.imageFiles(imagePasteboard),
            let text = ClipboardImage.pastedText(for: files)
        {
            pasteText(text)
            return
        }
        if pastesImagesWithControlV, ClipboardImage.isImageOnly(imagePasteboard) {
            // As the key would arrive: CSI 118;5u in the kitty mode both CLIs use.
            send(
                ControlKeyNormalizer.encoding(
                    letter: "v", shift: false, alt: false, flags: keyboardEnhancementFlags))
            return
        }
        super.paste(sender)
    }

    private func processTerminated(exitCode: Int32?) {
        programStatusProcessExited()
        onTerminated?(exitCode)
    }

    /// The PTY's window size in cells and pixels. The pixels are those of
    /// the grid's frame (SwiftTerm keeps the exact cell size internal); only
    /// image protocols read them.
    private func currentWindowSize() -> winsize {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        let dimensions = terminalDimensions
        let grid = getOptimalFrameSize().size
        return winsize(
            ws_row: UInt16(clamping: dimensions.rows), ws_col: UInt16(clamping: dimensions.cols),
            ws_xpixel: UInt16(clamping: Int(grid.width * scale)), ws_ypixel: UInt16(clamping: Int(grid.height * scale)))
    }

    // MARK: TerminalViewDelegate

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        // The shadow takes the new size before the program learns it: what
        // the program redraws for that size must be parsed at that size.
        suggestedCommands?.screen.resize(columns: newCols, rows: newRows)
        var size = currentWindowSize()
        tap.windowSize.withLock { $0 = size }
        _ = process.updateWindowSize(&size)
        tap.recorder.withLock { $0 }?.recordSize(TerminalSize(columns: newCols, rows: newRows))
        suggestedCommands?.scan()
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        onTitle?(title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        if let directory { onDirectory?(directory) }
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        process.send(data: data)
    }

    func scrolled(source: TerminalView, position: Double) {
        suggestedCommands?.place()
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities { [] }

    func kittyClipboardAvailableMimeTypes(source: TerminalView, location: KittyClipboardLocation) -> [String]? {
        nil
    }

    func kittyClipboardRead(
        source: TerminalView, location: KittyClipboardLocation, mimeType: String
    ) -> KittyClipboardReadResult? {
        nil
    }

    func kittyClipboardWrite(
        source: TerminalView, location: KittyClipboardLocation, content: KittyClipboardWriteContent
    ) -> KittyClipboardWriteResult {
        .unsupported
    }

    func kittyClipboardRequestPermission(
        source: TerminalView, request: KittyClipboardPermissionRequest
    ) -> KittyClipboardPermissionResult {
        .deny
    }
}

/// The `LocalProcess` delegate of a `PTYTerminalView`: called on SwiftTerm's
/// IO thread for output and on the main queue for the exit.
///
/// It holds the view weakly: the view owns it, and SwiftTerm documents the
/// view's `feed` as safe from a background thread. Everything else it reads
/// is behind a lock.
private final class OutputTap: LocalProcessDelegate, @unchecked Sendable {
    let recorder = Mutex<TranscriptRecorder?>(nil)
    let windowSize = Mutex(winsize())
    /// Web addresses of the plain text drawn as links (F15).
    private let links = Mutex(PlainLinkMarker())
    /// The unseen terminal that finds suggested commands (F26), if any.
    let shadow = Mutex<ShadowScreen?>(nil)
    /// A look at the shadow is due on the main queue.
    private let shadowLookDue = Mutex(false)
    /// Set once on the main actor before the start; called there.
    nonisolated(unsafe) var onTerminated: (@MainActor (Int32?) -> Void)?
    /// Set once on the main actor before the start; called there, at most
    /// every `shadowLookDelay` while output comes, and once after it stops.
    nonisolated(unsafe) var onShadowChanged: (@MainActor () -> Void)?
    static let shadowLookDelay = 0.3
    nonisolated(unsafe) private weak var view: TerminalView?

    @MainActor
    func attach(_ view: TerminalView) {
        self.view = view
    }

    func dataReceived(slice: ArraySlice<UInt8>) {
        // Recorded first, so the recording has the batch even if the parse
        // stops the program (it never does; the order only keeps them equal).
        recorder.withLock { $0 }?.record(slice)
        if let screen = shadow.withLock({ $0 }) {
            screen.feed(slice)
            let schedule = shadowLookDue.withLock { due in
                defer { due = true }
                return !due
            }
            if schedule {
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.shadowLookDelay) { [self] in
                    shadowLookDue.withLock { $0 = false }
                    MainActor.assumeIsolated { onShadowChanged?() }
                }
            }
        }
        if let marked = links.withLock({ $0.mark(slice) }) {
            view?.feed(byteArray: marked[...])
        } else {
            view?.feed(byteArray: slice)
        }
    }

    /// On the main queue (the process's dispatch queue), after the last output.
    func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        MainActor.assumeIsolated { onTerminated?(exitCode) }
    }

    func getWindowSize() -> winsize {
        windowSize.withLock { $0 }
    }
}

/// Links (F1): a program's own hyperlinks (OSC 8) are always underlined and
/// open with a click; while Command is held, an address or a path in plain
/// text is found under the pointer too, as before. SwiftTerm finds plain-text
/// links only in its hover modes and does not let a subclass see the
/// modifier keys, so one monitor of the app switches every terminal.
@MainActor
enum CommandKeyLinks {
    private static let views = NSHashTable<PTYTerminalView>.weakObjects()
    private static var monitor: Any?
    private static var activeObservers: [NSObjectProtocol] = []

    static func register(_ view: PTYTerminalView) {
        views.add(view)
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            apply(commandHeld: event.modifierFlags.contains(.command))
            return event
        }
        // The monitor sees nothing in another app: Command released there
        // (⌘-Tab) would leave every terminal in the mode of a held Command.
        let center = NotificationCenter.default
        activeObservers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { apply(commandHeld: false) }
            },
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { apply(commandHeld: NSEvent.modifierFlags.contains(.command)) }
            },
        ]
    }

    static func apply(commandHeld: Bool) {
        let mode: LinkHighlightMode = commandHeld ? .hoverWithModifier : .always
        for view in views.allObjects where view.linkHighlightMode != mode {
            view.linkHighlightMode = mode
        }
    }
}
