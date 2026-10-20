import AIDeskSyntax
import Darwin
import Foundation
import Testing

/// The highlighted words of a text: each span's text with its token.
private func tokens(_ text: String, _ language: SyntaxLanguage) async throws -> [String: Set<SyntaxToken>] {
    let highlighter = try SyntaxHighlighter(language: language)
    #expect(await highlighter.setText(text))
    var result: [String: Set<SyntaxToken>] = [:]
    let source = text as NSString
    for span in await highlighter.spans() {
        result[source.substring(with: span.range), default: []].insert(span.token)
    }
    return result
}

/// Every listed language produces its tokens on a small fixture (06.11).
struct SyntaxLanguageTests {
    @Test func php() async throws {
        let found = try await tokens(
            """
            <?php
            /** Billing. */
            final class Billing {
                const LIMIT = 42;
                // A comment.
                public function history(int $limit): array {
                    $name = "user\\n";
                    return $this->items->take($limit, true);
                }
            }
            """, .php)
        #expect(found["<?php"] == [.keyword])
        #expect(found["/** Billing. */"] == [.docComment])
        #expect(found["// A comment."] == [.comment])
        #expect(found["function"] == [.keyword])
        #expect(found["history"] == [.function])
        #expect(found["LIMIT"] == [.constant])
        #expect(found["42"] == [.number])
        #expect(found["\\n"] == [.escape])
        #expect(found["items"] == [.property])
        #expect(found["true"] == [.keyword])
        // A call is drawn as text.
        #expect(found["take"] == nil)
    }

    @Test func javaScriptTypeScriptAndTSX() async throws {
        let javaScript = try await tokens(
            """
            // Loads the history.
            export async function loadHistory(userId) {
              const response = await fetch(`/billing/${userId}`);
              return response.items.length > 10 ? "many" : null;
            }
            """, .javascript)
        #expect(javaScript["// Loads the history."] == [.comment])
        #expect(javaScript["function"] == [.keyword])
        #expect(javaScript["loadHistory"] == [.function])
        #expect(javaScript["\"many\""] == [.string])
        #expect(javaScript["10"] == [.number])
        #expect(javaScript["items"] == [.property])
        #expect(javaScript["null"] == [.keyword])
        #expect(javaScript["fetch"] == nil)

        let typeScript = try await tokens(
            "interface Payment { amount: number }\nfunction total(items: Payment[]): number { return 0 }\n",
            .typescript)
        #expect(typeScript["interface"] == [.keyword])
        #expect(typeScript["number"] == [.keyword])
        #expect(typeScript["total"] == [.function])

        let tsx = try await tokens("const view = <Row title=\"x\">{count}</Row>;\n", .tsx)
        #expect(tsx["const"] == [.keyword])
        #expect(tsx["\"x\""] == [.string])
    }

    @Test func jsonAndYAML() async throws {
        let json = try await tokens("{\"name\": \"AIDesk\", \"count\": 3, \"ok\": true, \"none\": null}", .json)
        #expect(json["\"name\""] == [.property])
        #expect(json["\"AIDesk\""] == [.string])
        #expect(json["3"] == [.number])
        #expect(json["true"] == [.keyword])

        let yaml = try await tokens("# Settings.\nname: AIDesk\ncount: 3\nenabled: true\nlist:\n  - \"x\"\n", .yaml)
        #expect(yaml["# Settings."] == [.docComment])
        #expect(yaml["name"] == [.keyword])
        #expect(yaml["AIDesk"] == [.string])
        #expect(yaml["3"] == [.number])
        #expect(yaml["true"] == [.keyword])
    }

    @Test func markdown() async throws {
        let found = try await tokens(
            "# Title\n\nSome text with a [link](https://example.com).\n\n- item\n\n```php\n$x = 1;\n```\n", .markdown)
        #expect(found["Title"] == [.heading])
        #expect(found["#"] == [.keyword])
        #expect(found["https://example.com"] == [.link])
        #expect(found["- "] == [.keyword])
        #expect(found["```"] == [.keyword])
    }

    @Test func shell() async throws {
        let found = try await tokens(
            "#!/bin/zsh\n# Builds.\nbuild() {\n  if [[ -f \"$1\" ]]; then\n    echo \"ok\" 2>&1\n  fi\n}\n", .shell)
        #expect(found["# Builds."] == [.comment])
        #expect(found["build"] == [.function])
        #expect(found["if"] == [.keyword])
        #expect(found["fi"] == [.keyword])
        #expect(found["echo"] == nil)
    }

    @Test func swift() async throws {
        let found = try await tokens(
            """
            /// A payment.
            @MainActor
            final class Payment {
                // The amount.
                var amount = 1.5
                func apply(_ change: Double) -> Bool { amount > 0 && name == "x" }
            }
            """, .swift)
        #expect(found["/// A payment."] == [.docComment])
        #expect(found["// The amount."] == [.comment])
        #expect(found["@MainActor"] == [.metadata])
        #expect(found["func"] == [.keyword])
        #expect(found["apply"] == [.function])
        #expect(found["1.5"] == [.number])
        #expect(found["\"x\""] == [.string])
    }

