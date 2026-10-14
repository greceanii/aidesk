import Foundation

/// The deterministic test programs in `app/Fixtures/`.
public enum FixturePaths {
    /// `app/` found from this source file, so tests work from `swift test`
    /// and from Xcode without copying resources.
    public static let appDirectory: URL = URL(filePath: #filePath)
        .deletingLastPathComponent()  // AIDeskTestSupport
        .deletingLastPathComponent()  // Sources
        .deletingLastPathComponent()  // AIDeskCore
        .deletingLastPathComponent()  // Packages
        .deletingLastPathComponent()  // app

    public static func fixture(_ name: String) -> String {
        appDirectory.appending(path: "Fixtures").appending(path: name).path
    }

    /// A new empty directory for one test; the caller removes it. `name`
    /// ends the directory name, so a test can put spaces or Unicode in it.
    public static func makeTemporaryDirectory(named name: String = "fixture") throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "aidesk-tests-\(UUID().uuidString)-\(name)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
