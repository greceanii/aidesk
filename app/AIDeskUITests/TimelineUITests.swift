import XCTest

/// Phase 08: the Timeline tab of the side panel and the task time.
///
/// An agent session (`Fixtures/agent-events.sh` through the real
/// `aidesk-hook`) starts a task: the pane header and the status bar count
/// "working · Ns" once a second; the timeline lists the task with its
/// source, under a day heading with its zone; a click on a row of the live
/// run only selects it. A shell's run is stopped, and a click on its row
/// opens its recording read-only at that moment, which Back to Terminal
/// closes. The app keeps its data in the test's data directory.
class TimelineUITests: XCTestCase, ThemedUITest {
    class var appearance: String { "light" }

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func waitForValue(_ element: Any, _ predicate: String, timeout: TimeInterval = 15) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    @MainActor
    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "timeline-row")
            // A row combines its texts: SwiftUI gives them as its value.
            .matching(NSPredicate(format: "value BEGINSWITH %@", title)).firstMatch
    }

    @MainActor
    func testTheTaskTimeCountsAndTheTimelineListsTheTask() throws {
        let data = try UITestData(projects: ["ui-here", "ui-there"])
        defer { _ = data }
        let app = data.app(sessions: 1, agents: 1, appearance: Self.appearance, sidePanel: "timeline")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        let there = app.descendants(matching: .any).matching(identifier: "project-row")
            .matching(NSPredicate(format: "label == 'ui-there'")).firstMatch
        XCTAssertTrue(there.waitForExistence(timeout: 10))
        there.click()
        waitForValue(app.staticTexts["pane-title"], "value == 'Claude Code · Agent 1'")

        try data.play("hook SessionStart", agent: 1)
        try data.play("hook UserPromptSubmit", agent: 1)
        let state = app.staticTexts["agent-state"]
        waitForValue(state, "value BEGINSWITH 'working · '")
        let first = state.text
        // It counts on, at most once a second.
        waitForValue(state, "value != '\(first)'", timeout: 5)
        waitForValue(app.staticTexts["status-line"], "value BEGINSWITH 'working · '")

        let started = row(app, "Task started")
        XCTAssertTrue(started.waitForExistence(timeout: 10), "no task row in the timeline")
        XCTAssertTrue(started.text.contains("hook · confirmed"), started.text)

        // A row of the live run is only selected: no history replaces the terminal.
        // Its details have the full date with the zone and UTC (the day's
        // heading may be scrolled out: the list shows its newest rows).
        started.click()
        let time = app.staticTexts["timeline-detail.time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertTrue(time.text.contains("GMT") && time.text.contains("UTC"), time.text)
        XCTAssertFalse(app.descendants(matching: .any)["run-banner"].exists)
        XCTAssertTrue(app.groups["terminal-host"].exists)

        try data.play("hook Stop", agent: 1)
        waitForValue(state, "value BEGINSWITH 'task finished · took '")
        XCTAssertTrue(row(app, "Task finished").waitForExistence(timeout: 10))
        app.terminate()
    }

    @MainActor
    func testARowOfAnEndedRunOpensItsHistoryAtThatMoment() throws {
        let data = try UITestData(projects: ["ui-history"])
        defer { _ = data }
        let app = data.app(sessions: 1, appearance: Self.appearance, sidePanel: "timeline")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        waitForValue(app.staticTexts["pane-title"], "value ENDSWITH 'Session 1'")
        let started = row(app, "Run started")
        XCTAssertTrue(started.waitForExistence(timeout: 10))

        app.choose("Stop Session…", inMenu: "Session")
        // SwiftUI's alert is a sheet of the window.
        let stop = app.sheets["alert"].buttons["Stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        stop.click()
        waitForValue(app.staticTexts["run-banner-title"], "value BEGINSWITH 'Run ended'")
        // zsh exits with code 1 on the hang-up of a graceful stop (phase 02).
        XCTAssertTrue(row(app, "Run exited").waitForExistence(timeout: 10), "no run end in the timeline")

        started.click()
        waitForValue(app.staticTexts["run-banner-title"], "value == 'History · read-only output of this run'")
        // The recording replayed read-only, and the opening in the log.
        XCTAssertTrue(app.groups["history-terminal"].waitForExistence(timeout: 10))
        XCTAssertTrue(row(app, "History opened").waitForExistence(timeout: 10))
        let back = app.buttons["close-history"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(back.label, "Back to Terminal")
        back.click()
        waitForValue(app.staticTexts["run-banner-title"], "value BEGINSWITH 'Run ended'")
        app.terminate()
    }
}

/// The same tests in the dark theme.
final class TimelineUITestsDark: TimelineUITests {
    override class var appearance: String { "dark" }
}
