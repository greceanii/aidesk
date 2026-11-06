import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

/// The Russian layout as the normalizer sees it, without changing the user's
/// input source: key code 8 ("c") types U+0441, 9 ("v") U+043C, 38 ("j") U+043E.
@MainActor
private struct RussianLayout: KeyboardLayoutSource {
    private static let russian: [UInt16: Character] = [8: "\u{0441}", 9: "\u{043C}", 38: "\u{043E}", 36: "\r"]
    private static let latin: [UInt16: Character] = [8: "c", 9: "v", 38: "j", 36: "\r"]

    func currentCharacter(forKeyCode keyCode: UInt16) -> Character? { Self.russian[keyCode] }
    func asciiCharacter(forKeyCode keyCode: UInt16) -> Character? { Self.latin[keyCode] }
}

@MainActor
private struct LatinLayout: KeyboardLayoutSource {
    func currentCharacter(forKeyCode keyCode: UInt16) -> Character? { keyCode == 8 ? "c" : nil }
    func asciiCharacter(forKeyCode keyCode: UInt16) -> Character? { keyCode == 8 ? "c" : nil }
}

/// Phase 02.6: the Ctrl+letter normalizer of ADR-003.
@MainActor
struct ControlKeyNormalizerTests {
    private func event(_ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
                characters: "\u{3}", charactersIgnoringModifiers: "\u{0441}", isARepeat: false, keyCode: keyCode))
    }

    private func text(_ bytes: [UInt8]?) -> String? {
        bytes.map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func russianCtrlCBecomesTheLatinKeyInKittyMode() throws {
        let normalizer = ControlKeyNormalizer(layouts: RussianLayout())
        let codex = KittyKeyboardFlags(rawValue: 7)
        let claude = KittyKeyboardFlags(rawValue: 5)
        #expect(
            text(normalizer.normalizedBytes(for: try event(8, .control), flags: codex, optionAsMeta: true))
                == "\u{1B}[99;5u\u{1B}[99;5:3u")
        #expect(
            text(normalizer.normalizedBytes(for: try event(8, .control), flags: claude, optionAsMeta: true))
                == "\u{1B}[99;5u")
        #expect(
            text(normalizer.normalizedBytes(for: try event(9, .control), flags: claude, optionAsMeta: true))
                == "\u{1B}[118;5u")
        #expect(
            text(normalizer.normalizedBytes(for: try event(38, .control), flags: claude, optionAsMeta: true))
                == "\u{1B}[106;5u")
        #expect(
            text(normalizer.normalizedBytes(for: try event(8, [.control, .shift]), flags: claude, optionAsMeta: true))
                == "\u{1B}[99;6u")
        #expect(
            text(normalizer.normalizedBytes(for: try event(8, [.control, .option]), flags: claude, optionAsMeta: true))
                == "\u{1B}[99;7u")
        // Option is Alt only when it is Meta, as in SwiftTerm's own encoder.
        #expect(
            text(
                normalizer.normalizedBytes(for: try event(8, [.control, .option]), flags: claude, optionAsMeta: false))
                == "\u{1B}[99;5u")
    }

    @Test func otherKeysAreLeftToSwiftTerm() throws {
        let russian = ControlKeyNormalizer(layouts: RussianLayout())
        let kitty = KittyKeyboardFlags(rawValue: 5)
        // Legacy mode: macOS already maps Control+key through the Latin layout.
        #expect(russian.normalizedBytes(for: try event(8, .control), flags: [], optionAsMeta: true) == nil)
        // Not Control, or Command as well: menu shortcuts.
        #expect(russian.normalizedBytes(for: try event(8, []), flags: kitty, optionAsMeta: true) == nil)
        #expect(
            russian.normalizedBytes(for: try event(8, [.control, .command]), flags: kitty, optionAsMeta: true) == nil)
        // Not a letter (Return).
        #expect(russian.normalizedBytes(for: try event(36, .control), flags: kitty, optionAsMeta: true) == nil)
        // A Latin layout is already right.
        let latin = ControlKeyNormalizer(layouts: LatinLayout())
        #expect(latin.normalizedBytes(for: try event(8, .control), flags: kitty, optionAsMeta: true) == nil)
    }

    @Test func legacyEncodingIsTheControlByte() {
        #expect(ControlKeyNormalizer.encoding(letter: "c", shift: false, alt: false, flags: []) == [0x03])
        #expect(ControlKeyNormalizer.encoding(letter: "C", shift: true, alt: true, flags: []) == [0x1B, 0x03])
    }
}

