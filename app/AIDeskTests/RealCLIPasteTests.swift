import AIDeskCore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// F27 with the real Claude Code and Codex (phase 20): an image file copied
/// in Finder (Cmd+C) and pasted with Cmd+V. Off unless
/// `AIDESK_REAL_CLI_PASTE=1` reaches the test process (`Scripts/test.sh
/// cli-paste`). No request: each paste is cleared with Ctrl+C.
///
/// The image files are copies of the fixture image under names like the
/// user's screenshots (spaces, Cyrillic, an em dash, U+00A0 and U+202F), in
/// a fixture folder of their own; the user's clipboard is saved and given
/// back, its content never read into the report.
@MainActor
@Suite(.serialized, .enabled(if: RealCLIPaste.enabled, "set AIDESK_REAL_CLI_PASTE=1"))
struct RealCLIPasteTests {
    @Test func codexAttachesFilesCopiedInFinder() async throws {
        let session = try await RealCLIBeta.start(
            .codex, kittyFlags: 7, arguments: ["-c", "projects={\"\(RealCLI.fixture)\"={trust_level=\"trusted\"}}"])
        defer { session.close() }
        try await RealCLIPaste.pasteEveryName(session) { $0.contains("[Image #") || $0.contains("[image ") }
        await session.stop()
    }

    @Test func claudeAttachesFilesCopiedInFinder() async throws {
        let session = try await RealCLIBeta.start(.claude, kittyFlags: 5, arguments: ["--permission-mode", "default"])
        defer { session.close() }
        try await RealCLIPaste.pasteEveryName(session) { $0.contains("[Image #") }
        await session.stop()
    }
}

@MainActor
enum RealCLIPaste {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.environment["AIDESK_REAL_CLI_PASTE"] == "1" }

    static var raw: URL {
        let directory = FixturePaths.appDirectory.deletingLastPathComponent()
            .appending(path: "validation/20-week-one-fixes/raw/cli")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// File names as macOS gives screenshots, in Unicode escapes (the
    /// project's text stays English): "Screenshot" in Russian, an em dash,
    /// "at" in Russian; then the no-break and the narrow no-break space.
    static let names = [
        "plain.png",
        "with space.png",
        "\u{0421}\u{043D}\u{0438}\u{043C}\u{043E}\u{043A} \u{044D}\u{043A}\u{0440}\u{0430}\u{043D}\u{0430} \u{2014} "
            + "2026-11-05 \u{0432} 13.45.55.png",
        "Screenshot\u{00A0}2026-11-05.png",
        "Screenshot 2026-11-05 at 1.45.55\u{202F}PM.png",
    ]

    /// The folder of the copies, made once per run.
    static func images() throws -> [URL] {
        let folder = URL(filePath: "/private/tmp/aidesk-fixtures/phase-20/paste", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = URL(filePath: FixturePaths.fixture("red-square.png"))
        return try names.map { name in
            let target = folder.appending(path: name)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: source, to: target)
            return target
        }
    }

    /// What Finder's Copy puts on the clipboard: the file's URL, its name as
    /// text and its icon.
    static func copyInFinder(_ file: URL, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString(file.absoluteString, forType: .fileURL)
        item.setString(file.lastPathComponent, forType: .string)
        if let icon = NSWorkspace.shared.icon(forFile: file.path).tiffRepresentation {
            item.setData(icon, forType: .tiff)
        }
        pasteboard.writeObjects([item])
    }

    /// Each name copied as Finder does and pasted with Cmd+V: the CLI shows
    /// an image in its prompt, and Ctrl+C clears it (nothing is sent).
    static func pasteEveryName(_ session: RealCLIBeta.Session, attached: (String) -> Bool) async throws {
        let provider = session.item.provider.rawValue
        let clipboard = ClipboardBackup(.general)
        defer { clipboard.restore() }
        var results: [String] = []
        for (index, file) in try images().enumerated() {
            copyInFinder(file, to: .general)
            #expect(ClipboardImage.imageFiles(.general) == [file])
            session.terminal.view.paste(self)
            let shown = await eventually(.seconds(10)) { attached(RealCLI.screen(session.terminal)) }
            try? RealCLI.screen(session.terminal).write(
                to: raw.appending(path: "paste-\(provider)-\(index).txt"), atomically: true, encoding: .utf8)
            results.append("\(index) \(shown ? "attached" : "NOT attached")")
            #expect(shown, "\(provider) did not attach name \(index)")
            let interrupt = ControlKeyNormalizer.encoding(
                letter: "c", shift: false, alt: false, flags: session.terminal.view.keyboardEnhancementFlags)
            session.model.runtime.write(interrupt, to: session.item.run)
            let cleared = await eventually(.seconds(10)) { !attached(RealCLI.screen(session.terminal)) }
            #expect(cleared, "Ctrl+C did not clear the prompt")
            try await Task.sleep(for: .seconds(1))
        }
        RealCLIBeta.note("\(provider) paste: \(results.joined(separator: ", "))")
    }
}
