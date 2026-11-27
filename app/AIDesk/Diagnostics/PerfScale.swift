import AIDeskCore
import AppKit
import OSLog

/// The full-scale measurements of phase 09 (`PERFORMANCE.md` P-A…P-F), run
/// by the Release app with `--data-root <dir> --perf-scale <result.json>
/// --scale-profile <a|b|d|e|workday|agents> --fixtures <dir>`; `Scripts/perf-scale.sh`
/// and `Scripts/perf-soak.sh` start it like Finder. Only fixture programs run,
/// in fixture folders under the data directory; nothing reads the user's data.
///
/// - `a` (P-A): 50 projects and 1000 saved sessions (`--seed-store 50x20`),
///   no process: idle CPU and memory, the session popup's search typed key
///   by key, the store search of titles and notes, switches to saved sessions.
/// - `b` (P-B, then P-C): the same metadata plus 30 fixture PTYs in three
///   projects, 25 waiting and 5 printing: the memory each hidden run adds,
///   CPU with the output hidden and shown, switches near and far, the popup
///   with 1030 sessions; then the split with two streaming terminals shown.
/// - `d` (P-D): 60 fixture PTYs with a defined, recorded stream: descriptors,
///   hooks, disk throughput, whether hidden runs keep draining, a burst.
/// - `e` (P-E): 100 create / run / close cycles: descriptors, zombies,
///   threads, the objects and runtime entries left behind, the memory curve.
/// - `workday` (P-F, `PerfWorkday`): hours of a working profile with samples.
/// - `agents` (phase 11.8, F4): agents shaped like Claude Code's working
///   screen with the window shown (`PerfScale+Agents`).
/// - `batch3` (phase 22): 11 tab groups and 44 tabs, Tab Overview, a very
///   large picture (`PerfScale+Batch3`).
///
/// Hidden runs are never stopped or frozen for a number (`AGENTS.md`, rule
/// 10): every stop here ends a run the measurement itself started.
@MainActor
final class PerfScale {
    enum Profile: String {
        case a, b, d, e, workday, agents, batch3
    }

    struct Options {
        var output: URL
        var fixtures: URL
        var profile: Profile
        var warmup: Duration = .seconds(60)
        var sample: Duration = .seconds(60)
        var cycles = 100
        /// How a cycle ends: deleted (P-E) or archived with its scrollback
        /// full (`--cycle-end archive`: what finished sessions kept in a
        /// launch cost).
        var archivesCycles = false
        /// The workday's length and its sample interval.
        var duration: Duration = .seconds(8 * 3600)
        var interval: Duration = .seconds(60)
        /// The workday's samples, one JSON object a line.
        var samples: URL?
        /// The recordings' total limit for this launch (the workday checks
        /// the rotation within hours); nil keeps the setting.
        var recordingLimitBytes: Int64?

        /// `--perf-scale <result.json> --scale-profile <p> --fixtures <dir>
        /// [--warmup s] [--sample s] [--cycles n] [--cycle-end delete|archive] [--duration s] [--interval s]
        /// [--samples file] [--recording-limit-mb n]`; nil without them.
        init?(arguments: [String]) {
            func value(_ name: String) -> String? {
                guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
                return arguments[index + 1]
            }
            guard let output = value("--perf-scale"), let fixtures = value("--fixtures"),
                let profile = value("--scale-profile").flatMap(Profile.init)
            else { return nil }
            self.output = URL(filePath: output)
            self.fixtures = URL(filePath: fixtures, directoryHint: .isDirectory)
            self.profile = profile
            if let seconds = value("--warmup").flatMap(Int.init) { warmup = .seconds(seconds) }
            if let seconds = value("--sample").flatMap(Int.init) { sample = .seconds(seconds) }
            if let count = value("--cycles").flatMap(Int.init) { cycles = count }
            archivesCycles = value("--cycle-end") == "archive"
            if let seconds = value("--duration").flatMap(Int.init) { duration = .seconds(seconds) }
            if let seconds = value("--interval").flatMap(Int.init) { interval = .seconds(seconds) }
            samples = value("--samples").map { URL(filePath: $0) }
            recordingLimitBytes = value("--recording-limit-mb").flatMap(Int64.init).map { $0 << 20 }
        }
    }

