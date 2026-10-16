import Darwin
import Foundation
import SwiftTreeSitter

/// Highlights one text off the main thread (06.11, ADR-011).
///
/// An actor: the parse and the queries run on the concurrency pool, never
/// on the main thread, and the tree-sitter objects never leave it. The text
/// is parsed whole once per change (about 100 ms per MB on the target Mac);
/// the highlight query then runs only for the range asked for — the visible
/// part of a document (a few ms whatever the file's size), or the whole text
/// for a short one or a diff (phase 07).
///
/// Above `sizeLimit` nothing is parsed: the document says why it shows the
/// text plain. The tree costs memory in proportion to the code's density:
/// dense PHP takes about 60 bytes per character (a 1 MB file about 60 MB),
/// so a document keeps it only while it is shown (`forget`).
public actor SyntaxHighlighter {
    /// UTF-16 units (about characters) above which a text is not highlighted.
    public static let sizeLimit = 1024 * 1024

    public let language: SyntaxLanguage
    private let grammar: SyntaxGrammars.Grammar
    private let parser = Parser()
    private var tree: MutableTree?
    private var inlineTree: MutableTree?
    private var text: NSString = ""
    /// Parses done, and whether any ran on the main thread (tests).
    public private(set) var parses = 0
    public private(set) var ranOnMainThread = false

    public init(language: SyntaxLanguage) throws(SyntaxProblem) {
        self.language = language
        grammar = try SyntaxGrammars.grammar(language)
        do {
            try parser.setLanguage(grammar.language)
        } catch {
            throw .incompatibleGrammar(language.displayName)
        }
    }

    /// Parses a new version of the text. Returns false, and forgets the old
    /// tree, when the text is above the limit.
    @discardableResult
    public func setText(_ newText: String) -> Bool {
        noteThread()
        let copy = newText as NSString
        guard copy.length <= Self.sizeLimit else {
            tree = nil
            inlineTree = nil
            text = ""
            return false
        }
        // A native, contiguous copy: a text that came from a text view is an
        // NSString, and reading it by UTF-16 offsets would copy it piece by
        // piece. The bridging leaves autoreleased objects behind, so the
        // work runs in its own pool.
        var source = newText
        source.makeContiguousUTF8()
        text = source as NSString
        autoreleasepool {
            tree = parser.parse(source)
            inlineTree = language == .markdown ? parseMarkdownInline(source) : nil
        }
        parses += 1
        return tree != nil
    }

    /// Drops the tree and the text (the document is not shown); `setText`
    /// parses again.
    public func forget() {
        tree = nil
        inlineTree = nil
        text = ""
    }

    /// Whether a parsed text is held.
    public var hasTree: Bool { tree != nil }

    /// The highlighted spans inside `range` (the whole text when nil), in
    /// order and without overlaps.
    public func spans(in range: NSRange? = nil) -> [SyntaxSpan] {
        noteThread()
        guard let tree else { return [] }
        let window =
            range.map { NSIntersectionRange($0, NSRange(location: 0, length: text.length)) }
            ?? NSRange(location: 0, length: text.length)
        guard window.length > 0 else { return [] }
        return autoreleasepool {
            var captures = collect(
                grammar.query, in: tree, window: window, laterPatternWins: grammar.laterPatternWins)
            if let inlineTree, let inline = try? SyntaxGrammars.markdownInlineQuery() {
                // Inline nodes sit inside block nodes: painted after them.
                let offset = captures.count
                captures += collect(inline, in: inlineTree, window: window, laterPatternWins: true).map {
                    Capture(range: $0.range, order: offset + $0.order, token: $0.token)
                }
            }
            return Self.paint(captures, in: window)
        }
    }

    /// Highlights a text once, for a diff or a preview (phase 07): parse and
    /// spans of the whole text, or nothing above the limit.
    public static func spans(of text: String, language: SyntaxLanguage) async -> [SyntaxSpan] {
        guard let highlighter = try? SyntaxHighlighter(language: language) else { return [] }
        guard await highlighter.setText(text) else { return [] }
        return await highlighter.spans()
    }

    // MARK: Painting

    /// A capture with the order it is painted in; nil token is the text colour.
    struct Capture {
        let range: NSRange
        let order: Int
        let token: SyntaxToken?
    }

    /// Captures that only mark text for other tools (spell checking) or for
    /// a predicate: they paint nothing.
    private static let ignoredCaptures: Set<String> = ["spell", "nospell", "conceal"]

    private func collect(_ query: Query, in tree: MutableTree, window: NSRange, laterPatternWins: Bool) -> [Capture] {
        let cursor = query.execute(in: tree)
        cursor.setRange(window)
        let source = text
        let context = Predicate.Context(textProvider: { range, _ in
            NSMaxRange(range) <= source.length ? source.substring(with: range) : nil
        })
        var result: [Capture] = []
        for match in cursor.resolve(with: context) {
            for capture in match.captures {
                guard let name = capture.name, !name.hasPrefix("_"), !Self.ignoredCaptures.contains(name) else {
                    continue
                }
                let node = capture.node
                let token = CaptureMapping.token(
                    for: name, language: language,
                    isDeclaration: { node.parent?.nodeType.map(CaptureMapping.declarations.contains) ?? false },
                    text: { NSMaxRange(node.range) <= source.length ? source.substring(with: node.range) : "" })
                // The same node: the winning pattern is painted last.
                let order = laterPatternWins ? match.patternIndex : -match.patternIndex
                result.append(Capture(range: node.range, order: order, token: token))
            }
        }
        return result
    }

    /// Paints the captures over the window: outer nodes first, inner ones
    /// over them (a string, then its escape), and for the same range the
    /// winning pattern last. Every capture paints, so a node captured as
    /// plain text clears what an outer node gave it (`${…}` in a string).
    static func paint(_ captures: [Capture], in window: NSRange) -> [SyntaxSpan] {
        let ordered = captures.enumerated().sorted { lhs, rhs in
            let (a, b) = (lhs.element, rhs.element)
            if a.range.location != b.range.location { return a.range.location < b.range.location }
            if a.range.length != b.range.length { return a.range.length > b.range.length }
            if a.order != b.order { return a.order < b.order }
            return lhs.offset < rhs.offset
        }
        // One byte per UTF-16 unit of the window: 0 is the text colour.
        var paint = [UInt8](repeating: 0, count: window.length)
        let tokens = SyntaxToken.allCases
        for (_, capture) in ordered {
            let clipped = NSIntersectionRange(capture.range, window)
            guard clipped.length > 0 else { continue }
            let value = capture.token.flatMap { tokens.firstIndex(of: $0) }.map { UInt8($0 + 1) } ?? 0
            let start = clipped.location - window.location
            for index in start..<(start + clipped.length) { paint[index] = value }
        }
        var spans: [SyntaxSpan] = []
        var index = 0
        while index < paint.count {
            let value = paint[index]
            var end = index + 1
            while end < paint.count && paint[end] == value { end += 1 }
            if value > 0 {
                spans.append(
                    SyntaxSpan(
                        range: NSRange(location: window.location + index, length: end - index),
                        token: tokens[Int(value) - 1]))
            }
            index = end
        }
        return spans
    }

    // MARK: Markdown

    /// Parses the inline parts of a Markdown text (paragraphs, headings)
    /// with the inline grammar, limited to those ranges.
    private func parseMarkdownInline(_ source: String) -> MutableTree? {
        guard let tree, let root = tree.rootNode else { return nil }
        var ranges: [TSRange] = []
        var stack = [root]
        while let node = stack.popLast() {
            if node.nodeType == "inline" {
                ranges.append(node.tsRange)
                continue
            }
            for index in (0..<node.childCount).reversed() {
                if let child = node.child(at: index) { stack.append(child) }
            }
        }
        guard !ranges.isEmpty else { return nil }
        let inline = Parser()
        do {
            try inline.setLanguage(Language(SyntaxGrammars.markdownInlineLanguage))
        } catch {
            return nil
        }
        inline.includedRanges = ranges.sorted { $0.bytes.lowerBound < $1.bytes.lowerBound }
        return inline.parse(source)
    }

    private func noteThread() {
        if pthread_main_np() != 0 { ranOnMainThread = true }
    }
}
