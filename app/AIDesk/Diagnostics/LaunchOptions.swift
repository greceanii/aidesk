import AIDeskCore
import AIDeskStore
import AppKit
import OSLog

/// Command-line options for tests and measurements. Without any, the app
/// keeps the user's data in Application Support (`metadata.sqlite`, the
/// recordings; phase 05).
///
/// - `--data-root <dir>`: the database, the recordings and the phase 03
///   `projects.json` to import are in `<dir>` instead (UI tests). The seed
///   options work only together with it, so test data never enters the
///   user's database.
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
/// - `--seed-store <projects>x<sessions>` (phase 05): with `--data-root`,
///   an empty database is filled with that many projects and sessions
///   (`StoreSeed`, the P-A launch measurement).
/// - `--side-panel files|changes|session|timeline` (phases 06–08): the side panel's tab at
///   launch; the UI tests that read the runtime counters choose `session`.
/// - `--perf-smoke …` (`PerfSmoke.Options`) keeps its data in a temporary
///   directory of its own; the unit-test host keeps it in memory only.
/// - `--already-running-quietly` (phase 10): with `--data-root`, a second
///   copy on the same data says so on stderr instead of an alert, then
///   quits as it would (the recovery checks launch two copies).
///
/// The event socket of agent hooks goes under `--data-root`, or the app's
/// data directory; the unit-test host has none (its tests make their own).
struct LaunchOptions {
    var dataRoot: URL?
    var fixtures: URL?
    var seedFixtureSessions = 0
    var seedAgentSessions = 0
    var seedRecords = 0
    /// Projects × sessions for an empty database (`--seed-store`).
    var seedStore: (projects: Int, sessions: Int)?
    var notifications: String?
    var windowSize: CGSize?
    var appearance: AppearanceMode?
    var sidePanelTab: SidePanelTab?
    var isPerfSmoke = false
    var isTestHost = false
    /// A second copy quits without its alert (`--already-running-quietly`).
    var quitsQuietlyWhenRunning = false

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
            let store = value("--seed-store")?.split(separator: "x").compactMap { Int($0) }
            if let store, store.count == 2 { seedStore = (store[0], store[1]) }
            let size = value("--window-size")?.split(separator: "x").compactMap { Double($0) }
            if let size, size.count == 2 { windowSize = CGSize(width: size[0], height: size[1]) }
            quitsQuietlyWhenRunning = arguments.contains("--already-running-quietly")
        }
        appearance = value("--appearance").flatMap(AppearanceMode.init)
        sidePanelTab = value("--side-panel").flatMap(SidePanelTab.init)
        notifications = value("--notifications")
        isPerfSmoke = arguments.contains("--perf-smoke")
        // Unit tests are hosted in the app; they must not read the user's data.
        isTestHost = environment["XCTestConfigurationFilePath"] != nil
    }

    static var current: LaunchOptions {
        LaunchOptions(arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment)
    }

    /// The store of this launch and where its recordings go.
    struct OpenedStore {
        let store: any SessionStore
        /// Where recordings go; nil records nothing.
        let paths: AppPaths?
        /// The SQLite store, for the import, the seed and the checkpoint at Quit.
        let database: SQLiteSessionStore?
        /// Why the user's data could not be opened: the launch saves nothing.
        let problem: String?
    }

    /// Where this launch keeps its data.
    enum DataLocation {
        /// The unit-test host keeps everything in memory.
        case memory
        case folder(AppPaths)
        case unavailable(String)
    }

    /// `--data-root`, a fresh temporary directory for perf-smoke, or the
    /// user's Application Support.
    func dataLocation() -> DataLocation {
        if isTestHost { return .memory }
        if let dataRoot { return .folder(AppPaths(root: dataRoot, caches: dataRoot.appending(path: "Caches"))) }
        if isPerfSmoke {
            let root = FileManager.default.temporaryDirectory.appending(
                path: "aidesk-perf-smoke-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
            return .folder(AppPaths(root: root, caches: root.appending(path: "Caches")))
        }
        do {
            return .folder(try AppPaths.standard(bundleIdentifier: AppModel.bundleIdentifier))
        } catch {
            return .unavailable("There is no Application Support directory: \(error).")
        }
    }

    /// One AIDesk per data directory (phase 10, RISKS Q34): taken before
    /// the store is opened. Nil when the launch keeps no data.
    func lockDataDirectory() -> (lock: DataDirectoryLock.Outcome, root: URL)? {
        guard case .folder(let paths) = dataLocation() else { return nil }
        return (DataDirectoryLock.acquire(root: paths.root), paths.root)
    }

    /// The database of `--data-root`, of perf-smoke or of the user; in
    /// memory for the unit-test host. A database that cannot be opened is
    /// never replaced: the launch keeps everything in memory and says so.
    func openStore() -> OpenedStore {
        let paths: AppPaths
        switch dataLocation() {
        case .memory: return OpenedStore(store: InMemorySessionStore(), paths: nil, database: nil, problem: nil)
        case .unavailable(let problem): return inMemory(problem: problem)
        case .folder(let found): paths = found
        }
        do {
            let database = try SQLiteSessionStore(url: paths.metadataDatabase)
            do {
                try paths.excludeTranscriptsFromBackup()
            } catch {
                // Recording still works; the folder is then in the backup.
                Logger(subsystem: AppModel.bundleIdentifier, category: "store")
                    .error("the recordings are not excluded from backups: \(error, privacy: .public)")
            }
            return OpenedStore(store: database, paths: paths, database: database, problem: nil)
        } catch {
            return inMemory(problem: "\(error)")
        }
    }

    private func inMemory(problem: String) -> OpenedStore {
        Logger(subsystem: AppModel.bundleIdentifier, category: "store")
            .error("the saved data is not used: \(problem, privacy: .public)")
        return OpenedStore(store: InMemorySessionStore(), paths: nil, database: nil, problem: problem)
    }

    /// Where the theme choice is kept: never the user's defaults for a test
    /// or a measurement.
    @MainActor
    func preferenceStore() -> (any PreferenceStore)? {
        if let dataRoot { return FilePreferenceStore(url: dataRoot.appending(path: "preferences.plist")) }
        if isPerfSmoke || isTestHost { return nil }
        return DefaultsPreferenceStore()
    }

    /// The activity log of the beta (`ActivityLog`) only for the user's own launches.
    var keepsActivityLog: Bool { dataRoot == nil && !isPerfSmoke && !isTestHost }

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

    /// Sets the main window's size once SwiftUI has made the window (UI tests),
    /// in the middle of the screen with the menu bar. The frame AppKit restores
    /// is the one the app saved last, on any screen: one saved on a side
    /// screen put the test's window across two screens, where XCUITest's
    /// drags, typing and clicks missed (the user's UI run, 2026-11-05).
    @MainActor
    func applyWindowSize(_ model: AppModel) async {
        guard let windowSize, let window = await MainWindow.ensure(using: model) else { return }
        window.setContentSize(windowSize)
        guard let visible = NSScreen.screens.first?.visibleFrame else { return }
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2))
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
