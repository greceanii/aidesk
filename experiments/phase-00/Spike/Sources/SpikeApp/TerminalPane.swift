import AppKit

/// A slot in the window that shows at most one session's terminal view.
///
/// Attaching moves the session's view into this pane; detaching removes it
/// from the window. Neither touches the process.
@MainActor
final class TerminalPane: NSView {
    let index: Int
    private(set) weak var session: TerminalSession?
    /// Called for files dropped from Finder or another app.
    var onDropFiles: ((TerminalSession, [URL]) -> Void)?

    init(index: Int, frame: NSRect) {
        self.index = index
        super.init(frame: frame)
        // SwiftTerm's view does not accept drops itself; the pane does.
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    func attach(_ session: TerminalSession) {
        if self.session === session { return }
        detach()
        let view = session.terminalView
        view.removeFromSuperview()
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        self.session = session
        window?.makeFirstResponder(view)
    }

    func detach() {
        session?.terminalView.removeFromSuperview()
        session = nil
    }

    /// Clears the reference when the session's view was moved to another pane.
    func forget(_ moved: TerminalSession) {
        if session === moved { session = nil }
    }

    // MARK: Drag and drop

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        session == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let session,
            let urls = sender.draggingPasteboard.readObjects(
                forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
            !urls.isEmpty
        else { return false }
        onDropFiles?(session, urls)
        return true
    }
}

/// Shell-escapes a path the way Terminal.app and iTerm2 insert dropped files.
func shellEscapedPath(_ path: String) -> String {
    let special = Set(" \t\\'\"`$&|;<>()[]{}*?!#~^,=")
    var result = ""
    for character in path {
        if special.contains(character) { result.append("\\") }
        result.append(character)
    }
    return result
}
