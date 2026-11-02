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
        XCTAssertTrue(app.element("changes-panel").waitForExistence(timeout: 10))
        for group in ["staged", "unstaged", "untracked"] {
            XCTAssertTrue(app.element("changes-group-\(group)").waitForExistence(timeout: 15), "no group \(group)")
        }
        let rows = app.descendants(matching: .any).matching(identifier: "change-row")
        waitFor(rows, "count == 3")
        XCTAssertTrue(app.element("changes-branch").text.contains("main"))

        // A click shows the diff in the editor island, read-only.
        let invoice = rows.matching(NSPredicate(format: "label == 'src/Invoice.php'")).firstMatch
        XCTAssertTrue(invoice.exists)
        invoice.click()
        XCTAssertTrue(app.element("diff-tab").waitForExistence(timeout: 10), "no diff tab")
        XCTAssertTrue(app.element("diff-group").text.contains("Changes"))
        waitFor(app.element("diff-summary"), "value CONTAINS '+1 −0'")
        XCTAssertTrue(app.element("diff-text").exists)
        // Viewing changed nothing in Git.
        XCTAssertEqual(try git(["status", "--porcelain=v1"], in: folder, home: home), before)

        // A new worktree from a new branch, with a shell in it.
        app.choose("New Session in Worktree…", inMenu: "File")
        let sheet = app.element("worktree-sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        app.element("worktree-mode").radioButtons["New worktree"].click()
        let name = app.textFields["worktree-branch-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("2026")
        let path = app.textFields["worktree-path"]
        waitFor(path, "value CONTAINS 'ui-git.worktrees/2026'")
        let submit = app.buttons["worktree-submit"]
        waitFor(submit, "isEnabled == true")
        submit.click()
        XCTAssertTrue(app.element("project-environment").waitForExistence(timeout: 20), "no worktree in the header")
        XCTAssertTrue(app.element("project-environment").text.contains("Worktree · 2026"))
        waitFor(app.element("project-branch"), "value CONTAINS '2026' OR label CONTAINS '2026'")
        let list = try git(["worktree", "list", "--porcelain"], in: folder, home: home)
        XCTAssertTrue(list.contains("branch refs/heads/2026"), list)
        // The shared folder's changes are as they were.
        XCTAssertEqual(try git(["status", "--porcelain=v1"], in: folder, home: home), before)
    }

    /// Step 3 of the handoff's manual checks: attaching a linked worktree
    /// (spaces and Unicode in its path), the header, Files and Changes
    /// following the current tab, the refusals of a checked-out branch and
    /// of a folder that is not empty, and a worktree whose folder is deleted.
    @MainActor
    func testAttachRefusalsAndADeletedWorktree() throws {
        let data = try UITestData(projects: ["ui-wt"])
        let folder = data.projectFolders[0]
        let home = data.root.appending(path: "home")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try git(["init", "-q", "-b", "main"], in: folder, home: home)
        try data.write("<?php\necho 1;\n", to: "src/Cart.php")
        try data.write("ci: old\n", to: "config/ci.yml")
        try git(["add", "-A"], in: folder, home: home)
        try git(["commit", "-q", "-m", "init"], in: folder, home: home)
        try git(["branch", "fix/cart"], in: folder, home: home)
        let worktree = folder.deletingLastPathComponent().appending(path: "ui-wt.worktrees/fix cart ü")
        try git(["worktree", "add", "-q", worktree.path, "fix/cart"], in: folder, home: home)
        try Data("ci: new\n".utf8).write(to: worktree.appending(path: "config/ci.yml"))
        try data.write("<?php\necho 2;\n", to: "src/Cart.php")
        try data.write("new\n", to: "docs/notes ü.md")
        // A folder that is not empty where a new worktree "2027" would go.
        let occupied = folder.deletingLastPathComponent().appending(path: "ui-wt.worktrees/2027")
        try FileManager.default.createDirectory(at: occupied, withIntermediateDirectories: true)
        try Data("keep\n".utf8).write(to: occupied.appending(path: "readme.txt"))
        let before = try git(["status", "--porcelain=v1"], in: folder, home: home)

        let app = data.app(sessions: 1, appearance: Self.appearance, sidePanel: "changes")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        let rows = app.descendants(matching: .any).matching(identifier: "change-row")
        waitFor(rows, "count == 2")
        XCTAssertTrue(app.element("changes-group-untracked").exists)

        // Attach the existing worktree: a shell starts in its folder.
        app.choose("New Session in Worktree…", inMenu: "File")
        XCTAssertTrue(app.element("worktree-sheet").waitForExistence(timeout: 10))
        let candidate = app.element("worktree-candidate")
        XCTAssertTrue(candidate.waitForExistence(timeout: 10), "no candidate")
        let submit = app.buttons["worktree-submit"]
        waitFor(submit, "isEnabled == true")
        submit.click()
        let environment = app.element("project-environment")
        XCTAssertTrue(environment.waitForExistence(timeout: 20), "no worktree in the header")
        XCTAssertTrue(environment.text.contains("Worktree · fix cart ü"), environment.text)
        waitFor(app.element("project-branch"), "value CONTAINS 'fix/cart' OR label CONTAINS 'fix/cart'")
        waitFor(rows, "count == 1")
        XCTAssertTrue(rows.matching(NSPredicate(format: "label == 'config/ci.yml'")).firstMatch.exists)

        // The shared folder's tab switches everything back.
        let tabs = app.buttons.matching(identifier: "tab")
        waitFor(tabs, "count == 2")
        tabs.element(boundBy: 0).click()
        waitFor(environment, "exists == false")
        waitFor(rows, "count == 2")
        tabs.element(boundBy: 1).click()
        waitFor(environment, "exists == true")
        waitFor(rows, "count == 1")

        // A branch checked out elsewhere and a folder that is not empty are refused.
        app.choose("New Session in Worktree…", inMenu: "File")
        let sheet = app.element("worktree-sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        app.element("worktree-mode").radioButtons["New worktree"].click()
        let name = app.textFields["worktree-branch-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("2027")
        let refusals = app.element("worktree-refusals")
        waitFor(refusals, "label CONTAINS 'is not empty' OR value CONTAINS 'is not empty'")
        XCTAssertFalse(submit.isEnabled)
        app.element("worktree-branch-kind").radioButtons["Existing branch"].click()
        let existing = app.element("worktree-existing-branch")
        XCTAssertTrue(existing.waitForExistence(timeout: 5))
        existing.click()
        app.menuItems["fix/cart"].click()
        waitFor(refusals, "label CONTAINS 'is checked out in' OR value CONTAINS 'is checked out in'")
        XCTAssertFalse(submit.isEnabled)
        app.buttons["Cancel"].click()
        waitFor(sheet, "exists == false")

        // The worktree's folder is deleted outside AIDesk: said so, nothing recreated.
        try FileManager.default.removeItem(at: worktree)
        XCTAssertTrue(app.element("changes-missing").waitForExistence(timeout: 20), "no missing-folder banner")
        XCTAssertEqual(tabs.count, 2, "the session went away")
        XCTAssertFalse(FileManager.default.fileExists(atPath: worktree.path), "the folder was recreated")
        let list = try git(["worktree", "list", "--porcelain"], in: folder, home: home)
        XCTAssertFalse(list.contains("branch refs/heads/2027"), list)
        XCTAssertEqual(try git(["status", "--porcelain=v1"], in: folder, home: home), before)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: occupied.path), ["readme.txt"])
    }
}

