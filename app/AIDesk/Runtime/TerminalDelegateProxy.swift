import AppKit
import SwiftTerm

/// Sits between SwiftTerm's view and its own delegate implementation and
/// changes three things (ADR-003, the spike's `TerminalDelegateProxy`):
///
/// - BEL is reported to the run instead of beeping. SwiftTerm handles BEL in
///   a protocol-extension default that a subclass cannot override.
/// - OSC 52 clipboard access is denied: SwiftTerm's own handling would let
///   any terminal output, even a `cat` of an untrusted file, read the
///   clipboard back through the PTY or replace it silently. The user's own
///   Copy and Paste do not go through these calls.
/// - A link goes to the app (`onOpenLink`, F1): web and mail links open in
///   their apps, a file is shown in the editor or in Finder, never opened
///   with its default app; a link in terminal output must not launch an app.
///
/// Everything else goes to the view's own implementation unchanged.
@MainActor
final class TerminalDelegateProxy: TerminalViewDelegate {
    weak var target: PTYTerminalView?
    var onBell: (() -> Void)?
    var onClipboardDenied: (() -> Void)?
    /// A link the user clicked, as the terminal reported it (OSC 8 or found
    /// in the text).
    var onOpenLink: ((String) -> Void)?

    private var forward: (any TerminalViewDelegate)? { target }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        forward?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        forward?.setTerminalTitle(source: source, title: title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        forward?.hostCurrentDirectoryUpdate(source: source, directory: directory)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        forward?.send(source: source, data: data)
    }

    func scrolled(source: TerminalView, position: Double) {
        forward?.scrolled(source: source, position: position)
    }

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        // A click without Command found a plain-text link: only an address
        // opens, a path needs Command (F1, F15).
        if (source as? PTYTerminalView)?.isPlainClick == true, !TerminalLink.isAddress(link) { return }
        (source as? PTYTerminalView)?.noteLinkOpened()
        onOpenLink?(link)
    }

    func bell(source: TerminalView) {
        onBell?()
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        onClipboardDenied?()
    }

    func clipboardRead(source: TerminalView) -> Data? {
        onClipboardDenied?()
        return nil
    }

    func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities {
        forward?.kittyClipboardCapabilities(source: source) ?? []
    }

    func kittyClipboardAvailableMimeTypes(source: TerminalView, location: KittyClipboardLocation) -> [String]? {
        forward?.kittyClipboardAvailableMimeTypes(source: source, location: location)
    }

    func kittyClipboardRead(
        source: TerminalView, location: KittyClipboardLocation, mimeType: String
    ) -> KittyClipboardReadResult? {
        forward?.kittyClipboardRead(source: source, location: location, mimeType: mimeType)
    }

    func kittyClipboardWrite(
        source: TerminalView, location: KittyClipboardLocation, content: KittyClipboardWriteContent
    ) -> KittyClipboardWriteResult {
        forward?.kittyClipboardWrite(source: source, location: location, content: content) ?? .unsupported
    }

    func kittyClipboardRequestPermission(
        source: TerminalView, request: KittyClipboardPermissionRequest
    ) -> KittyClipboardPermissionResult {
        forward?.kittyClipboardRequestPermission(source: source, request: request) ?? .deny
    }

    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {
        forward?.iTermContent(source: source, content: content)
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        forward?.rangeChanged(source: source, startY: startY, endY: endY)
    }

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        forward?.programStatusChanged(source: source, records: records)
    }
}
