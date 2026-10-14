import Foundation
import XCTest

/// A data directory for one UI test: the app keeps its project list there
/// (`--data-root`), never in the user's Application Support. The projects
/// are empty temporary folders; seeded sessions run `app/Fixtures/silent.sh`
/// and no login shell.
final class UITestData {
    let root: URL
    private(set) var projectFolders: [URL] = []

    init(projects names: [String]) throws {
        root = FileManager.default.temporaryDirectory.appending(path: "aidesk-ui-\(UUID().uuidString)")
        var records: [String] = []
        for (index, name) in names.enumerated() {
            let folder = root.appending(path: "projects/\(name)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            projectFolders.append(folder)
            records.append(
                """
                {"id":"\(UUID().uuidString)","name":"\(name)","rootPath":"\(folder.path)",\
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

    static var fixtures: String {
        URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures")
            .path
    }

    /// The app with this data, optionally seeded with fixture sessions and
    /// metadata records in the first project.
    @MainActor
    func app(sessions: Int = 0, records: Int = 0, windowSize: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--data-root", root.appending(path: "data").path, "--fixtures", Self.fixtures]
        if sessions > 0 { app.launchArguments += ["--seed-fixture-sessions", "\(sessions)"] }
        if records > 0 { app.launchArguments += ["--seed-records", "\(records)"] }
        if let windowSize { app.launchArguments += ["--window-size", windowSize] }
        return app
    }
}

@MainActor
extension XCUIElement {
    /// The text a SwiftUI `Text` shows: macOS exposes it as the value.
    var text: String { value as? String ?? "" }
}
