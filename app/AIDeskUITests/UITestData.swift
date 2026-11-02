import Foundation
import XCTest

/// A data directory for one UI test: the app keeps its project list there
/// (`--data-root`), never in the user's Application Support. The projects
/// are empty temporary folders unless `rootPaths` names one; seeded sessions run `app/Fixtures/silent.sh`
/// and no login shell.
final class UITestData {
    let root: URL
    private(set) var projectFolders: [URL] = []

    /// A name in `rootPaths` is a project in a folder that exists already.
    init(projects names: [String], rootPaths: [String: String] = [:]) throws {
        // Letters only: the tests search by digits, which a path must not contain.
        let name = String((0..<12).map { _ in "abcdefghijklmnopqrstuvwxyz".randomElement()! })
        root = FileManager.default.temporaryDirectory.appending(path: "aidesk-ui-\(name)")
        var records: [String] = []
        for (index, name) in names.enumerated() {
            let folder: URL
            if let existing = rootPaths[name] {
                folder = URL(filePath: existing)
            } else {
                folder = root.appending(path: "projects/\(name)")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            // A path from outside this class: it can hold what JSON must escape.
            let rootPath = String(decoding: try JSONEncoder().encode(folder.path), as: UTF8.self)
            projectFolders.append(folder)
            records.append(
                """
                {"id":"\(UUID().uuidString)","name":"\(name)","rootPath":\(rootPath),\
                "isFavorite":false,"sortOrder":\(index),"createdAt":"2026-10-14T08:00:00.000Z"}
                """)
        }
        let list = "{\"formatVersion\":1,\"projects\":[\(records.joined(separator: ","))]}"
        try FileManager.default.createDirectory(at: root.appending(path: "data"), withIntermediateDirectories: true)
        try Data(list.utf8).write(to: root.appending(path: "data/projects.json"))
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// Writes a file into a project's folder (phase 06).
    @discardableResult
    func write(_ text: String, to path: String, inProject index: Int = 0) throws -> URL {
        let file = projectFolders[index].appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        return file
    }

    /// Makes the seeded agent session `Agent <number>` do `action`
    /// (`Fixtures/agent-events.sh`), such as `hook PermissionRequest`.
    func play(_ action: String, agent number: Int) throws {
        let directory = root.appending(path: "data/agents/Agent \(number)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        playCount += 1
        try action.write(
            to: directory.appending(path: String(format: "%04d.event", playCount)), atomically: true, encoding: .utf8)
    }

    private var playCount = 0

    static var fixtures: String {
        URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures")
            .path
    }

    /// The app with this data, optionally seeded with fixture sessions and
    /// metadata records in the first project, in the given theme (`light`,
    /// `dark`; nil keeps the choice stored in the data directory). The side
    /// panel shows the session's details and counters, which most tests
    /// read; the file tests ask for `files` (phase 06).
    @MainActor
    func app(
        sessions: Int = 0, agents: Int = 0, records: Int = 0, windowSize: String? = nil, appearance: String? = nil,
        sidePanel: String = "session"
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--data-root", root.appending(path: "data").path, "--fixtures", Self.fixtures, "--side-panel", sidePanel,
        ]
        if let appearance { app.launchArguments += ["--appearance", appearance] }
        if sessions > 0 { app.launchArguments += ["--seed-fixture-sessions", "\(sessions)"] }
        if agents > 0 { app.launchArguments += ["--seed-agent-sessions", "\(agents)"] }
        if records > 0 { app.launchArguments += ["--seed-records", "\(records)"] }
        if let windowSize { app.launchArguments += ["--window-size", windowSize] }
        return app
    }
}

/// The phase 02–03 UI tests run in both themes (14.13): a test class runs
/// them in the light theme, its `…Dark` subclass in the dark one.
protocol ThemedUITest {
    static var appearance: String { get }
}

@MainActor
extension XCUIApplication {
    /// The element with this accessibility identifier, of any type.
    func element(_ identifier: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Chooses an item of a menu's submenu, such as View → Appearance → Dark.
    func choose(_ item: String, inSubmenu submenu: String, ofMenu menu: String) {
        let bar = menuBars.menuBarItems[menu]
        bar.click()
        bar.menuItems[submenu].hover()
        bar.menuItems[submenu].menuItems[item].click()
    }

    /// Chooses a menu command. Commands with a letter shortcut are chosen
    /// from the menu: XCUITest cannot type Command+letter while a non-Latin
    /// keyboard layout (the user's Russian one) is active, though AppKit
    /// matches such keys for a person typing. The shortcuts themselves are
    /// checked against the menu by `HotkeyTests`.
    func choose(_ item: String, inMenu menu: String) {
        let bar = menuBars.menuBarItems[menu]
        bar.click()
        bar.menuItems[item].click()
    }
}

@MainActor
extension XCUIElement {
    /// The text a SwiftUI `Text` shows: macOS exposes it as the value.
    var text: String { value as? String ?? "" }
}
