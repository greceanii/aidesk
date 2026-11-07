import AIDeskCore
import AIDeskSyntax
import AppKit
import SwiftUI

/// The design tokens of AIDesk's design system "Refined Islands" (ADR-012):
/// every value of `design/system/tokens.json`, in a light and a dark theme.
///
/// This file is the only place with the colours, sizes and fonts of the UI;
/// views use these names, never raw or system colours (`Scripts/lint.sh`
/// checks the views). A token's Swift name is its `tokens.json` name in camel
/// case (`text-muted` → `textMuted`, a type style `body` → `bodyFont`).
/// `DesignTokensTests` reads `tokens.json` and compares it with the values
/// here, so a change starts in `tokens.json` and is copied here
/// (`DESIGN-SYSTEM.md`, "The source of values").
enum DesignTokens {
    // MARK: Surfaces

    static let windowBackground = ThemeColor("windowBackground", light: "#E6E8EC", dark: "#27292E")
    static let islandBackground = ThemeColor("islandBackground", light: "#FFFFFF", dark: "#18191C")
    static let insetBackground = ThemeColor("insetBackground", light: "#F5F6F8", dark: "#202226")
    static let separator = ThemeColor("separator", light: "#E6E8EC", dark: "#27292E")
    static let popupBackground = ThemeColor("popupBackground", light: "#FFFFFF", dark: "#232529")
    static let popupBorder = ThemeColor("popupBorder", light: "#D3D6DC", dark: "#3A3D44")
    static let controlBackground = ThemeColor("controlBackground", light: "#FFFFFF", dark: "#18191C")
    static let controlBorder = ThemeColor("controlBorder", light: "#868A93", dark: "#6B6F78")

    // MARK: Text

    static let textPrimary = ThemeColor("textPrimary", light: "#16181C", dark: "#DCDEE3")
    static let textMuted = ThemeColor("textMuted", light: "#50545C", dark: "#A3A7AE")
    static let textSecondary = ThemeColor("textSecondary", light: "#62666E", dark: "#959AA2")
    static let textDisabled = ThemeColor("textDisabled", light: "#A2A5AB", dark: "#5A5D63")
    static let textLink = ThemeColor("textLink", light: "#2459C7", dark: "#7AA6FF")
    static let textError = ThemeColor("textError", light: "#C2343F", dark: "#F07F86")
    static let textWarning = ThemeColor("textWarning", light: "#9A5300", dark: "#E3A350")
    static let textSuccess = ThemeColor("textSuccess", light: "#2A7A49", dark: "#6BC28A")
    static let textOnAccent = ThemeColor("textOnAccent", light: "#FFFFFF", dark: "#FFFFFF")

    // MARK: Accent, selection, interaction

    static let accent = ThemeColor("accent", light: "#2E6BE6", dark: "#3871E1")
    static let selectionActive = ThemeColor("selectionActive", light: "#DCE7FD", dark: "#253A63")
    static let selectionActiveMuted = ThemeColor("selectionActiveMuted", light: "#E8EFFD", dark: "#22355A")
    static let selectionInactive = ThemeColor("selectionInactive", light: "#E6E8EC", dark: "#2E3035")
    static let rowHover = ThemeColor("rowHover", light: "#00000008", dark: "#FFFFFF0F")
    static let hoverBackground = ThemeColor("hoverBackground", light: "#00000012", dark: "#FFFFFF17")
    static let pressedBackground = ThemeColor("pressedBackground", light: "#00000020", dark: "#FFFFFF29")

    // MARK: Tabs

    static let tabSelectedBackground = ThemeColor("tabSelectedBackground", light: "#E8EFFD", dark: "#22355A")
    static let tabSelectedBorder = ThemeColor("tabSelectedBorder", light: "#A9C3F7", dark: "#30508D")
    static let tabSelectedInactiveBackground = ThemeColor(
        "tabSelectedInactiveBackground", light: "#EDEEF1", dark: "#25272B")
    static let tabSelectedInactiveBorder = ThemeColor("tabSelectedInactiveBorder", light: "#D3D6DC", dark: "#3D4047")
    static let tabHoverBackground = ThemeColor("tabHoverBackground", light: "#00000012", dark: "#FFFFFF17")
    static let tabGroupChipText = ThemeColor("tabGroupChipText", light: "#FFFFFF", dark: "#18191C")
    /// An unselected tab's title is `textPrimary` at this opacity (`EditorTabs.unselectedAlpha`).
    static let tabUnselectedTitleOpacity = 0.75