/// The same in the dark theme (14.13).
final class GitUITestsDark: GitUITests {
    override class var appearance: String { "dark" }
}

/// Phase 17's look at a hostile repository, in a window: its changes and a
/// diff, then a link that leads outside the project, read-only with a banner
/// until Edit Anyway. `Scripts/test.sh ui` makes the fixture outside the
/// runner's sandbox, where its payloads could not run at all, gives its folder
/// in `AIDESK_HOSTILE_REPO`, and afterwards checks that no payload ran and
/// that the file behind the link is unchanged.
class HostileRepositoryUITests: XCTestCase, ThemedUITest {
    class var appearance: String { "light" }

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testChangesAndALinkOutsideThatNeedsEditAnyway() throws {
        guard let repo = ProcessInfo.processInfo.environment["AIDESK_HOSTILE_REPO"] else {
            throw XCTSkip("Scripts/test.sh ui makes the fixture")
        }
        let data = try UITestData(projects: ["repo"], rootPaths: ["repo": repo])

        let changes = data.app(appearance: Self.appearance, sidePanel: "changes")
        changes.launch()
        XCTAssertTrue(changes.windows["AIDesk"].waitForExistence(timeout: 10))
        XCTAssertTrue(changes.element("changes-panel").waitForExistence(timeout: 10))
        XCTAssertTrue(changes.element("changes-group-unstaged").waitForExistence(timeout: 20), "no changed files")

        // A diff of a file with a hostile filter and diff driver.
        let rows = changes.descendants(matching: .any).matching(identifier: "change-row")
        let tracked = rows.matching(NSPredicate(format: "label == 'tracked.txt'")).firstMatch
        XCTAssertTrue(tracked.waitForExistence(timeout: 10), "no row of tracked.txt")
        tracked.click()
        XCTAssertTrue(changes.element("diff-tab").waitForExistence(timeout: 10), "no diff tab")
        XCTAssertTrue(changes.element("diff-text").waitForExistence(timeout: 10), "no diff")
        changes.terminate()

        // The link, from the tree.
        let files = data.app(appearance: Self.appearance, sidePanel: "files")
        files.launch()
        XCTAssertTrue(files.element("files-panel").waitForExistence(timeout: 10))
        let banner = openLink(files, "link-outside.txt", showing: "SECRET-LOOKING")
        let shot = XCTAttachment(screenshot: files.windows["AIDesk"].screenshot())
        shot.name = "edit-anyway-banner-\(Self.appearance)"
        shot.lifetime = .keepAlways
        add(shot)

        // Read-only means it: the script checks the file after the test.
        let text = files.textViews["editor-text"]
        assertTypingIsRefused(in: text)

        // Another link, so that this file stays unchanged. The same keys are
        // refused, then, after Edit Anyway, reach the text: so they did arrive.
        _ = openLink(files, "link-editable.txt", showing: "second link")
        assertTypingIsRefused(in: text)
        files.element("outside-link-edit").click()
        wait(for: banner, "exists == false", "the banner stayed")
        XCTAssertFalse(files.element("editor-mode").exists, "still read-only")
        text.click()
        text.typeText("2027")
        wait(for: text, "value CONTAINS '2027'", "typing did not reach the text")
        // The script checks that this reached the file, and through the link.
        wait(for: files.staticTexts["editor-saved"], "value BEGINSWITH 'Saved '", "not saved")
    }

    /// Opens a link from the tree: its text, read-only, under the banner.
    @MainActor
    private func openLink(_ app: XCUIApplication, _ name: String, showing part: String) -> XCUIElement {
        let link = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name))
            .matching(NSPredicate(format: "identifier IN {'tree-folder', 'tree-file'}")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 15), "no \(name) in the tree")
        link.click()
        wait(for: app.textViews["editor-text"], "value CONTAINS '\(part)'", "\(name) did not open")
        let banner = app.element("editor-outside-link")
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "no banner")
        XCTAssertTrue(app.element("editor-mode").exists, "the link is not read-only")
        return banner
    }

    @MainActor
    private func assertTypingIsRefused(in text: XCUIElement) {
        let before = text.value as? String
        text.click()
        text.typeText("2026")
        Thread.sleep(forTimeInterval: 2.5)
        XCTAssertEqual(text.value as? String, before, "typing changed a read-only text")
    }

    private func wait(for element: XCUIElement, _ condition: String, _ message: String) {
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: condition), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 10), .completed, message)
    }
}

final class HostileRepositoryUITestsDark: HostileRepositoryUITests {
    override class var appearance: String { "dark" }
}
