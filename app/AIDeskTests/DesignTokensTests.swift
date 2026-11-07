import AIDeskCore
import AIDeskSyntax
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AIDesk

/// `DesignTokens` against `design/system/tokens.json` (15.8), which the build
/// copies into this test bundle, and the contrast of every pair the tokens'
/// usage notes name, with the thresholds of `design/scripts/contrast.py`. A
/// value changed on one side only fails here until the two agree again.
@MainActor
struct DesignTokensTests {
    static let tokens = DesignTokenFile.load()

    /// `DESIGN-SYSTEM.md`, read from the repository this test was built from:
    /// its tables of code mappings (session states, timeline).
    static let document: DesignDocument = {
        let url = FixturePaths.appDirectory.deletingLastPathComponent().appending(path: "DESIGN-SYSTEM.md")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            preconditionFailure("DESIGN-SYSTEM.md not found at \(url.path)")
        }
        return DesignDocument(text)
    }()

    @Test func everyColourTokenMatchesTheFile() {
        let file = Self.tokens.colours
        #expect(file.count == 106, "colour tokens in tokens.json: \(file.count)")
        let code = DesignTokens.allColors
        #expect(Set(code.map(\.name)).count == code.count, "a colour is listed twice in DesignTokens")
        #expect(Set(file.map(\.name)) == Set(code.map(\.name)), "colour names differ between tokens.json and the code")
        let byName = Dictionary(uniqueKeysWithValues: code.map { ($0.name, $0) })
        for row in file {
            guard let token = byName[row.name] else { continue }
            #expect(token.light.description == row.light, "\(row.name) light: file \(row.light), code \(token.light)")
            #expect(token.dark.description == row.dark, "\(row.name) dark: file \(row.dark), code \(token.dark)")
        }
        for (index, color) in DesignTokens.ansi.enumerated() {
            #expect(color.name == "ansi\(index)")
        }
    }

    @Test func everyMetricMatchesTheFile() {
        let file = Self.tokens.metrics
        #expect(
            Set(file.keys) == Set(DesignTokens.metrics.keys), "metric names differ between tokens.json and the code")
        for (name, value) in file {
            #expect(
                DesignTokens.metrics[name] == value, "\(name): file \(value), code \(DesignTokens.metrics[name] ?? -1)")
        }
        #expect(Self.tokens.opacities == DesignTokens.opacities)
    }

    @Test func everyTypeStyleMatchesTheFile() {
        let file = Self.tokens.typeStyles
        #expect(
            Set(file.keys) == Set(DesignTokens.typeStyles.keys), "type styles differ between tokens.json and the code")
        for (name, style) in file {
            let code = DesignTokens.typeStyles[name]
            #expect(code?.size == style.size, "\(name) size: file \(style.size), code \(code?.size ?? -1)")
            #expect(code?.semibold == style.semibold, "\(name) weight")
        }
        #expect(Self.tokens.fontFamilies == ["mono", "ui"], "system families only, nothing bundled")
        #expect(DesignTokens.editorFont.isFixedPitch)
        #expect(DesignTokens.lineNumberFont.pointSize == DesignTokens.lineNumberFontSize)
        let font = DesignTokens.terminalFont
        #expect(font.pointSize == DesignTokens.terminalFontSize)
        #expect(font.isFixedPitch)
        // The system monospaced font is SF Mono under its private name.
        #expect(font == NSFont.monospacedSystemFont(ofSize: 12, weight: .regular), "\(font.fontName)")
        #expect(font.fontName.contains("Monospaced") || font.fontName.hasPrefix("SFMono"), "\(font.fontName)")
    }

    /// One colour per token of the highlighter, and one per change kind.
    @Test func syntaxAndFileStatusTokensCoverTheirKinds() {
        #expect(Set(DesignTokens.syntaxColors.map(\.name)).count == SyntaxToken.allCases.count)
        for token in SyntaxToken.allCases {
            #expect(
                DesignTokens.syntaxColor(for: token).name == "syntax" + token.rawValue.prefix(1).uppercased()
                    + token.rawValue.dropFirst())
        }
        let kinds: [GitChange.Kind] = [
            .added, .modified, .deleted, .renamed, .copied, .typeChanged, .untracked, .conflicted,
        ]
        #expect(Set(kinds.map { DesignTokens.fileStatusColor(for: $0).name }).count == 6)
    }

    /// Native controls take the accent through the app's accent colour, in
    /// each appearance.
    @Test func theAccentColorAssetIsTheAccentToken() throws {
        let url = FixturePaths.appDirectory.appending(path: "AIDesk/Assets.xcassets/AccentColor.colorset/Contents.json")
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let colors = try #require(json["colors"] as? [[String: Any]])
        #expect(colors.count == 2, "a light and a dark value")
        for entry in colors {
            let isDark = (entry["appearances"] as? [[String: String]])?.contains { $0["value"] == "dark" } ?? false
            let components = try #require((entry["color"] as? [String: Any])?["components"] as? [String: String])
            func byte(_ key: String) -> Int { Int(components[key]?.dropFirst(2) ?? "", radix: 16) ?? -1 }
            let hex = String(format: "#%02X%02X%02X", byte("red"), byte("green"), byte("blue"))
            #expect(hex == DesignTokens.accent.value(dark: isDark).description, "dark: \(isDark)")
        }
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSAccentColorName") as? String == "AccentColor")
    }

    /// The AppKit colour and the SwiftUI style resolve to the light value in
    /// Aqua and to the dark value in Dark Aqua.
    @Test(arguments: [false, true])
    func tokensResolveThroughTheAppearance(dark: Bool) throws {
        let appearance = try #require(NSAppearance(named: dark ? .darkAqua : .aqua))
        var environment = EnvironmentValues()
        environment.colorScheme = dark ? .dark : .light
        for token in DesignTokens.allColors {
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

    /// Every pair the usage notes name, in both themes, with the code's
    /// values: the same pairs and thresholds as `design/scripts/contrast.py`.
    @Test(arguments: [false, true])
    func everyNamedPairMeetsItsThreshold(dark: Bool) throws {
        let pairs = Self.tokens.contrastPairs
        #expect(pairs.count == 174, "pairs named by the notes: \(pairs.count)")
        let byName = Dictionary(uniqueKeysWithValues: DesignTokens.allColors.map { ($0.name, $0) })
        for pair in pairs {
            let foreground = try #require(byName[pair.foreground], "\(pair.foreground)")
            let ground = try #require(byName[pair.ground], "\(pair.foreground) names \(pair.ground)")
            let ratio = Contrast.ratio(foreground.value(dark: dark), over: ground.value(dark: dark))
            guard !pair.belowOnPurpose else { continue }
            #expect(
                ratio >= pair.minimum - 0.005,
                "\(pair.foreground) on \(pair.ground) (\(pair.kind)): \(String(format: "%.2f", ratio)):1 < \(pair.minimum):1"
            )
        }
    }

    @Test func contrastFormulaGivesKnownValues() {
        #expect(abs(Contrast.ratio(RGBA(hex: "#000000"), RGBA(hex: "#FFFFFF")) - 21) < 0.01)
        #expect(abs(Contrast.ratio(RGBA(hex: "#FFFFFF"), RGBA(hex: "#FFFFFF")) - 1) < 0.01)
        #expect(abs(Contrast.ratio(RGBA(hex: "#191A1C"), RGBA(hex: "#26282C")) - 1.18) < 0.005)
        // Half-transparent black is laid over white first: #7F7F7F, 4.00:1 (as `contrast.py`).
        #expect(abs(Contrast.ratio(RGBA(hex: "#00000080"), over: RGBA(hex: "#FFFFFF")) - 4.00) < 0.01)
    }
}

