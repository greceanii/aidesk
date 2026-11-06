import XCTest

/// Phase 20, F24 and F35 (the user, 2026-11-05), with a real right click and
/// real clicks. A pinned project's row said "Pin" in its menu, so it could
/// not be unpinned, and a project row that changed section stayed marked as
/// selected after another project was chosen: a row that moved kept its old
/// values. The projects are empty folders in the test's data directory.
class ProjectListUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func projectRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "project-row")
            .matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    @MainActor
    private func assertProjects(_ app: XCUIApplication, _ names: [String], line: UInt = #line) {
        let tops = names.map { projectRow(app, $0).frame.minY }
        XCTAssertEqual(tops, tops.sorted(), "the projects are not in the order \(names)", line: line)
    }

    /// Right-clicks the row and chooses an entry of its menu; fails when the
    /// menu has no such entry.
    @MainActor
    private func choose(_ entry: String, inMenuOf name: String, _ app: XCUIApplication, line: UInt = #line) {
        projectRow(app, name).rightClick()
        let menu = app.element("island-menu")
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "no menu", line: line)
        let item = menu.descendants(matching: .any).matching(NSPredicate(format: "label == %@", entry)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 2), "the menu of \(name) has no \(entry)", line: line)
        item.click()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5), line: line)
    }

    @MainActor
    func testAPinnedProjectUnpinsFromItsRowAndOnlyTheChosenRowIsMarked() throws {
        let data = try UITestData(projects: ["ui-one", "ui-two", "ui-three"])
        let app = data.app(windowSize: "1400x800", appearance: "light")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        XCTAssertTrue(projectRow(app, "ui-three").waitForExistence(timeout: 10))
        assertProjects(app, ["ui-one", "ui-two", "ui-three"])

        // F24: pinned from its menu, the row moves up and its menu says Unpin.
        choose("Pin", inMenuOf: "ui-three", app)
        assertProjects(app, ["ui-three", "ui-one", "ui-two"])
        // F35: the row that changed section is not marked once another one is chosen.
        projectRow(app, "ui-one").click()
        XCTAssertTrue(projectRow(app, "ui-one").isSelected)
        XCTAssertFalse(projectRow(app, "ui-three").isSelected)
        XCTAssertFalse(projectRow(app, "ui-two").isSelected)
        projectRow(app, "ui-three").click()
        XCTAssertTrue(projectRow(app, "ui-three").isSelected)
        XCTAssertFalse(projectRow(app, "ui-one").isSelected)

        choose("Unpin", inMenuOf: "ui-three", app)
        assertProjects(app, ["ui-one", "ui-two", "ui-three"])
        projectRow(app, "ui-two").click()
        XCTAssertTrue(projectRow(app, "ui-two").isSelected)
        XCTAssertFalse(projectRow(app, "ui-three").isSelected)
        // And pinned again: the menu follows each move.
        choose("Pin", inMenuOf: "ui-three", app)
        choose("Unpin", inMenuOf: "ui-three", app)
        app.terminate()
    }
}
