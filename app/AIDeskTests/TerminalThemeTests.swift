import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

/// The terminal palette of the theme and a live switch (14.10): the theme
/// recolours every terminal, tells a subscribed program, and changes nothing
/// else — not the process, the run, the grid or the unfinished input.
@MainActor
@Suite(.serialized)
struct TerminalThemeTests {
    /// A model with one fixture session of an empty project; the theme
    /// starts light.
    private func session(_ launch: (RunIdentity) -> ResolvedLaunch) throws -> (AppModel, SessionItem, RunTerminal) {
        let model = AppModel()
        model.appearance.select(.light)
        let project = model.addProject(directory: NSTemporaryDirectory()).id
        let item = try model.addResolvedSession(title: "Theme", in: project, launch: launch)
        return (model, item, try #require(model.runtime.terminal(for: item.run)))
    }

    private func finish(_ model: AppModel) async {
        await model.stopAll(mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        NSApp.appearance = nil
    }

    private func expectPalette(_ view: TerminalView, dark: Bool, _ comment: Comment) {
        #expect(view.nativeBackgroundColor.rgba == DesignTokens.terminalBackground.value(dark: dark), comment)
        #expect(view.nativeForegroundColor.rgba == DesignTokens.terminalForeground.value(dark: dark), comment)
        #expect(view.caretColor.rgba == DesignTokens.terminalCursor.value(dark: dark), comment)
        #expect(view.selectedTextBackgroundColor.rgba == DesignTokens.terminalSelection.value(dark: dark), comment)
        #expect(view.layer?.backgroundColor.flatMap(NSColor.init(cgColor:))?.rgba == view.nativeBackgroundColor.rgba)
    }

    @Test func aNewTerminalHasTheThemePaletteAndSFMono() async throws {
        let (model, _, terminal) = try session { FixtureLaunch.zsh("silent.sh", run: $0) }
        defer { Task { await finish(model) } }
        expectPalette(terminal.view, dark: false, "light at the start")
        #expect(terminal.view.font == DesignTokens.terminalFont)

        model.appearance.select(.dark)
        let project = try #require(model.selectedProjectID)
        let darkItem = try model.addResolvedSession(title: "Dark", in: project) {
            FixtureLaunch.zsh("silent.sh", run: $0)
        }
        let dark = try #require(model.runtime.terminal(for: darkItem.run))
        expectPalette(dark.view, dark: true, "a terminal made in the dark theme")
        await finish(model)
    }

    /// The fixture shell survives 10 switches with the same PID, run, grid
    /// and unfinished input, hidden and shown; its colours change each time.
    @Test func aShellKeepsItsRunGridAndInputThroughTenSwitches() async throws {
        let (model, item, terminal) = try session { FixtureLaunch.interactiveShell(run: $0) }
        let window = TestWindow()
        window.show(terminal)
        defer {
            window.close()
            Task { await finish(model) }
        }
        #expect(await eventually { !terminal.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        model.runtime.write(Array("echo kept-input".utf8), to: item.run)
        #expect(await eventually { terminal.text.contains("echo kept-input") })
        let leader = try #require(model.runtime.lifecycle(of: item.run)?.leader)
        let size = terminal.size
        let text = terminal.text

        for index in 0..<10 {
            let dark = index.isMultiple(of: 2)
            // Every second switch happens with the terminal hidden.
            if index.isMultiple(of: 3) { window.container.detach() } else { window.show(terminal) }
            model.appearance.select(dark ? .dark : .light)
            expectPalette(terminal.view, dark: dark, "switch \(index + 1)")
            #expect(model.runtime.lifecycle(of: item.run)?.leader == leader)
        }
        window.show(terminal)
        #expect(model.runtime.terminal(for: item.run) === terminal, "the terminal was recreated")
        #expect(model.runtime.liveRuns == [item.run])
        #expect(model.runsStarted == 1)
        #expect(terminal.size == size)
        #expect(terminal.text == text, "the grid changed")

        model.runtime.write([13], to: item.run)
        #expect(await eventually { terminal.lines.contains("kept-input") }, "the unfinished input was lost")
        await finish(model)
    }

    /// The terminal font size (phase 15): a change reaches every terminal,
    /// shown and hidden, keeps the process, the run, the modes and the
    /// unfinished input, and tells the program the new grid.
    @Test func theFontSizeChangesLiveAndKeepsTheRun() async throws {
        let (model, item, terminal) = try session { FixtureLaunch.interactiveShell(run: $0) }
        let window = TestWindow()
        window.show(terminal)
        defer {
            window.close()
            Task { await finish(model) }
        }
        #expect(terminal.view.font.pointSize == DesignTokens.terminalFontSize)
        #expect(await eventually { !terminal.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        // Bracketed paste on, as Claude Code and Codex turn it on, and input not sent yet.
        // and the kitty keyboard protocol, as both CLIs ask for it.
        model.runtime.write(Array("printf '\\033[?2004h\\033[>1u'; echo MODES-ON\r".utf8), to: item.run)
        #expect(await eventually { terminal.lines.contains("MODES-ON") })
        #expect(terminal.view.terminalStateSnapshot().bracketedPasteMode)
        let keyboard = terminal.view.keyboardEnhancementFlags
        #expect(!keyboard.isEmpty)
        model.runtime.write(Array("echo kept-input".utf8), to: item.run)
        #expect(await eventually { terminal.text.contains("echo kept-input") })
        let leader = try #require(model.runtime.lifecycle(of: item.run)?.leader)
        let before = terminal.size

        model.terminalFont.select(16)
        #expect(terminal.view.font.pointSize == 16)
        #expect(terminal.size.columns < before.columns && terminal.size.rows < before.rows, "the grid follows the font")
        #expect(terminal.view.terminalStateSnapshot().bracketedPasteMode, "bracketed paste was reset")
        #expect(terminal.view.keyboardEnhancementFlags == keyboard, "the keyboard protocol was reset")
        // Hidden, the next change still reaches it.
        window.container.detach()
        model.terminalFont.smaller()
        #expect(terminal.view.font.pointSize == 15)
        window.show(terminal)
        #expect(model.runtime.lifecycle(of: item.run)?.leader == leader)
        #expect(model.runtime.terminal(for: item.run) === terminal, "the terminal was recreated")
        #expect(model.runsStarted == 1)

        // The input is kept; the program sees the new grid.
        model.runtime.write(Array("; stty size\r".utf8), to: item.run)
        let size = terminal.size
        #expect(await eventually { terminal.lines.contains("\(size.rows) \(size.columns)") }, "\(terminal.text)")
        #expect(terminal.lines.contains("kept-input"))

        // A new terminal starts at the chosen size; Actual Size goes back to 12.
        let project = try #require(model.selectedProjectID)
        let other = try model.addResolvedSession(title: "Second", in: project) {
            FixtureLaunch.zsh("silent.sh", run: $0)
        }
        #expect(model.runtime.terminal(for: other.run)?.view.font.pointSize == 15)
        model.terminalFont.actualSize()
        #expect(terminal.view.font.pointSize == DesignTokens.terminalFontSize)
        #expect(model.runtime.terminal(for: other.run)?.view.font.pointSize == DesignTokens.terminalFontSize)
        await finish(model)
    }

    /// SwiftTerm's own font change soft-resets the terminal: application
    /// cursor keys would go off under a running TUI. The app's change keeps
    /// them: Up still arrives as ESC O A.
    @Test func aFontChangeKeepsApplicationCursorKeys() async throws {
        let (model, item, terminal) = try session {
            FixtureLaunch.python("keybytes.py", ["--app-cursor"], run: $0)
        }
        let window = TestWindow()
        window.show(terminal)
        defer {
            window.close()
            Task { await finish(model) }
        }
        #expect(await eventually { terminal.text.contains("KEYBYTES-READY") })
        model.terminalFont.bigger()
        model.terminalFont.bigger()
        try window.press(keyCode: 126, characters: "\u{F700}", ignoringModifiers: "\u{F700}", modifiers: .function)
        let received = { terminal.lines.filter { $0.hasPrefix("RX ") }.joined(separator: " ") }
        #expect(await eventually { received().contains("1b 4f 41") }, "got \(received())")
        model.runtime.write(Array("QUIT".utf8), to: item.run)
        await finish(model)
    }

    @Test func theFontSizeStaysInItsRangeAndIsKept() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "aidesk-font-\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: url) }
        let setting = TerminalFontSetting(store: FilePreferenceStore(url: url))
        #expect(setting.size == 12 && setting.isActualSize)
        for _ in 0..<20 { setting.bigger() }
        #expect(setting.size == DesignTokens.terminalFontSizeMax && !setting.canGrow)
        for _ in 0..<20 { setting.smaller() }
        #expect(setting.size == DesignTokens.terminalFontSizeMin && !setting.canShrink)
        setting.select(14)
        #expect(TerminalFontSetting(store: FilePreferenceStore(url: url)).size == 14, "kept for the next launch")
        setting.select(99)
        #expect(setting.size == 20)
    }

    /// A program that subscribed with `CSI ? 2031 h` gets `CSI ? 997 ; 1 n`
    /// for dark and `2 n` for light; its OSC 10 / 11 / 4 queries then return
    /// the new foreground, background and ANSI colours, and `CSI ? 996 n`
    /// the scheme of a terminal made in the light theme.
    @Test func aSubscribedProgramIsToldAndQueriesTheNewColours() async throws {
        let (model, _, terminal) = try session { FixtureLaunch.python("colorscheme.py", run: $0) }
        defer { Task { await finish(model) } }
        func count(_ needle: String) -> Int { terminal.text.components(separatedBy: needle).count - 1 }

        // The first questions, then the same again after the answer to
        // `CSI ? 996 n`, which looks like a notice to the fixture.
        #expect(await eventually { terminal.text.contains("SCHEME-READY") && count("]4;15;") == 2 }, "\(terminal.text)")
        #expect(count("[?997;2n") == 1, "CSI ? 996 n did not answer light")
        expectAnswers(in: terminal.text, dark: false)

        model.appearance.select(.dark)
        #expect(await eventually { count("[?997;1n") == 1 && count("]4;15;") == 3 }, "\(terminal.text)")
        expectAnswers(in: terminal.text, dark: true)

        model.appearance.select(.light)
        #expect(await eventually { count("[?997;2n") == 2 && count("]4;15;") == 4 }, "\(terminal.text)")
        expectAnswers(in: terminal.text, dark: false)
        await finish(model)
    }

    /// The last answers of `colorscheme.py` against the palette of the theme.
    private func expectAnswers(in text: String, dark: Bool) {
        var answers: [String: String] = [:]
        for line in text.split(separator: "\n") {
            guard let match = line.firstMatch(of: /REPLY \\x1b\](10|11|4;\d+);(rgb:[0-9a-f\/]+)/) else { continue }
            answers[String(match.1)] = String(match.2)
        }
        #expect(answers["10"] == DesignTokens.terminalForeground.value(dark: dark).xcolor, "OSC 10")
        #expect(answers["11"] == DesignTokens.terminalBackground.value(dark: dark).xcolor, "OSC 11")
        for (index, token) in DesignTokens.ansi.enumerated() {
            #expect(answers["4;\(index)"] == token.value(dark: dark).xcolor, "ANSI \(index), dark: \(dark)")
        }
    }
}

extension RGBA {
    /// As a terminal answers a colour query: `rgb:rrrr/gggg/bbbb`.
    var xcolor: String {
        "rgb:" + [red, green, blue].map { String(format: "%04x", Int(($0 * 65535).rounded())) }.joined(separator: "/")
    }
}

extension NSColor {
    /// The colour in sRGB, rounded to 8 bits as the tokens are written.
    var rgba: RGBA? {
        guard let srgb = usingColorSpace(.sRGB) else { return nil }
        let components = [srgb.redComponent, srgb.greenComponent, srgb.blueComponent, srgb.alphaComponent]
        return RGBA(hex: "#" + components.map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined())
    }
}