    let model: AppModel
    let options: Options
    let dataRoot: URL
    let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "perf-scale")
    let signposter = OSSignposter(subsystem: AppModel.bundleIdentifier, category: "perf-scale")
    let clock = ContinuousClock()
    let heartbeat = Heartbeat()
    var window: NSWindow?

    init(model: AppModel, options: Options, dataRoot: URL) {
        self.model = model
        self.options = options
        self.dataRoot = dataRoot
    }

    func run() async {
        var result: [String: Any] = ["profile": options.profile.rawValue]
        PerfProbe.isOn = true
        if let limit = options.recordingLimitBytes {
            model.persistence.policy.totalLimitBytes = limit
            model.persistence.enforceRetention()
        }
        do {
            result["environment"] = environment
            window = await placeWindow()
            switch options.profile {
            case .a: try await savedSessions(into: &result)
            case .b: try await liveSessions(into: &result)
            case .d: try await wideLoad(into: &result)
            case .e: try await cycles(into: &result)
            case .workday: try await PerfWorkday(scale: self).run(into: &result)
            case .agents: try await workingAgents(into: &result)
            case .batch3: try await batch3(into: &result)
            }
        } catch {
            result["error"] = "\(error)"
            logger.error("perf-scale failed: \(String(describing: error), privacy: .public)")
        }
        await model.stopAll(mode: .graceful(timeout: .seconds(3), then: .standard))
        result["liveRunsAfterStop"] = model.runtime.liveRuns.count
        result["zombiesAfterStop"] = ProcessInspector.zombieChildren(of: getpid()).count
        result["descriptorsAfterStop"] = ProcessCounters.descriptors()
        write(result, to: options.output)
        if model.runtime.liveRuns.isEmpty {
            // From the run loop, not from this main-actor job: Quit waits for
            // the last writes on the main actor (`AppDelegate.finishSaving`).
            RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        } else {
            // Quit would ask about the live runs; the result already says they survived.
            exit(1)
        }
    }

    // MARK: P-A — saved sessions, no process

    private func savedSessions(into result: inout [String: Any]) async throws {
        result["projects"] = model.projects.projects.count
        result["sessions"] = model.sessions.count
        result["tabs"] = model.sessions.filter(\.hasTab).count
        try await Task.sleep(for: .seconds(10))
        result["idle"] = try await stage(over: options.sample)
        result["popup"] = try await popupSearch()
        result["storeSearch"] = await storeSearch()
        // Switches between saved sessions of projects far apart in the list.
        let order = model.projects.sidebarOrder
        let targets = (0..<20).compactMap { step -> SessionItem? in
            let project = order[(step * 17) % order.count]
            return model.tabs(of: project).first
        }
        var times: [Double] = []
        for item in targets {
            times.append(try await show(item))
            try await Task.sleep(for: .milliseconds(250))
        }
        result["savedSwitch"] = summary(times)
        result["renderers"] = model.runtime.renderingTerminalCount
        result["runsStarted"] = model.runsStarted
        result["afterSwitches"] = snapshot()
    }

    // MARK: P-B and P-C — 30 live fixture PTYs over 1000 saved sessions

    private func liveSessions(into result: inout [String: Any]) async throws {
        let projects = try (1...3).map { try fixtureProject("live-\($0)") }
        model.selectProject(projects[0])
        try await Task.sleep(for: .seconds(10))
        result["savedSessions"] = model.sessions.count
        var ramp: [[String: Any]] = [["runs": 0, "snapshot": snapshot()]]
        var silent: [SessionItem] = []
        for batch in 0..<5 {
            for index in 0..<5 {
                let number = batch * 5 + index
                silent.append(
                    try startFixture(
                        "silent.sh", title: "silent \(number + 1)", in: projects[number % projects.count]))
            }
            if batch == 0 { model.activate(silent[0]) }
            try await Task.sleep(for: .seconds(4))
            ramp.append(["runs": silent.count, "snapshot": snapshot()])
        }
        result["ramp"] = ramp
        var tickers: [SessionItem] = []
        for number in 0..<5 {
            tickers.append(
                try startFixture(
                    "ticker.sh", ["0.1"], title: "ticker \(number + 1)", in: projects[number % projects.count]))
        }
        model.activate(silent[0])
        try await Task.sleep(for: options.warmup)
        result["hiddenOutput"] = try await stage(over: options.sample)
        model.activate(tickers[0])
        try await Task.sleep(for: .seconds(3))
        result["visibleOutput"] = try await stage(over: options.sample)

        // Switches: within a project between its first and last tab, and
        // between projects (the far switch: the tab row, the sidebar, the side
        // panel's tree all change).
        var near: [Double] = []
        var far: [Double] = []
        for step in 0..<20 {
            let tabs = model.tabs(of: projects[0])
            near.append(try await switchTo(step.isMultiple(of: 2) ? tabs[tabs.count - 1] : tabs[0], step: step))
            try await Task.sleep(for: .milliseconds(250))
        }
        for step in 0..<20 {
            let project = projects[(step + 1) % projects.count]
            let tabs = model.tabs(of: project)
            far.append(try await switchTo(tabs[(step * 3) % tabs.count], step: 100 + step))
            try await Task.sleep(for: .milliseconds(250))
        }
        result["nearSwitch"] = summary(near)
        result["farSwitch"] = summary(far)
        model.activate(tickers[0])
        try await Task.sleep(for: .seconds(2))
        result["popup"] = try await popupSearch()
        result["renderers"] = model.runtime.renderingTerminalCount
        result["descendantCount"] = descendants().count

        // P-C: the split with two streaming terminals shown.
        model.activate(tickers[0])
        model.showInSecondPane(tickers[3])
        try await Task.sleep(for: .seconds(5))
        var split = try await stage(over: options.sample)
        split["renderers"] = model.runtime.renderingTerminalCount
        var focus: [Double] = []
        for step in 0..<20 {
            focus.append(try await focusPane(step.isMultiple(of: 2) ? .secondary : .primary))
            try await Task.sleep(for: .milliseconds(250))
        }
        split["paneFocus"] = summary(focus)
        var switches: [Double] = []
        let tabs = model.tabs(of: projects[0]).filter { $0 !== tickers[3] }
        for step in 0..<20 {
            switches.append(try await switchTo(tabs[(step * 5) % tabs.count], step: 200 + step))
            try await Task.sleep(for: .milliseconds(250))
        }
        split["switch"] = summary(switches)
        result["split"] = split
    }

    // MARK: Measuring

    /// The app's and the descendants' CPU over `duration` with no input,
    /// the wakeups and the disk writes, and a snapshot at the end. The main
    /// thread's lateness is measured afterwards over a window of its own
    /// (`mainThreadWindow`), as its 10 ms timer adds about 100 wakeups a
    /// second and some CPU of its own.
    func stage(over duration: Duration, mainThreadWindow: Duration = .seconds(20)) async throws -> [String: Any] {
        let leaders = runLeaders()
        let start = clock.now
        let own = ResourceUsage.ownCPUTime()
        let children = descendantCPU(of: leaders)
        let usage = ProcessCounters.usage()
        let visible = window?.occlusionState.contains(.visible) ?? false
        try await Task.sleep(for: duration)
        let elapsed = clock.now - start
        let after = ProcessCounters.usage()
        var stage: [String: Any] = [
            "seconds": (seconds(elapsed) * 10).rounded() / 10,
            "appCPUPercentOfCore": percent(ResourceUsage.ownCPUTime() - own, of: elapsed),
            "descendantsCPUPercentOfCore": percent(descendantCPU(of: leaders) - children, of: elapsed),
            "windowVisible": [visible, window?.occlusionState.contains(.visible) ?? false],
            "snapshot": snapshot(),
        ]
        if mainThreadWindow > .zero {
            heartbeat.start(interval: .milliseconds(10))
            try await Task.sleep(for: mainThreadWindow)
            stage["mainThread"] = heartbeat.take()
            heartbeat.stop()
        }
        if let usage, let after {
            stage["wakeupsPerSecond"] = (Double(after.wakeups - usage.wakeups) / seconds(elapsed) * 10).rounded() / 10
            stage["diskWrittenKBPerSecond"] =
                (Double(after.diskWritten - usage.diskWritten) / 1024 / seconds(elapsed) * 10).rounded() / 10
        }
        return stage
    }

    /// Memory, descriptors, threads, runs and processes now.
    func snapshot() -> [String: Any] {
        let memory = ResourceUsage.ownMemory()
        let tree = descendants()
        let held = model.runtime.heldCounts
        return [
            "residentMB": megabytes(memory?.resident ?? 0), "footprintMB": megabytes(memory?.footprint ?? 0),
            "descriptors": ProcessCounters.descriptors(), "threads": ProcessCounters.threads(),
            "liveRuns": model.runtime.liveRuns.count, "runtimeRuns": held.runs, "runtimePIDs": held.pids,
            "sessions": model.sessions.count, "renderers": model.runtime.renderingTerminalCount,
            "zombies": ProcessInspector.zombieChildren(of: getpid()).count, "descendants": tree.count,
            "descendantsResidentMB": megabytes(
                tree.compactMap { ProcessInspector.residentBytes(of: $0.identity.pid) }.reduce(0, +)),
            "hubAccepted": model.hub.accepted, "hubRefused": model.hub.refused,
            "fileLimitSoft": ProcessCounters.fileLimits().soft,
            "windowVisible": window?.occlusionState.contains(.visible) ?? false,
        ]
    }

    /// The leaders of the live runs: each is the session leader of its tree.
    func runLeaders() -> Set<Int32> {
        Set(model.runtime.liveRuns.compactMap { model.runtime.lifecycle(of: $0)?.leader?.pid })
    }

    func descendants() -> [ProcessRecord] {
        let leaders = runLeaders()
        return ProcessInspector.allProcesses().filter { leaders.contains($0.session) }
    }

    func descendantCPU(of leaders: Set<Int32>) -> Duration {
        ProcessInspector.allProcesses().filter { leaders.contains($0.session) }
            .compactMap { ResourceUsage.cpuTime(of: $0.identity.pid) }
            .reduce(.zero, +)
    }

    /// Milliseconds from the selection change to the drawn terminal, as
    /// perf-smoke measures a switch.
    func switchTo(_ item: SessionItem, step: Int) async throws -> Double {
        guard let terminal = model.runtime.terminal(for: item.run) else { throw PerfScaleError.missing("terminal") }
        let interval = signposter.beginInterval("switch", id: signposter.makeSignpostID(), "\(step)")
        defer { signposter.endInterval("switch", interval) }
        let start = clock.now
        model.activate(item)
        while terminal.view.window == nil {
            guard clock.now - start < .seconds(5) else { throw PerfScaleError.timeout("switch") }
            try await Task.sleep(for: .milliseconds(1))
        }
        terminal.view.window?.displayIfNeeded()
        return seconds(clock.now - start) * 1000
    }

    /// A switch to a session without a terminal (a saved one): SwiftUI
    /// applies the selection on the next turn of the run loop, then the
    /// window is drawn.
    func show(_ item: SessionItem) async throws -> Double {
        let start = clock.now
        model.activate(item)
        try await Task.sleep(for: .milliseconds(1))
        window?.displayIfNeeded()
        return seconds(clock.now - start) * 1000
    }

    /// The keyboard focus moved to the other pane of the split, until drawn.
    private func focusPane(_ pane: TerminalPaneRole) async throws -> Double {
        let start = clock.now
        model.shell.focusedPane = pane
        model.shell.terminalFocusRequest += 1
        try await Task.sleep(for: .milliseconds(1))
        window?.displayIfNeeded()
        return seconds(clock.now - start) * 1000
    }

    // MARK: The session popup

    /// The Cmd+K popup over every session: queries typed key by key into
    /// its search field (the field editor, as the keyboard does), each key
    /// from the insert until the popup filtered for it and was drawn; then
    /// the query cleared. Closes the popup.
    func popupSearch() async throws -> [String: Any] {
        model.shell.isSidebarVisible = true
        try await Task.sleep(for: .milliseconds(300))
        // Opening: until the popup's field is in a window and the popup was drawn.
        var field: NSSearchField?
        let start = clock.now
        model.shell.sessionList = .everything
        while field?.window == nil {
            guard clock.now - start < .seconds(5) else { throw PerfScaleError.missing("popup search field") }
            try await Task.sleep(for: .milliseconds(1))
            field = Self.searchField()
        }
        guard let field, let popup = field.window else { throw PerfScaleError.missing("popup") }
        popup.displayIfNeeded()
        let opening = seconds(clock.now - start) * 1000
        popup.makeFirstResponder(field)
        try await Task.sleep(for: .milliseconds(300))
        var keys: [Double] = []
        var clears: [Double] = []
        for query in ["task 7", "project 3", "codex", "work", "zzz", "ticker"] {
            for character in query {
                keys.append(try await type(String(character), into: field))
            }
            try await Task.sleep(for: .milliseconds(200))
            clears.append(try await type(nil, into: field))
            try await Task.sleep(for: .milliseconds(200))
        }
        model.shell.sessionList = nil
        try await Task.sleep(for: .milliseconds(300))
        return [
            "sessions": model.sessions.count, "openMs": (opening * 10).rounded() / 10, "keys": summary(keys),
            "clear": summary(clears),
        ]
    }

    /// Types `text` (nil: selects all and deletes) and waits until the popup
    /// filtered for the new query, then draws its window.
    private func type(_ text: String?, into field: NSSearchField) async throws -> Double {
        guard let editor = field.currentEditor() as? NSTextView else { throw PerfScaleError.missing("field editor") }
        let start = clock.now
        if let text {
            editor.insertText(text, replacementRange: editor.selectedRange())
        } else {
            editor.selectAll(nil)
            editor.deleteBackward(nil)
        }
        let query = field.stringValue
        while PerfProbe.popupQuery != query {
            guard clock.now - start < .seconds(5) else { throw PerfScaleError.timeout("popup filter") }
            try await Task.sleep(for: .milliseconds(1))
        }
        field.window?.displayIfNeeded()
        return seconds(clock.now - start) * 1000
    }

    private static func searchField() -> NSSearchField? {
        func find(in view: NSView?) -> NSSearchField? {
            guard let view else { return nil }
            if let field = view as? NSSearchField, field.accessibilityIdentifier() == "session-search" { return field }
            for child in view.subviews {
                if let field = find(in: child) { return field }
            }
            return nil
        }
        for window in NSApp.windows where window.isVisible {
            if let field = find(in: window.contentView) { return field }
        }
        return nil
    }

    /// The popup's store search of titles and notes (phase 08), ten queries.
    private func storeSearch() async -> [String: Any] {
        var times: [Double] = []
        var found = 0
        for query in ["task", "work", "7-1", "zzz", "Task 12", "✳", "project", "3-4", "codex", "x"] {
            let start = clock.now
            found += await model.searchTitlesAndNotes(query).count
            times.append(seconds(clock.now - start) * 1000)
        }
        return ["queries": times.count, "matches": found, "times": summary(times)]
    }

    // MARK: Fixtures

    /// A project over a small folder of its own under the data directory
    /// (a README and a PHP file), selected.
    func fixtureProject(_ name: String) throws -> ProjectID {
        let folder = dataRoot.appending(path: "fixtures").appending(path: name, directoryHint: .isDirectory)
        let source = folder.appending(path: "src")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("# \(name)\n".utf8).write(to: folder.appending(path: "README.md"))
        try Data("<?php\n\necho '\(name)';\n".utf8).write(to: source.appending(path: "app.php"))
        return model.addProject(directory: folder.path).id
    }

    /// A session running a fixture program in the project's folder.
    @discardableResult
    func startFixture(
        _ script: String, _ arguments: [String] = [], title: String, in project: ProjectID,
        provider: SessionProvider = .shell, hooks: Bool = false
    ) throws -> SessionItem {
        let environment = ProcessInfo.processInfo.environment
        let path = options.fixtures.appending(path: script).path
        let folder = model.projects.project(project)?.rootPath ?? NSTemporaryDirectory()
        let endpoint = hooks ? (model.hub.endpoint?.environment ?? [:]) : [:]
        return try model.addResolvedSession(title: title, in: project, provider: provider) { run in
            ResolvedLaunch(
                executable: script.hasSuffix(".py") ? "/usr/bin/python3" : "/bin/zsh",
                arguments: (script.hasSuffix(".py") ? ["-I", path] : ["-f", path]) + arguments,
                workingDirectory: folder,
                environment: ChildEnvironment.make(
                    appEnvironment: environment, path: "/usr/bin:/bin:/usr/sbin:/sbin", lang: "en_US.UTF-8",
                    run: run, agent: endpoint),
                hooks: hooks
                    ? (endpoint.isEmpty ? .unavailable(reason: model.hub.problem ?? "") : .attached) : .off)
        }
    }

    /// The main window on the primary screen, 1280 × 760 points, in front.
    private func placeWindow() async -> NSWindow? {
        guard let window = await MainWindow.ensure(using: model), let screen = NSScreen.screens.first else {
            return nil
        }
        let size = NSSize(width: 1280, height: 760)
        let area = screen.visibleFrame
        window.setFrame(
            NSRect(
                x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height),
            display: true)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        return window
    }

    private var environment: [String: Any] {
        var load = [Double](repeating: 0, count: 3)
        let loads = getloadavg(&load, 3)
        let screen = window?.screen ?? NSScreen.screens.first
        let limits = ProcessCounters.fileLimits()
        // Whether the screen was locked or the window covered: drawing then stops.
        let session = (CGSessionCopyCurrentDictionary() as? [String: Any]) ?? [:]
        return [
            "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
            "app": AppModel.buildFacts.map { "\($0.name) \($0.value)" }.joined(separator: ", "),
            "cpuCores": ProcessInfo.processInfo.activeProcessorCount,
            "memoryGB": Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824,
            "lowPowerMode": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "screen": screen?.localizedName ?? "none", "screenFPS": screen?.maximumFramesPerSecond ?? 0,
            "backingScale": screen?.backingScaleFactor ?? 0, "loadAverage1m": loads > 0 ? load[0] : -1,
            "scrollbackLines": RunTerminal.scrollbackLines, "fileLimitSoft": limits.soft,
            "fileLimitHard": limits.hard, "recordingLimitMB": model.persistence.policy.totalLimitBytes >> 20,
            "screenLocked": session["CGSSessionScreenIsLocked"] as? Bool ?? false,
            "onConsole": session[kCGSessionOnConsoleKey] as? Bool ?? false, "appActive": NSApp.isActive,
            "windowKey": window?.isKeyWindow ?? false,
        ]
    }

    // MARK: Numbers

    func write(_ object: [String: Any], to url: URL) {
        do {
            let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: url)
        } catch {
            logger.error("perf-scale result not written: \(String(describing: error), privacy: .public)")
        }
    }

    /// Count, p50, p95 (nearest rank) and max, in the samples' unit.
    func summary(_ values: [Double]) -> [String: Any] {
        let sorted = values.sorted()
        func rank(_ quantile: Double) -> Double {
            guard !sorted.isEmpty else { return 0 }
            let position = Int((quantile * Double(sorted.count)).rounded(.up)) - 1
            return (sorted[min(max(position, 0), sorted.count - 1)] * 10).rounded() / 10
        }
        var summary: [String: Any] = ["count": sorted.count, "p50": rank(0.5), "p95": rank(0.95), "max": rank(1)]
        if values.count <= 60 { summary["values"] = values.map { ($0 * 10).rounded() / 10 } }
        return summary
    }

    func percent(_ used: Duration, of elapsed: Duration) -> Double {
        (seconds(used) / seconds(elapsed) * 10_000).rounded() / 100
    }

    func megabytes(_ bytes: UInt64) -> Double {
        (Double(bytes) / 1_048_576 * 10).rounded() / 10
    }

    func seconds(_ duration: Duration) -> Double {
        duration.timeInterval
    }
}

