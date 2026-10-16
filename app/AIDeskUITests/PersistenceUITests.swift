import XCTest

/// Phase 05: a restart restores the sessions with their tabs and shows each
/// one's saved output read-only; nothing starts by itself. The app keeps its
/// database and recordings in the test's data directory (`--data-root`).
class PersistenceUITests: XCTestCase, ThemedUITest {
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
    func testARestartRestoresTheTabsAndStartsNothing() throws {
        let data = try UITestData(projects: ["ui-saved"])
        let first = data.app(sessions: 3, appearance: Self.appearance)
        first.launch()
        XCTAssertTrue(first.windows["AIDesk"].waitForExistence(timeout: 10))
        let tabs = first.buttons.matching(identifier: "tab")
        waitForValue(tabs, "count == 3")
        waitForValue(first.staticTexts["runtime.live-runs"], "value == '3'")
        tabs["Session 2"].click()
        waitForValue(first.groups["terminal-host"], "label == 'Terminal: Session 2'")

        // Quit as the user does: the live sessions are stopped after the question.
        first.choose("Quit AIDesk", inMenu: "AIDesk")
        let stopAndQuit = first.dialogs["alert"].buttons["Stop and Quit"]
        XCTAssertTrue(stopAndQuit.waitForExistence(timeout: 5), "Quit did not ask about the live sessions")
        stopAndQuit.click()
        XCTAssertTrue(first.wait(for: .notRunning, timeout: 20), "the app did not quit")

        // The same data, nothing seeded: everything comes from the database.
        let second = data.app(appearance: Self.appearance)
        second.launch()
        XCTAssertTrue(second.windows["AIDesk"].waitForExistence(timeout: 10))
        let restored = second.buttons.matching(identifier: "tab")
        waitForValue(restored, "count == 3")
        XCTAssertTrue(restored["Session 1"].exists && restored["Session 3"].exists)
        // The session shown before the Quit is shown again, as its history.
        waitForValue(second.staticTexts["pane-title"], "value ENDSWITH 'Session 2'")
        XCTAssertTrue(second.staticTexts["history-chip"].waitForExistence(timeout: 10), "no History label")
        waitForValue(
            second.staticTexts["run-banner-title"], "value BEGINSWITH 'History · read-only'")
        XCTAssertTrue(second.buttons["new-run"].exists, "no New Run for the ended session")
        XCTAssertFalse(second.buttons["resume-session"].exists, "a shell has no conversation to resume")
        XCTAssertEqual(second.staticTexts["runtime.runs-started"].text, "0", "a restart started a run")
        XCTAssertEqual(second.staticTexts["runtime.live-runs"].text, "0")

        // New Run starts the shell again in the same session: a new run.
        second.buttons["new-run"].click()
        waitForValue(second.staticTexts["runtime.runs-started"], "value == '1'")
        waitForValue(second.groups["terminal-host"], "label == 'Terminal: Session 2'")
        XCTAssertFalse(second.staticTexts["history-chip"].exists)
        second.terminate()
    }
}

/// The same test in the dark theme.
final class PersistenceUITestsDark: PersistenceUITests {
    override class var appearance: String { "dark" }
}
