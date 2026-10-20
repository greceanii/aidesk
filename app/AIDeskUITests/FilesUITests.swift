import XCTest

/// Phase 06 regression 5 of `TESTING.md`: open a file read-only → edit →
/// save → an external edit → the conflict flow without losing the file; the
/// tree, Find File and the editor by their accessibility identifiers. Typing
/// uses digits only: XCUITest drops Latin letters while a non-Latin keyboard
/// layout is active, and Cmd+letter is chosen from the menu (`UITestData`).
class FilesUITests: XCTestCase, ThemedUITest {
    class var appearance: String { "light" }

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func waitForValue(_ element: Any, _ predicate: String, timeout: TimeInterval = 10) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    /// Waits until an element's value is exactly `text`; the text goes in as
    /// an argument, since a format string cannot hold a line break.
    @MainActor
    private func waitForText(_ element: XCUIElement, _ text: String, timeout: TimeInterval = 10) {
        expectation(for: NSPredicate(format: "value == %@", text), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    @MainActor
    private func treeRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name))
            .matching(NSPredicate(format: "identifier IN {'tree-folder', 'tree-file'}")).firstMatch
    }

    @MainActor
    func testReadOnlyEditSaveAndAnExternalChange() throws {
        let data = try UITestData(projects: ["ui-files"])
        let file = try data.write("<?php\n// one\n", to: "src/Billing/Invoice.php")
        try data.write("<?php\n", to: "routes/api2026.php")
        try data.write("x", to: "vendor/package/Skipped2026.php")
        let app = data.app(appearance: Self.appearance, sidePanel: "files")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "files-panel").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "files-root").text.contains("ui-files"))

        // The lazy tree: open the folders, then the file, read-only.
        for name in ["src", "Billing"] {
            let row = treeRow(app, name)
            XCTAssertTrue(row.waitForExistence(timeout: 5), "no row \(name)")
            row.click()
        }
        let fileRow = treeRow(app, "Invoice.php")
        XCTAssertTrue(fileRow.waitForExistence(timeout: 5))
        fileRow.click()
        let mode = app.staticTexts["editor-mode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 5), "the editor did not open")
        XCTAssertEqual(mode.text, "Read-only")
        let text = app.textViews["editor-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.click()
        text.typeText("123")
        XCTAssertEqual(text.value as? String, "<?php\n// one\n", "a read-only file took input")

        // Edit → type → File → Save: the file on disk has the text.
        app.buttons["editor-edit"].click()
        waitForValue(mode, "value == 'Editing'")
        text.click()
        text.typeKey(.downArrow, modifierFlags: .command)
        text.typeText("2026")
        waitForValue(mode, "value == 'Editing · unsaved'")
        app.choose("Save", inMenu: "File")
        waitForValue(mode, "value == 'Editing'")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "<?php\n// one\n2026")

        // An unchanged buffer follows an external change.
        try Data("<?php\n// two\n".utf8).write(to: file)
        waitForText(text, "<?php\n// two\n")

        // A changed one does not: the conflict banner, the file keeps the other version.
        text.click()
        text.typeKey(.downArrow, modifierFlags: .command)
        text.typeText("77")
        try Data("<?php\n// three\n".utf8).write(to: file)
        XCTAssertTrue(element(app, "editor-conflict").waitForExistence(timeout: 10), "no conflict banner")
        app.choose("Save", inMenu: "File")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "<?php\n// three\n")
        app.buttons["conflict-reload"].click()
        waitForText(text, "<?php\n// three\n")
        XCTAssertFalse(element(app, "editor-conflict").exists)

        // Find File: this workspace, generated folders skipped.
        app.choose("Find File…", inMenu: "File")
        let search = app.searchFields["file-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("2026")
        let rows = app.descendants(matching: .any).matching(identifier: "file-search-row")
        waitForValue(rows, "count == 1")
        XCTAssertEqual(rows.firstMatch.label, "routes/api2026.php")
        search.typeText("\r")
        waitForValue(app.descendants(matching: .any).matching(identifier: "file-tab"), "count == 2")
        XCTAssertEqual(app.staticTexts["editor-path"].text, "routes/api2026.php")
    }
}

/// The same in the dark theme (14.13).
final class FilesUITestsDark: FilesUITests {
    override class var appearance: String { "dark" }
}
