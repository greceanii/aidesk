import AIDeskCore
import AIDeskSyntax
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AIDesk

/// `DesignTokens` against the tables of `DESIGN-SYSTEM.md` (14.3) and the
/// contrast thresholds of phase 14. A value changed on one side only fails
/// here until the document and the code agree again.
@MainActor
struct DesignTokensTests {
    /// The document, read from the repository this test was built from.
    static let document: DesignDocument = {
        let url = FixturePaths.appDirectory.deletingLastPathComponent().appending(path: "DESIGN-SYSTEM.md")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            preconditionFailure("DESIGN-SYSTEM.md not found at \(url.path)")
        }
        return DesignDocument(text)
    }()

    @Test func everyColourTokenMatchesTheDocument() {
        let document = Self.document.colours(inSection: "## Colour tokens")
        #expect(document.count == 42, "colour rows found in the document: \(document.count)")
        expectSame(document, DesignTokens.colors)
    }

    @Test func theTerminalPaletteMatchesTheDocument() {
        let section = "## Terminal palette"
        expectSame(Self.document.colours(inSection: section), DesignTokens.terminalColors)
        let ansi = Self.document.ansi(inSection: section)
        #expect(ansi.count == 16)
        #expect(DesignTokens.ansi.count == 16)
        for (index, row) in ansi.enumerated() {
            #expect(row.index == index)
            #expect(DesignTokens.ansi[index].light.description == row.light, "ANSI \(index) light")
            #expect(DesignTokens.ansi[index].dark.description == row.dark, "ANSI \(index) dark")
        }
    }

    /// The editor and the syntax colours of phase 06 (06.11): both tables,
    /// and one colour per token of the highlighter.
    @Test func theEditorAndSyntaxColoursMatchTheDocument() {
        let rows = Self.document.colours(inSection: "## Editor and syntax")
        #expect(rows.count == 22, "editor and syntax rows found in the document: \(rows.count)")
        expectSame(rows, DesignTokens.editorColors + DesignTokens.syntaxColors)
        #expect(Set(DesignTokens.syntaxColors.map(\.name)).count == SyntaxToken.allCases.count)
        for token in SyntaxToken.allCases {
            #expect(
                DesignTokens.syntaxColor(for: token).name == "syntax" + token.rawValue.prefix(1).uppercased()
                    + token.rawValue.dropFirst())
        }
    }

    /// The diff and file status colours of phase 07: the table, one colour
    /// per change kind, and the readability of text on them.
    @Test func theDiffAndFileStatusColoursMatchTheDocument() {
        let rows = Self.document.colours(inSection: "## Git changes and diff")
        #expect(rows.count == 10, "diff rows found in the document: \(rows.count)")
        expectSame(rows, DesignTokens.diffColors + DesignTokens.fileStatusColors)
        let kinds: [GitChange.Kind] = [
            .added, .modified, .deleted, .renamed, .copied, .typeChanged, .untracked, .conflicted,
        ]
        #expect(Set(kinds.map { DesignTokens.fileStatusColor(for: $0).name }).count == 6)
        for dark in [false, true] {
            // The modified background is under line numbers only.
            for background in DesignTokens.diffColors where background.name != "diffModifiedBackground" {
                let ratio = Contrast.ratio(
                    DesignTokens.editorForeground.value(dark: dark), background.value(dark: dark))
                #expect(ratio >= 4.5, "editorForeground on \(background.name): \(ratio)")
            }
            for status in DesignTokens.fileStatusColors {
                let ratio = Contrast.ratio(status.value(dark: dark), DesignTokens.islandBackground.value(dark: dark))
                #expect(ratio >= 3, "\(status.name) on islandBackground: \(ratio)")
            }
        }
    }

    @Test func theGeometryMatchesTheDocument() {
        let code: [String: CGFloat] = [
            "islandRadius": DesignTokens.islandRadius, "islandGap": DesignTokens.islandGap,
            "controlRadius": DesignTokens.controlRadius, "tabHeight": DesignTokens.tabHeight,
            "tabRadius": DesignTokens.tabRadius, "tabSpacing": DesignTokens.tabSpacing,
            "tabRowHeight": DesignTokens.tabRowHeight, "rowHeight": DesignTokens.rowHeight,
            "rowSelectionRadius": DesignTokens.rowSelectionRadius, "popupRadius": DesignTokens.popupRadius,
            "topBarHeight": DesignTokens.topBarHeight, "statusBarHeight": DesignTokens.statusBarHeight,
        ]
        let rows = Self.document.geometry()
        #expect(Set(rows.map(\.name)) == Set(code.keys), "geometry tokens differ")
        for row in rows {
            #expect(code[row.name] == row.value, "\(row.name): document \(row.value), code \(code[row.name] ?? -1)")
        }
        let inset = rows.first { $0.name == "rowSelectionRadius" }?.inset
        #expect(inset == DesignTokens.rowSelectionInset)
    }

    @Test func theTypographyMatchesTheDocument() {
        let text = Self.document.text
        #expect(text.contains("Body \(Int(DesignTokens.bodyFontSize)) pt"))
        #expect(text.contains("secondary rows \(Int(DesignTokens.secondaryFontSize)) pt"))
        #expect(text.contains("SF Mono \(Int(DesignTokens.terminalFontSize)) pt"))
        #expect(
            text.contains(
                "the empty window's title \(Int(DesignTokens.emptyStateTitleFontSize)) pt, "
                    + "its icon \(Int(DesignTokens.emptyStateIconSize)) pt"))
        #expect(text.contains("a group's chevron \(Int(DesignTokens.disclosureFontSize)) pt semibold"))
        #expect(text.contains("the side panel's values \(Int(DesignTokens.factFontSize)) pt"))
        #expect(text.contains("SF Mono \(Int(DesignTokens.editorFontSize)) pt as well (`editorFontSize`)"))
        #expect(DesignTokens.editorFont.isFixedPitch)
        let font = DesignTokens.terminalFont
        #expect(font.pointSize == DesignTokens.terminalFontSize)
        #expect(font.isFixedPitch)
        // The system monospaced font is SF Mono under its private name.
        #expect(font == NSFont.monospacedSystemFont(ofSize: 13, weight: .regular), "\(font.fontName)")
        #expect(font.fontName.contains("Monospaced") || font.fontName.hasPrefix("SFMono"), "\(font.fontName)")
    }

    /// Native controls take the Islands blue through the app's accent colour.
    @Test func theAccentColorAssetIsTheAccentToken() throws {
        let url = FixturePaths.appDirectory.appending(path: "AIDesk/Assets.xcassets/AccentColor.colorset/Contents.json")
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let colors = try #require(json["colors"] as? [[String: Any]])
        #expect(colors.count == 1, "one value for every appearance")
        let components = try #require((colors.first?["color"] as? [String: Any])?["components"] as? [String: String])
        func byte(_ key: String) -> Int { Int(components[key]?.dropFirst(2) ?? "", radix: 16) ?? -1 }
        let hex = String(format: "#%02X%02X%02X", byte("red"), byte("green"), byte("blue"))
        #expect(hex == DesignTokens.accent.light.description)
        #expect(hex == DesignTokens.accent.dark.description)
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSAccentColorName") as? String == "AccentColor")
    }

    /// The AppKit colour and the SwiftUI style resolve to the light value in
    /// Aqua and to the dark value in Dark Aqua.
    @Test(arguments: [false, true])
    func tokensResolveThroughTheAppearance(dark: Bool) throws {
        let appearance = try #require(NSAppearance(named: dark ? .darkAqua : .aqua))
        var environment = EnvironmentValues()
        environment.colorScheme = dark ? .dark : .light
        for token in DesignTokens.colors + DesignTokens.terminalColors + DesignTokens.ansi + DesignTokens.editorColors
            + DesignTokens.syntaxColors + DesignTokens.diffColors + DesignTokens.fileStatusColors
        {
            var resolved: NSColor?
            appearance.performAsCurrentDrawingAppearance { resolved = token.nsColor.usingColorSpace(.sRGB) }
            let color = try #require(resolved)
            let expected = token.value(dark: dark)
            #expect(abs(color.redComponent - expected.red) < 0.002, "\(token.name)")
            #expect(abs(color.greenComponent - expected.green) < 0.002, "\(token.name)")
            #expect(abs(color.blueComponent - expected.blue) < 0.002, "\(token.name)")
            #expect(abs(color.alphaComponent - expected.alpha) < 0.002, "\(token.name)")
            let style = token.resolve(in: environment)
            #expect(abs(Double(style.red) - expected.red) < 0.002, "\(token.name) in SwiftUI")
            #expect(abs(Double(style.opacity) - expected.alpha) < 0.002, "\(token.name) in SwiftUI")
        }
    }

    /// The contrast checks of phase 14 (WCAG 2 formula) in both themes. The
    /// ANSI table is not checked: the IDE palette has low-contrast entries
    /// (`DESIGN-SYSTEM.md`, known limitation).
    @Test(arguments: [false, true])
    func contrastMeetsThePhaseThresholds(dark: Bool) {
        typealias T = DesignTokens
        let pairs: [(ThemeColor, ThemeColor, Double)] =
            [
                (T.textPrimary, T.islandBackground, 4.5), (T.textPrimary, T.windowBackground, 4.5),
                (T.textMuted, T.islandBackground, 4.5), (T.textMuted, T.windowBackground, 4.5),
                (T.textSecondary, T.islandBackground, 3), (T.terminalForeground, T.terminalBackground, 7),
                // The Islands Dark value; the SDK recommends 1.20:1.
                (T.islandBackground, T.windowBackground, 1.18),
                // The editor (phase 06); the line numbers are lower on purpose, as in the IDE.
                (T.editorForeground, T.editorBackground, 7), (T.editorLineNumberCurrent, T.editorBackground, 4),
                (T.editorForeground, T.editorSelection, 4.5),
            ] + T.syntaxColors.map { ($0, T.editorBackground, 3) }
        for (foreground, background, minimum) in pairs {
            let ratio = Contrast.ratio(foreground.value(dark: dark), background.value(dark: dark))
            // Ratios are quoted with two decimals: Islands Dark's 1.1795 is its 1.18:1.
            #expect(
                (ratio * 100).rounded() / 100 >= minimum,
                "\(foreground.name) on \(background.name): \(String(format: "%.2f", ratio)):1 < \(minimum):1")
        }
    }

    @Test func contrastFormulaGivesKnownValues() {
        #expect(abs(Contrast.ratio(RGBA(hex: "#000000"), RGBA(hex: "#FFFFFF")) - 21) < 0.01)
        #expect(abs(Contrast.ratio(RGBA(hex: "#FFFFFF"), RGBA(hex: "#FFFFFF")) - 1) < 0.01)
        // Islands Dark: islands against the window background, the documented 1.18:1.
        #expect(abs(Contrast.ratio(RGBA(hex: "#191A1C"), RGBA(hex: "#26282C")) - 1.18) < 0.005)
    }

    private func expectSame(_ document: [DesignDocument.ColourRow], _ tokens: [ThemeColor]) {
        let code = Dictionary(uniqueKeysWithValues: tokens.map { ($0.name, $0) })
        #expect(Set(document.map(\.name)) == Set(code.keys), "token names differ between the document and the code")
        #expect(document.count == tokens.count, "a token is listed twice")
        for row in document {
            guard let token = code[row.name] else { continue }
            #expect(
                token.light.description == row.light, "\(row.name) light: document \(row.light), code \(token.light)")
            #expect(token.dark.description == row.dark, "\(row.name) dark: document \(row.dark), code \(token.dark)")
        }
    }
}

