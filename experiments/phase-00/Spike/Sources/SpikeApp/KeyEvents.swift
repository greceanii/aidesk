import AppKit

/// Builds the same NSEvent objects AppKit creates for a physical key press on
/// a US keyboard layout, so a test exercises the terminal's real keyDown path.
@MainActor
enum KeyEvents {
    private struct Key {
        let code: UInt16
        let text: String
    }

    private static let named: [String: Key] = [
        "return": Key(code: 36, text: "\r"),
        "tab": Key(code: 48, text: "\t"),
        "space": Key(code: 49, text: " "),
        "backspace": Key(code: 51, text: "\u{7f}"),
        "escape": Key(code: 53, text: "\u{1b}"),
        "left": Key(code: 123, text: "\u{F702}"),
        "right": Key(code: 124, text: "\u{F703}"),
        "down": Key(code: 125, text: "\u{F701}"),
        "up": Key(code: 126, text: "\u{F700}"),
    ]

    private static let letterCodes: [Character: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
        "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "8": 28, "0": 29, "o": 31,
        "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
    ]

    /// What macOS types for Option+letter on the US layout (used when Option is not Meta).
    private static let optionText: [Character: String] = [
        "b": "∫", "f": "ƒ", "d": "∂", "a": "å", "e": "´", "n": "˜", "u": "¨",
    ]

    static func modifierFlags(_ names: [String]) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        for name in names {
            switch name {
            case "shift": flags.insert(.shift)
            case "option", "alt": flags.insert(.option)
            case "control", "ctrl": flags.insert(.control)
            case "command", "cmd": flags.insert(.command)
            default: break
            }
        }
        return flags
    }

    /// Returns key-down and key-up events, or nil for an unknown key name.
    static func events(key: String, modifiers names: [String], window: NSWindow) -> (NSEvent, NSEvent)? {
        let flags = modifierFlags(names)
        let code: UInt16
        var unmodified: String
        if let namedKey = named[key] {
            code = namedKey.code
            unmodified = namedKey.text
        } else if key.count == 1, let character = key.first, let letterCode = letterCodes[character] {
            code = letterCode
            unmodified = key
        } else {
            return nil
        }
        var text = unmodified
        if key == "tab" && flags.contains(.shift) {
            // AppKit reports Shift+Tab as the BackTab character (0x19).
            text = "\u{19}"
            unmodified = "\u{19}"
        }
        if key.count == 1, let character = key.first {
            if flags.contains(.shift) {
                // charactersIgnoringModifiers keeps the effect of Shift: "A" for Shift+A.
                unmodified = unmodified.uppercased()
            }
            if flags.contains(.control), let ascii = character.asciiValue, character.isLetter {
                text = String(UnicodeScalar(ascii & 0x1F))
            } else if flags.contains(.option) {
                text = optionText[character] ?? unmodified
            } else if flags.contains(.shift) {
                text = unmodified
            }
        }
        let time = ProcessInfo.processInfo.systemUptime
        guard
            let down = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: time,
                windowNumber: window.windowNumber, context: nil, characters: text,
                charactersIgnoringModifiers: unmodified, isARepeat: false, keyCode: code),
            let up = NSEvent.keyEvent(
                with: .keyUp, location: .zero, modifierFlags: flags, timestamp: time + 0.01,
                windowNumber: window.windowNumber, context: nil, characters: text,
                charactersIgnoringModifiers: unmodified, isARepeat: false, keyCode: code)
        else { return nil }
        return (down, up)
    }
}
