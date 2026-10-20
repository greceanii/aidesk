import XCTest

/// Phase 07 regression 6 of `TESTING.md` in a temporary repository: the
/// Changes tab keeps staged, changed and untracked files apart, a click
/// shows the diff in the editor island; "New Session in Worktree…" makes a
/// worktree from a new branch and starts a session there, and the header
/// shows its environment and branch. Typing uses digits only (`FilesUITests`).
class GitUITests: XCTestCase, ThemedUITest {
    class var appearance: String { "light" }

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func waitFor(_ object: Any, _ predicate: String, timeout: TimeInterval = 15) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: object)
        waitForExpectations(timeout: timeout)
    }

    /// The fixture's own Git, with a home folder of its own.
    @discardableResult
    private func git(_ arguments: [String], in folder: URL, home: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(
            filePath: ["/opt/homebrew/bin/git", "/usr/local/bin/git", "/usr/bin/git"].first {
                FileManager.default.isExecutableFile(atPath: $0)
            } ?? "/usr/bin/git")
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.environment = [
            "PATH": "/usr/bin:/bin", "HOME": home.path, "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "Fixture", "GIT_AUTHOR_EMAIL": "fixture@example.invalid",
            "GIT_COMMITTER_NAME": "Fixture", "GIT_COMMITTER_EMAIL": "fixture@example.invalid",
        ]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "git \(arguments.joined(separator: " "))")
        return String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }

    @MainActor
    func testChangesDiffAndANewWorktree() throws {
        let data = try UITestData(projects: ["ui-git"])
        let folder = data.projectFolders[0]
        let home = data.root.appending(path: "home")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try git(["init", "-q", "-b", "main"], in: folder, home: home)
        try data.write("<?php\necho 1;\n", to: "src/Invoice.php")
        try data.write("<?php\necho 2;\n", to: "src/Staged.php")
        try git(["add", "-A"], in: folder, home: home)
        try git(["commit", "-q", "-m", "init"], in: folder, home: home)
        try data.write("<?php\necho 1;\necho 2026;\n", to: "src/Invoice.php")
        try data.write("<?php\necho 3;\n", to: "src/Staged.php")
        try git(["add", "src/Staged.php"], in: folder, home: home)
        try data.write("new\n", to: "notes.txt")
        let before = try git(["status", "--porcelain=v1"], in: folder, home: home)

        let app = data.app(appearance: Self.appearance, sidePanel: "changes")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "changes-panel").waitForExistence(timeout: 10))
        for group in ["staged", "unstaged", "untracked"] {
            XCTAssertTrue(element(app, "changes-group-\(group)").waitForExistence(timeout: 15), "no group \(group)")
        }
        let rows = app.descendants(matching: .any).matching(identifier: "change-row")
        waitFor(rows, "count == 3")
        XCTAssertTrue(element(app, "changes-branch").text.contains("main"))

        // A click shows the diff in the editor island, read-only.
        let invoice = rows.matching(NSPredicate(format: "label == 'src/Invoice.php'")).firstMatch
        XCTAssertTrue(invoice.exists)
        invoice.click()
        XCTAssertTrue(element(app, "diff-tab").waitForExistence(timeout: 10), "no diff tab")
        XCTAssertTrue(element(app, "diff-group").text.contains("Changes"))
        waitFor(element(app, "diff-summary"), "value CONTAINS '+1 −0'")
        XCTAssertTrue(element(app, "diff-text").exists)
        // Viewing changed nothing in Git.
        XCTAssertEqual(try git(["status", "--porcelain=v1"], in: folder, home: home), before)

        // A new worktree from a new branch, with a shell in it.
        app.choose("New Session in Worktree…", inMenu: "File")
        let sheet = element(app, "worktree-sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        element(app, "worktree-mode").radioButtons["New worktree"].click()
        let name = app.textFields["worktree-branch-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("2026")
        let path = app.textFields["worktree-path"]
        waitFor(path, "value CONTAINS 'ui-git.worktrees/2026'")
        let submit = app.buttons["worktree-submit"]
        waitFor(submit, "isEnabled == true")
        submit.click()
        XCTAssertTrue(element(app, "project-environment").waitForExistence(timeout: 20), "no worktree in the header")
        XCTAssertTrue(element(app, "project-environment").text.contains("Worktree · 2026"))
        waitFor(element(app, "project-branch"), "value CONTAINS '2026' OR label CONTAINS '2026'")
        let list = try git(["worktree", "list", "--porcelain"], in: folder, home: home)
        XCTAssertTrue(list.contains("branch refs/heads/2026"), list)
        // The shared folder's changes are as they were.
        XCTAssertEqual(try git(["status", "--porcelain=v1"], in: folder, home: home), before)
    }
}

/// The same in the dark theme (14.13).
final class GitUITestsDark: GitUITests {
    override class var appearance: String { "dark" }
}
