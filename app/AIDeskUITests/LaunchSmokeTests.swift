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
        XCTAssertTrue(app.descendants(matching: .any)["terminal"].waitForExistence(timeout: 5))

        let architecture = app.staticTexts["diagnostics.CPU architecture"]
        XCTAssertTrue(architecture.waitForExistence(timeout: 5))
        XCTAssertEqual(architecture.label, "arm64")
        XCTAssertTrue(app.staticTexts["diagnostics.terminal engine"].label.hasPrefix("SwiftTerm "))
        app.terminate()
    }

    /// Closing the window is not Quit (ADR-002): the app keeps running.
    @MainActor
    func testClosingTheWindowKeepsTheAppRunning() {
        let app = XCUIApplication()
        app.launch()
        let window = app.windows["AIDesk"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))

        window.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(window.waitForNonExistence(timeout: 5), "the window did not close")
        XCTAssertNotEqual(app.state, .notRunning)
        app.terminate()
    }
}