/// The WCAG 2 contrast ratio of two colours.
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

    /// The ratio of a colour with alpha laid over an opaque ground, rounded
    /// to whole channel values as `contrast.py` does.
    static func ratio(_ foreground: RGBA, over ground: RGBA) -> Double {
        guard foreground.alpha < 1 else { return ratio(foreground, ground) }
        func mix(_ top: Double, _ bottom: Double) -> String {
            let value = (top * 255 * foreground.alpha + bottom * 255 * (1 - foreground.alpha)).rounded()
            return String(format: "%02X", Int(value))
        }
        let laid = RGBA(
            hex: "#" + mix(foreground.red, ground.red) + mix(foreground.green, ground.green)
                + mix(foreground.blue, ground.blue))
        return ratio(laid, ground)
    }
}

/// `design/system/tokens.json` as the build copied it into the test bundle,
/// with the Swift names of its tokens (kebab case → camel case).
struct DesignTokenFile {
    struct ColourRow {
        let name: String
        let light: String
        let dark: String
    }

    struct ContrastPair {
        let foreground: String
        let ground: String
        let kind: String
        let minimum: Double
        let belowOnPurpose: Bool
    }

    let colours: [ColourRow]
    let metrics: [String: CGFloat]
    let opacities: [String: Double]
    let typeStyles: [String: (size: CGFloat, semibold: Bool)]
    let fontFamilies: [String]
    let contrastPairs: [ContrastPair]