    @Test func cssAndHTML() async throws {
        let css = try await tokens(
            "/* Rows. */\n.row > a:hover { color: #3871e1; margin: 4px; }\n@media (max-width: 600px) {}\n", .css)
        #expect(css["/* Rows. */"] == [.comment])
        #expect(css["a"] == [.tag])
        #expect(css["color"] == [.property])
        #expect(css["@media"] == [.keyword])

        let html = try await tokens(
            "<!doctype html>\n<p class=\"note\">Fish &amp; chips<!-- end --></p>\n", .html)
        #expect(html["p"] == [.tag])
        #expect(html["class"] == [.attribute])
        #expect(html["\"note\""] == [.string])
        #expect(html["&amp;"] == [.entity])
        #expect(html["<!-- end -->"] == [.comment])
    }
}

struct SyntaxHighlighterTests {
    @Test func languagesAreFoundByNameExtensionAndShebang() {
        #expect(SyntaxLanguage.detect(fileName: "BillingController.php") == .php)
        #expect(SyntaxLanguage.detect(fileName: "view.blade.php") == .php)
        #expect(SyntaxLanguage.detect(fileName: "app.tsx") == .tsx)
        #expect(SyntaxLanguage.detect(fileName: "composer.lock") == .json)
        #expect(SyntaxLanguage.detect(fileName: "yarn.lock") == nil)
        #expect(SyntaxLanguage.detect(fileName: ".zshrc") == .shell)
        #expect(SyntaxLanguage.detect(fileName: "README.MD") == .markdown)
        #expect(SyntaxLanguage.detect(fileName: "deploy", firstLine: "#!/usr/bin/env bash") == .shell)
        #expect(SyntaxLanguage.detect(fileName: "build", firstLine: "#!/bin/zsh -l") == .shell)
        #expect(SyntaxLanguage.detect(fileName: "artisan", firstLine: "#!/usr/bin/env php") == .php)
        #expect(SyntaxLanguage.detect(fileName: "notes.txt") == nil)
        #expect(SyntaxLanguage.detect(fileName: "Makefile", firstLine: "all:") == nil)
    }

    @Test func everyLanguageLoadsItsGrammarAndQuery() throws {
        for language in SyntaxLanguage.allCases {
            _ = try SyntaxHighlighter(language: language)
        }
    }

    @Test func aWindowGivesTheSameSpansAsTheWholeTextThere() async throws {
        let text = String(repeating: "$a = \"x\"; // c\nfunction f() { return 42; }\n", count: 200)
        let highlighter = try SyntaxHighlighter(language: .php)
        await highlighter.setText("<?php\n" + text)
        let whole = await highlighter.spans()
        let window = NSRange(location: 1000, length: 600)
        let part = await highlighter.spans(in: window)
        let expected = whole.compactMap { span -> SyntaxSpan? in
            let clipped = NSIntersectionRange(span.range, window)
            return clipped.length > 0 ? SyntaxSpan(range: clipped, token: span.token) : nil
        }
        #expect(part == expected)
        #expect(!part.isEmpty)
    }

    @Test func aTextAboveTheLimitIsNotParsed() async throws {
        let highlighter = try SyntaxHighlighter(language: .json)
        #expect(await highlighter.setText("[1]"))
        #expect(!(await highlighter.spans()).isEmpty)
        let large = "[" + String(repeating: "1,", count: SyntaxHighlighter.sizeLimit / 2 + 1) + "1]"
        #expect(!(await highlighter.setText(large)))
        #expect(await highlighter.spans().isEmpty)
        #expect(await SyntaxHighlighter.spans(of: large, language: .json).isEmpty)
    }

    @MainActor
    @Test func highlightingNeverRunsOnTheMainThread() async throws {
        #expect(pthread_main_np() != 0)
        let highlighter = try SyntaxHighlighter(language: .swift)
        await highlighter.setText("let a = 1\n")
        _ = await highlighter.spans()
        #expect(await highlighter.parses == 1)
        #expect(await !highlighter.ranOnMainThread)
    }

    @Test func spansAreOrderedAndDoNotOverlap() async throws {
        let text = "<?php\n$s = \"a\\tb {$x} c\";\n"
        let spans = await SyntaxHighlighter.spans(of: text, language: .php)
        for (first, second) in zip(spans, spans.dropFirst()) {
            #expect(NSMaxRange(first.range) <= second.range.location)
        }
        // The escape inside the string keeps its own colour.
        let source = text as NSString
        #expect(spans.contains { source.substring(with: $0.range) == "\\t" && $0.token == .escape })
    }

    /// A 1 MB PHP file: the parse and a page of spans (the numbers are in
    /// the phase report; Debug builds are several times slower than Release).
    @Test func aLargeFileIsParsedOnceAndAPageIsCheap() async throws {
        var text = "<?php\n"
        while text.utf8.count < 1_048_576 {
            text +=
                "    /** Doc. */\n    public function f\(text.count)(int $a): string { return \"v\\n\" . $a * 1.5; }\n"
        }
        let highlighter = try SyntaxHighlighter(language: .php)
        let clock = ContinuousClock()
        let parse = await clock.measure { await highlighter.setText(text) }
        let page = await clock.measure { _ = await highlighter.spans(in: NSRange(location: 500_000, length: 8000)) }
        print("SYNTAX-PERF 1 MB PHP: parse \(parse), page \(page)")
        #expect(page < .seconds(1))
    }
}
