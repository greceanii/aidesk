import AIDeskCore
import AIDeskSyntax
import AppKit
import SwiftUI

/// The design tokens of `DESIGN-SYSTEM.md`: the Islands look of the JetBrains
/// IDEs in a light and a dark theme (ADR-010).
///
/// This file is the only place with the colours, sizes and fonts that the
/// document covers; views use these names, never raw or system colours
/// (`Scripts/lint.sh` checks the shell views). `DesignTokensTests` reads the
/// tables of the document and compares them with the values here, so a change
/// starts in the document and is copied here. The Swift names are the token
/// names of the document.
enum DesignTokens {
    // MARK: Surfaces

    static let windowBackground = ThemeColor("windowBackground", light: "#E9EAEE", dark: "#26282C")
    static let islandBackground = ThemeColor("islandBackground", light: "#FFFFFF", dark: "#191A1C")
    static let insetBackground = ThemeColor("insetBackground", light: "#F7F8F9", dark: "#212326")
    static let separator = ThemeColor("separator", light: "#E9EAEE", dark: "#26282C")
    static let popupBackground = ThemeColor("popupBackground", light: "#FFFFFF", dark: "#26282C")
    static let popupBorder = ThemeColor("popupBorder", light: "#D1D3D9", dark: "#33353B")
    static let controlBackground = ThemeColor("controlBackground", light: "#FFFFFF", dark: "#191A1C")
    static let controlBorder = ThemeColor("controlBorder", light: "#D1D3D9", dark: "#40434A")

    // MARK: Text

    static let textPrimary = ThemeColor("textPrimary", light: "#000000", dark: "#D1D3D9")
    static let textMuted = ThemeColor("textMuted", light: "#5F6269", dark: "#9FA2A8")
    static let textSecondary = ThemeColor("textSecondary", light: "#73767C", dark: "#73767C")
    static let textDisabled = ThemeColor("textDisabled", light: "#9FA2A8", dark: "#4C4F56")
    static let textLink = ThemeColor("textLink", light: "#2F5EB9", dark: "#71A1FE")
    static let textError = ThemeColor("textError", light: "#C54E58", dark: "#F57E84")
    static let textWarning = ThemeColor("textWarning", light: "#A56906", dark: "#D59637")
    static let textSuccess = ThemeColor("textSuccess", light: "#338555", dark: "#6DB083")
    static let textOnAccent = ThemeColor("textOnAccent", light: "#FFFFFF", dark: "#FFFFFF")

    // MARK: Accent, selection, interaction

    static let accent = ThemeColor("accent", light: "#3871E1", dark: "#3871E1")
    static let selectionActive = ThemeColor("selectionActive", light: "#D0DFFE", dark: "#2A4371")
    static let selectionActiveMuted = ThemeColor("selectionActiveMuted", light: "#E3EBFE", dark: "#233558")
    static let selectionInactive = ThemeColor("selectionInactive", light: "#E9EAEE", dark: "#33353B")
    static let rowHover = ThemeColor("rowHover", light: "#00000008", dark: "#FFFFFF10")
    static let hoverBackground = ThemeColor("hoverBackground", light: "#00000012", dark: "#FFFFFF17")
    static let pressedBackground = ThemeColor("pressedBackground", light: "#00000020", dark: "#FFFFFF29")

    // MARK: Tabs

    static let tabSelectedBackground = ThemeColor("tabSelectedBackground", light: "#E3EBFE", dark: "#233558")
    static let tabSelectedBorder = ThemeColor("tabSelectedBorder", light: "#A7C5FF", dark: "#2E4D89")
    static let tabSelectedInactiveBackground = ThemeColor(
        "tabSelectedInactiveBackground", light: "#E9EAEE", dark: "#26282C")
    static let tabSelectedInactiveBorder = ThemeColor("tabSelectedInactiveBorder", light: "#D1D3D9", dark: "#40434A")
    static let tabHoverBackground = ThemeColor("tabHoverBackground", light: "#00000012", dark: "#FFFFFF17")
    /// An unselected tab's title is `textPrimary` at this opacity (`EditorTabs.unselectedAlpha`).
    static let unselectedTabTitleOpacity = 0.75

