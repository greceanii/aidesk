import AppKit
import Carbon
import SwiftTerm

/// Makes Control+letter work in kitty keyboard mode with a non-Latin layout.
///
/// With the kitty protocol active, SwiftTerm sends the key of the current
/// layout as the primary code: Control+C on a Russian layout becomes
/// `CSI 1089::99;5u` (Cyrillic U+0441, base key "c"). Claude Code reads the base
/// key, Codex 0.162 does not, so Control+C / Control+V / Control+J do nothing
/// there. For that case the app sends the code of the Latin key itself, as a
/// terminal with a Latin layout would. Other keys go to SwiftTerm unchanged.
@MainActor
enum ControlKeyNormalizer {
    /// Returns true when the event was handled and must not reach SwiftTerm.
    static func handle(_ event: NSEvent, in view: TerminalView) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard event.type == .keyDown, flags.contains(.control), !flags.contains(.command) else { return false }
        let kittyFlags = view.keyboardEnhancementFlags
        // Legacy mode already maps Control+key through the Latin layout.
        guard !kittyFlags.isEmpty else { return false }
        guard let current = character(for: event.keyCode, layout: currentLayout()),
            !current.isASCII,
            let latin = character(for: event.keyCode, layout: asciiLayout()),
            latin.isASCII, latin.isLetter,
            let code = latin.lowercased().unicodeScalars.first?.value
        else { return false }
        var modifiers = 1 + 4
        if flags.contains(.shift) { modifiers += 1 }
        // Option counts as Alt only when it is Meta, as in SwiftTerm's own encoder.
        if flags.contains(.option) && view.optionAsMetaKey { modifiers += 2 }
        view.send(txt: "\u{1b}[\(code);\(modifiers)u")
        if kittyFlags.contains(.reportEvents) {
            view.send(txt: "\u{1b}[\(code);\(modifiers):3u")
        }
        return true
    }

    private static func currentLayout() -> TISInputSource? {
        TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
    }

    private static func asciiLayout() -> TISInputSource? {
        TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue()
    }

    /// The character a key produces without modifiers in the given layout.
    private static func character(for keyCode: UInt16, layout: TISInputSource?) -> Character? {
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
