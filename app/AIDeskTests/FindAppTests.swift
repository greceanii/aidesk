import AIDeskCore
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AIDesk

/// Search (phase 21, F33) through the app: the find bar of the open file
/// marks its matches and walks them from the Edit menu's items, Find in
/// Files leaves generated and ignored folders out and opens a result at
/// its line. Fixture projects only; no login shell, no network.
@MainActor
@Suite(.serialized)
struct FindAppTests {
    private static let totals = """
        <?php
        final class Totals
        {
            // keep the rounding of the currency
            public function total(): Money { return Money::round($this->sum, $this->currency); }
            public function rounded(): Money { return Money::Round($this->sum); }
        }

        """

    private func model() async throws -> (AppModel, URL, SessionItem) {
        let model = AppModel()
        model.editorSettings.setAutosave(false)
        await model.loadProjects()
        let folder = try FileFixtures.project(named: "Find")
        let project = model.addProject(directory: folder.path).id
        let session = try model.addResolvedSession(title: "find shell", in: project) {
            FixtureLaunch.zsh("silent.sh", in: folder.path, run: $0)
        }
        model.activate(session)
        try FileManager.default.createDirectory(
            at: folder.appending(path: "src/Cart"), withIntermediateDirectories: true)
        try Data(Self.totals.utf8).write(to: folder.appending(path: "src/Cart/Totals.php"))
        return (model, folder, session)
    }

    private func cleanUp(_ model: AppModel, _ folder: URL) async {
        model.fileWatcher?.stop()
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }

    /// The text view as the editor shows it: redrawn when the find bar's
    /// marks or a reveal change.
    private struct Host: View {
        let document: TextDocument

        var body: some View {
            CodeTextView(
                document: document, isEditable: true, highlightRevision: document.highlightRevision,
                highlight: document.highlight, findRevision: document.find.drawRevision, reveal: document.reveal,
                onFocusChange: { _ in })
        }
    }

    private func textView(in view: NSView?) -> EditorTextView? {
        guard let view else { return nil }
        if let textView = view as? EditorTextView { return textView }
        for subview in view.subviews {
            if let found = textView(in: subview) { return found }
        }
        return nil
    }

    private func finderItem(_ action: NSTextFinder.Action) -> NSMenuItem {
        let item = NSMenuItem(title: "", action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "")
        item.tag = action.rawValue
        return item
    }

    @Test func theFindBarMarksTheMatchesAndTheMenuWalksThem() async throws {
        let (model, folder, _) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        let document = try #require(model.openFile(folder.appending(path: "src/Cart/Totals.php").path))
        #expect(await eventually { document.content == .text })
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: Host(document: document))
        window.orderFront(nil)
        #expect(await eventually { textView(in: window.contentView) != nil })
        let text = try #require(textView(in: window.contentView))
        let layoutManager = try #require(text.layoutManager)
        func mark(at location: Int) -> NSColor? {
            layoutManager.temporaryAttribute(.backgroundColor, atCharacterIndex: location, effectiveRange: nil)
                as? NSColor
        }
        let string = document.storage.string as NSString
        let classWord = string.range(of: "class")
        text.setSelectedRange(classWord)

        // Cmd+F: the bar opens with the selection as its text; AppKit's own bar never shows.
        #expect(text.validateUserInterfaceItem(finderItem(.showFindInterface)))
        text.performTextFinderAction(finderItem(.showFindInterface))
        let find = document.find
        #expect(find.isShown && find.text == "class")
        #expect(!text.usesFindBar && !text.usesFindPanel)

        // Four "round", case ignored; the first after the caret is shown.
        find.text = "round"
        if let first = await find.refresh(in: document.storage.string) { document.reveal(first) }
        #expect(find.matches.count == 4)
        #expect(find.counter == "1 of 4")
        #expect(await eventually { text.selectedRange() == find.matches[0] })
        #expect(await eventually { mark(at: find.matches[0].location) === DesignTokens.searchMatchCurrent.nsColor })
        #expect(mark(at: find.matches[1].location) === DesignTokens.searchMatch.nsColor)

        // ⌘G and ⇧⌘G from the Edit menu walk them and wrap around.
        text.performTextFinderAction(finderItem(.nextMatch))
        #expect(find.counter == "2 of 4")
        #expect(await eventually { text.selectedRange() == find.matches[1] })
        text.performTextFinderAction(finderItem(.previousMatch))
        text.performTextFinderAction(finderItem(.previousMatch))
        #expect(find.counter == "4 of 4")
        #expect(await eventually { text.selectedRange() == find.matches[3] })

        // Aa and W narrow it; a broken regular expression says so.
        find.matchCase = true
        _ = await find.refresh(in: document.storage.string)
        #expect(find.matches.count == 3)
        find.wholeWords = true
        _ = await find.refresh(in: document.storage.string)
        #expect(find.matches.count == 1, "only Money::round, not rounding or rounded")
        find.regex = true
        find.text = "round("
        _ = await find.refresh(in: document.storage.string)
        #expect(find.problem != nil && find.matches.isEmpty && find.counter == "Invalid pattern")

