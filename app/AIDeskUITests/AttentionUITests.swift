import XCTest

/// Phase 04, `TESTING.md` UI regression 8: a hidden session of another
/// project asks for a permission (the fixture runs the real `aidesk-hook`)
/// → the project badge, the Attention section, the banner, a notification
/// (recorded: UI tests never ask macOS for the permission) and the Dock
/// counter; Session → Show Next Waiting Session (⇧⌘U) opens exactly that
/// session, which is then read.
class AttentionUITests: XCTestCase {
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
    func testAWaitingSessionElsewhereIsShownNotifiedAndOpened() throws {
        let data = try UITestData(projects: ["ui-here", "ui-there"])
        defer { _ = data }
        let app = data.app(sessions: 1, agents: 1, appearance: Self.appearance)
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        waitForValue(app.staticTexts["project-title"], "value == 'ui-here'")
        waitForValue(app.staticTexts["runtime.agent-events"], "value BEGINSWITH 'listening'")

        try data.play("hook UserPromptSubmit", agent: 1)
        try data.play("hook PermissionRequest", agent: 1)

        let there = app.descendants(matching: .any).matching(identifier: "project-row")
            .matching(NSPredicate(format: "label == 'ui-there'")).firstMatch
        waitForValue(there, "value CONTAINS '1 needs attention'")
        XCTAssertTrue(app.descendants(matching: .any)["attention-row"].waitForExistence(timeout: 5))
        let banner = app.descendants(matching: .any)["attention-banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        XCTAssertEqual(banner.label, "Claude Code in ui-there is waiting for permission")
        waitForValue(app.staticTexts["runtime.notifications"], "value BEGINSWITH 'recorded: 1 posted'")
        waitForValue(app.staticTexts["runtime.notifications"], "value ENDSWITH 'badge 1'")
        // The visible session of this project is not the one waiting.
        XCTAssertEqual(app.staticTexts["runtime.attention"].text, "1")

        app.choose("Show Next Waiting Session", inMenu: "Session")
        waitForValue(app.staticTexts["project-title"], "value == 'ui-there'")
        waitForValue(app.staticTexts["pane-title"], "value == 'Claude Code · Agent 1'")
        // With the task's time since phase 08: "waiting for permission · 4s".
        waitForValue(app.staticTexts["agent-state"], "value BEGINSWITH 'waiting for permission'")
        // Shown in the key window: read, the notice withdrawn, no badge.
        waitForValue(app.staticTexts["runtime.attention"], "value == '0'")
        waitForValue(app.staticTexts["runtime.notifications"], "value == 'recorded: 1 posted, 1 withdrawn, badge 0'")
        XCTAssertFalse(banner.exists)

        // The agent goes on after the permission: working, nothing to read.
        try data.play("hook PostToolUse", agent: 1)
        waitForValue(app.staticTexts["agent-state"], "value BEGINSWITH 'working · '")
        XCTAssertEqual(app.staticTexts["runtime.attention"].text, "0")
    }
}

/// The same in the dark theme.
final class AttentionUITestsDark: AttentionUITests {
    override class var appearance: String { "dark" }
}
