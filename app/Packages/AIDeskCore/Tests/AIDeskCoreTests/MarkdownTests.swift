import AIDeskCore
import Foundation
import Testing

/// The Markdown preview's blocks and what its links and images may do
/// (phase 21, F32).
struct MarkdownTests {
    @Test func blocksOfAReadme() {
        let text = """
            # Lumen Shop

            Checkout and cart for the [Lumen](https://lumen.example) stores.
            Second line.

            Setup
            -----

            - PHP 8.3 and Composer
              with extensions
            - `composer install`
              1. nested
            - [x] done

            > A quote
            > on two lines

            ```php
            <?php echo 1;
            ```

            | Command | What |
            |---|:---:|
            | `make test` | The unit tests |
            | only one |

            ***

            ![Checkout](docs/checkout.png "The page")
            <script>alert(1)</script>
            """
        let blocks = MarkdownBlocks.parse(text)
        #expect(
            blocks.map(\.block) == [
                .heading(level: 1, text: "Lumen Shop"),
                .paragraph("Checkout and cart for the [Lumen](https://lumen.example) stores.\nSecond line."),
                .heading(level: 2, text: "Setup"),
                .listItem(depth: 0, marker: "•", text: "PHP 8.3 and Composer with extensions", checked: nil),
                .listItem(depth: 0, marker: "•", text: "`composer install`", checked: nil),
                .listItem(depth: 1, marker: "1.", text: "nested", checked: nil),
                .listItem(depth: 0, marker: "", text: "done", checked: true),
                .quote("A quote\non two lines"),
                .code(language: "php", text: "<?php echo 1;"),
                .table(header: ["Command", "What"], rows: [["`make test`", "The unit tests"], ["only one", ""]]),
                .rule,
                .paragraph("![Checkout](docs/checkout.png \"The page\")\n<script>alert(1)</script>"),
            ])
        #expect(blocks.map(\.line) == [0, 2, 5, 8, 10, 11, 12, 14, 17, 21, 26, 28])
        #expect(
            MarkdownBlocks.parse("![Checkout](docs/checkout.png \"The page\")").map(\.block) == [
                .image(alt: "Checkout", source: "docs/checkout.png")
            ])
    }

    /// A longer fence holds a shorter one; a fence with a language never closes.
    @Test func aFenceClosesOnlyOnItsOwnMarker() {
        let text = "````markdown\n```bash\nls\n```\n````\n# After"
        #expect(
            MarkdownBlocks.parse(text).map(\.block) == [
                .code(language: "markdown", text: "```bash\nls\n```"), .heading(level: 1, text: "After"),
            ])
        #expect(
            MarkdownBlocks.parse("```\na\n```js\n```  \nb").map(\.block) == [
                .code(language: nil, text: "a\n```js"), .paragraph("b"),
            ])
        #expect(MarkdownBlocks.parse("~~~\n```\n~~~").map(\.block) == [.code(language: nil, text: "```")])
    }

    @Test func anUnclosedFenceRunsToTheEnd() {
        #expect(MarkdownBlocks.parse("```\na\nb").map(\.block) == [.code(language: nil, text: "a\nb")])
    }

    @Test func linksOpenOnlyWebPagesAndProjectFiles() {
        let root = "/work/shop"
        let readme = "/work/shop/docs/README.md"
        #expect(
            MarkdownTarget.resolve("https://lumen.example/a", from: readme, root: root)
                == .web(URL(string: "https://lumen.example/a")!))
        #expect(
            MarkdownTarget.resolve("../src/App.php#L3", from: readme, root: root)
                == .projectFile("/work/shop/src/App.php"))
        #expect(
            MarkdownTarget.resolve("guide%20one.md", from: readme, root: root)
                == .projectFile("/work/shop/docs/guide one.md"))
        for refused in [
            "../../etc/passwd", "/etc/hosts", "file:///etc/hosts", "javascript:alert(1)", "mailto:a@b.c", "#setup", "",
            "x-man-page://ls",
        ] {
            guard case .refused = MarkdownTarget.resolve(refused, from: readme, root: root) else {
                Issue.record("\(refused) was not refused")
                continue
            }
        }
    }

    @Test func remoteImagesAreNeverLoadedOnlyNamed() {
        let root = "/work/shop"
        let readme = "/work/shop/README.md"
        #expect(
            MarkdownImage.resolve("https://img.shields.io/badge/x.svg", from: readme, root: root)
                == .remote(host: "img.shields.io"))
        #expect(
            MarkdownImage.resolve("docs/checkout.png", from: readme, root: root)
                == .local("/work/shop/docs/checkout.png"))
        #expect(MarkdownImage.resolve("docs/notes.txt", from: readme, root: root) == .refused("Not an image file."))
        guard case .refused = MarkdownImage.resolve("../secret.png", from: readme, root: root) else {
            Issue.record("an image outside the project was not refused")
            return
        }
    }

    @Test func modesAreKeptPerFile() {
        var modes = MarkdownModes()
        #expect(modes.mode(for: "/a.md") == .split)
        let changed = modes.set(.preview, for: "/a.md")
        let changedAgain = modes.set(.preview, for: "/a.md")
        #expect(changed && !changedAgain)
        #expect(modes.mode(for: "/a.md") == .preview)
        #expect(MarkdownViewMode.isMarkdown("/x/README.MD"))
        #expect(!MarkdownViewMode.isMarkdown("/x/notes.txt"))
    }
}