        // Done: no marks are left in the text.
        find.text = "round"
        find.regex = false
        _ = await find.refresh(in: document.storage.string)
        let shown = try #require(find.matches.first)
        #expect(await eventually { mark(at: shown.location) != nil })
        find.hide()
        #expect(await eventually { mark(at: shown.location) == nil })
        #expect(find.matches.isEmpty && find.current == nil)
    }

    /// Edit → Find holds Find, Find in Files, Find Next and Find Previous,
    /// and no shortcut of the app's menus is given to two items (UX.md's
    /// table: ⇧⌘G is Find Previous, so New Group is ⌥⇧⌘G).
    @Test func theFindItemsAreInTheEditMenuAndNoShortcutIsTakenTwice() async throws {
        #expect(await eventually { NSApp.mainMenu?.item(withTitle: "Edit")?.submenu?.item(withTitle: "Find") != nil })
        let find = try #require(NSApp.mainMenu?.item(withTitle: "Edit")?.submenu?.item(withTitle: "Find")?.submenu)
        func shortcut(_ title: String) -> String? {
            find.item(withTitle: title).map { Self.shortcut($0) }
        }
        #expect(shortcut("Find…") == "⌘f")
        #expect(shortcut("Find in Files…") == "⇧⌘f")
        #expect(shortcut("Find Next") == "⌘g")
        #expect(shortcut("Find Previous") == "⇧⌘g")
        let file = try #require(NSApp.mainMenu?.item(withTitle: "File")?.submenu)
        #expect(file.item(withTitle: "Go to File…").map { Self.shortcut($0) } == "⇧⌘o")
        #expect(file.item(withTitle: "Find File…").map { Self.shortcut($0) } == "⌘p")

        var titles: [String: Set<String>] = [:]
        func walk(_ menu: NSMenu) {
            for item in menu.items {
                if !item.keyEquivalent.isEmpty, item.keyEquivalentModifierMask.contains(.command), !item.isAlternate {
                    titles[Self.shortcut(item), default: []].insert(item.title)
                }
                if let submenu = item.submenu { walk(submenu) }
            }
        }
        walk(try #require(NSApp.mainMenu))
        let taken = titles.filter { $0.value.count > 1 }
        #expect(taken.isEmpty, "shortcuts on two items: \(taken)")
    }

    private static func shortcut(_ item: NSMenuItem) -> String {
        var mask = item.keyEquivalentModifierMask
        let key = item.keyEquivalent
        if key != key.lowercased() { mask.insert(.shift) }
        var text = ""
        if mask.contains(.control) { text += "⌃" }
        if mask.contains(.option) { text += "⌥" }
        if mask.contains(.shift) { text += "⇧" }
        if mask.contains(.command) { text += "⌘" }
        return text + key.lowercased()
    }

    @Test func findInFilesSkipsGeneratedAndIgnoredFilesAndOpensAResultAtItsLine() async throws {
        let (model, folder, _) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        for (path, text) in [
            "vendor/acme/Round.php": "rounding in vendor\n",
            "node_modules/x/index.js": "rounding in node_modules\n",
            ".gitignore": "/ignored/\n*.log\n",
            "ignored/notes.php": "rounding ignored\n",
            "storage/debug.log": "rounding in a log\n",
            "public/logo.png": "rounding\u{0}binary\n",
        ] {
            let url = folder.appending(path: path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        let root = try #require(model.files?.root)
        // Shift+Cmd+O and Shift+Cmd+F: one popup at a time.
        model.showGoToFile()
        #expect(model.shell.showsGoToFile)
        model.showFindInFiles()
        #expect(model.shell.showsFindInFiles && !model.shell.showsGoToFile)
        let find = model.findInFiles
        find.text = "rounding"
        await find.search(root: root, debounce: .zero)
        #expect(find.groups.map(\.path) == ["src/Cart/Totals.php"])
        #expect(find.summary == "1 match in 1 file")
        #expect(find.result.skippedBinary == 1)

        // A newer query cancels the running one; nothing it found is shown.
        find.text = "Money"
        let cancelled = Task { await find.search(root: root, debounce: .milliseconds(200)) }
        cancelled.cancel()
        await cancelled.value
        #expect(find.resultKey?.query.text == "rounding")
        await find.search(root: root, debounce: .zero)
        #expect(find.result.matchCount == 4)
        #expect(find.groups.first?.matches.map(\.line) == [5, 6])
        // A search cancelled when the query went back to the one shown
        // leaves nothing searching.
        find.text = "Moneyx"
        let abandoned = Task { await find.search(root: root, debounce: .milliseconds(200)) }
        abandoned.cancel()
        await abandoned.value
        #expect(find.isSearching)
        find.text = "Money"
        await find.search(root: root, debounce: .zero)
        #expect(!find.isSearching)
        #expect(find.summary == "4 matches in 1 file")

        // A click opens the file at the line with its first match selected.
        let match = try #require(find.groups.first?.matches.first)
        #expect(!model.openFindResult(match, root: "/elsewhere"), "a result of another folder is not opened")
        #expect(model.openFindResult(match, root: root))
        let document = try #require(model.currentDocument)
        #expect(document.openedPath.hasSuffix("src/Cart/Totals.php"))
        #expect(await eventually { document.reveal != nil })
        let lineStart = document.lines.starts[4]
        let reveal = try #require(document.reveal)
        #expect(reveal.focuses)
        #expect(reveal.range.location == lineStart + (match.ranges.first?.location ?? -1))
        #expect((document.storage.string as NSString).substring(with: reveal.range) == "Money")

        // A match far into a long line stays in the row: it starts with "…" shortly before it.
        let long = String(repeating: "x", count: 60) + " Money"
        let row = String(
            FindMarks.marked(long, ranges: [NSRange(location: 61, length: 5)], trimsIndent: true).characters)
        #expect(row == "…" + String(repeating: "x", count: 15) + " Money")
    }
}
