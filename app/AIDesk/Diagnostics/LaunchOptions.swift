import AIDeskCore
import AppKit
import OSLog

/// Command-line options for tests and measurements. Without any, the app
/// keeps the user's project list in Application Support.
///
/// - `--data-root <dir>`: the project list is `<dir>/projects.json` instead
///   (UI tests). The seed options work only together with it, so test data
///   never enters the user's list.
/// - `--fixtures <dir>`: the fixture programs (`app/Fixtures`).
/// - `--seed-fixture-sessions <n>`: n sessions running `silent.sh` in the
///   first project; they need no login shell and no CLI.
/// - `--seed-records <n>`: n session records without a run in the first
///   project, all with closed tabs and every fourth archived: metadata for
///   the popup, never a terminal.
/// - `--window-size <w>x<h>`: the main window's content size at launch
///   (UI tests of the minimum size; the window never gets smaller than it).
/// - `--perf-smoke …` (`PerfSmoke.Options`) and the unit-test host keep the
///   list in memory only.
struct LaunchOptions {
    var dataRoot: URL?
    var fixtures: URL?
    var seedFixtureSessions = 0
    var seedRecords = 0
    var windowSize: CGSize?
    var isPerfSmoke = false
    var isTestHost = false

    init(arguments: [String], environment: [String: String]) {
        func value(_ name: String) -> String? {
            guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        dataRoot = value("--data-root").map { URL(filePath: $0, directoryHint: .isDirectory) }
        fixtures = value("--fixtures").map { URL(filePath: $0, directoryHint: .isDirectory) }
        if dataRoot != nil {
            seedFixtureSessions = value("--seed-fixture-sessions").flatMap(Int.init) ?? 0
            seedRecords = value("--seed-records").flatMap(Int.init) ?? 0
            let size = value("--window-size")?.split(separator: "x").compactMap { Double($0) }
            if let size, size.count == 2 { windowSize = CGSize(width: size[0], height: size[1]) }
        }
        isPerfSmoke = arguments.contains("--perf-smoke")
        // Unit tests are hosted in the app; they must not read the user's data.
        isTestHost = environment["XCTestConfigurationFilePath"] != nil
    }

    static var current: LaunchOptions {
        LaunchOptions(arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment)
    }

    func projectStore() -> any ProjectStore {
        if let dataRoot {
            return JSONProjectStore(
                file: AppPaths(root: dataRoot, caches: dataRoot.appending(path: "Caches")).projectList)
        }
        if isPerfSmoke || isTestHost { return InMemoryProjectStore() }
        do {
            return JSONProjectStore(
                file: try AppPaths.standard(bundleIdentifier: AppModel.bundleIdentifier).projectList)
        } catch {
            Logger(subsystem: AppModel.bundleIdentifier, category: "projects")
                .error("no Application Support directory: \(String(describing: error), privacy: .public)")
            return InMemoryProjectStore()
        }
    }

    /// Sets the main window's size once SwiftUI has made the window (UI tests).
    @MainActor
    func applyWindowSize() async {
        guard let windowSize else { return }
        for _ in 0..<50 {
            if let window = NSApp.windows.first(where: { $0.title == "AIDesk" && $0.isVisible }) {
                window.setContentSize(windowSize)
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Adds the seeded sessions to the first project of the list (UI tests).
    @MainActor
    func seed(_ model: AppModel) {
        guard dataRoot != nil, let project = ProjectSection.sidebarOrder(of: model.projects.projects).first else {
            return
        }
        if seedFixtureSessions > 0, let fixtures {
            let script = fixtures.appending(path: "silent.sh").path
            let environment = ProcessInfo.processInfo.environment
            for number in 1...seedFixtureSessions {
                _ = try? model.addResolvedSession(title: "Session \(number)", in: project) { run in
                    ResolvedLaunch(
                        executable: "/bin/zsh", arguments: ["-f", script],
                        workingDirectory: model.projects.project(project)?.rootPath ?? NSTemporaryDirectory(),
                        environment: ChildEnvironment.make(
                            appEnvironment: environment, path: "/usr/bin:/bin:/usr/sbin:/sbin", lang: "en_US.UTF-8",
                            run: run))
                }
            }
        }
        for number in stride(from: 1, through: seedRecords, by: 1) {
            let provider: SessionProvider =
                number.isMultiple(of: 3) ? .codex : number.isMultiple(of: 2) ? .claude : .shell
            model.addRecord(
                title: String(format: "Record %04d", number), provider: provider, in: project,
                visibility: number.isMultiple(of: 4) ? .archived : .hidden)
        }
    }
}
