import AppKit
import Foundation
import Highlightr
import SwiftTreeSitter
import TreeSitterBash
import TreeSitterCSS
import TreeSitterHTML
import TreeSitterJSON
import TreeSitterJavaScript
import TreeSitterMarkdown
import TreeSitterPHP
import TreeSitterSwift
import TreeSitterTypeScript
import TreeSitterYAML

// Usage: swift run -c release SyntaxProbe [sizes in KB, default 100,1024,5120]
// Prints, per language and size, the time to parse and to run the highlight
// query (tree-sitter), and the time highlight.js (Highlightr) takes.

func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}

func time(_ body: () -> Void) -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    body()
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
}

/// The highlights.scm of a grammar's resource bundle next to the executable.
func query(_ bundleSuffix: String, _ subpath: String = "queries/highlights.scm") -> String {
    let directory = Bundle.main.bundleURL
    let bundles = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    guard let bundle = bundles.first(where: { $0.hasSuffix("_\(bundleSuffix).bundle") }) else {
        fatalError("no bundle for \(bundleSuffix) in \(bundles)")
    }
    let url = directory.appending(path: bundle).appending(path: subpath)
    return (try? String(contentsOf: url, encoding: .utf8)) ?? { fatalError("no query at \(url.path)") }()
}

struct Grammar {
    let name: String
    let sample: String
    let language: OpaquePointer
    let highlights: String
}

var grammars: [Grammar] = []
grammars.append(Grammar(name: "PHP", sample: "php", language: tree_sitter_php(), highlights: query("TreeSitterPHP")))
grammars.append(Grammar(name: "JavaScript", sample: "javascript", language: tree_sitter_javascript(), highlights: query("TreeSitterJavaScript")))
let typeScriptQuery: String = query("TreeSitterTypeScript") + "\n" + query("TreeSitterJavaScript")
grammars.append(Grammar(name: "TypeScript", sample: "typescript", language: tree_sitter_typescript(), highlights: typeScriptQuery))
grammars.append(Grammar(name: "JSON", sample: "json", language: tree_sitter_json(), highlights: query("TreeSitterJSON")))
grammars.append(Grammar(name: "YAML", sample: "yaml", language: tree_sitter_yaml(), highlights: query("TreeSitterYAML")))
grammars.append(Grammar(name: "Markdown", sample: "markdown", language: tree_sitter_markdown(), highlights: query("TreeSitterMarkdown")))
grammars.append(Grammar(name: "Shell", sample: "bash", language: tree_sitter_bash(), highlights: query("TreeSitterBash")))
grammars.append(Grammar(name: "Swift", sample: "swift", language: tree_sitter_swift(), highlights: query("TreeSitterSwift")))
grammars.append(Grammar(name: "CSS", sample: "css", language: tree_sitter_css(), highlights: query("TreeSitterCSS")))
grammars.append(Grammar(name: "HTML", sample: "html", language: tree_sitter_html(), highlights: query("TreeSitterHTML")))

let sizes = CommandLine.arguments.dropFirst().first.map { $0.split(separator: ",").compactMap { Int($0) } }
    ?? [100, 1024, 5120]
print("footprint at start: \(String(format: "%.1f", footprintMB())) MB")
print("tree-sitter (SwiftTreeSitter 0.25.0, tree-sitter 0.25.10): parse + highlight query, median of 3")
print("language | size | lines | parse ms | query ms | total ms | page query ms | captures | errors | tree MB | footprint MB")
for grammar in grammars {
    let language = Language(language: grammar.language)
    let highlightQuery: Query
    do {
        highlightQuery = try Query(language: language, data: Data(grammar.highlights.utf8))
    } catch {
        print("\(grammar.name): query failed: \(error)")
        continue
    }
    for kb in sizes {
        let text = Samples.make(grammar.sample, bytes: kb * 1024)
        let lines = text.reduce(into: 0) { if $1 == "\n" { $0 += 1 } }
        var parses: [Double] = []
        var queries: [Double] = []
        var windows: [Double] = []
        var captures = 0
        var hasErrors = false
        var treeMB = 0.0
        for _ in 0..<3 {
            autoreleasepool {
                let before = footprintMB()
                let parser = Parser()
                try! parser.setLanguage(language)
                var tree: MutableTree?
                parses.append(time { tree = parser.parse(text) })
                guard let tree else { fatalError("no tree") }
                treeMB = footprintMB() - before
                hasErrors = tree.rootNode?.hasError ?? true
                queries.append(
                    time {
                        let cursor = highlightQuery.execute(in: tree)
                        let resolved = cursor.resolve(with: .init(string: text))
                        captures = resolved.highlights().count
                    })
                // A window of about 200 lines in the middle, as a visible page.
                let utf16 = text.utf16.count
                let window = NSRange(location: utf16 / 2, length: min(utf16 / 2, 200 * 40))
                windows.append(
                    time {
                        let cursor = highlightQuery.execute(in: tree)
                        cursor.setRange(window)
                        _ = cursor.resolve(with: .init(string: text)).highlights().count
                    })
            }
        }
        let parse = parses.sorted()[1]
        let queryTime = queries.sorted()[1]
        let windowTime = windows.sorted()[1]
        print(
            "\(grammar.name) | \(kb) KB | \(lines) | \(String(format: "%.1f", parse)) | \(String(format: "%.1f", queryTime)) | \(String(format: "%.1f", parse + queryTime)) | \(String(format: "%.2f", windowTime)) | \(captures) | \(hasErrors) | \(String(format: "%.1f", treeMB)) | \(String(format: "%.1f", footprintMB()))"
        )
    }
}

print("highlight.js (Highlightr 2.3.0, JavaScriptCore): highlight(code, as:), median of 3 (one run above 1 MB)")
print("language | size | ms | footprint MB")
let highlightr = Highlightr()!
highlightr.setTheme(to: "xcode")
for (name, sample, hljs) in [("PHP", "php", "php"), ("JavaScript", "javascript", "javascript"), ("JSON", "json", "json")] {
    for kb in sizes {
        let text = Samples.make(sample, bytes: kb * 1024)
        var runs: [Double] = []
        for _ in 0..<(kb > 1024 ? 1 : 3) {
            autoreleasepool { runs.append(time { _ = highlightr.highlight(text, as: hljs) }) }
        }
        print("\(name) | \(kb) KB | \(String(format: "%.1f", runs.sorted()[runs.count / 2])) | \(String(format: "%.1f", footprintMB()))")
    }
}