    // MARK: Feedback and statuses

    static let infoBackground = ThemeColor("infoBackground", light: "#F7F8FF", dark: "#233558")
    static let infoBorder = ThemeColor("infoBorder", light: "#BDD3FF", dark: "#2E4D89")
    static let warningBackground = ThemeColor("warningBackground", light: "#FFF6E9", dark: "#44321D")
    static let warningBorder = ThemeColor("warningBorder", light: "#F4CD9A", dark: "#694820")
    static let errorBackground = ThemeColor("errorBackground", light: "#FFF6F5", dark: "#56272B")
    static let errorBorder = ThemeColor("errorBorder", light: "#FFC4C5", dark: "#80383E")
    static let successBackground = ThemeColor("successBackground", light: "#F5FAF3", dark: "#203B2A")
    static let successBorder = ThemeColor("successBorder", light: "#BBDBC2", dark: "#29583C")
    static let statusBrand = ThemeColor("statusBrand", light: "#3871E1", dark: "#3871E1")
    static let statusWarning = ThemeColor("statusWarning", light: "#C28013", dark: "#A56906")
    static let statusError = ThemeColor("statusError", light: "#E4656E", dark: "#C54E58")
    static let statusSuccess = ThemeColor("statusSuccess", light: "#4E9D6C", dark: "#338555")
    static let statusNeutral = ThemeColor("statusNeutral", light: "#8B8E94", dark: "#73767C")

    /// Every colour token of the four UI tables, for the document test.
    static let colors: [ThemeColor] = [
        windowBackground, islandBackground, insetBackground, separator, popupBackground, popupBorder,
        controlBackground, controlBorder,
        textPrimary, textMuted, textSecondary, textDisabled, textLink, textError, textWarning, textSuccess,
        textOnAccent,
        accent, selectionActive, selectionActiveMuted, selectionInactive, rowHover, hoverBackground,
        pressedBackground,
        tabSelectedBackground, tabSelectedBorder, tabSelectedInactiveBackground, tabSelectedInactiveBorder,
        tabHoverBackground,
        infoBackground, infoBorder, warningBackground, warningBorder, errorBackground, errorBorder,
        successBackground, successBorder, statusBrand, statusWarning, statusError, statusSuccess, statusNeutral,
    ]

    // MARK: Terminal palette

    static let terminalBackground = ThemeColor("terminalBackground", light: "#FFFFFF", dark: "#191A1C")
    static let terminalForeground = ThemeColor("terminalForeground", light: "#000000", dark: "#BCBEC4")
    static let terminalCursor = ThemeColor("terminalCursor", light: "#000000", dark: "#CED0D6")
    static let terminalSelection = ThemeColor("terminalSelection", light: "#A6D2FF", dark: "#214283")

    static let terminalColors: [ThemeColor] = [
        terminalBackground, terminalForeground, terminalCursor, terminalSelection,
    ]

    /// ANSI colours 0–15 of the IDE's Reworked terminal (`BLOCK_TERMINAL_*`).
    static let ansi: [ThemeColor] = [
        ThemeColor("ansi0", light: "#000000", dark: "#000000"),
        ThemeColor("ansi1", light: "#C93645", dark: "#F27481"),
        ThemeColor("ansi2", light: "#357D1F", dark: "#6BCC62"),
        ThemeColor("ansi3", light: "#B2A400", dark: "#E0CE70"),
        ThemeColor("ansi4", light: "#225CD6", dark: "#5594FA"),
        ThemeColor("ansi5", light: "#6E32E5", dark: "#C092FA"),
        ThemeColor("ansi6", light: "#007A80", dark: "#47CCBD"),
        ThemeColor("ansi7", light: "#BEC0C5", dark: "#CED0D6"),
        ThemeColor("ansi8", light: "#6C707E", dark: "#4E5157"),
        ThemeColor("ansi9", light: "#FF5462", dark: "#FF6B7A"),
        ThemeColor("ansi10", light: "#3DCC3D", dark: "#67FF59"),
        ThemeColor("ansi11", light: "#D4BB00", dark: "#FFEC1A"),
        ThemeColor("ansi12", light: "#009DFF", dark: "#3399FF"),
        ThemeColor("ansi13", light: "#D659FF", dark: "#D970FF"),
        ThemeColor("ansi14", light: "#31C4B3", dark: "#40FFE9"),
        ThemeColor("ansi15", light: "#D2D4D9", dark: "#FFFFFF"),
    ]

