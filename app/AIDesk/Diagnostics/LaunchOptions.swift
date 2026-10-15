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
///   project ("Record aaa", "Record aab", …), all with closed tabs and every
///   fourth archived: metadata for the popup, never a terminal.
/// - `--window-size <w>x<h>`: the main window's content size at launch
///   (UI tests of the minimum size; the window never gets smaller than it).
/// - `--appearance system|light|dark`: the theme for this launch (tests,
///   snapshots, perf-smoke); a choice in the View menu is then not stored.
///   With `--data-root` the choice is kept in `<dir>/preferences.plist`
///   instead of the user defaults.
/// - `--seed-agent-sessions <n>` (phase 04): n Claude Code sessions in the
///   second project (the first when there is one) that run
///   `Fixtures/agent-events.sh <dir>/agents/Agent <k>`: a test drops action
///   files there to send hook events and terminal signals.
/// - `--notifications record|system`: `record` keeps notices and the Dock
///   counter in memory (shown in the side panel) instead of asking macOS;
///   the default with `--data-root`, for perf-smoke and the unit-test host.
/// - `--perf-smoke …` (`PerfSmoke.Options`) and the unit-test host keep the
///   list in memory only.
///
/// The event socket of agent hooks goes under `--data-root`, or the app's
/// data directory; the unit-test host has none (its tests make their own).
struct LaunchOptions {
    var dataRoot: URL?
    var fixtures: URL?
    var seedFixtureSessions = 0
    var seedAgentSessions = 0
    var seedRecords = 0
    var notifications: String?
    var windowSize: CGSize?
    var appearance: AppearanceMode?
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
            seedAgentSessions = value("--seed-agent-sessions").flatMap(Int.init) ?? 0
            seedRecords = value("--seed-records").flatMap(Int.init) ?? 0
            let size = value("--window-size")?.split(separator: "x").compactMap { Double($0) }
            if let size, size.count == 2 { windowSize = CGSize(width: size[0], height: size[1]) }
        }
        appearance = value("--appearance").flatMap(AppearanceMode.init)
        notifications = value("--notifications")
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

    /// Where the theme choice is kept: never the user's defaults for a test
    /// or a measurement.
    @MainActor
    func preferenceStore() -> (any PreferenceStore)? {
        if let dataRoot { return FilePreferenceStore(url: dataRoot.appending(path: "preferences.plist")) }
        if isPerfSmoke || isTestHost { return nil }
        return DefaultsPreferenceStore()
    }

    /// macOS notifications only for the user's own launches.
    var usesSystemNotifications: Bool {
        if let notifications { return notifications == "system" }
        return dataRoot == nil && !isPerfSmoke && !isTestHost
    }

    /// Where the event socket goes: the test data, a private directory for
    /// perf-smoke, the app's data directory; none in the unit-test host.
    func agentEventsRoot() -> URL? {
        if let dataRoot { return dataRoot }
        if isTestHost { return nil }
        if isPerfSmoke { return FileManager.default.temporaryDirectory.appending(path: "aidesk-perf-smoke") }
        return try? AppPaths.standard(bundleIdentifier: AppModel.bundleIdentifier).root
    }

    /// Sets the main window's size once SwiftUI has made the window (UI tests).
    @MainActor
    func applyWindowSize(_ model: AppModel) async {
        guard let windowSize else { return }
        await MainWindow.ensure(using: model)?.setContentSize(windowSize)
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
        if seedAgentSessions > 0, let fixtures, let dataRoot {
            let order = ProjectSection.sidebarOrder(of: model.projects.projects)
            let target = order.count > 1 ? order[1] : project
            let script = fixtures.appending(path: "agent-events.sh").path
            let environment = ProcessInfo.processInfo.environment
            for number in 1...seedAgentSessions {
                let title = "Agent \(number)"
                let actions = dataRoot.appending(path: "agents").appending(path: title).path
                _ = try? model.addResolvedSession(title: title, in: target, provider: .claude) { run in
                    ResolvedLaunch(
                        executable: "/bin/zsh", arguments: ["-f", script, actions],
                        workingDirectory: model.projects.project(target)?.rootPath ?? NSTemporaryDirectory(),
                        environment: ChildEnvironment.make(
                            appEnvironment: environment, path: "/usr/bin:/bin:/usr/sbin:/sbin", lang: "en_US.UTF-8",
                            run: run, agent: model.hub.endpoint?.environment ?? [:]),
                        hooks: model.hub.endpoint == nil ? .unavailable(reason: model.hub.problem ?? "") : .attached)
                }
            }
        }
        for number in stride(from: 1, through: seedRecords, by: 1) {
            let provider: SessionProvider =
                number.isMultiple(of: 3) ? .codex : number.isMultiple(of: 2) ? .claude : .shell
            model.addRecord(
                title: "Record \(Self.letters(number))", provider: provider, in: project,
                visibility: number.isMultiple(of: 4) ? .archived : .hidden)
        }
    }

    /// 1 → "aaa", 2 → "aab", …: record names without digits, so a UI test
    /// can find "Session 20" by typing "20". Digits are what XCUITest can
    /// type under any keyboard layout; letters it drops under a non-Latin one.
    static func letters(_ number: Int) -> String {
        var value = number - 1
        var text = ""
        for _ in 0..<3 {
            text = String(UnicodeScalar(UInt8(97 + value % 26))) + text
            value /= 26
        }
        return text
    }
}
