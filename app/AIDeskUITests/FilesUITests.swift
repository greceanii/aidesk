import XCTest

/// Phase 06 regression 5 of `TESTING.md`, as phase 10 changed it (ADR-013):
/// a file opens editable and is saved as you type → an external edit → the
/// conflict flow without losing the file → Quit asks nothing once all is
/// written; a conflict left at a crash comes back as a draft. The tree, Find
/// File and the editor by their accessibility identifiers. Typing uses
/// digits only: XCUITest drops Latin letters while a non-Latin keyboard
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

    /// Waits until the file on disk holds `text` (an autosave).
    @MainActor
    private func waitForFile(_ file: URL, _ text: String, timeout: TimeInterval = 10) {
        let written = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in (try? String(contentsOf: file, encoding: .utf8)) == text }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [written], timeout: timeout), .completed, "the file is not \(text)")
    }

    @MainActor
    private func openInvoice(_ app: XCUIApplication) -> XCUIElement {
        for name in ["src", "Billing"] {
            let row = treeRow(app, name)
            XCTAssertTrue(row.waitForExistence(timeout: 5), "no row \(name)")
            row.click()
        }
        let fileRow = treeRow(app, "Invoice.php")
        XCTAssertTrue(fileRow.waitForExistence(timeout: 5))
        fileRow.click()
        let text = app.textViews["editor-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5), "the editor did not open")
        return text
    }

    @MainActor
    func testSavedAsYouTypeAnExternalChangeAndQuit() throws {
        let data = try UITestData(projects: ["ui-files"])
        let file = try data.write("<?php\n// one\n", to: "src/Billing/Invoice.php")
        try data.write("<?php\n", to: "routes/api2026.php")
        try data.write("x", to: "vendor/package/Skipped2026.php")
        let app = data.app(appearance: Self.appearance, sidePanel: "files")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "files-panel").waitForExistence(timeout: 10))
        // The folder's name is the label since phase 11 (P1); the value says expanded or not.
        XCTAssertTrue(element(app, "files-root").label.contains("ui-files"))

        // The lazy tree, then the file: editable at once, no Edit / Done.
        let text = openInvoice(app)
        XCTAssertFalse(app.staticTexts["editor-mode"].exists, "a text file has no read-only mode")
        XCTAssertFalse(app.buttons["editor-edit"].exists)
        text.click()
        text.typeKey(.downArrow, modifierFlags: .command)
        text.typeText("2026")
        // Saved after the pause in typing, nothing chosen.
        waitForFile(file, "<?php\n// one\n2026")
        let saved = app.staticTexts["editor-saved"]
        waitForValue(saved, "value BEGINSWITH 'Saved '")

        // An unchanged buffer follows an external change.
        try Data("<?php\n// two\n".utf8).write(to: file)
        waitForText(text, "<?php\n// two\n")

        // A change on disk before the autosave: the conflict banner, the
        // file keeps the other version, the autosave waits, Save writes nothing.
        text.click()
        text.typeKey(.downArrow, modifierFlags: .command)
        text.typeText("77")
        try Data("<?php\n// three\n".utf8).write(to: file)
        XCTAssertTrue(element(app, "editor-conflict").waitForExistence(timeout: 10), "no conflict banner")
        waitForValue(saved, "value == 'Not saved — the file changed on disk'")
        Thread.sleep(forTimeInterval: 2.5)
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

        // Typed, then Quit at once: written first, and nothing is asked.
        let routes = app.textViews["editor-text"]
        routes.click()
        routes.typeKey(.downArrow, modifierFlags: .command)
        routes.typeText("9")
        app.choose("Quit AIDesk", inMenu: "AIDesk")
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "Quit asked something or did not end")
        XCTAssertEqual(
            try String(contentsOf: data.projectFolders[0].appending(path: "routes/api2026.php"), encoding: .utf8),
            "<?php\n9")
    }

    /// A conflict left when the app ended comes back after a relaunch as a
    /// draft: Restore Changes keeps the text as the conflict, the file keeps
    /// the other version.
    @MainActor
    func testAConflictLeftAtACrashComesBackAsADraft() throws {
        let data = try UITestData(projects: ["ui-drafts"])
        let file = try data.write("<?php\n// one\n", to: "src/Billing/Invoice.php")
        let app = data.app(appearance: Self.appearance, sidePanel: "files")
        app.launch()
        XCTAssertTrue(element(app, "files-panel").waitForExistence(timeout: 10))
        let text = openInvoice(app)
        text.click()
        text.typeKey(.downArrow, modifierFlags: .command)
        text.typeText("55")
        try Data("<?php\n// theirs\n".utf8).write(to: file)
        XCTAssertTrue(element(app, "editor-conflict").waitForExistence(timeout: 10), "no conflict banner")
        // Ended without Quit, as a crash (the draft of a conflict is written at once).
        Thread.sleep(forTimeInterval: 1)
        app.terminate()

        let again = data.app(appearance: Self.appearance, sidePanel: "files")
        again.launch()
        let recovered = element(again, "editor-recovered")
        XCTAssertTrue(recovered.waitForExistence(timeout: 10), "the draft did not come back")
        let shown = again.textViews["editor-text"]
        waitForText(shown, "<?php\n// one\n55")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "<?php\n// theirs\n")
        again.buttons["draft-restore"].click()
        XCTAssertTrue(element(again, "editor-conflict").waitForExistence(timeout: 5), "the restore is no conflict")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "<?php\n// theirs\n")
        again.buttons["conflict-overwrite"].click()
        waitForFile(file, "<?php\n// one\n55")
    }
}

/// The same in the dark theme (14.13).
final class FilesUITestsDark: FilesUITests {
    override class var appearance: String { "dark" }
}
