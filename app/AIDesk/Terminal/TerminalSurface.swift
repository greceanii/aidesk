import AppKit
import SwiftTerm

/// The visual terminal of one session.
///
/// The surface owns the engine's view for the session's whole life. Hosts in
/// windows attach and detach the view; they never create or destroy it, so
/// the terminal state survives a tab switch, a split change or a closed
/// window (`ARCHITECTURE.md`, "Lifetime").
@MainActor
final class TerminalSurface {
    let view: TerminalView
    /// Run in order before the engine sees a key; the first that returns true
    /// consumes the key (phase 02.6: Ctrl+letter on a non-Latin layout).
    var keyInterceptors: [any TerminalKeyInterceptor] = []
    /// Without a handler the terminal refuses file drops.
    var fileDropHandler: (any TerminalFileDropHandler)?

    /// A terminal with no program, such as the start screen.
    convenience init() {
        self.init(view: TerminalView(frame: NSRect(x: 0, y: 0, width: 640, height: 400)))
    }

    /// The surface of a run: the view is SwiftTerm's `LocalProcessTerminalView`,
    /// which holds the PTY (`RunTerminal`).
    init(view: TerminalView) {
        self.view = view
    }

    /// Shows text that is not program output, such as the start screen.
    func showMessage(_ lines: [String]) {
        view.feed(text: lines.joined(separator: "\r\n") + "\r\n")
    }

    /// Inserts text as a paste: in bracketed paste mode when the program
    /// enabled it, so a newline in the text is not Enter.
    func paste(_ text: String) {
        view.pasteText(text)
    }

    func handleKeyDown(_ event: NSEvent) -> Bool {
        keyInterceptors.contains { $0.handle(event, in: view) }
    }

    func handleDroppedFiles(_ files: [URL]) -> Bool {
        guard let text = fileDropHandler?.text(forDroppedFiles: files) else { return false }
        paste(text)
        return true
    }
}