    // MARK: Feedback and statuses

    static let infoBackground = ThemeColor("infoBackground", light: "#EEF3FE", dark: "#1F2E4C")
    static let infoBorder = ThemeColor("infoBorder", light: "#BCD0FA", dark: "#30508D")
    static let warningBackground = ThemeColor("warningBackground", light: "#FFF5E8", dark: "#3D2E1B")
    static let warningBorder = ThemeColor("warningBorder", light: "#F2CD98", dark: "#6A4A20")
    static let errorBackground = ThemeColor("errorBackground", light: "#FFF2F2", dark: "#4A2427")
    static let errorBorder = ThemeColor("errorBorder", light: "#F5C2C5", dark: "#7A3A40")
    static let successBackground = ThemeColor("successBackground", light: "#F2F9F4", dark: "#1E3527")
    static let successBorder = ThemeColor("successBorder", light: "#B7DBC2", dark: "#2C5A3D")
    static let statusBrand = ThemeColor("statusBrand", light: "#2E6BE6", dark: "#4C84F5")
    static let statusWarning = ThemeColor("statusWarning", light: "#C26A06", dark: "#D98E2B")
    static let statusError = ThemeColor("statusError", light: "#D23F4A", dark: "#E5656E")
    static let statusSuccess = ThemeColor("statusSuccess", light: "#2F8A55", dark: "#4FAE72")
    static let statusNeutral = ThemeColor("statusNeutral", light: "#7C8088", dark: "#7D818A")

    /// The UI colour tokens (surfaces to statuses).
    static let colors: [ThemeColor] = [
        windowBackground, islandBackground, insetBackground, separator, popupBackground, popupBorder,
        controlBackground, controlBorder,
        textPrimary, textMuted, textSecondary, textDisabled, textLink, textError, textWarning, textSuccess,
        textOnAccent,
        accent, selectionActive, selectionActiveMuted, selectionInactive, rowHover, hoverBackground,
        pressedBackground,
        tabSelectedBackground, tabSelectedBorder, tabSelectedInactiveBackground, tabSelectedInactiveBorder,
        tabHoverBackground, tabGroupChipText,
        infoBackground, infoBorder, warningBackground, warningBorder, errorBackground, errorBorder,
        successBackground, successBorder, statusBrand, statusWarning, statusError, statusSuccess, statusNeutral,
    ]

    // MARK: Marks

    /// The eight mark colours (phase 11): a repository's square, a project's
    /// colour. Never the only sign; the name is beside it.
    static let mark1 = ThemeColor("mark1", light: "#D9434B", dark: "#F0646B")
    static let mark2 = ThemeColor("mark2", light: "#C8601A", dark: "#EE8A45")
    static let mark3 = ThemeColor("mark3", light: "#9C7400", dark: "#D9B341")
    static let mark4 = ThemeColor("mark4", light: "#2F8F55", dark: "#55BE7C")
    static let mark5 = ThemeColor("mark5", light: "#0E8C93", dark: "#3CC2C2")
    static let mark6 = ThemeColor("mark6", light: "#3369DB", dark: "#6A98F7")
    static let mark7 = ThemeColor("mark7", light: "#7550D6", dark: "#A58BF5")
    static let mark8 = ThemeColor("mark8", light: "#C93C93", dark: "#E874BA")
    static let markColors: [ThemeColor] = [mark1, mark2, mark3, mark4, mark5, mark6, mark7, mark8]

    /// The mark colour of a number (a repository's place in its project);
    /// after the eighth the colours repeat.
    static func markColor(_ index: Int) -> ThemeColor { markColors[((index % 8) + 8) % 8] }

