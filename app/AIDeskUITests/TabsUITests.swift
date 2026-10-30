import XCTest

/// Phase 03 regressions of `TESTING.md` ("UI regressions" 1–4, 9) by
/// accessibility identifiers: 24 tabs in one row, the popup with search and
/// filters, Escape / click outside, project switches, Cmd+W, the split and
/// the minimum window size. The sessions are `silent.sh` fixture runs.
class TabsUITests: XCTestCase, ThemedUITest {
    class var appearance: String { "light" }

    override func setUp() {
        continueAfterFailure = false
    }

    /// An element by identifier whatever its type (a SwiftUI list may be an
    /// outline or a table).
    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func tabs(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(identifier: "tab")
    }

    @MainActor
    private func waitForValue(_ element: Any, _ predicate: String, timeout: TimeInterval = 10) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    @MainActor
    private func launchWith24Sessions(records: Int = 0, projects: [String] = ["ui-tabs"]) throws -> (
        XCUIApplication, UITestData
    ) {
        let data = try UITestData(projects: projects)
        let app = data.app(sessions: 24, records: records, appearance: Self.appearance)
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        // The theme of this run (`--appearance`), as the side panel reports it.
        waitForValue(app.staticTexts["runtime.theme"], "value BEGINSWITH '\(Self.appearance.capitalized)'")
        let count = tabs(app).count
        if count != 24 {
            expectation(for: NSPredicate(format: "count == 24"), evaluatedWith: tabs(app))
            waitForExpectations(timeout: 20)
        }
        return (app, data)
    }

    /// 1. 24 sessions → one row → the popup lists all → search → choose #20
    /// → its tab is active and visible, its terminal is shown.
    @MainActor
    func testTwentyFourTabsPopupSearchAndDistantChoice() throws {
        let (app, data) = try launchWith24Sessions(records: 1000)
        defer { _ = data }

        // One row: every tab has the same vertical position.
        let rows = Set(tabs(app).allElementsBoundByIndex.map { Int($0.frame.minY) })
        XCTAssertEqual(rows.count, 1, "the tabs wrapped: \(rows)")
        let strip = element(app, "tab-strip")
        XCTAssertTrue(strip.exists)
        let twentieth = tabs(app)["Session 20"]
        XCTAssertFalse(strip.frame.contains(twentieth.frame), "tab 20 should start outside the visible row")

        let allButton = app.buttons["all-sessions"]
        XCTAssertTrue(allButton.exists, "the All N button is always there")
        allButton.click()
        let search = app.searchFields["session-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the popup did not open")
        let count = app.staticTexts["session-count"]
        XCTAssertEqual(count.text, "1024 of 1024 sessions")

        // Filters do not close the popup.
        app.buttons["filter.history"].click()
        XCTAssertTrue(search.exists, "a filter closed the popup")
        waitForValue(count, "value == '250 of 1024 sessions'")
        app.buttons["filter.open"].click()
        waitForValue(count, "value == '774 of 1024 sessions'")

        // Digits only: XCUITest drops Latin letters while a non-Latin keyboard
        // layout is active; "20" matches only "Session 20" in this data.
        search.typeText("20")
        waitForValue(count, "value == '1 of 1024 sessions'")
        search.typeText("\r")
        XCTAssertTrue(search.waitForNonExistence(timeout: 5), "Return did not close the popup")

        let chosen = tabs(app)["Session 20"]
        waitForValue(chosen, "value ENDSWITH 'selected'")
        // Scrolling into view is animated.
        let visible = NSPredicate { _, _ in strip.frame.contains(chosen.frame) }
        expectation(for: visible, evaluatedWith: chosen)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(app.groups["terminal-host"].label, "Terminal: Session 20")
        XCTAssertEqual(app.groups["terminal-host"].value as? String, "attached")
    }

    /// 2. Escape and a click outside close the popup; the search does not
    /// switch the session by itself.
    @MainActor
    func testEscapeAndClickOutsideClosePopup() throws {
        let (app, data) = try launchWith24Sessions()
        defer { _ = data }
        let host = app.groups["terminal-host"]
        waitForValue(host, "value == 'attached'")
        let before = host.label

        app.choose("Show All Sessions", inMenu: "Session")
        let search = app.searchFields["session-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "Show All Sessions (Cmd+E) did not open the popup")
        search.typeText("7")
        XCTAssertEqual(host.label, before, "searching switched the session")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(search.waitForNonExistence(timeout: 5), "Escape did not close the popup")
        XCTAssertEqual(host.label, before)

        app.buttons["all-sessions"].click()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        host.click()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5), "a click outside did not close the popup")
        XCTAssertEqual(host.label, before)

        // Cmd+K: projects and sessions of every project.
        app.choose("Search Projects and Sessions", inMenu: "Session")
        XCTAssertTrue(search.waitForExistence(timeout: 5), "Search (Cmd+K) did not open")
        // The hyphen of "ui-tabs" (typeable under any layout).
        search.typeText("-")
        XCTAssertTrue(app.buttons.matching(identifier: "project-result").firstMatch.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
    }

