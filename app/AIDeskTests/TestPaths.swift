import Foundation

/// The fixtures in `app/Fixtures` and temporary directories for the app's tests.
///
/// The app tests do not link `AIDeskTestSupport`: linking the package into
/// the test bundle as well as the app makes Xcode build `AIDeskCore` a second
/// time, as a framework, and the tests would see two copies of every domain
/// type. These few lines are repeated instead.
enum FixturePaths {
    /// `app/` found from this source file.
    static let appDirectory: URL = URL(filePath: #filePath)
        .deletingLastPathComponent()  // AIDeskTests
        .deletingLastPathComponent()  // app

    static func fixture(_ name: String) -> String {
        appDirectory.appending(path: "Fixtures").appending(path: name).path
    }

    /// A new empty directory for one test; the caller removes it.
    static func makeTemporaryDirectory(named name: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "aidesk-tests-\(UUID().uuidString)-\(name)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