    // MARK: Editor and syntax (phase 06)

    static let editorBackground = ThemeColor("editorBackground", light: "#FFFFFF", dark: "#191A1C")
    static let editorForeground = ThemeColor("editorForeground", light: "#080808", dark: "#BCBEC4")
    static let editorCaret = ThemeColor("editorCaret", light: "#000000", dark: "#CED0D6")
    static let editorCaretRow = ThemeColor("editorCaretRow", light: "#F5F8FE", dark: "#1F2024")
    static let editorSelection = ThemeColor("editorSelection", light: "#A6D2FF", dark: "#214283")
    static let editorLineNumber = ThemeColor("editorLineNumber", light: "#AEB3C2", dark: "#4B5059")
    static let editorLineNumberCurrent = ThemeColor("editorLineNumberCurrent", light: "#767A8A", dark: "#A1A3AB")

    static let editorColors: [ThemeColor] = [
        editorBackground, editorForeground, editorCaret, editorCaretRow, editorSelection, editorLineNumber,
        editorLineNumberCurrent,
    ]

    static let syntaxKeyword = ThemeColor("syntaxKeyword", light: "#0033B3", dark: "#CF8E6D")
    static let syntaxString = ThemeColor("syntaxString", light: "#067D17", dark: "#6AAB73")
    static let syntaxEscape = ThemeColor("syntaxEscape", light: "#0037A6", dark: "#CF8E6D")
    static let syntaxNumber = ThemeColor("syntaxNumber", light: "#1750EB", dark: "#2AACB8")
    static let syntaxComment = ThemeColor("syntaxComment", light: "#8C8C8C", dark: "#7A7E85")
    static let syntaxDocComment = ThemeColor("syntaxDocComment", light: "#8C8C8C", dark: "#5F826B")
    static let syntaxFunction = ThemeColor("syntaxFunction", light: "#00627A", dark: "#56A8F5")
    static let syntaxConstant = ThemeColor("syntaxConstant", light: "#871094", dark: "#C77DBB")
    static let syntaxProperty = ThemeColor("syntaxProperty", light: "#871094", dark: "#C77DBB")
    static let syntaxMetadata = ThemeColor("syntaxMetadata", light: "#9E880D", dark: "#B3AE60")
    static let syntaxTag = ThemeColor("syntaxTag", light: "#0033B3", dark: "#D5B778")
    static let syntaxAttribute = ThemeColor("syntaxAttribute", light: "#174AD4", dark: "#BCBEC4")
    static let syntaxEntity = ThemeColor("syntaxEntity", light: "#174BE6", dark: "#56A8F5")
    static let syntaxHeading = ThemeColor("syntaxHeading", light: "#871094", dark: "#C77DBB")
    static let syntaxLink = ThemeColor("syntaxLink", light: "#006DCC", dark: "#56A8F5")

    /// The colour of each syntax token (`DESIGN-SYSTEM.md`, "Editor and syntax").
    static func syntaxColor(for token: SyntaxToken) -> ThemeColor {
        switch token {
        case .keyword: syntaxKeyword
        case .string: syntaxString
        case .escape: syntaxEscape
        case .number: syntaxNumber
        case .comment: syntaxComment
        case .docComment: syntaxDocComment
        case .function: syntaxFunction
        case .constant: syntaxConstant
        case .property: syntaxProperty
        case .metadata: syntaxMetadata
        case .tag: syntaxTag
        case .attribute: syntaxAttribute
        case .entity: syntaxEntity
        case .heading: syntaxHeading
        case .link: syntaxLink
        }
    }