    /// A file's symbol in the colour of its type (phase 11, P4.A, as the
    /// IDE's file icons); other files `textMuted`. The name beside it
    /// tells the type.
    static func fileTypeColor(of name: String) -> ThemeColor {
        switch (name.lowercased() as NSString).pathExtension {
        case "php", "phtml": mark7
        case "js", "mjs", "cjs", "jsx": mark3
        case "ts", "tsx", "md", "markdown", "py": mark6
        case "json", "swift", "html", "htm", "rs": mark2
        case "css", "scss", "sass", "less": mark8
        case "sh", "zsh", "bash", "xml", "yml", "yaml", "toml", "go": mark5
        case "vue", "svelte": mark4
        case "rb": mark1
        default: textMuted
        }
    }

    // MARK: Terminal palette

    static let terminalBackground = ThemeColor("terminalBackground", light: "#FFFFFF", dark: "#18191C")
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

    static let editorBackground = ThemeColor("editorBackground", light: "#FFFFFF", dark: "#18191C")
    static let editorForeground = ThemeColor("editorForeground", light: "#080808", dark: "#BCBEC4")
    static let editorCaret = ThemeColor("editorCaret", light: "#000000", dark: "#CED0D6")
    static let editorCaretRow = ThemeColor("editorCaretRow", light: "#F5F8FE", dark: "#1F2024")
    static let editorSelection = ThemeColor("editorSelection", light: "#A6D2FF", dark: "#214283")
    static let editorLineNumber = ThemeColor("editorLineNumber", light: "#AEB3C2", dark: "#4B5059")
    static let editorLineNumberCurrent = ThemeColor("editorLineNumberCurrent", light: "#767A8A", dark: "#A1A3AB")

    // Search (phase 21, F33): every match, the current one and its border.
    static let searchMatch = ThemeColor("searchMatch", light: "#FCEBA4", dark: "#2B4430")
    static let searchMatchCurrent = ThemeColor("searchMatchCurrent", light: "#F9D669", dark: "#33553A")
    static let searchMatchBorder = ThemeColor("searchMatchBorder", light: "#9C7400", dark: "#7FBF86")

