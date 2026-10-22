import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

/// Claude Code and Codex in the light and the dark theme (14.12, RISKS Q29).
///
/// Off unless `AIDESK_REAL_CLI_THEME=1` reaches the test process
/// (`Scripts/test.sh cli-theme`): each case starts the installed CLI in the
/// fixture project of `RealCLI` (the user's login shell startup files run),
/// sends one short paid request, then switches the theme live. Nothing in the
/// CLIs' configuration is changed. Each state is drawn to a PNG in
/// `validation/14-design-system/raw/cli/` (not in Git) and measured: the
/// contrast of every cell with text against its background, from the pixels
/// the terminal draws.
@MainActor
@Suite(.serialized, .enabled(if: RealCLITheme.enabled, "set AIDESK_REAL_CLI_THEME=1 (Scripts/test.sh cli-theme)"))
struct RealCLIThemeTests {
    @Test(arguments: [SessionProvider.claude, .codex], [false, true])
    func readableInTheThemeAndAfterALiveSwitch(provider: SessionProvider, startsDark: Bool) async throws {
        let first = startsDark ? "dark" : "light"
        let second = startsDark ? "light" : "dark"
        let name = "\(provider.rawValue)-starts-\(first)"
        let harness = RuntimeHarness()
        harness.runtime.palette = TerminalPalette(isDark: startsDark)
        let (run, terminal) = try await RealCLI.start(provider, harness: harness)
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        defer { window.close() }
        window.show(terminal)
        // On screen, so the terminal draws its text for the pictures.
        window.window.orderFront(nil)
        let kitty = provider == .claude ? 5 : 7
        #expect(await eventually(.seconds(30)) { terminal.view.keyboardEnhancementFlags.rawValue == kitty })
        try await Task.sleep(for: .seconds(3))
        RealCLITheme.capture(terminal, "\(name)-1-started-\(first)")

        harness.runtime.write(
            Array("Reply with only the word OK, a hyphen and the number forty-two in digits.".utf8), to: run)
        #expect(await eventually { RealCLI.screen(terminal).contains("forty-two") }, "the prompt was not typed")
        try await Task.sleep(for: .milliseconds(500))
        harness.runtime.write([13], to: run)
        #expect(await eventually(.seconds(120)) { terminal.text.contains("OK-42") }, "no reply")
        try await Task.sleep(for: .seconds(3))
        RealCLITheme.capture(terminal, "\(name)-2-replied-\(first)")

        // The live switch: the new palette, then the notice for a program
        // that subscribed (CSI ? 2031 h). What the CLI draws next shows
        // whether it follows.
        let leader = harness.runtime.lifecycle(of: run)?.leader
        harness.runtime.palette = TerminalPalette(isDark: !startsDark)
        try await Task.sleep(for: .seconds(3))
        RealCLITheme.capture(terminal, "\(name)-3-switched-to-\(second)")
        harness.runtime.write(Array("x".utf8), to: run)
        try await Task.sleep(for: .seconds(2))
        RealCLITheme.capture(terminal, "\(name)-4-switched-typed-\(second)")
        harness.runtime.write([127], to: run)
        #expect(harness.runtime.lifecycle(of: run)?.leader == leader, "the switch restarted the CLI")
        #expect(harness.runtime.liveRuns == [run])

        let outcome = await harness.runtime.stop(run, mode: .graceful(timeout: .seconds(8), then: .standard))
        #expect(outcome.survivors.isEmpty)
        await harness.finish()
    }
}

