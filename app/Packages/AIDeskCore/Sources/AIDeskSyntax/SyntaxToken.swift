import Foundation

/// The kinds of highlighted text (06.11). Each is one colour of the syntax
/// table of `DESIGN-SYSTEM.md`, taken from the IDE key named here; text
/// without a kind is drawn in the editor's text colour.
///
/// Only kinds whose colour differs from the text in at least one theme
/// exist: the IDE draws function calls, class references, variables and
/// parameters in the text colour, so they have no kind.
public enum SyntaxToken: String, CaseIterable, Hashable, Sendable {
    /// `DEFAULT_KEYWORD`; also YAML keys (`YAML_SCALAR_KEY`), Markdown
    /// markers (`MARKDOWN_HEADER_MARKER` and the like), `true` / `false` /
    /// `null` and built-in types.
    case keyword
    /// `DEFAULT_STRING`.
    case string
    /// `DEFAULT_VALID_STRING_ESCAPE`.
    case escape
    /// `DEFAULT_NUMBER`.
    case number
    /// `DEFAULT_LINE_COMMENT` and `DEFAULT_BLOCK_COMMENT` (the same colour).
    case comment
    /// `DEFAULT_DOC_COMMENT`: `/** … */`, `///`, and YAML comments (`YAML_COMMENT`).
    case docComment
    /// `DEFAULT_FUNCTION_DECLARATION`: the name where a function or method is declared.
    case function
    /// `DEFAULT_CONSTANT`.
    case constant
    /// `DEFAULT_INSTANCE_FIELD`: properties, fields, JSON keys (`JSON.PROPERTY_KEY`).
    case property
    /// `DEFAULT_METADATA`: Swift attributes.
    case metadata
    /// `HTML_TAG_NAME`.
    case tag
    /// `HTML_ATTRIBUTE_NAME`.
    case attribute
    /// `HTML_ENTITY_REFERENCE`.
    case entity
    /// `MARKDOWN_HEADER_LEVEL_1` (every level).
    case heading
    /// `MARKDOWN_LINK_TEXT`.
    case link
}

/// A highlighted range of a text: UTF-16 offsets, as `NSString` and the
/// text view count them.
public struct SyntaxSpan: Hashable, Sendable {
    public let range: NSRange
    public let token: SyntaxToken

    public init(range: NSRange, token: SyntaxToken) {
        self.range = range
        self.token = token
    }
}

/// From a tree-sitter capture name ("keyword.function", "string.special.key")
/// to a token (06.11). The grammars' own queries name what they capture; this
/// table decides which IDE colour that is. Nil means the text colour.
enum CaptureMapping {
    /// Node types that declare the function named by their child: only
    /// there is a `@function` capture a declaration.
    static let declarations: Set<String> = [
        "function_definition", "method_declaration", "function_declaration", "method_definition",
        "generator_function_declaration", "function_signature", "method_signature", "abstract_method_signature",
        "protocol_function_declaration", "function_expression",
    ]

    static func token(
        for capture: String, language: SyntaxLanguage, isDeclaration: () -> Bool, text: () -> String
    ) -> SyntaxToken? {
        if let override = languageToken(for: capture, language: language) { return override.token }
        let parts = capture.split(separator: ".").map(String.init)
        switch parts.first {
        case "comment":
            if parts.dropFirst().first == "documentation" { return .docComment }
            let start = text().prefix(3)
            return start == "/**" || start == "///" ? .docComment : .comment
        case "string":
            switch parts.dropFirst().first {
            case "escape": return .escape
            case "special":
                if parts.contains("key") { return .property }
                if parts.contains("url") { return .link }
                return .string
            default: return .string
            }
        case "escape": return .escape
        case "character": return parts.contains("special") ? .escape : .string
        case "number", "float": return .number
        case "boolean": return .keyword
        case "constant":
            return parts.count == 1 ? .constant : .keyword
        case "keyword": return .keyword
        case "type", "variable":
            return parts.dropFirst().first == "builtin" ? .keyword : nil
        case "property", "field": return .property
        case "function", "method":
            // Calls are drawn as text; only the declared name has the colour.
            return parts.contains("call") || !isDeclaration() ? nil : .function
        case "attribute": return .attribute
        case "tag": return parts.dropFirst().first == "error" ? nil : .tag
        case "entity": return .entity
        default: return nil
        }
    }

    /// What a language's IDE colours differently from the defaults above.
    private static func languageToken(for capture: String, language: SyntaxLanguage) -> Override? {
        switch (language, capture) {
        // PHP: `<?php` / `?>` are keywords in PhpStorm.
        case (.php, "tag"): Override(.keyword)
        // YAML: keys are YAML_SCALAR_KEY (falls back to the keyword colour),
        // comments YAML_COMMENT (falls back to the doc comment colour).
        case (.yaml, "property"): Override(.keyword)
        case (.yaml, "comment"): Override(.docComment)
        case (.yaml, "attribute"): Override(.keyword)
        case (.yaml, "type"), (.yaml, "label"): Override(nil)
        // Shell: variable names and options are text (BASH.VAR_DEF, arguments).
        case (.shell, "property"), (.shell, "constant"), (.shell, "embedded"): Override(nil)
        // Swift: `@MainActor` and the like are annotations (DEFAULT_METADATA).
        case (.swift, "attribute"): Override(.metadata)
        case (.swift, "keyword.directive"), (.swift, "function.macro"), (.swift, "constant.macro"): Override(.keyword)
        // Markdown: headings, links and markers (MarkdownHighlighterColors).
        case (.markdown, "text.title"): Override(.heading)
        case (.markdown, "text.uri"), (.markdown, "text.reference"): Override(.link)
        case (.markdown, "punctuation.special"), (.markdown, "punctuation.delimiter"): Override(.keyword)
        case (.markdown, "text.literal"), (.markdown, "text.emphasis"), (.markdown, "text.strong"): Override(nil)
        // HTML: the doctype; entities have no capture of their own in the grammar.
        case (.html, "constant"): Override(.keyword)
        // CSS: function names (`rgb`, `url`) are calls.
        case (.css, "function"): Override(nil)
        default: nil
        }
    }

    private struct Override {
        let token: SyntaxToken?
        init(_ token: SyntaxToken?) { self.token = token }
    }
}