    static var syntaxColors: [ThemeColor] { SyntaxToken.allCases.map(syntaxColor) }

    // MARK: Git changes and diff (phase 07)

    static let diffInsertedBackground = ThemeColor("diffInsertedBackground", light: "#BEE6BE", dark: "#294436")
    static let diffDeletedBackground = ThemeColor("diffDeletedBackground", light: "#D6D6D6", dark: "#484A4A")
    static let diffModifiedBackground = ThemeColor("diffModifiedBackground", light: "#C2D8F2", dark: "#385570")
    static let diffSeparatorBackground = ThemeColor("diffSeparatorBackground", light: "#E4E6EB", dark: "#2B2D30")
    static let fileStatusAdded = ThemeColor("fileStatusAdded", light: "#067D17", dark: "#73BD79")
    static let fileStatusModified = ThemeColor("fileStatusModified", light: "#0033B3", dark: "#70AEFF")
    static let fileStatusDeleted = ThemeColor("fileStatusDeleted", light: "#6C707E", dark: "#6F737A")
    static let fileStatusRenamed = ThemeColor("fileStatusRenamed", light: "#0033B3", dark: "#70AEFF")
    static let fileStatusUntracked = ThemeColor("fileStatusUntracked", light: "#B23247", dark: "#E88F89")
    static let fileStatusConflict = ThemeColor("fileStatusConflict", light: "#DE1B2E", dark: "#DE6A66")

    static let diffColors: [ThemeColor] = [
        diffInsertedBackground, diffDeletedBackground, diffModifiedBackground, diffSeparatorBackground,
    ]
    static let fileStatusColors: [ThemeColor] = [
        fileStatusAdded, fileStatusModified, fileStatusDeleted, fileStatusRenamed, fileStatusUntracked,
        fileStatusConflict,
    ]

    /// The colour of a file's name and status letter in the Changes list.
    static func fileStatusColor(for kind: GitChange.Kind) -> ThemeColor {
        switch kind {
        case .added, .copied: fileStatusAdded
        case .modified, .typeChanged: fileStatusModified
        case .deleted: fileStatusDeleted
        case .renamed: fileStatusRenamed
        case .untracked: fileStatusUntracked
        case .conflicted: fileStatusConflict
        }
    }

    // MARK: Typography

    /// Body text: the system font, as the IDE uses on macOS.
    static let bodyFontSize: CGFloat = 13
    /// Secondary rows: paths, counts, times.
    static let secondaryFontSize: CGFloat = 11
    static let terminalFontSize: CGFloat = 13
    static let bodyFont = Font.system(size: bodyFontSize)
    static let secondaryFont = Font.system(size: secondaryFontSize)
    /// The project name in the top bar.
    static let projectNameFont = Font.system(size: bodyFontSize, weight: .semibold)
    /// The empty window (no project yet): its title and its icon.
    static let emptyStateTitleFontSize: CGFloat = 15
    static let emptyStateIconSize: CGFloat = 40
    static let emptyStateTitleFont = Font.system(size: emptyStateTitleFontSize)
    static let emptyStateIconFont = Font.system(size: emptyStateIconSize)
    /// The chevron that folds a group of the project list.
    static let disclosureFontSize: CGFloat = 9
    static let disclosureFont = Font.system(size: disclosureFontSize, weight: .semibold)
    /// The agent mark of a tab ("$", "C"), in SF Mono.
    static let markFont = Font.system(size: secondaryFontSize, design: .monospaced)
    /// The side panel's values (paths, PATH, versions), in SF Mono.
    static let factFontSize: CGFloat = 12
    static let factFont = Font.system(size: factFontSize, design: .monospaced)
    /// SF Mono, the system monospaced font.
    static var terminalFont: NSFont { NSFont.monospacedSystemFont(ofSize: terminalFontSize, weight: .regular) }
    /// The editor's text (phase 06): the terminal's font.
    static let editorFontSize: CGFloat = 13
    static var editorFont: NSFont { NSFont.monospacedSystemFont(ofSize: editorFontSize, weight: .regular) }
    /// The editor's line numbers, in SF Mono at the secondary size.
    static var lineNumberFont: NSFont { NSFont.monospacedSystemFont(ofSize: secondaryFontSize, weight: .regular) }

