import Darwin
import Foundation
import SwiftTreeSitter
import Synchronization
import TreeSitter
import TreeSitterBash
import TreeSitterCSS
import TreeSitterHTML
import TreeSitterJSON
import TreeSitterJavaScript
import TreeSitterMarkdown
import TreeSitterMarkdownInline
import TreeSitterPHP
import TreeSitterSwift
import TreeSitterTSX
import TreeSitterTypeScript
import TreeSitterYAML

/// Why a language cannot be highlighted; the editor shows the text plain.
public enum SyntaxProblem: Error, Hashable, Sendable, CustomStringConvertible {
    /// A grammar's `highlights.scm` was not found in the app's resources.
    case missingQuery(String)
    /// The query does not compile against the pinned grammar.
    case invalidQuery(String, String)
    case incompatibleGrammar(String)

    public var description: String {
        switch self {
        case .missingQuery(let name): "The highlighting rules of \(name) are missing from the app."
        case .invalidQuery(let name, let reason): "The highlighting rules of \(name) do not load: \(reason)."
        case .incompatibleGrammar(let name): "The \(name) grammar does not fit this version of tree-sitter."
        }
    }
}

/// The tree-sitter grammar of each language and its highlight query
/// (ADR-011). The queries are the grammars' own `queries/highlights.scm`,
/// read from their resource bundles, plus a few AIDesk patterns.
enum SyntaxGrammars {
    struct Grammar: Sendable {
        let language: Language
        let query: Query
        /// Which pattern wins when several capture the same node. The pinned
        /// queries list their general patterns first and the specific ones
        /// after them (`(identifier) @variable` before `(function_declaration
        /// name: (identifier) @function)`), so a later one wins; JSON's lists
        /// the key before the string, so there the earlier one wins.
        let laterPatternWins: Bool
    }

    static func tsLanguage(_ language: SyntaxLanguage) -> OpaquePointer {
        switch language {
        case .php: tree_sitter_php()
        case .javascript: tree_sitter_javascript()
        case .typescript: tree_sitter_typescript()
        case .tsx: tree_sitter_tsx()
        case .json: tree_sitter_json()
        case .yaml: tree_sitter_yaml()
        case .markdown: tree_sitter_markdown()
        case .shell: tree_sitter_bash()
        case .swift: tree_sitter_swift()
        case .css: tree_sitter_css()
        case .html: tree_sitter_html()
        }
    }

    static var markdownInlineLanguage: OpaquePointer { tree_sitter_markdown_inline() }

    /// The resource bundles that hold each language's queries, in the order
    /// their files are joined: TypeScript's rules come before the JavaScript
    /// ones they extend, as the grammar's `tree-sitter.json` lists them.
    private static func bundles(_ language: SyntaxLanguage) -> [String] {
        switch language {
        case .php: ["TreeSitterPHP_TreeSitterPHP"]
        case .javascript: ["TreeSitterJavaScript_TreeSitterJavaScript"]
        case .typescript:
            ["TreeSitterTypeScript_TreeSitterTypeScript", "TreeSitterJavaScript_TreeSitterJavaScript"]
        case .tsx: ["TreeSitterTypeScript_TreeSitterTSX", "TreeSitterJavaScript_TreeSitterJavaScript"]
        case .json: ["TreeSitterJSON_TreeSitterJSON"]
        case .yaml: ["TreeSitterYAML_TreeSitterYAML"]
        case .markdown: ["TreeSitterMarkdown_TreeSitterMarkdown"]
        case .shell: ["TreeSitterBash_TreeSitterBash"]
        case .swift: ["TreeSitterSwift_TreeSitterSwift"]
        case .css: ["TreeSitterCSS_TreeSitterCSS"]
        case .html: ["TreeSitterHTML_TreeSitterHTML"]
        }
    }

    /// AIDesk's own patterns, after the grammar's: what the IDE colours and
    /// the grammar's query leaves out.
    private static func extraPatterns(_ language: SyntaxLanguage) -> String {
        switch language {
        // HTML: entities, and the quotes of an attribute value with the value.
        case .html: "\n(entity) @entity\n(quoted_attribute_value) @string\n"
        // Escapes inside strings.
        case .php, .javascript, .typescript, .tsx: "\n(escape_sequence) @string.escape\n"
        default: ""
        }
    }

    private static let cache = Mutex<[SyntaxLanguage: Grammar]>([:])
    private static let inlineCache = Mutex<Query?>(nil)

    /// The grammar and the compiled query; compiled once per language.
    static func grammar(_ language: SyntaxLanguage) throws(SyntaxProblem) -> Grammar {
        if let cached = cache.withLock({ $0[language] }) { return cached }
        let tsLanguage = Language(tsLanguage(language))
        guard (Language.minimumCompatibleVersion...Language.version).contains(tsLanguage.ABIVersion) else {
            throw .incompatibleGrammar(language.displayName)
        }
        var source = ""
        for bundle in bundles(language) {
            guard let text = queryText(bundle: bundle) else { throw .missingQuery(language.displayName) }
            source += text + "\n"
        }
        source += extraPatterns(language)
        let query: Query
        do {
            query = try Query(language: tsLanguage, data: Data(source.utf8))
        } catch {
            throw .invalidQuery(language.displayName, String(describing: error))
        }
        let grammar = Grammar(language: tsLanguage, query: query, laterPatternWins: language != .json)
        cache.withLock { $0[language] = grammar }
        return grammar
    }

    /// Markdown's inline grammar: emphasis, code spans and links inside paragraphs.
    static func markdownInlineQuery() throws(SyntaxProblem) -> Query {
        if let cached = inlineCache.withLock({ $0 }) { return cached }
        guard let text = queryText(bundle: "TreeSitterMarkdown_TreeSitterMarkdownInline") else {
            throw .missingQuery("Markdown")
        }
        do {
            let query = try Query(language: Language(markdownInlineLanguage), data: Data(text.utf8))
            inlineCache.withLock { $0 = query }
            return query
        } catch {
            throw .invalidQuery("Markdown", String(describing: error))
        }
    }

    /// The `queries/highlights.scm` of a grammar's resource bundle. Xcode
    /// copies the bundles into the app's resources; `swift test` puts them
    /// next to the test bundle, which is found from this code's own image.
    private static func queryText(bundle name: String) -> String? {
        for folder in searchFolders {
            for candidate in ["\(name).bundle/queries", "\(name).bundle/Contents/Resources/queries"] {
                let file = folder.appending(path: candidate).appending(path: "highlights.scm")
                if let text = try? String(contentsOf: file, encoding: .utf8) { return text }
            }
        }
        return nil
    }

    private static let searchFolders: [URL] = {
        var folders = [Bundle.main.resourceURL, Bundle.main.bundleURL].compactMap(\.self)
        var info = Dl_info()
        if dladdr(#dsohandle, &info) != 0, let path = info.dli_fname {
            // The image's folder and those above it, with their Resources.
            var folder = URL(filePath: String(cString: path)).deletingLastPathComponent()
            for _ in 0..<5 {
                folders += [folder, folder.appending(path: "Resources")]
                folder.deleteLastPathComponent()
            }
        }
        return folders
    }()
}
