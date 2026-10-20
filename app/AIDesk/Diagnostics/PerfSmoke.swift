import AIDeskCore
import AppKit
import OSLog

/// perf-smoke, the P-S profile of `PERFORMANCE.md` (phase 02.13), run by the
/// Release app itself when it is started with `--perf-smoke <result.json>`
/// (`Scripts/perf-smoke.sh` does that, like a launch from Finder).
///
/// Profile: 30 fixture PTYs in the real window, 5 printing a line every
/// 100 ms (`ticker.sh`, about 800 bytes/s each), 25 waiting for input
/// (`silent.sh`), 1 visible; warm-up, then CPU and memory over the sample
/// window with no input, then 20 switches of the visible session. The
/// switch time runs from the selection change until the new terminal is in
/// the window and the window finished drawing it. The app and its
/// descendants are measured separately. Since phase 14 the theme is then
/// switched 10 times with every terminal live (each switch installs the
/// palette in all 30), and the app's CPU over 20 s before and after the
/// switches shows whether they leave load behind. Since phase 04 a waiting
/// session is then shown and 5 more sessions play busy agents
/// (`agent-load.sh`): a title spinner ten times a second each and a hook
/// event every half second each through the real hook command and the event
/// socket; the app's CPU over the same window before, during and after that
/// load shows whether agent events and flickering titles keep it busy (RISKS
/// Q14). Since phase 05 every run is recorded (`TranscriptRecorder`, in a
/// temporary data directory of its own), and a last stage prints a large
/// output in one hidden run, without and with a recording, for the memory
/// and the time it costs. At the end every run is stopped and the app quits.
///
/// Since phase 03 the runs are tabs of one project, so the window has its tab row, and a switch is a tab
/// activation: the tab row, the pane and the side panel update with it.
///
/// The window is put on the primary screen (the one with the menu bar) at a
/// fixed size, because drawing cost depends on the screen: a Retina screen
/// has four times the pixels of a 1080p one. The screen, its refresh rate,
/// whether the window was visible and the system load are recorded with the
/// result, so a changed number can be told from a changed setup.
@MainActor
final class PerfSmoke {
    struct Options {
        var output: URL
        var fixtures: URL
        var warmup: Duration = .seconds(60)
        var sample: Duration = .seconds(60)
        var switches = 20
        var themeSwitches = 10
        var themeSample: Duration = .seconds(20)
        var agents = 5
        var agentSample: Duration = .seconds(30)
        /// Lines of 80 bytes the large-output stage prints (phase 05).
        var largeOutputLines = 1_000_000
        /// Saved sessions in projects of their own beside the fixtures (profile
        /// v2, phase 09): 50 projects of 20 records, no process. 0 is the
        /// phase 02–08 profile (v1).
        var savedSessions = 1000
        var producing = 5
        var waiting = 25
        /// The session shown during the sample: 0 is a ticker (the profile),
        /// a number from `producing` on is a waiting one (for analysis only).
        var visible = 0

        /// `--perf-smoke <result.json> --fixtures <dir> [--warmup s] [--sample s] [--visible n] [--saved n]`;
        /// nil without `--perf-smoke`.
        init?(arguments: [String]) {
            func value(_ name: String) -> String? {
                guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
                return arguments[index + 1]
            }
            guard let output = value("--perf-smoke"), let fixtures = value("--fixtures") else { return nil }
            self.output = URL(filePath: output)
            self.fixtures = URL(filePath: fixtures, directoryHint: .isDirectory)
            if let seconds = value("--warmup").flatMap(Int.init) { warmup = .seconds(seconds) }
            if let seconds = value("--sample").flatMap(Int.init) { sample = .seconds(seconds) }
            if let count = value("--saved").flatMap(Int.init) { savedSessions = max(0, count) }
            if let index = value("--visible").flatMap(Int.init), (0..<(producing + waiting)).contains(index) {
                visible = index
            }
        }
    }