    private final class BundleMarker {}

    static func load() -> DesignTokenFile {
        guard let url = Bundle(for: BundleMarker.self).url(forResource: "tokens", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { preconditionFailure("tokens.json is not in the test bundle") }
        return DesignTokenFile(json)
    }

    static func swiftName(_ name: String) -> String {
        let parts = name.split(separator: "-")
        return parts.enumerated().map { $0.offset == 0 ? String($0.element) : $0.element.capitalized }.joined()
    }

    /// `"6px"` → 6.
    static func points(_ value: Any?) -> CGFloat? {
        guard let text = value as? String, text.hasSuffix("px"), let number = Double(text.dropLast(2)) else {
            return nil
        }
        return CGFloat(number)
    }

    /// The thresholds of `contrast.py`.
    static let thresholds: [String: Double] = [
        "text": 4.5, "large text": 3, "mark": 3, "terminal text": 7, "ground": 1.18,
    ]

    init(_ json: [String: Any]) {
        func tokens(_ group: String) -> [[String: Any]] {
            (json[group] as? [String: Any])?["tokens"] as? [[String: Any]] ?? []
        }
        let colourTokens = tokens("color")
        colours = colourTokens.compactMap { token in
            guard let name = token["name"] as? String, let value = token["value"] as? [String: String],
                let light = value["light"], let dark = value["dark"]
            else { return nil }
            return ColourRow(name: Self.swiftName(name), light: light.uppercased(), dark: dark.uppercased())
        }
        var metrics: [String: CGFloat] = [:]
        for group in ["spacing", "radius", "size", "stroke"] {
            for token in tokens(group) {
                guard let name = token["name"] as? String, let value = Self.points(token["value"]) else { continue }
                metrics[Self.swiftName(name)] = value
            }
        }
        self.metrics = metrics
        var opacities: [String: Double] = [:]
        for token in tokens("opacity") {
            guard let name = token["name"] as? String, let value = (token["value"] as? String).flatMap(Double.init)
            else { continue }
            opacities[Self.swiftName(name) + "Opacity"] = value
        }
        self.opacities = opacities
        let type = json["type"] as? [String: Any] ?? [:]
        var styles: [String: (size: CGFloat, semibold: Bool)] = [:]
        for group in type["groups"] as? [[String: Any]] ?? [] {
            for style in group["styles"] as? [[String: Any]] ?? [] {
                guard let name = style["name"] as? String, let size = Self.points(style["fontSize"]) else { continue }
                styles[Self.swiftName(name)] = (size, (style["fontWeight"] as? Int ?? 400) >= 600)
            }
        }
        typeStyles = styles
        fontFamilies = ((type["families"] as? [String: String]) ?? [:]).keys.sorted()
        #expect((type["fonts"] as? [Any])?.isEmpty ?? true, "no bundled font")
        // The sentences of `contrast.py`: "Text on `a`, `b` and `c`." and the like.
        let sentence =
            /(?<kind>Terminal text|Large text|Text|Mark|Ground) on (?<grounds>(?:`[A-Za-z0-9_.-]+`(?:, | and | or |,? and )?)+)(?<rest>[^.]*)\./
        var pairs: [ContrastPair] = []
        for token in colourTokens {
            guard let name = token["name"] as? String, let usage = token["usage"] as? String else { continue }
            for match in usage.matches(of: sentence) {
                let kind = match.output.kind.lowercased()
                let exempt = match.output.rest.contains("below on purpose")
                for ground in match.output.grounds.matches(of: /`([A-Za-z0-9_.-]+)`/) {
                    pairs.append(
                        ContrastPair(
                            foreground: Self.swiftName(name), ground: Self.swiftName(String(ground.output.1)),
                            kind: kind, minimum: Self.thresholds[kind] ?? 99, belowOnPurpose: exempt))
                }
            }
        }
        contrastPairs = pairs
    }
}

/// The tables of `DESIGN-SYSTEM.md`, read from its Markdown.
struct DesignDocument {
    let text: String

    init(_ text: String) {
        self.text = text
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
}