/// Claude Code and Codex in the design system's terminal (15.11), without a
/// model request: the CLI starts in the fixture project, a draft is typed
/// into its prompt and never sent, the theme switches live and the font
/// size changes. Off unless `AIDESK_REAL_CLI_LOOK=1` reaches the test
/// process (`Scripts/test.sh cli-look`). Pictures and measurements go to
/// `validation/15-product-design/raw/cli/` (not in Git).
@MainActor
@Suite(.serialized, .enabled(if: RealCLITheme.lookEnabled, "set AIDESK_REAL_CLI_LOOK=1 (Scripts/test.sh cli-look)"))
struct RealCLILookTests {
    @Test(arguments: [SessionProvider.claude, .codex], [false, true])
    func readableWithoutARequest(provider: SessionProvider, startsDark: Bool) async throws {
        let directory = RealCLITheme.lookDirectory
        let first = startsDark ? "dark" : "light"
        let second = startsDark ? "light" : "dark"
        let name = "\(provider.rawValue)-starts-\(first)"
        let harness = RuntimeHarness()
        harness.runtime.palette = TerminalPalette(isDark: startsDark)
        let (run, terminal) = try await RealCLI.start(provider, harness: harness)
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        defer { window.close() }
        window.show(terminal)
        window.window.orderFront(nil)
        let kitty = provider == .claude ? 5 : 7
        #expect(await eventually(.seconds(30)) { terminal.view.keyboardEnhancementFlags.rawValue == kitty })
        try await Task.sleep(for: .seconds(3))
        #expect(terminal.view.font.pointSize == DesignTokens.terminalFontSize)
        RealCLITheme.capture(terminal, "\(name)-1-started-\(first)", in: directory)

        // A draft in the prompt, never sent: no request reaches a model.
        let draft = "Draft only, not sent: check the totals"
        harness.runtime.write(Array(draft.utf8), to: run)
        #expect(await eventually { RealCLI.screen(terminal).contains("not sent") }, "the draft was not typed")
        try await Task.sleep(for: .seconds(1))
        RealCLITheme.capture(terminal, "\(name)-2-draft-\(first)", in: directory)

        let leader = harness.runtime.lifecycle(of: run)?.leader
        harness.runtime.palette = TerminalPalette(isDark: !startsDark)
        try await Task.sleep(for: .seconds(3))
        RealCLITheme.capture(terminal, "\(name)-3-switched-to-\(second)", in: directory)

        // The font size setting: bigger, the CLI redraws for the new grid.
        let size = terminal.size
        harness.runtime.fontSize = 15
        #expect(terminal.size.columns < size.columns)
        try await Task.sleep(for: .seconds(3))
        #expect(RealCLI.screen(terminal).contains("not sent"), "the draft was lost")
        RealCLITheme.capture(terminal, "\(name)-4-font-15-\(second)", in: directory)
        #expect(harness.runtime.lifecycle(of: run)?.leader == leader, "the CLI was restarted")
        #expect(terminal.view.keyboardEnhancementFlags.rawValue == kitty, "the keyboard protocol was reset")

        // Ctrl+U clears the draft before the CLI is asked to stop.
        harness.runtime.write([21], to: run)
        let outcome = await harness.runtime.stop(run, mode: .graceful(timeout: .seconds(8), then: .standard))
        #expect(outcome.survivors.isEmpty)
        await harness.finish()
    }
}

/// The measurement of the CLI pictures on a known screen: `ansi-colors.sh`
/// in the light theme, where ANSI 7, 11 and 15 are below 3:1 on white
/// (`DESIGN-SYSTEM.md`, known limitation) and the default text is black.
@MainActor
struct ReadabilityMeasureTests {
    @Test func theMeasurementFindsTheLowContrastColours() async throws {
        let harness = RuntimeHarness()
        harness.runtime.palette = TerminalPalette(isDark: false)
        let (_, terminal) = try harness.start({ FixtureLaunch.zsh("ansi-colors.sh", run: $0) })
        let window = TestWindow(size: NSSize(width: 900, height: 400))
        window.show(terminal)
        window.window.orderFront(nil)
        defer { window.close() }
        #expect(await eventually { terminal.text.contains("ANSI-READY") })
        let directory = try FixturePaths.makeTemporaryDirectory(named: "readability")
        defer { try? FileManager.default.removeItem(at: directory) }
        // The window draws on the main thread, which other suites share: wait
        // for a drawn picture instead of a fixed pause (phase 04).
        var captured: RealCLITheme.Readability?
        _ = await eventually(.seconds(10)) {
            captured = RealCLITheme.capture(terminal, "ansi-light", in: directory)
            return (captured?.textCells ?? 0) > 150
        }
        let result = try #require(captured)
        // Two rows of "colour N", the attribute row, the samples, ANSI-READY.
        #expect(result.textCells > 150, "\(result)")
        #expect(result.below3 > 10, "\(result)")
        #expect(result.below3 < result.textCells / 2, "\(result)")
        #expect(
            result.worstRows.contains { $0.text.contains("colour 15") || $0.text.contains("colour 7") },
            "\(result.worstRows)")
        await harness.finish()
    }
}