    static let editorColors: [ThemeColor] = [
        editorBackground, editorForeground, editorCaret, editorCaretRow, editorSelection, editorLineNumber,
        editorLineNumberCurrent, searchMatch, searchMatchCurrent, searchMatchBorder,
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

    /// The colour of each syntax token (`DESIGN-SYSTEM.md`, "Editor, syntax, diff and file status").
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
    static let fileStatusDeleted = ThemeColor("fileStatusDeleted", light: "#6C707E", dark: "#878B93")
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

    /// Body text: names, rows, buttons, the tab title (SF Pro).
    static let bodyFontSize: CGFloat = 13
    static let bodyFont = Font.system(size: bodyFontSize)
    /// The project name in the top bar and popups; a pane header's title.
    static let bodyStrongFontSize: CGFloat = 13
    static let bodyStrongFont = Font.system(size: bodyStrongFontSize, weight: .semibold)
    /// Secondary rows: paths, counts, times, the status bar, chips, banners' facts.
    static let secondaryFontSize: CGFloat = 11
    static let secondaryFont = Font.system(size: secondaryFontSize)
    /// The same for AppKit text (the About panel's credits).
    static var secondaryNSFont: NSFont { NSFont.systemFont(ofSize: secondaryFontSize) }
    /// Section headers of the sidebar, group headers, the attention badge's count.
    static let secondaryStrongFontSize: CGFloat = 11
    static let secondaryStrongFont = Font.system(size: secondaryStrongFontSize, weight: .semibold)
    /// The title of an empty window or sheet.
    static let emptyTitleFontSize: CGFloat = 15
    static let emptyTitleFont = Font.system(size: emptyTitleFontSize)
    /// The chevron that folds a group or a tree folder.
    static let disclosureFontSize: CGFloat = 9
    static let disclosureFont = Font.system(size: disclosureFontSize, weight: .semibold)
    /// The terminal's default size (SF Mono); the size itself is the user's
    /// setting, from `terminalFontSizeMin` to `terminalFontSizeMax`.
    static let terminalFontSize: CGFloat = 12
    static var terminalFont: NSFont { terminalFont(size: terminalFontSize) }
    static func terminalFont(size: CGFloat) -> NSFont { NSFont.monospacedSystemFont(ofSize: size, weight: .regular) }
    /// The editor's and the diff's text (SF Mono).
    static let editorFontSize: CGFloat = 13
    static var editorFont: NSFont { NSFont.monospacedSystemFont(ofSize: editorFontSize, weight: .regular) }
    /// Editor and diff line numbers.
    static let lineNumberFontSize: CGFloat = 11
    static var lineNumberFont: NSFont { NSFont.monospacedSystemFont(ofSize: lineNumberFontSize, weight: .regular) }
    /// The % of a usage tile.
    static let usageFigureFontSize: CGFloat = 20
    static let usageFigureFont = Font.system(size: usageFigureFontSize, weight: .semibold).monospacedDigit()
    /// The side panel's values: paths, PATH, versions, times.
    static let factFontSize: CGFloat = 12
    static let factFont = Font.system(size: factFontSize, design: .monospaced)
    /// A change row's status letter.
    static let markFontSize: CGFloat = 11
    static let markFont = Font.system(size: markFontSize, design: .monospaced)
    /// The shell's "$" beside the agents' logos (phase 21, F36).
    static let shellMarkFontSize: CGFloat = 15
    static let shellMarkFont = Font.system(size: shellMarkFontSize, design: .monospaced)
    /// The Markdown preview's headings (phase 21, F32); levels 4 to 6 are `bodyStrongFont`.
    static let markdownH1FontSize: CGFloat = 22
    static let markdownH1Font = Font.system(size: markdownH1FontSize, weight: .semibold)
    static let markdownH2FontSize: CGFloat = 17
    static let markdownH2Font = Font.system(size: markdownH2FontSize, weight: .semibold)
    static let markdownH3FontSize: CGFloat = 14
    static let markdownH3Font = Font.system(size: markdownH3FontSize, weight: .semibold)
    /// The symbol of an empty window, at `emptyStateIcon`.
    static let emptyStateIconFont = Font.system(size: emptyStateIcon)

    /// Every type style of `tokens.json`: its size, and whether it is semibold.
    static let typeStyles: [String: (size: CGFloat, semibold: Bool)] = [
        "body": (bodyFontSize, false), "bodyStrong": (bodyStrongFontSize, true),
        "secondary": (secondaryFontSize, false), "secondaryStrong": (secondaryStrongFontSize, true),
        "emptyTitle": (emptyTitleFontSize, false), "disclosure": (disclosureFontSize, true),
        "terminal": (terminalFontSize, false), "editor": (editorFontSize, false),
        "lineNumber": (lineNumberFontSize, false), "fact": (factFontSize, false), "mark": (markFontSize, false),
        "shellMark": (shellMarkFontSize, false), "usageFigure": (usageFigureFontSize, true),
        "markdownH1": (markdownH1FontSize, true), "markdownH2": (markdownH2FontSize, true),
        "markdownH3": (markdownH3FontSize, true),
    ]

    // MARK: Spacing

    static let space2: CGFloat = 2
    static let space4: CGFloat = 4
    static let space6: CGFloat = 6
    static let space8: CGFloat = 8
    static let space10: CGFloat = 10
    static let space12: CGFloat = 12
    static let space16: CGFloat = 16
    static let space20: CGFloat = 20
    /// Between islands and between an island and the window edge; the gap is the resize handle.
    static let islandGap: CGFloat = 6
    /// Between two tabs.
    static let tabSpacing: CGFloat = 4
    /// A row's selection and hover are inset this much from the island's edge.
    static let rowSelectionInset: CGFloat = 4
    /// The indent of one tree level.
    static let treeIndent: CGFloat = 14

    // MARK: Radius

    static let islandRadius: CGFloat = 10
    static let popupRadius: CGFloat = 10
    static let tabRadius: CGFloat = 6
    static let controlRadius: CGFloat = 4
    static let rowSelectionRadius: CGFloat = 4

    // MARK: Size

    static let topBarHeight: CGFloat = 40
    static let statusBarHeight: CGFloat = 24
    static let tabHeight: CGFloat = 28
    static let tabRowHeight: CGFloat = 36
    /// The height of a one-line list row; a row with a second line grows with it.
    static let rowHeight: CGFloat = 24
    /// A pane header; the editor's path bar.
    static let barHeight: CGFloat = 30
    static let iconButtonSize: CGFloat = 22
    /// The Claude Code and Codex logos of a session tab (phase 21, F36).
    static let agentLogoSize: CGFloat = 14
    static let statusDotSize: CGFloat = 7
    /// The dot's room and its unread ring's diameter.
    static let statusDotFrame: CGFloat = 13
    static let badgeMinWidth: CGFloat = 18
    static let badgeHeight: CGFloat = 16
    static let emptyStateIcon: CGFloat = 40
    /// The left column's default width.
    static let sidebarWidth: CGFloat = 240
    /// The Attention island's default height, under the projects island.
    static let attentionIslandHeight: CGFloat = 200
    /// The Usage island's default height, under the side panel.
    static let usageIslandHeight: CGFloat = 320
    /// The bar of a usage tile.
    static let usageBarHeight: CGFloat = 6
    static let sidePanelWidth: CGFloat = 260
    static let windowMinWidth: CGFloat = 1000
    static let windowMinHeight: CGFloat = 680
    static let terminalFontSizeMin: CGFloat = 10
    static let terminalFontSizeMax: CGFloat = 20

    // MARK: Stroke

    /// Separators, banner, chip, popup and tab borders.
    static let strokeHairline: CGFloat = 1
    /// The focused pane's accent line.
    static let strokeFocus: CGFloat = 2
    /// The ring of a state dot the process alone reports.
    static let strokeRing: CGFloat = 1.2
    /// The outer ring of a session that needs the user.
    static let strokeAttention: CGFloat = 1.5

    /// Every spacing, radius, size and stroke token of `tokens.json`, in points.
    static let metrics: [String: CGFloat] = [
        "space2": space2, "space4": space4, "space6": space6, "space8": space8, "space10": space10,
        "space12": space12, "space16": space16, "space20": space20, "islandGap": islandGap,
        "tabSpacing": tabSpacing, "rowSelectionInset": rowSelectionInset, "treeIndent": treeIndent,
        "islandRadius": islandRadius, "popupRadius": popupRadius, "tabRadius": tabRadius,
        "controlRadius": controlRadius, "rowSelectionRadius": rowSelectionRadius,
        "topBarHeight": topBarHeight, "statusBarHeight": statusBarHeight, "tabHeight": tabHeight,
        "tabRowHeight": tabRowHeight, "rowHeight": rowHeight, "barHeight": barHeight,
        "iconButtonSize": iconButtonSize, "agentLogoSize": agentLogoSize,
        "statusDotSize": statusDotSize, "statusDotFrame": statusDotFrame,
        "badgeMinWidth": badgeMinWidth, "badgeHeight": badgeHeight, "emptyStateIcon": emptyStateIcon,
        "sidebarWidth": sidebarWidth, "attentionIslandHeight": attentionIslandHeight,
        "usageIslandHeight": usageIslandHeight, "usageBarHeight": usageBarHeight,
        "sidePanelWidth": sidePanelWidth, "windowMinWidth": windowMinWidth, "windowMinHeight": windowMinHeight,
        "terminalFontSizeMin": terminalFontSizeMin, "terminalFontSizeMax": terminalFontSizeMax,
        "strokeHairline": strokeHairline, "strokeFocus": strokeFocus, "strokeRing": strokeRing,
        "strokeAttention": strokeAttention,
    ]

    /// Every opacity token of `tokens.json`.
    static let opacities: [String: Double] = ["tabUnselectedTitleOpacity": tabUnselectedTitleOpacity]

    /// Every colour token, for the test against `tokens.json`.
    static var allColors: [ThemeColor] {
        colors + markColors + terminalColors + ansi + editorColors + syntaxColors + diffColors
            + fileStatusColors
    }
}

/// A colour token: a light and a dark value, written as in
/// `tokens.json` (`#RRGGBB` or `#RRGGBBAA`, sRGB).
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

    /// Written as in `tokens.json`: the alpha only when it is not 1.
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