enum PerfScaleError: Error {
    case missing(String)
    case timeout(String)
}

/// The main thread's lateness: a timer on the main run loop (every 10 ms
/// for a short window, every 100 ms through the soak) notes how late each
/// tick came. `take()` gives the worst, the 99th percentile and the ticks
/// later than one 60 Hz frame and than 100 ms since the start or the last
/// `take()`.
@MainActor
final class Heartbeat {
    private var timer: Timer?
    private var interval = Duration.milliseconds(10)
    private var last = ContinuousClock.now
    private var lateness: [Double] = []

    func start(interval: Duration) {
        lateness.removeAll(keepingCapacity: true)
        resume(interval: interval)
    }

    /// Starts the ticks again, keeping the lateness noted so far (the
    /// activity log pauses while the app is in the background).
    func resume(interval: Duration) {
        stop()
        self.interval = interval
        last = .now
        let timer = Timer(timeInterval: interval.timeInterval, repeats: true) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        let now = ContinuousClock.now
        let late = now - last - interval
        last = now
        let (seconds, attoseconds) = late.components
        lateness.append(max(0, Double(seconds) * 1000 + Double(attoseconds) / 1e15))
        // A day of ticks would be millions: keep the newest hour at most.
        if lateness.count > 360_000 { lateness.removeFirst(60_000) }
    }

    func take() -> [String: Any] {
        let sorted = lateness.sorted()
        lateness.removeAll(keepingCapacity: true)
        guard !sorted.isEmpty else { return ["ticks": 0] }
        let p99 = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.99))]
        return [
            "ticks": sorted.count, "worstMs": ((sorted.last ?? 0) * 10).rounded() / 10,
            "p99Ms": (p99 * 10).rounded() / 10, "over17Ms": sorted.filter { $0 > 16.7 }.count,
            "over100Ms": sorted.filter { $0 > 100 }.count,
        ]
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}
