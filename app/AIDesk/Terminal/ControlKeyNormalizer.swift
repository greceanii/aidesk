import AIDeskCore
import AppKit
import Carbon
import SwiftTerm

/// The character a key produces in a keyboard layout, without modifiers.
@MainActor
protocol KeyboardLayoutSource {
    /// In the layout the user has selected now.
    func currentCharacter(forKeyCode keyCode: UInt16) -> Character?
    /// In the layout macOS uses for ASCII input (the Latin one).
    func asciiCharacter(forKeyCode keyCode: UInt16) -> Character?
}

/// Makes Control+letter work in kitty keyboard mode with a non-Latin layout
/// (phase 02.6, ADR-003; verified in the spike's `ControlKeyNormalizer`).
///
/// With the kitty protocol active, SwiftTerm sends the key of the current
/// layout as the primary code: Control+C on the Russian layout becomes
/// `CSI 1089::99;5u` (U+0441, base key "c"). Claude Code reads the base key;
/// Codex 0.162 does not, so Control+C / Control+V / Control+J do nothing
/// there. For that case the app sends the code of the Latin key itself, as a
/// terminal with a Latin layout would. Every other key reaches SwiftTerm
/// unchanged, and so does every key in legacy mode, where macOS already maps
/// Control+key through the Latin layout.
@MainActor
struct ControlKeyNormalizer: TerminalKeyInterceptor {
    var layouts: any KeyboardLayoutSource = SystemKeyboardLayouts()

    func handle(_ event: NSEvent, in terminal: TerminalView) -> Bool {
        guard
            let bytes = normalizedBytes(
                for: event, flags: terminal.keyboardEnhancementFlags, optionAsMeta: terminal.optionAsMetaKey)
        else { return false }
        terminal.send(bytes)
        return true
    }

    /// The bytes to send instead of SwiftTerm's encoding, or nil to let SwiftTerm handle the key.
    func normalizedBytes(for event: NSEvent, flags kitty: KittyKeyboardFlags, optionAsMeta: Bool) -> [UInt8]? {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard event.type == .keyDown, modifiers.contains(.control), !modifiers.contains(.command), !kitty.isEmpty,
            let current = layouts.currentCharacter(forKeyCode: event.keyCode), !current.isASCII,
            let latin = layouts.asciiCharacter(forKeyCode: event.keyCode), latin.isASCII, latin.isLetter
        else { return nil }
        // Option counts as Alt only when it is Meta, as in SwiftTerm's own encoder.
        return Self.encoding(
            letter: latin, shift: modifiers.contains(.shift), alt: modifiers.contains(.option) && optionAsMeta,
            flags: kitty)
    }

    /// Control+letter as a terminal with a Latin layout sends it: the kitty
    /// form `CSI <code>;<modifiers>u` (and its release when the program asked
    /// for key events), or the C0 control byte in legacy mode.
    static func encoding(letter: Character, shift: Bool, alt: Bool, flags: KittyKeyboardFlags) -> [UInt8] {
        let lower = Character(letter.lowercased())
        guard !flags.isEmpty else {
            let control = (lower.asciiValue ?? 0) & 0x1F
            return alt ? [0x1B, control] : [control]
        }
        let code = lower.unicodeScalars.first.map { Int($0.value) } ?? 0
        var modifiers = 1 + 4
        if shift { modifiers += 1 }
        if alt { modifiers += 2 }
        var text = "\u{1B}[\(code);\(modifiers)u"
        if flags.contains(.reportEvents) {
            text += "\u{1B}[\(code);\(modifiers):3u"
        }
        return Array(text.utf8)
    }
}

/// The layouts of the system, through the Text Input Sources API.
@MainActor
struct SystemKeyboardLayouts: KeyboardLayoutSource {
    func currentCharacter(forKeyCode keyCode: UInt16) -> Character? {
        Self.character(for: keyCode, in: TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue())
    }

    func asciiCharacter(forKeyCode keyCode: UInt16) -> Character? {
        Self.character(for: keyCode, in: TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue())
    }

    private static func character(for keyCode: UInt16, in layout: TISInputSource?) -> Character? {
        guard let layout, let pointer = TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { raw -> OSStatus in
            guard let layoutData = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(
                layoutData, keyCode, UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeyState, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length).first
    }
}

/// Inserts dropped files as shell-escaped paths, as a paste and without
/// Enter (phase 02.6, ADR-003).
@MainActor
struct PathDropHandler: TerminalFileDropHandler {
    func text(forDroppedFiles files: [URL]) -> String? {
        DroppedFiles.text(forPaths: files.filter(\.isFileURL).map(\.path))
    }
}
