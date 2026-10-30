import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

/// F1: what a link clicked in a terminal opens. Addresses go to their apps,
/// files are found from the run's folder, a `:line:column` suffix is dropped,
/// and nothing else is opened.
struct TerminalLinkTests {
    @Test func addressesFilesAndRefusals() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "aidesk-links-\(UUID())").path
        defer { try? FileManager.default.removeItem(atPath: root) }
        try FileManager.default.createDirectory(atPath: root + "/verification/F32", withIntermediateDirectories: true)
        let report = root + "/verification/F32/report.md"
        FileManager.default.createFile(atPath: report, contents: Data("# report".utf8))

        #expect(
            TerminalLink.target("https://example.com/a?b=1", directory: root)
                == .web(URL(string: "https://example.com/a?b=1")!))
        #expect(TerminalLink.target("mailto:someone@example.com", directory: root) != nil)
        // Claude Code's OSC 8 link of a file, with a percent-encoded space.
        let spaced = root + "/with space.txt"
        FileManager.default.createFile(atPath: spaced, contents: Data())
        let fileURL = URL(filePath: spaced).absoluteString
        #expect(TerminalLink.target(fileURL, directory: "/") == .file(spaced))
        // A path in the text, relative to the run's folder, with and without a line.
        #expect(TerminalLink.target("verification/F32/report.md", directory: root) == .file(report))
        #expect(TerminalLink.target("verification/F32/report.md:12:4", directory: root) == .file(report))
        #expect(TerminalLink.target("./verification/../verification/F32/report.md", directory: root) == .file(report))
        #expect(TerminalLink.target(report, directory: "/") == .file(report))
        #expect(TerminalLink.target("verification", directory: root) == .file(root + "/verification"))

        // Never opened: another scheme, a missing file.
        #expect(TerminalLink.target("ssh://host", directory: root) == nil)
        #expect(TerminalLink.target("javascript://alert(1)", directory: root) == nil)
        #expect(TerminalLink.target("missing.md", directory: root) == nil)
        #expect(TerminalLink.target("report.md:12", directory: root) == nil)
    }
}

/// F15 (the second beta day): an address the agent printed as plain text,
/// such as one in the user's own prompt, opens on a click without Command;
/// a plain path still needs Command; the agent's OSC 8 links stay as F1.
@MainActor
struct PlainLinkClickTests {
    static let columns = 80
    static let rows = 24

    private func click(_ view: PTYTerminalView, column: Int, command: Bool = false) {
        let size = view.getOptimalFrameSize().size
        let cols = Self.columns
        // The same line is on every row: the row the point lands on does not matter.
        let local = NSPoint(x: size.width / CGFloat(cols) * (CGFloat(column) + 0.5), y: size.height / 2)
        let point = view.convert(local, to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: command ? .command : [], timestamp: 0,
                windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1)!
            if type == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
        }
    }

    private func terminal(showing line: String, marked: Bool = false) -> (
        PTYTerminalView, TerminalDelegateProxy, NSWindow
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 400), styleMask: [.titled], backing: .buffered,
            defer: false)
        // Closed by the test, released by Swift.
        window.isReleasedWhenClosed = false
        let view = PTYTerminalView(
            frame: NSRect(x: 0, y: 0, width: 640, height: 400), font: DesignTokens.terminalFont(size: 12),
            options: TerminalOptions.default)
        view.resize(cols: Self.columns, rows: Self.rows)
        view.setFrameSize(view.getOptimalFrameSize().size)
        window.contentView?.addSubview(view)
        let proxy = TerminalDelegateProxy()
        proxy.target = view
        view.terminalDelegate = proxy
        let text = Array(Array(repeating: line, count: Self.rows).joined(separator: "\r\n").utf8)
        var marker = PlainLinkMarker()
        view.feed(byteArray: (marked ? marker.mark(text[...]) ?? text : text)[...])
        return (view, proxy, window)
    }

    /// The live output's addresses become the terminal's own links (F15):
    /// SwiftTerm takes the marked sequence, and a click opens the address.
    @Test func aMarkedAddressIsALinkOfTheTerminal() {
        let (view, proxy, window) = terminal(showing: "❯ review https://example.com/aidesk-f15 now", marked: true)
        defer { window.close() }
        var opened: [String] = []
        proxy.onOpenLink = { opened.append($0) }
        click(view, column: 12)
        #expect(opened == ["https://example.com/aidesk-f15"])
        click(view, column: 2)
        #expect(opened.count == 1)
    }

    @Test func aPlainAddressOpensOnAClickAndAPathOnlyWithCommand() throws {
        let (view, proxy, window) = terminal(showing: "https://example.com/aidesk-f15 and more")
        defer { window.close() }
        var opened: [String] = []
        proxy.onOpenLink = { opened.append($0) }
        click(view, column: 4)
        #expect(opened == ["https://example.com/aidesk-f15"])
        // After the click the agent's links are underlined again as always.
        #expect(view.linkHighlightMode == .always && !view.isPlainClick)
        // Beside the address: nothing.
        click(view, column: 36)
        #expect(opened.count == 1)

        let folder = FileManager.default.temporaryDirectory.appending(path: "aidesk-f15-\(UUID())").path
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let file = folder + "/notes.md"
        FileManager.default.createFile(atPath: file, contents: Data("x".utf8))
        let (pathView, pathProxy, pathWindow) = terminal(showing: file)
        defer { pathWindow.close() }
        var paths: [String] = []
        pathProxy.onOpenLink = { paths.append($0) }
        click(pathView, column: 3)
        #expect(paths.isEmpty)
        CommandKeyLinks.apply(commandHeld: true)
        defer { CommandKeyLinks.apply(commandHeld: false) }
        pathView.flagsChanged(
            with: NSEvent.keyEvent(
                with: .flagsChanged, location: .zero, modifierFlags: .command, timestamp: 0,
                windowNumber: pathWindow.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: false, keyCode: 55)!)
        click(pathView, column: 3, command: true)
        #expect(paths == [file])
    }
}