@MainActor
enum RealCLITheme {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.environment["AIDESK_REAL_CLI_THEME"] == "1" }
    nonisolated static var lookEnabled: Bool { ProcessInfo.processInfo.environment["AIDESK_REAL_CLI_LOOK"] == "1" }

    static var lookDirectory: URL {
        FixturePaths.appDirectory.deletingLastPathComponent().appending(path: "validation/15-product-design/raw/cli")
    }

    static var directory: URL {
        FixturePaths.appDirectory.deletingLastPathComponent().appending(path: "validation/14-design-system/raw/cli")
    }

    /// What one picture showed: how many cells have text, and how many of
    /// them are below the WCAG thresholds against their background.
    struct Readability: CustomStringConvertible {
        var textCells = 0
        var below3 = 0
        var below45 = 0
        var minimum = 21.0
        /// The rows with the most cells below 3:1, with their text.
        var worstRows: [(row: Int, count: Int, text: String)] = []

        var description: String {
            let share = { (count: Int) in textCells == 0 ? 0 : Double(count) * 100 / Double(textCells) }
            return String(
                format: "%d text cells, %.1f%% below 3:1, %.1f%% below 4.5:1, minimum %.2f:1", textCells,
                share(below3), share(below45), minimum)
        }
    }

    /// Draws the terminal (with its default background, which its layer
    /// paints), writes the PNG and the measurement, and prints a summary line.
    @discardableResult
    static func capture(_ terminal: RunTerminal, _ name: String, in directory: URL = directory) -> Readability? {
        let view = terminal.view
        guard let cache = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: cache)
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: cache.pixelsWide, pixelsHigh: cache.pixelsHigh, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0)
        guard let image else { return nil }
        // Points to pixels, before the context is made from it.
        image.size = view.bounds.size
        guard let context = NSGraphicsContext(bitmapImageRep: image) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        view.nativeBackgroundColor.setFill()
        NSRect(origin: .zero, size: view.bounds.size).fill()
        cache.draw(
            in: NSRect(origin: .zero, size: view.bounds.size), from: .zero, operation: .sourceOver, fraction: 1,
            respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? image.representation(using: .png, properties: [:])?.write(to: directory.appending(path: "\(name).png"))
        let readability = measure(image, terminal: terminal)
        var lines = ["\(name): \(readability)"]
        for row in readability.worstRows {
            lines.append("  row \(row.row): \(row.count) cells below 3:1 — \(row.text)")
        }
        try? lines.joined(separator: "\n").write(
            to: directory.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
        RealCLI.record("theme \(lines.joined(separator: "\n"))")
        return readability
    }

    /// Per cell: the background is the cell's most frequent colour, the text
    /// colour the pixel with the most contrast to it. A cell whose best pixel
    /// differs by less than 1.3:1 holds no text.
    static func measure(_ image: NSBitmapImageRep, terminal: RunTerminal) -> Readability {
        let view = terminal.view
        let dimensions = view.terminalDimensions
        let scale = CGFloat(image.pixelsWide) / view.bounds.width
        let cellHeight = view.getOptimalFrameSize().height / CGFloat(dimensions.rows) * scale
        let font = view.font
        let cellWidth = font.advancement(forGlyph: font.glyph(withName: "W")).width * scale
        let rows = RealCLI.rows(terminal)
        var result = Readability()
        var perRow: [Int: Int] = [:]
        guard let data = image.bitmapData else { return result }
        let bytesPerRow = image.bytesPerRow
        // The WCAG luminance of each 8-bit channel value, once.
        let linear = (0..<256).map { value -> Double in
            let channel = Double(value) / 255
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        func luminance(_ offset: Int) -> Double {
            0.2126 * linear[Int(data[offset])] + 0.7152 * linear[Int(data[offset + 1])] + 0.0722
                * linear[Int(data[offset + 2])]
        }
        for row in 0..<dimensions.rows {
            for column in 0..<dimensions.cols {
                let x0 = Int(CGFloat(column) * cellWidth)
                let y0 = Int(CGFloat(row) * cellHeight)
                let x1 = min(Int(CGFloat(column + 1) * cellWidth), image.pixelsWide)
                let y1 = min(Int(CGFloat(row + 1) * cellHeight), image.pixelsHigh)
                guard x1 > x0 + 2, y1 > y0 + 2 else { continue }
                var counts: [UInt32: Int] = [:]
                for y in (y0 + 1)..<(y1 - 1) {
                    for x in (x0 + 1)..<(x1 - 1) {
                        let offset = y * bytesPerRow + x * 4
                        let key = UInt32(data[offset]) << 16 | UInt32(data[offset + 1]) << 8 | UInt32(data[offset + 2])
                        counts[key, default: 0] += 1
                    }
                }
                guard let background = counts.max(by: { $0.value < $1.value })?.key else { continue }
                let backgroundLuminance =
                    0.2126 * linear[Int(background >> 16 & 0xFF)] + 0.7152 * linear[Int(background >> 8 & 0xFF)]
                    + 0.0722 * linear[Int(background & 0xFF)]
                var best = 1.0
                for y in (y0 + 1)..<(y1 - 1) {
                    for x in (x0 + 1)..<(x1 - 1) {
                        let value = luminance(y * bytesPerRow + x * 4)
                        let ratio = (max(value, backgroundLuminance) + 0.05) / (min(value, backgroundLuminance) + 0.05)
                        best = max(best, ratio)
                    }
                }
                guard best >= 1.3 else { continue }
                result.textCells += 1
                result.minimum = min(result.minimum, best)
                if best < 4.5 { result.below45 += 1 }
                if best < 3 {
                    result.below3 += 1
                    perRow[row, default: 0] += 1
                }
            }
        }
        result.worstRows = perRow.sorted { $0.value > $1.value }.prefix(6).map { row, count in
            let text = row < rows.count ? rows[row].trimmingCharacters(in: .whitespaces) : ""
            return (row, count, String(text.prefix(100)))
        }
        return result
    }
}
