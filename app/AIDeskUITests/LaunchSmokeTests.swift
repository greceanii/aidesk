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