/// The keyboard and paste matrix of phase 00.7 through the app's runtime:
/// real key events through the window, the app's key routing and SwiftTerm,
/// read back by a fixture that prints the bytes it receives.
@MainActor
@Suite(.serialized)
struct KeyBytesTests {
    private func startKeyBytes(_ arguments: [String], harness: RuntimeHarness) async throws -> (
        RunIdentity, RunTerminal
    ) {
        let started = try harness.start { FixtureLaunch.python("keybytes.py", arguments, run: $0) }
        #expect(await eventually { started.1.text.contains("KEYBYTES-READY") })
        return started
    }

    /// All bytes the fixture reported, as hex.
    private func received(_ terminal: RunTerminal) -> String {
        terminal.lines.filter { $0.hasPrefix("RX ") }.map { String($0.dropFirst(3)) }.joined(separator: " ")
    }

    private func hex(_ text: String) -> String {
        text.utf8.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    private func quit(_ run: RunIdentity, _ harness: RuntimeHarness) async {
        harness.runtime.write(Array("QUIT".utf8), to: run)
        _ = await eventually { harness.runtime.lifecycle(of: run)?.state.isFinal == true }
    }

    /// F2: Cmd+V with only an image on the clipboard reaches an agent as the
    /// Ctrl+V key, in the keyboard mode the program chose (Claude Code and
    /// Codex then read the image themselves); the user's clipboard is not used.
    @Test func anImageOnlyPasteReachesAnAgentAsCtrlV() async throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("aidesk-test-\(UUID())"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        let image = NSImage(size: NSSize(width: 4, height: 4))
        pasteboard.writeObjects([image])
        #expect(ClipboardImage.isImageOnly(pasteboard))

        for (arguments, expected) in [(["--kitty", "5"], hex("\u{1B}[118;5u")), ([], "16")] {
            let harness = RuntimeHarness()
            let (run, terminal) = try await startKeyBytes(arguments, harness: harness)
            terminal.view.pastesImagesWithControlV = true
            terminal.view.imagePasteboard = pasteboard
            terminal.view.paste(self)
            #expect(await eventually { received(terminal).contains(expected) }, "got \(received(terminal))")
            await quit(run, harness)
        }
    }

    /// F27: an image file copied in Finder (its URL, its name as text and its
    /// icon) reaches an agent as the file's path, as a drop gives it; the
    /// CLIs attach a pasted image path. Names as the user's screenshots.
    @Test func anImageFileCopiedInFinderReachesAnAgentAsItsPath() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "aidesk-tests-\(UUID())-paste")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // "Screenshot" in Russian, an em dash and a narrow no-break space.
        let file = folder.appending(
            path: "\u{0421}\u{043D}\u{0438}\u{043C}\u{043E}\u{043A} \u{2014} 13.45.55\u{202F}PM.png")
        try FileManager.default.copyItem(at: URL(filePath: FixturePaths.fixture("red-square.png")), to: file)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("aidesk-test-\(UUID())"))
        defer { pasteboard.releaseGlobally() }
        Self.copyInFinder([file], to: pasteboard)
        #expect(ClipboardImage.imageFiles(pasteboard) == [file])
        #expect(!ClipboardImage.isImageOnly(pasteboard))

        let harness = RuntimeHarness()
        let (run, terminal) = try await startKeyBytes([], harness: harness)
        terminal.view.pastesImagesWithControlV = true
        terminal.view.imagePasteboard = pasteboard
        terminal.view.paste(self)
        let expected = hex(DroppedFiles.text(forPaths: [file.path(percentEncoded: false)]) ?? "-")
        #expect(await eventually { received(terminal).contains(expected) }, "got \(received(terminal))")
        await quit(run, harness)
    }

    /// What is not image files keeps the paste as it was (F27): a text file,
    /// an image file and a text file together, a file that is gone, text.
    @Test func otherFinderCopiesKeepTheirPaste() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "aidesk-tests-\(UUID())-paste")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appending(path: "shot.png")
        let text = folder.appending(path: "notes.txt")
        try FileManager.default.copyItem(at: URL(filePath: FixturePaths.fixture("red-square.png")), to: image)
        try "notes".write(to: text, atomically: true, encoding: .utf8)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("aidesk-test-\(UUID())"))
        defer { pasteboard.releaseGlobally() }
        Self.copyInFinder([text], to: pasteboard)
        #expect(ClipboardImage.imageFiles(pasteboard) == nil)
        Self.copyInFinder([image, text], to: pasteboard)
        #expect(ClipboardImage.imageFiles(pasteboard) == nil)
        Self.copyInFinder([image, image], to: pasteboard)
        #expect(ClipboardImage.imageFiles(pasteboard) == [image, image])
        Self.copyInFinder([folder.appending(path: "gone.png")], to: pasteboard)
        #expect(ClipboardImage.imageFiles(pasteboard) == nil)
        pasteboard.clearContents()
        pasteboard.writeObjects([image.path as NSString])
        #expect(ClipboardImage.imageFiles(pasteboard) == nil, "a path as text stays text")
    }

    /// Finder's Copy: one item per file with its URL, its name and its icon.
    static func copyInFinder(_ files: [URL], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.writeObjects(
            files.map { file in
                let item = NSPasteboardItem()
                item.setString(file.absoluteString, forType: .fileURL)
                item.setString(file.lastPathComponent, forType: .string)
                if let icon = NSWorkspace.shared.icon(forFile: file.path).tiffRepresentation {
                    item.setData(icon, forType: .tiff)
                }
                return item
            })
    }

    @Test func textOnTheClipboardIsPastedAsText() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("aidesk-test-\(UUID())"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.writeObjects([NSImage(size: NSSize(width: 4, height: 4)), "a name" as NSString])
        #expect(!ClipboardImage.isImageOnly(pasteboard), "text wins over an image")
        pasteboard.clearContents()
        #expect(!ClipboardImage.isImageOnly(pasteboard), "an empty clipboard is no image")
    }

    @Test func russianCtrlCReachesTheProgramAsTheLatinKey() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try await startKeyBytes(["--kitty", "7"], harness: harness)
        #expect(terminal.view.keyboardEnhancementFlags.rawValue == 7)
        terminal.surface.keyInterceptors = [ControlKeyNormalizer(layouts: RussianLayout())]
        let window = TestWindow()
        defer { window.close() }
        window.show(terminal)
        try window.press(keyCode: 8, characters: "\u{3}", ignoringModifiers: "\u{0441}", modifiers: .control)
        let expected = hex("\u{1B}[99;5u\u{1B}[99;5:3u")
        #expect(await eventually { received(terminal).contains(expected) }, "got \(received(terminal))")
        await quit(run, harness)
        await harness.finish()
    }

    /// Line breaks in the CLIs: Shift+Enter and Option+Enter are distinct in kitty mode.
    @Test func shiftAndOptionEnterAreDistinctInKittyMode() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try await startKeyBytes(["--kitty", "1"], harness: harness)
        let window = TestWindow()
        defer { window.close() }
        window.show(terminal)
        try window.press(keyCode: 36, characters: "\r", ignoringModifiers: "\r", modifiers: .shift)
        #expect(await eventually { received(terminal).contains(hex("\u{1B}[13;2u")) }, "got \(received(terminal))")
        try window.press(keyCode: 36, characters: "\r", ignoringModifiers: "\r", modifiers: .option)
        #expect(await eventually { received(terminal).contains(hex("\u{1B}[13;3u")) }, "got \(received(terminal))")
        await quit(run, harness)
        await harness.finish()
    }

    /// Option as Meta (the setting): Option+B is ESC b with it, the layout's character without it.
    @Test func optionAsMetaFollowsTheSetting() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try await startKeyBytes([], harness: harness)
        let window = TestWindow()
        defer { window.close() }
        window.show(terminal)
        try window.press(keyCode: 11, characters: "\u{222B}", ignoringModifiers: "b", modifiers: .option)
        #expect(await eventually { received(terminal).contains("1b 62") }, "got \(received(terminal))")
        harness.runtime.optionAsMeta = false
        #expect(!terminal.view.optionAsMetaKey)
        try window.press(keyCode: 11, characters: "\u{222B}", ignoringModifiers: "b", modifiers: .option)
        #expect(await eventually { received(terminal).contains(hex("\u{222B}")) }, "got \(received(terminal))")
        await quit(run, harness)
        await harness.finish()
    }

    /// A paste is one bracketed block: its newline is not Enter.
    @Test func pasteIsBracketed() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try await startKeyBytes(["--bracketed"], harness: harness)
        terminal.paste("one\ntwo")
        let expected = hex("\u{1B}[200~one\ntwo\u{1B}[201~")
        #expect(await eventually { received(terminal).contains(expected) }, "got \(received(terminal))")
        await quit(run, harness)
        await harness.finish()
    }

    /// A dropped path is inserted escaped and never sends Enter, even with a
    /// newline in the name and without bracketed paste.
    @Test func droppedPathsAreEscapedWithoutEnter() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try await startKeyBytes([], harness: harness)
        #expect(
            terminal.surface.handleDroppedFiles([
                URL(filePath: "/tmp/a b/line\nbreak.png"), URL(filePath: "/tmp/c.txt"),
            ]))
        #expect(await eventually { received(terminal).contains(hex("/tmp/c.txt ")) }, "got \(received(terminal))")
        let bytes = received(terminal)
        #expect(bytes.contains(hex("$'/tmp/a b/line\\nbreak.png'")))
        #expect(!bytes.split(separator: " ").contains("0a"))
        #expect(!bytes.split(separator: " ").contains("0d"))
        await quit(run, harness)
        await harness.finish()
    }
}
