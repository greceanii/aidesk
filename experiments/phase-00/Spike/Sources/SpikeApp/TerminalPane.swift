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
    // A raw newline would reach the program as Enter (outside bracketed paste
    // the terminal sends LF as CR), and the rest of the name would run as input.
    if path.unicodeScalars.contains(where: isControlCharacter) {
        return ansiCQuoted(path)
    }
    let special = Set(" \t\\'\"`$&|;<>()[]{}*?!#~^,=")
    var result = ""
    for character in path {
        if special.contains(character) { result.append("\\") }
        result.append(character)
    }
    return result
}

/// `$'...'` quoting: control characters are written as escapes, so the text
/// sent to the terminal contains none of them.
private func ansiCQuoted(_ text: String) -> String {
    var result = "$'"
    for scalar in text.unicodeScalars {
        switch scalar {
        case "\\": result += "\\\\"
        case "'": result += "\\'"
        case "\n": result += "\\n"
        case "\t": result += "\\t"
        case "\r": result += "\\r"
        default:
            if isControlCharacter(scalar) {
                result += String(format: "\\x%02x", scalar.value)
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
    }
    return result + "'"
}

private func isControlCharacter(_ scalar: Unicode.Scalar) -> Bool {
    scalar.value < 0x20 || scalar.value == 0x7F
}
