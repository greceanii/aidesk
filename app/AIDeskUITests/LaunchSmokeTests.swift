import XCTest

/// Launches the real app and checks the main window (01 checks: UI smoke test
/// of the window launch).
final class LaunchSmokeTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testMainWindowShowsTerminalAndDiagnostics() {
        let app = XCUIApplication()
        app.launch()

        let window = app.windows["AIDesk"]
        XCTAssertTrue(window.waitForExistence(timeout: 10), "the main window did not appear")
        let terminal = app.groups["terminal-host"]
        XCTAssertTrue(terminal.waitForExistence(timeout: 5), "the terminal host is missing")
        XCTAssertEqual(terminal.value as? String, "attached", "no terminal view in the host")

        let architecture = app.staticTexts["diagnostics.CPU architecture"]
        XCTAssertTrue(architecture.waitForExistence(timeout: 5))
        // SwiftUI exposes the text of a Text as its accessibility value on macOS.
        XCTAssertEqual(architecture.value as? String, "arm64")
        let engine = app.staticTexts["diagnostics.terminal engine"].value as? String
        XCTAssertEqual(engine, "SwiftTerm v1.99.0", "the linked engine is not the pinned version")
        app.terminate()
    }

    /// Phase 02: a shell session starts from the window, and Quit with a
    /// live session asks first (ADR-002). Cancel keeps it running; "Stop and
    /// Quit" stops it and quits.
    @MainActor
    func testShellSessionRunsAndQuitAsksBeforeStoppingIt() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))

        app.buttons["new-shell"].click()
        let state = app.staticTexts["run-state"]
        XCTAssertTrue(state.waitForExistence(timeout: 10), "no run state for the new session")
        let running = NSPredicate(format: "value BEGINSWITH 'running'")
        expectation(for: running, evaluatedWith: state)
        waitForExpectations(timeout: 20)
        XCTAssertEqual(app.groups["terminal-host"].value as? String, "attached", "the session's terminal is not shown")

        app.typeKey("q", modifierFlags: .command)
        // The alert's buttons, not their copies on the Touch Bar.
        let alert = app.dialogs["alert"]
        let cancel = alert.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "Quit did not ask about the live session")
        cancel.click()
        XCTAssertFalse(app.wait(for: .notRunning, timeout: 2), "Cancel quit the app")
        XCTAssertTrue((state.value as? String)?.hasPrefix("running") == true, "Cancel stopped the session")

        app.typeKey("q", modifierFlags: .command)
        let stopAndQuit = app.dialogs["alert"].buttons["Stop and Quit"]
        XCTAssertTrue(stopAndQuit.waitForExistence(timeout: 5))
        stopAndQuit.click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "the app did not quit after stopping the session")
    }

    /// Closing the window is not Quit (ADR-002): the app keeps running.
    @MainActor
    func testClosingTheWindowKeepsTheAppRunning() {
        let app = XCUIApplication()
        app.launch()
        let window = app.windows["AIDesk"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))

        window.buttons["_XCUI:CloseWindow"].click()
        XCTAssertTrue(window.waitForNonExistence(timeout: 5), "the window did not close")
        // A quit caused by the close comes a moment after it, so the app is
        // watched for a while rather than checked once.
        XCTAssertFalse(app.wait(for: .notRunning, timeout: 3), "the app quit after its window closed")
        app.terminate()
    }
}