/// The WCAG 2 contrast ratio of two opaque colours.
enum Contrast {
    static func ratio(_ first: RGBA, _ second: RGBA) -> Double {
        let (a, b) = (luminance(first), luminance(second))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    static func luminance(_ color: RGBA) -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(color.red) + 0.7152 * channel(color.green) + 0.0722 * channel(color.blue)
    }
}

/// The tables of `DESIGN-SYSTEM.md`, read from its Markdown.
struct DesignDocument {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    struct ColourRow {
        let name: String
        let light: String
        let dark: String
    }

    struct AnsiRow {
        let index: Int
        let light: String
        let dark: String
    }

    struct GeometryRow {
        let name: String
        let value: CGFloat
        let inset: CGFloat?
    }

    /// The lines from a `## ` heading to the next one.
    func section(_ heading: String) -> [Substring] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard let start = lines.firstIndex(where: { $0 == heading }) else { return [] }
        let rest = lines[(start + 1)...]
        let end = rest.firstIndex { $0.hasPrefix("## ") } ?? rest.endIndex
        return Array(rest[..<end])
    }

    /// The cells of a table row, without the outer pipes; nil for other lines.
    static func cells(_ line: Substring) -> [String]? {
        guard line.hasPrefix("|"), line.hasSuffix("|") else { return nil }
        return line.dropFirst().dropLast().split(separator: "|", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
    }

    /// A cell with one backticked value: `` `name` `` → name.
    static func code(_ cell: String) -> String? {
        guard cell.hasPrefix("`"), cell.hasSuffix("`"), cell.count > 2 else { return nil }
        let inner = cell.dropFirst().dropLast()
        return inner.contains("`") ? nil : String(inner)
    }

    /// Rows `| `token` | source | `#light` | `#dark` | … |` of a section.
    func colours(inSection heading: String) -> [ColourRow] {
        section(heading).compactMap { line in
            guard let cells = Self.cells(line), cells.count >= 4, let name = Self.code(cells[0]),
                let light = Self.code(cells[2]), let dark = Self.code(cells[3]), light.hasPrefix("#")
            else { return nil }
            return ColourRow(name: name, light: light, dark: dark)
        }
    }

    /// Rows `| 0 black | source | `#light` | `#dark` |`.
    func ansi(inSection heading: String) -> [AnsiRow] {
        section(heading).compactMap { line in
            guard let cells = Self.cells(line), cells.count == 4,
                let index = cells[0].split(separator: " ").first.flatMap({ Int($0) }),
                let light = Self.code(cells[2]), let dark = Self.code(cells[3])
            else { return nil }
            return AnsiRow(index: index, light: light, dark: dark)
        }
    }

    /// Rows `| `token` | 10 pt … | source |` of "Geometry".
    func geometry() -> [GeometryRow] {
        section("## Geometry").compactMap { line in
            guard let cells = Self.cells(line), cells.count == 3, let name = Self.code(cells[0]),
                let match = cells[1].firstMatch(of: /^(\d+(?:\.\d+)?) pt/)
            else { return nil }
            let inset = cells[1].firstMatch(of: /inset (\d+) pt/).flatMap { Double($0.1) }.map { CGFloat($0) }
            return GeometryRow(name: name, value: CGFloat(Double(match.1) ?? -1), inset: inset)
        }
    }
}