    private let model: AppModel
    private let options: Options
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "perf-smoke")
    private let signposter = OSSignposter(subsystem: AppModel.bundleIdentifier, category: "perf-smoke")

    init(model: AppModel, options: Options) {
        self.model = model
        self.options = options
    }

    func run() async {
        var result: [String: Any] = ["profile": profile]
        do {
            try await measure(into: &result)
        } catch {
            result["error"] = "\(error)"
            logger.error("perf-smoke failed: \(String(describing: error), privacy: .public)")
        }
        await model.runtime.stopAll(
            mode: .forced(EscalationPolicy(terminateGrace: .seconds(2), killGrace: .seconds(1))))
        try? FileManager.default.removeItem(at: projectFolder)
        result["liveRunsAfterStop"] = model.runtime.liveRuns.count
        result["zombiesAfterStop"] = ProcessInspector.zombieChildren(of: getpid()).count
        write(result)
        if model.runtime.liveRuns.isEmpty {
            // From the run loop, not from this main-actor job: Quit waits for
            // the last writes on the main actor (`AppDelegate.finishSaving`).
            RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        } else {
            // Quit would ask about the live runs; the result already says they survived.
            exit(1)
        }
    }

    private var profile: [String: Any] {
        [
            "ptys": options.producing + options.waiting, "producing": options.producing, "waiting": options.waiting,
            "outputPerProducer": "81 bytes every 100 ms", "visible": 1, "warmupSeconds": seconds(options.warmup),
            "sampleSeconds": seconds(options.sample), "switches": options.switches,
            "scrollbackLines": RunTerminal.scrollbackLines, "visibleSession": options.visible,
            "themeSwitches": options.themeSwitches, "themeSampleSeconds": seconds(options.themeSample),
            "agents": options.agents, "agentSampleSeconds": seconds(options.agentSample),
            "largeOutputLines": options.largeOutputLines, "savedSessions": options.savedSessions,
            "version": options.savedSessions > 0 ? "v2" : "v1",
        ]
    }

    private func measure(into result: inout [String: Any]) async throws {
        let sessions = try startFixtures()
        model.activate(sessions[options.visible])
        let window = await placeWindow()
        result["environment"] = environment
        logger.notice("perf-smoke: \(sessions.count, privacy: .public) runs started, warming up")
        try await Task.sleep(for: options.warmup)

        // CPU over the sample window, with no input.
        let leaders = Set(sessions.compactMap { model.runtime.lifecycle(of: $0.run)?.leader?.pid })
        let clock = ContinuousClock()
        let start = clock.now
        let visibleAtStart = window?.occlusionState.contains(.visible) ?? false
        let ownBefore = ResourceUsage.ownCPUTime()
        let descendantsBefore = descendantCPU(of: leaders)
        try await Task.sleep(for: options.sample)
        let elapsed = clock.now - start
        let ownUsed = ResourceUsage.ownCPUTime() - ownBefore
        let descendantsUsed = descendantCPU(of: leaders) - descendantsBefore
        let memory = ResourceUsage.ownMemory()
        let descendants = ProcessInspector.allProcesses().filter { leaders.contains($0.session) }
        let descendantResident = descendants.compactMap { ProcessInspector.residentBytes(of: $0.identity.pid) }
            .reduce(0, +)
        result["appCPUPercentOfCore"] = percent(ownUsed, of: elapsed)
        result["descendantsCPUPercentOfCore"] = percent(descendantsUsed, of: elapsed)
        result["appResidentMB"] = megabytes(memory?.resident ?? 0)
        result["appFootprintMB"] = megabytes(memory?.footprint ?? 0)
        result["descendantsResidentMB"] = megabytes(descendantResident)
        result["descendantCount"] = descendants.count
        result["renderers"] = renderers
        result["liveRuns"] = model.runtime.liveRuns.count
        result["window"] = windowFacts(window, visibleAtStart: visibleAtStart, visible: sessions[options.visible])

        // Switches of the visible session, across producing and waiting ones.
        var times: [Double] = []
        var index = 0
        for step in 1...options.switches {
            index = (index + 7) % sessions.count
            times.append(try await switchTo(sessions[index], step: step))
            try await Task.sleep(for: .milliseconds(250))
        }
        let sorted = times.sorted()
        result["switchMilliseconds"] = times.map { ($0 * 10).rounded() / 10 }
        result["switchP50"] = rank(sorted, 0.50)
        result["switchP95"] = rank(sorted, 0.95)
        result["switchMax"] = sorted.last ?? 0
        result["renderersAfterSwitches"] = renderers
        try await measureThemeSwitches(back: sessions[options.visible], into: &result)
        try await measureAgentLoad(showing: sessions[options.producing], into: &result)
        try await measureLargeOutput(showing: sessions[options.producing], into: &result)
    }

    /// Phase 05: one hidden run prints `largeOutputLines` lines of 80 bytes
    /// as fast as the terminal reads them, once without a recording and once
    /// recorded: the time, the app's CPU time and memory (before, the peak
    /// while it prints, after), and what reached the disk. The terminal keeps
    /// its 5000 lines either way; the recording must not grow in memory.
    private func measureLargeOutput(showing waiting: SessionItem, into result: inout [String: Any]) async throws {
        model.activate(waiting)
        try await Task.sleep(for: .seconds(3))
        var stages: [String: Any] = ["lines": options.largeOutputLines]
        for recorded in [false, true] {
            stages[recorded ? "recorded" : "notRecorded"] = try await largeOutput(recorded: recorded)
            try await Task.sleep(for: .seconds(3))
        }
        result["largeOutput"] = stages
    }

    private func largeOutput(recorded: Bool) async throws -> [String: Any] {
        let run = RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))
        // A run of no session: its recording is not indexed in the database.
        let recorder = model.persistence.paths.flatMap { paths in
            recorded
                ? TranscriptRecorder(
                    run: run, directory: paths.transcriptDirectory(for: run), policy: model.persistence.policy,
                    time: SystemTimeSource()) : nil
        }
        let launch = ResolvedLaunch(
            executable: "/bin/zsh",
            arguments: ["-f", options.fixtures.appending(path: "burst.sh").path, "\(options.largeOutputLines)"],
            workingDirectory: NSTemporaryDirectory(),
            environment: ChildEnvironment.make(
                appEnvironment: ProcessInfo.processInfo.environment, path: "/usr/bin:/bin:/usr/sbin:/sbin",
                lang: "en_US.UTF-8", run: run))
        let before = ResourceUsage.ownMemory()
        let cpuBefore = ResourceUsage.ownCPUTime()
        let clock = ContinuousClock()
        let start = clock.now
        try model.runtime.start(launch, as: run, size: TerminalSize(columns: 100, rows: 30), recorder: recorder)
        guard let terminal = model.runtime.terminal(for: run) else { throw PerfSmokeError.noTerminal }
        var peakResident: UInt64 = before?.resident ?? 0
        var peakFootprint: UInt64 = before?.footprint ?? 0
        let done = "BURST-DONE \(options.largeOutputLines)"
        while !terminal.view.visibleRowsText(0..<30).contains(where: { $0.contains(done) }) {
            guard clock.now - start < .seconds(600) else { throw PerfSmokeError.switchTimedOut }
            try await Task.sleep(for: .milliseconds(250))
            if let memory = ResourceUsage.ownMemory() {
                peakResident = max(peakResident, memory.resident)
                peakFootprint = max(peakFootprint, memory.footprint)
            }
        }
        let elapsed = clock.now - start
        let cpu = ResourceUsage.ownCPUTime() - cpuBefore
        model.runtime.write([13], to: run)
        while model.runtime.lifecycle(of: run)?.state.isFinal != true, clock.now - start < .seconds(620) {
            try await Task.sleep(for: .milliseconds(100))
        }
        let recording = recorder?.finish()
        // The last segment is compressed on a utility queue.
        try await Task.sleep(for: .seconds(3))
        let after = ResourceUsage.ownMemory()
        model.runtime.discard(run)
        var stage: [String: Any] = [
            "seconds": (seconds(elapsed) * 100).rounded() / 100, "appCPUSeconds": (seconds(cpu) * 100).rounded() / 100,
            "residentBeforeMB": megabytes(before?.resident ?? 0), "residentPeakMB": megabytes(peakResident),
            "residentAfterMB": megabytes(after?.resident ?? 0), "footprintBeforeMB": megabytes(before?.footprint ?? 0),
            "footprintPeakMB": megabytes(peakFootprint), "footprintAfterMB": megabytes(after?.footprint ?? 0),
        ]
        if let recording, let paths = model.persistence.paths {
            stage["recordedMB"] = megabytes(UInt64(recording.recordedBytes))
            stage["lostBytes"] = recording.lostBytes
            stage["state"] = recording.state.rawValue
            stage["diskMB"] = megabytes(UInt64(TranscriptArchive.storedBytes(in: paths.transcriptDirectory(for: run))))
        }
        return stage
    }

    /// Phase 04: busy agents in hidden tabs while a waiting session is shown
    /// (a streaming terminal on screen would hide the difference). The app's
    /// CPU before, during and after the load, the hook messages it took and
    /// the title changes that reached the tabs.
    private func measureAgentLoad(showing waiting: SessionItem, into result: inout [String: Any]) async throws {
        model.activate(waiting)
        try await Task.sleep(for: .seconds(3))
        let before = try await ownCPU(over: options.agentSample)
        let accepted = model.hub.accepted
        let script = options.fixtures.appending(path: "agent-load.sh").path
        let environment = ProcessInfo.processInfo.environment
        let hooks = model.hub.endpoint?.environment ?? [:]
        let project = waiting.projectID
        var agents: [SessionItem] = []
        for number in 1...options.agents {
            agents.append(
                try model.addResolvedSession(title: "agent \(number)", in: project, provider: .codex) { run in
                    ResolvedLaunch(
                        executable: "/bin/zsh", arguments: ["-f", script, "codex"],
                        workingDirectory: projectFolder.path,
                        environment: ChildEnvironment.make(
                            appEnvironment: environment, path: "/usr/bin:/bin:/usr/sbin:/sbin", lang: "en_US.UTF-8",
                            run: run, agent: hooks),
                        hooks: hooks.isEmpty ? .unavailable(reason: model.hub.problem ?? "") : .attached)
                })
        }
        try await Task.sleep(for: .seconds(5))
        let titles = agents.map(\.appliedTitleCount).reduce(0, +)
        let during = try await ownCPU(over: options.agentSample)
        let titlesApplied = agents.map(\.appliedTitleCount).reduce(0, +) - titles
        let messages = model.hub.accepted - accepted
        let notices = (model.notifier as? RecordingAttentionNotifier)?.posted.count ?? -1
        for agent in agents {
            _ = await model.runtime.stop(
                agent.run, mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        }
        try await Task.sleep(for: .seconds(3))
        let after = try await ownCPU(over: options.agentSample)
        result["agentLoad"] = [
            "appCPUBefore": before, "appCPUDuring": during, "appCPUAfter": after,
            "hookMessagesAccepted": messages, "hookMessagesRefused": model.hub.refused,
            "titleFramesSent": options.agents * Int(seconds(options.agentSample) * 10),
            "titleChangesApplied": titlesApplied, "noticesRecorded": notices,
            "hooks": model.hub.endpoint == nil ? (model.hub.problem ?? "off") : "attached",
            "hubAcceptedTotal": model.hub.accepted, "hubRefusedTotal": model.hub.refused,
            "hubLastRefusal": model.hub.lastRefusal ?? "",
            "agentHooks": agents.map { "\($0.hooks)" }, "agentEvents": agents.map(\.agentEvents.count),
            "windowVisible": MainWindow.current?.occlusionState.contains(.visible) ?? false,
        ]
    }

    /// 10 theme switches with every terminal live (14.10): how long one
    /// takes until the window drew it, and the app's CPU over the same
    /// window of time before and after them.
    private func measureThemeSwitches(back visible: SessionItem, into result: inout [String: Any]) async throws {
        model.activate(visible)
        try await Task.sleep(for: .seconds(3))
        let window = MainWindow.current
        let visibleAtStart = window?.occlusionState.contains(.visible) ?? false
        let before = try await ownCPU(over: options.themeSample)
        let clock = ContinuousClock()
        var times: [Double] = []
        let startsDark = model.appearance.isDark
        for step in 0..<options.themeSwitches {
            let dark = step.isMultiple(of: 2) ? !startsDark : startsDark
            let start = clock.now
            model.appearance.select(dark ? .dark : .light)
            for window in NSApp.windows { window.displayIfNeeded() }
            times.append(seconds(clock.now - start) * 1000)
            try await Task.sleep(for: .milliseconds(500))
        }
        // Let the last frames and the programs' answers settle.
        try await Task.sleep(for: .seconds(5))
        let after = try await ownCPU(over: options.themeSample)
        let sorted = times.sorted()
        result["themeSwitchMilliseconds"] = times.map { ($0 * 10).rounded() / 10 }
        result["themeSwitchMax"] = sorted.last ?? 0
        result["appCPUBeforeThemeSwitches"] = before
        result["appCPUAfterThemeSwitches"] = after
        result["liveRunsAfterThemeSwitches"] = model.runtime.liveRuns.count
        result["themeWindowVisible"] = [visibleAtStart, window?.occlusionState.contains(.visible) ?? false]
    }

    /// The app's CPU, in percent of a core, over `duration` with no input.
    private func ownCPU(over duration: Duration) async throws -> Double {
        let clock = ContinuousClock()
        let start = clock.now
        let before = ResourceUsage.ownCPUTime()
        try await Task.sleep(for: duration)
        return percent(ResourceUsage.ownCPUTime() - before, of: clock.now - start)
    }

    /// The project's folder (phase 06): a small fixture folder of its own,
    /// so the side panel's tree and the watcher show it, not the busy
    /// temporary directory (thousands of entries, written all the time).
    private var projectFolder: URL {
        FileManager.default.temporaryDirectory.appending(
            path: "aidesk-perf-smoke-project-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
    }

    private func makeProjectFolder() throws -> String {
        let source = projectFolder.appending(path: "src")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("# perf-smoke\n".utf8).write(to: projectFolder.appending(path: "README.md"))
        try Data("<?php\n\necho 'perf-smoke';\n".utf8).write(to: source.appending(path: "app.php"))
        return projectFolder.path
    }

    /// Profile v2: saved sessions in 50 projects of their own, made before
    /// the fixtures' project, as records without a run (`StoreSeed`'s shape:
    /// four tabs a project, every third of the rest archived). A switch and
    /// the views then work over the metadata of a real archive, which is
    /// where phase 09 found a switch growing with the number of sessions.
    private func addSavedSessions() {
        guard options.savedSessions > 0 else { return }
        let projects = 50
        let perProject = max(1, options.savedSessions / projects)
        let root = projectFolder.appending(path: "saved")
        for number in 1...projects {
            let project = model.addProject(directory: root.appending(path: String(format: "project-%02d", number)).path)
            for index in 1...perProject {
                let provider: SessionProvider = [.claude, .codex, .shell][index % 3]
                model.addRecord(
                    title: "Task \(number)-\(index) work", provider: provider, in: project.id,
                    visibility: index <= 4 ? .visible : index.isMultiple(of: 3) ? .archived : .hidden)
            }
        }
    }

    private func startFixtures() throws -> [SessionItem] {
        let environment = ProcessInfo.processInfo.environment
        addSavedSessions()
        let folder = try makeProjectFolder()
        let project = model.addProject(directory: folder).id
        var items: [SessionItem] = []
        for number in 0..<(options.producing + options.waiting) {
            let producing = number < options.producing
            let script = options.fixtures.appending(path: producing ? "ticker.sh" : "silent.sh").path
            let title = producing ? "ticker \(number + 1)" : "silent \(number + 1)"
            let item = try model.addResolvedSession(title: title, in: project) { run in
                ResolvedLaunch(
                    executable: "/bin/zsh", arguments: ["-f", script] + (producing ? ["0.1"] : []),
                    workingDirectory: folder,
                    environment: ChildEnvironment.make(
                        appEnvironment: environment, path: "/usr/bin:/bin:/usr/sbin:/sbin", lang: "en_US.UTF-8",
                        run: run))
            }
            items.append(item)
        }
        return items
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

    private func windowFacts(_ window: NSWindow?, visibleAtStart: Bool, visible item: SessionItem) -> [String: Any] {
        var load = [Double](repeating: 0, count: 3)
        let loads = getloadavg(&load, 3)
        let screen = window?.screen
        let grid = model.runtime.terminal(for: item.run)?.size
        return [
            "screen": screen?.localizedName ?? "none", "screenFPS": screen?.maximumFramesPerSecond ?? 0,
            "backingScale": screen?.backingScaleFactor ?? 0, "screens": NSScreen.screens.count,
            "visibleAtSampleStart": visibleAtStart,
            "visibleAtSampleEnd": window?.occlusionState.contains(.visible) ?? false,
            "isKey": window?.isKeyWindow ?? false,
            "terminalGrid": grid.map { "\($0.columns)x\($0.rows)" } ?? "none",
            "loadAverage1m": loads > 0 ? (load[0] * 100).rounded() / 100 : -1,
        ]
    }

    /// Milliseconds from the selection change to the drawn terminal.
    private func switchTo(_ item: SessionItem, step: Int) async throws -> Double {
        guard let terminal = model.runtime.terminal(for: item.run) else { throw PerfSmokeError.noTerminal }
        let interval = signposter.beginInterval("switch", id: signposter.makeSignpostID(), "\(step)")
        let clock = ContinuousClock()
        let start = clock.now
        model.activate(item)
        // SwiftUI applies the selection in its next update.
        while terminal.view.window == nil {
            guard clock.now - start < .seconds(5) else { throw PerfSmokeError.switchTimedOut }
            try await Task.sleep(for: .milliseconds(1))
        }
        terminal.view.window?.displayIfNeeded()
        let elapsed = clock.now - start
        signposter.endInterval("switch", interval)
        return seconds(elapsed) * 1000
    }

    /// Terminal views in a window: the renderers (`PERFORMANCE.md`).
    private var renderers: Int {
        model.runtime.renderingTerminalCount
    }

    private func descendantCPU(of leaders: Set<Int32>) -> Duration {
        ProcessInspector.allProcesses().filter { leaders.contains($0.session) }
            .compactMap { ResourceUsage.cpuTime(of: $0.identity.pid) }
            .reduce(.zero, +)
    }

    private var environment: [String: Any] {
        [
            "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
            "app": AppModel.buildFacts.map { "\($0.name) \($0.value)" }.joined(separator: ", "),
            "cpuCores": ProcessInfo.processInfo.activeProcessorCount,
            "memoryGB": Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824,
            "lowPowerMode": ProcessInfo.processInfo.isLowPowerModeEnabled,
        ]
    }

    private func write(_ result: [String: Any]) {
        do {
            let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: options.output)
        } catch {
            logger.error("perf-smoke result not written: \(String(describing: error), privacy: .public)")
        }
    }

    /// Nearest rank: with 20 samples p95 is the 19th smallest.
    private func rank(_ sorted: [Double], _ quantile: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let position = Int((quantile * Double(sorted.count)).rounded(.up)) - 1
        return sorted[min(max(position, 0), sorted.count - 1)]
    }

    private func percent(_ used: Duration, of elapsed: Duration) -> Double {
        (seconds(used) / seconds(elapsed) * 10_000).rounded() / 100
    }

    private func megabytes(_ bytes: UInt64) -> Double {
        (Double(bytes) / 1_048_576 * 10).rounded() / 10
    }

    private func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }
}

enum PerfSmokeError: Error {
    case noTerminal
    case switchTimedOut
}