    // MARK: Geometry

    static let islandRadius: CGFloat = 10
    static let islandGap: CGFloat = 5
    static let controlRadius: CGFloat = 4
    static let tabHeight: CGFloat = 28
    static let tabRadius: CGFloat = 6
    /// On each side of a tab.
    static let tabSpacing: CGFloat = 4
    static let tabRowHeight: CGFloat = 36
    /// The height of a one-line list row; a row with a second line grows with it.
    static let rowHeight: CGFloat = 24
    static let rowSelectionRadius: CGFloat = 4
    /// The selection of a row is inset this much from the island's edge.
    static let rowSelectionInset: CGFloat = 4
    static let popupRadius: CGFloat = 10
    static let topBarHeight: CGFloat = 40
    static let statusBarHeight: CGFloat = 24
}

/// A colour token: a light and a dark value, written as in
/// `DESIGN-SYSTEM.md` (`#RRGGBB` or `#RRGGBBAA`, sRGB).
///
/// In SwiftUI it is a shape style that picks its value from the colour scheme
/// of the view that draws it, so a theme switch needs no view change:
/// `.foregroundStyle(DesignTokens.textMuted)`. AppKit code uses `nsColor`,
/// which resolves through the appearance of whatever draws it.
struct ThemeColor: ShapeStyle {
    let name: String
    let light: RGBA
    let dark: RGBA
    /// A dynamic colour for AppKit: the window background, layers.
    let nsColor: NSColor

    init(_ name: String, light: String, dark: String) {
        self.name = name
        let light = RGBA(hex: light)
        let dark = RGBA(hex: dark)
        self.light = light
        self.dark = dark
        nsColor = NSColor(name: name) { appearance in
            appearance.isDark ? dark.nsColor : light.nsColor
        }
    }

    func value(dark isDark: Bool) -> RGBA {
        isDark ? dark : light
    }

    /// The SwiftUI colour; it resolves like `nsColor`.
    var color: Color { Color(nsColor: nsColor) }

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        value(dark: environment.colorScheme == .dark).resolved
    }
}

/// A colour in sRGB with components from 0 to 1.
struct RGBA: Equatable, Sendable, CustomStringConvertible {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    /// `#RRGGBB` or `#RRGGBBAA`; anything else is a mistake in this file.
    init(hex: String) {
        let digits = hex.dropFirst()
        guard hex.hasPrefix("#"), digits.count == 6 || digits.count == 8, let value = UInt32(digits, radix: 16)
        else { preconditionFailure("not a colour: \(hex)") }
        let rgba = digits.count == 6 ? value << 8 | 0xFF : value
        red = Double(rgba >> 24 & 0xFF) / 255
        green = Double(rgba >> 16 & 0xFF) / 255
        blue = Double(rgba >> 8 & 0xFF) / 255
        alpha = Double(rgba & 0xFF) / 255
    }

    /// Written as in `DESIGN-SYSTEM.md`: the alpha only when it is not 1.
    var description: String {
        let components = alpha == 1 ? [red, green, blue] : [red, green, blue, alpha]
        return "#" + components.map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
    }

    var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }

    var resolved: Color.Resolved {
        Color.Resolved(
            colorSpace: .sRGB, red: Float(red), green: Float(green), blue: Float(blue), opacity: Float(alpha))
    }
}

extension NSAppearance {
    /// Dark Aqua and its variants; everything else uses the light values.
    var isDark: Bool {
        bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}
