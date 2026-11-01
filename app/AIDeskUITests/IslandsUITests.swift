import XCTest

/// Phase 14 in the real app: the View → Appearance choice and its relaunch,
/// the top bar that moves and zooms the window, the gaps that resize the
/// islands, and the popup's button closing its own popup.
final class IslandsUITests: XCTestCase {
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

    /// The items switch the theme at once; the choice is kept (here in the
    /// test's data directory) and comes back after a relaunch.
    @MainActor
    func testAppearanceMenuSwitchesTheThemeAndKeepsItAfterARelaunch() throws {
        let data = try UITestData(projects: ["ui-theme"])
        var app = data.app(sessions: 1)
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        let theme = app.staticTexts["runtime.theme"]
        waitForValue(theme, "value ENDSWITH '(System)'")
        let host = app.groups["terminal-host"]
        waitForValue(host, "value == 'attached'")
        let started = app.staticTexts["runtime.runs-started"]
        waitForValue(started, "value == '1'")

        app.choose("Dark", inSubmenu: "Appearance", ofMenu: "View")
        waitForValue(theme, "value == 'Dark (Dark)'")
        app.choose("Light", inSubmenu: "Appearance", ofMenu: "View")
        waitForValue(theme, "value == 'Light (Light)'")
        app.choose("Dark", inSubmenu: "Appearance", ofMenu: "View")
        waitForValue(theme, "value == 'Dark (Dark)'")
        // Switching restarts nothing.
        XCTAssertEqual(started.text, "1")
        XCTAssertEqual(app.staticTexts["runtime.live-runs"].text, "1")
        XCTAssertEqual(host.value as? String, "attached")

        app.terminate()
        app = data.app(sessions: 1)
        app.launch()
        waitForValue(app.staticTexts["runtime.theme"], "value == 'Dark (Dark)'")
        app.choose("System", inSubmenu: "Appearance", ofMenu: "View")
        waitForValue(app.staticTexts["runtime.theme"], "value ENDSWITH '(System)'")
        app.terminate()
    }

    /// The empty part of the top bar moves the window; a double click zooms
    /// it (the macOS default for a title bar) and a second one restores it.
    @MainActor
    func testTheTopBarMovesAndZoomsTheWindow() throws {
        try XCTSkipIf(
            UserDefaults(suiteName: UserDefaults.globalDomain)?.string(forKey: "AppleActionOnDoubleClick") != nil,
            "the double-click action of title bars is not the default")
        let data = try UITestData(projects: ["ui-window"])
        let app = data.app(sessions: 1, windowSize: "1100x700", appearance: "light")
        app.launch()
        let window = app.windows["AIDesk"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        // A block: a key path into the frame (`NSValue`) is not readable by KVC.
        expectation(for: NSPredicate { _, _ in abs(window.frame.width - 1100) < 1 }, evaluatedWith: window)
        waitForExpectations(timeout: 10)
        let before = window.frame
        // The middle of the top bar, between the project title and the buttons.
        // From the menu bar, which stays: a point of the window moves with the drag.
        // The menu bar is not at (0, 0) when the window opens on another display.
        let menuBar = app.menuBars.firstMatch
        let screen = menuBar.coordinate(withNormalizedOffset: .zero)
        let bar = screen.withOffset(
            CGVector(dx: before.midX - menuBar.frame.minX, dy: before.minY + 20 - menuBar.frame.minY))
        bar.press(forDuration: 0.2, thenDragTo: bar.withOffset(CGVector(dx: 60, dy: 40)))
        let moved = window.frame
        XCTAssertEqual(moved.minX, before.minX + 60, accuracy: 4, "dragging the top bar did not move the window")
        XCTAssertEqual(moved.minY, before.minY + 40, accuracy: 4)
        XCTAssertEqual(moved.size, before.size)

        let middle = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: moved.width / 2, dy: 20))
        middle.doubleClick()
        let zoomed = NSPredicate { _, _ in window.frame.width > moved.width + 50 }
        expectation(for: zoomed, evaluatedWith: window)
        waitForExpectations(timeout: 5)
        let again = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 300, dy: 20))
        again.doubleClick()
        let restored = NSPredicate { _, _ in abs(window.frame.width - moved.width) < 2 }
        expectation(for: restored, evaluatedWith: window)
        waitForExpectations(timeout: 5)

        // A double click on a button of the top bar is the button's: the side
        // panel hides and comes back, the window keeps its size.
        let panel = app.buttons["toggle-side-panel"]
        panel.doubleClick()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(window.frame.width, moved.width, accuracy: 2, "a double click on a button zoomed the window")
        XCTAssertEqual(panel.value as? String, "on")
        app.terminate()
    }

    /// The gap between two islands resizes them; a hidden island leaves
    /// none behind.
    @MainActor
    func testGapsResizeTheIslands() throws {
        let data = try UITestData(projects: ["ui-gaps"])
        let app = data.app(sessions: 2, windowSize: "1280x760", appearance: "dark")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        let projects = element(app, "projects")
        let terminal = app.groups["terminal-host"]
        let panel = element(app, "diagnostics")
        waitForValue(terminal, "value == 'attached'")
        let projectsWidth = projects.frame.width
        let terminalWidth = terminal.frame.width

        let sidebarGap = element(app, "resize-sidebar")
        XCTAssertTrue(sidebarGap.exists)
        let start = sidebarGap.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: 80, dy: 0)))
        XCTAssertEqual(projects.frame.width, projectsWidth + 80, accuracy: 3, "the sidebar did not widen")
        XCTAssertEqual(terminal.frame.width, terminalWidth - 80, accuracy: 3, "the workspace did not give way")

        let panelWidth = panel.frame.width
        let panelGap = element(app, "resize-side-panel")
        let panelStart = panelGap.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        panelStart.press(forDuration: 0.2, thenDragTo: panelStart.withOffset(CGVector(dx: -60, dy: 0)))
        XCTAssertEqual(panel.frame.width, panelWidth + 60, accuracy: 3, "the side panel did not widen")

        // Hiding the projects gives their width and their gap to the workspace.
        let workspace = terminal.frame.width
        let hiddenWidth = projects.frame.width
        app.buttons["toggle-sidebar"].click()
        XCTAssertTrue(sidebarGap.waitForNonExistence(timeout: 5))
        XCTAssertEqual(terminal.frame.width, workspace + hiddenWidth + 5, accuracy: 3)
        app.terminate()
    }

    /// A click on "All N" while its popup is open closes it, as with the
    /// popover of phase 03; a click outside closes it too.
    @MainActor
    func testThePopupButtonClosesItsOwnPopup() throws {
        let data = try UITestData(projects: ["ui-popup"])
        let app = data.app(sessions: 3, appearance: "light")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        let button = app.buttons["all-sessions"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        let search = app.searchFields["session-search"]
        button.click()
        XCTAssertTrue(search.waitForExistence(timeout: 5), "All N did not open the popup")
        button.click()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5), "All N did not close its popup")
        // Stays closed: the click did not open it again.
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertFalse(search.exists, "the popup opened again")
        button.click()
        XCTAssertTrue(search.waitForExistence(timeout: 5), "All N did not open the popup again")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        app.terminate()
    }
}