    /// 3 and 9. Project A → B → A keeps the active session and starts no
    /// run; Cmd+W asks before it closes a running session, Cancel keeps it,
    /// Close stops it and moves it to History (F6), and the popup brings it
    /// back without a run.
    @MainActor
    func testProjectSwitchKeepsTheRunsAndCloseStopsOne() throws {
        let (app, data) = try launchWith24Sessions(projects: ["ui-alpha", "ui-beta"])
        defer { _ = data }
        let started = app.staticTexts["runtime.runs-started"]
        let live = app.staticTexts["runtime.live-runs"]
        waitForValue(started, "value == '24'")
        waitForValue(live, "value == '24'")
        tabs(app)["Session 3"].click()
        waitForValue(app.groups["terminal-host"], "label == 'Terminal: Session 3'")

        app.typeKey(.downArrow, modifierFlags: [.command, .option])
        waitForValue(app.staticTexts["project-title"], "value == 'ui-beta'")
        XCTAssertEqual(tabs(app).count, 0)
        app.typeKey(.upArrow, modifierFlags: [.command, .option])
        waitForValue(app.staticTexts["project-title"], "value == 'ui-alpha'")
        waitForValue(app.groups["terminal-host"], "label == 'Terminal: Session 3'")
        XCTAssertEqual(started.text, "24", "a switch started a run")
        XCTAssertEqual(live.text, "24")

        app.choose("Close Session", inMenu: "File")
        let cancel = app.sheets["alert"].buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "Close Session (Cmd+W) did not ask")
        cancel.click()
        XCTAssertEqual(tabs(app).count, 24)
        XCTAssertEqual(live.text, "24", "Cancel stopped the process")
        app.choose("Close Session", inMenu: "File")
        let close = app.sheets["alert"].buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.click()
        waitForValue(tabs(app), "count == 23")
        XCTAssertFalse(tabs(app)["Session 3"].exists)
        waitForValue(live, "value == '23'")
        XCTAssertTrue(app.windows["AIDesk"].exists, "Close Session (Cmd+W) closed the window")

        app.choose("Show All Sessions", inMenu: "Session")
        let search = app.searchFields["session-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("3")
        app.buttons.matching(identifier: "session-row").matching(NSPredicate(format: "label == 'Session 3'"))
            .firstMatch.click()
        waitForValue(tabs(app), "count == 24")
        // Stopped: its ended run's output, read-only, and no new run.
        waitForValue(tabs(app)["Session 3"], "value CONTAINS 'selected'")
        waitForValue(
            app.staticTexts["run-banner-title"], "value BEGINSWITH 'Run ended' OR value BEGINSWITH 'History'")
        XCTAssertEqual(started.text, "24")
        XCTAssertEqual(live.text, "23")
    }

    /// 4. Split: two different terminals; closing the split stops nothing.
    @MainActor
    func testSplitShowsTwoSessionsAndClosingItStopsNothing() throws {
        let (app, data) = try launchWith24Sessions()
        defer { _ = data }
        let renderers = app.staticTexts["runtime.renderers"]
        app.choose("Split", inMenu: "Session")
        let second = app.groups["terminal-host.secondary"]
        XCTAssertTrue(second.waitForExistence(timeout: 5), "Split (Cmd+D) did not open the second pane")
        waitForValue(second, "value == 'attached'")
        XCTAssertNotEqual(second.label, app.groups["terminal-host"].label, "one session in both panes")

        // The side panel steps aside during a split; its top bar button
        // (Cmd+B) brings it back. Since phase 11 XCUITest finds View → Show
        // Side Panel during a split but gets no point on the screen for it,
        // while the item shows and works for a person (the user's check,
        // 2026-10-29): the button runs the same action.
        element(app, "toggle-side-panel").click()
        waitForValue(renderers, "value == '2'")

        second.click()
        app.choose("Close Split", inMenu: "Session")
        XCTAssertTrue(second.waitForNonExistence(timeout: 5), "Close Split (Cmd+Shift+D) did not close the split")
        waitForValue(renderers, "value == '1'")
        XCTAssertEqual(app.staticTexts["runtime.live-runs"].text, "24")
        XCTAssertEqual(tabs(app).count, 24)
    }

    /// The minimum window size: the panels do not overlap.
    @MainActor
    func testMinimumWindowSizeKeepsThePanelsApart() throws {
        let data = try UITestData(projects: ["ui-minimum"])
        let app = data.app(sessions: 3, windowSize: "1000x680", appearance: Self.appearance)
        app.launch()
        let window = app.windows["AIDesk"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        let host = app.groups["terminal-host"]
        waitForValue(host, "value == 'attached'")
        // The accepted minimum content size (`UX.md`); a user cannot drag it smaller.
        let content = window.frame
        XCTAssertGreaterThanOrEqual(content.width, 1000)
        XCTAssertGreaterThanOrEqual(content.height, 680)

        let parts = [element(app, "projects"), element(app, "tab-strip"), host, element(app, "diagnostics")]
        for part in parts { XCTAssertTrue(part.exists, "\(part) is missing") }
        let frames = parts.map(\.frame)
        for (index, frame) in frames.enumerated() {
            XCTAssertTrue(content.contains(frame.insetBy(dx: 1, dy: 1)), "\(parts[index]) is outside the window")
            for other in frames[(index + 1)...] where frame.intersects(other.insetBy(dx: 1, dy: 1)) {
                XCTFail("\(frame) overlaps \(other)")
            }
        }
        XCTAssertGreaterThan(host.frame.width, 400, "the terminal is too narrow")
    }
}

/// The same tests in the dark theme.
final class TabsUITestsDark: TabsUITests {
    override class var appearance: String { "dark" }
}
