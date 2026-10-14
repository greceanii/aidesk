import AppKit
import SwiftTerm

/// Sits between SwiftTerm's view and its own delegate implementation and
/// changes three things (ADR-003, the spike's `TerminalDelegateProxy`):
///
/// - BEL is reported to the run instead of beeping. SwiftTerm handles BEL in
///   a protocol-extension default that a subclass cannot override.
/// - OSC 52 clipboard access is denied: `LocalProcessTerminalView` would let
///   any terminal output, even a `cat` of an untrusted file, read the
///   clipboard back through the PTY or replace it silently. The user's own
///   Copy and Paste do not go through these calls.
/// - Only web and mail links open; a link in terminal output must not launch
///   an app or open a file.
///
/// Everything else goes to the view's own implementation unchanged.
@MainActor
final class TerminalDelegateProxy: TerminalViewDelegate {
    weak var target: LocalProcessTerminalView?
    var onBell: (() -> Void)?
    var onClipboardDenied: (() -> Void)?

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
        guard let scheme = URL(string: link)?.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme)
        else { return }
        forward?.requestOpenLink(source: source, link: link, params: params)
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
