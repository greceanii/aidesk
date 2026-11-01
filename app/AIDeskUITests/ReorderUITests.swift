import XCTest

/// Phase 16, F9 and F17: a real mouse drag moves a project row and a tab, and
/// both orders are there after a restart. The sessions are `silent.sh` fixture
/// runs, the projects empty folders in the test's data directory.
class ReorderUITests: XCTestCase, ThemedUITest {
    class var appearance: String { "light" }

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func waitForValue(_ element: Any, _ predicate: String, timeout: TimeInterval = 10) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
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

    @MainActor
    private func assertTabs(_ app: XCUIApplication, _ titles: [String], line: UInt = #line) {
        let tabs = app.buttons.matching(identifier: "tab")
        let lefts = titles.map { tabs[$0].frame.minX }
        XCTAssertEqual(lefts, lefts.sorted(), "the tabs are not in the order \(titles)", line: line)
    }

    /// The pointer is pressed on the middle of `source` and let go at the
    /// `target` point, slowly enough for the list's drop line or gap to follow.
    @MainActor
    private func drag(_ source: XCUIElement, to target: XCUICoordinate) {
        source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.3, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// A drag let go where nothing takes it leaves nothing behind for a later
    /// drag of the other list to move.
    @MainActor
    func testACancelledDragIsNotMovedByADragOfTheOtherList() throws {
        let data = try UITestData(projects: ["ui-one", "ui-two", "ui-three"])
        let app = data.app(sessions: 3, windowSize: "1500x800", appearance: Self.appearance)
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        let tabs = app.buttons.matching(identifier: "tab")
        waitForValue(tabs, "count == 3")
        let nowhere = app.windows["AIDesk"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))

        drag(tabs["Session 1"], to: nowhere)
        drag(
            projectRow(app, "ui-two"),
            to: tabs["Session 3"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        assertTabs(app, ["Session 1", "Session 2", "Session 3"])
        assertProjects(app, ["ui-one", "ui-two", "ui-three"])

        drag(projectRow(app, "ui-three"), to: nowhere)
        drag(
            tabs["Session 2"],
            to: projectRow(app, "ui-one").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
        assertProjects(app, ["ui-one", "ui-two", "ui-three"])
        assertTabs(app, ["Session 1", "Session 2", "Session 3"])
        app.terminate()
    }

    @MainActor
    func testDraggedProjectsAndTabsKeepTheirOrderAfterARestart() throws {
        let data = try UITestData(projects: ["ui-one", "ui-two", "ui-three"])
        // Wide enough for all three tabs: a drop beyond the visible strip is refused.
        let first = data.app(sessions: 3, windowSize: "1500x800", appearance: Self.appearance)
        first.launch()
        XCTAssertTrue(first.windows["AIDesk"].waitForExistence(timeout: 10))
        let tabs = first.buttons.matching(identifier: "tab")
        waitForValue(tabs, "count == 3")
        waitForValue(first.staticTexts["runtime.live-runs"], "value == '3'")
        assertProjects(first, ["ui-one", "ui-two", "ui-three"])
        assertTabs(first, ["Session 1", "Session 2", "Session 3"])

        // The last project to above the first: its upper edge is the drop line.
        drag(
            projectRow(first, "ui-three"),
            to: projectRow(first, "ui-one").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
        assertProjects(first, ["ui-three", "ui-one", "ui-two"])
        // The first tab to after the last: its right edge is the gap.
        drag(tabs["Session 1"], to: tabs["Session 3"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        assertTabs(first, ["Session 2", "Session 3", "Session 1"])
        XCTAssertEqual(first.staticTexts["runtime.live-runs"].text, "3", "a drag stopped a run")

        first.choose("Quit AIDesk", inMenu: "AIDesk")
        let stopAndQuit = first.dialogs["alert"].buttons["Stop and Quit"]
        XCTAssertTrue(stopAndQuit.waitForExistence(timeout: 5), "Quit did not ask about the live sessions")
        stopAndQuit.click()
        XCTAssertTrue(first.wait(for: .notRunning, timeout: 20), "the app did not quit")

        // The same data, nothing seeded: both orders come from the store.
        let second = data.app(appearance: Self.appearance)
        second.launch()
        XCTAssertTrue(second.windows["AIDesk"].waitForExistence(timeout: 10))
        assertProjects(second, ["ui-three", "ui-one", "ui-two"])
        // No project was chosen by hand, so the first in the list is selected.
        projectRow(second, "ui-one").click()
        waitForValue(second.buttons.matching(identifier: "tab"), "count == 3")
        assertTabs(second, ["Session 2", "Session 3", "Session 1"])
        second.terminate()
    }
}

final class ReorderUITestsDark: ReorderUITests {
    override class var appearance: String { "dark" }
}
