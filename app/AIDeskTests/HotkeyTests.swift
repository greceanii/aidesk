import AIDeskCore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// The agreed hotkey table of `UX.md` against the app's real main menu (the
/// unit tests are hosted in the app, so SwiftUI built it from `AppCommands`).
/// The terminal keeps Ctrl and Option: no app shortcut lacks Command (03.6).
@MainActor
struct HotkeyTests {
    private struct Shortcut: Hashable, CustomStringConvertible {
        let key: String
        let modifiers: NSEvent.ModifierFlags

        var description: String {
            var text = ""
            if modifiers.contains(.control) { text += "⌃" }
            if modifiers.contains(.option) { text += "⌥" }
            if modifiers.contains(.shift) { text += "⇧" }
            if modifiers.contains(.command) { text += "⌘" }
            return text + key
        }

        /// A key a terminal could receive: a character or a function key
        /// such as an arrow, not a special key like the dictation key (🎤).
        var isKeyboardKey: Bool {
            key.unicodeScalars.allSatisfy { $0.isASCII || (0xF700...0xF8FF).contains($0.value) }
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(key)
            hasher.combine(modifiers.rawValue)
        }
    }

    private struct MenuShortcut {
        let title: String
        let shortcut: Shortcut
        let usesGlobeKey: Bool
    }

    /// Every menu item with a key equivalent, by its title.
    private var menuShortcuts: [MenuShortcut] {
        func walk(_ menu: NSMenu) -> [MenuShortcut] {
            menu.items.flatMap { item -> [MenuShortcut] in
                var found: [MenuShortcut] = []
                if !item.keyEquivalent.isEmpty {
                    let mask = item.keyEquivalentModifierMask
                    found.append(
                        MenuShortcut(
                            title: item.title,
                            shortcut: Shortcut(
                                key: item.keyEquivalent.lowercased(),
                                modifiers: mask.intersection([.command, .shift, .option, .control])),
                            usesGlobeKey: mask.contains(.function)))
                }
                if let submenu = item.submenu { found += walk(submenu) }
                return found
            }
        }
        return NSApp.mainMenu.map(walk) ?? []
    }

    @Test func theAgreedTableIsInTheMenuOnce() throws {
        let up = String(Character(UnicodeScalar(NSUpArrowFunctionKey)!))
        let down = String(Character(UnicodeScalar(NSDownArrowFunctionKey)!))
        let agreed: [(String, Shortcut)] =
            [
                ("New Session", Shortcut(key: "t", modifiers: .command)),
                ("Close Tab", Shortcut(key: "w", modifiers: .command)),
                ("Show Next Tab", Shortcut(key: "]", modifiers: [.command, .shift])),
                ("Show Previous Tab", Shortcut(key: "[", modifiers: [.command, .shift])),
                ("Show All Sessions", Shortcut(key: "e", modifiers: .command)),
                ("Search Projects and Sessions", Shortcut(key: "k", modifiers: .command)),
                ("Previous Project", Shortcut(key: up, modifiers: [.command, .option])),
                ("Next Project", Shortcut(key: down, modifiers: [.command, .option])),
                ("Split", Shortcut(key: "d", modifiers: .command)),
                ("Close Split", Shortcut(key: "d", modifiers: [.command, .shift])),
                ("Focus Terminal", Shortcut(key: "j", modifiers: .command)),
                // Phase 04.
                ("Show Next Waiting Session", Shortcut(key: "u", modifiers: [.command, .shift])),
            ] + (1...9).map { ("Tab \($0)", Shortcut(key: "\($0)", modifiers: .command)) }
        let shortcuts = menuShortcuts
        try #require(!shortcuts.isEmpty, "the app has no main menu")
        for (title, shortcut) in agreed {
            let items = shortcuts.filter { $0.shortcut == shortcut && !$0.usesGlobeKey }
            #expect(items.map(\.title) == [title], "\(shortcut) should be only “\(title)”, is \(items.map(\.title))")
        }
        // Cmd+B shows / hides the side panel (the tree from phase 06).
        #expect(shortcuts.filter { $0.shortcut == Shortcut(key: "b", modifiers: .command) }.count == 1)
        // Reserved for phase 06; nothing else may take it meanwhile.
        for reserved in [Shortcut(key: "p", modifiers: .command)] {
            #expect(shortcuts.filter { $0.shortcut == reserved }.isEmpty, "\(reserved) is reserved")
        }
    }

    /// Ctrl, Option, Esc and Tab belong to the terminal: the menu has no
    /// shortcut without Command, so none can take a terminal key. The system's
    /// own Edit items use the Globe (fn) key instead, which is not terminal
    /// input either.
    @Test func noAppShortcutTakesTerminalKeys() {
        let withoutCommand = menuShortcuts.filter {
            !$0.shortcut.modifiers.contains(.command) && !$0.usesGlobeKey && $0.shortcut.isKeyboardKey
        }
        #expect(withoutCommand.isEmpty, "shortcuts without ⌘: \(withoutCommand.map { "\($0.title) \($0.shortcut)" })")
        let stop = menuShortcuts.filter { $0.title.hasPrefix("Stop") || $0.title.hasPrefix("Force Stop") }
        #expect(stop.isEmpty, "Stop has no hotkey (UX.md)")
    }

    /// Ctrl+C, Option+B, Escape and Tab in a focused terminal: the menu does
    /// not claim them, and the program receives their bytes.
    @Test func terminalKeysReachTheProgram() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.python("keybytes.py", run: $0) }
        let window = TestWindow()
        defer { window.close() }
        window.show(terminal)
        #expect(await eventually { terminal.text.contains("KEYBYTES-READY") })
        let keys: [(UInt16, String, String, NSEvent.ModifierFlags)] = [
            (8, "\u{3}", "c", .control), (11, "∫", "b", .option), (53, "\u{1b}", "\u{1b}", []), (48, "\t", "\t", []),
        ]
        for (code, characters, ignoring, modifiers) in keys {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                    windowNumber: window.window.windowNumber, context: nil, characters: characters,
                    charactersIgnoringModifiers: ignoring, isARepeat: false, keyCode: code))
            #expect(NSApp.mainMenu?.performKeyEquivalent(with: event) != true, "the menu took \(ignoring)")
            try window.press(keyCode: code, characters: characters, ignoringModifiers: ignoring, modifiers: modifiers)
        }
        // keybytes.py prints what it reads as hex: Ctrl+C, ESC b (Option as Meta), ESC, Tab.
        let expected = "03 1b 62 1b 09"
        #expect(await eventually { received(terminal).contains(expected) }, "got \(received(terminal))")
        harness.runtime.write(Array("QUIT".utf8), to: run)
        await harness.finish()
    }

    private func received(_ terminal: RunTerminal) -> String {
        terminal.lines.filter { $0.hasPrefix("RX ") }.map { String($0.dropFirst(3)) }.joined(separator: " ")
    }
}
