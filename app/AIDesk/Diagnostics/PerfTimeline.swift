import AIDeskCore
import AppKit
import OSLog

/// The timeline measurements of phase 08, run by the Release app with
/// `--data-root <dir> --perf-timeline <result.json> --fixtures <dir>`
/// (`Scripts/perf-timeline.sh` starts it like Finder).
///
/// - a session with `--timeline-events` (default 5000) logged events and 50
///   notes, through the app's own log: opening its Timeline tab (to the rows
///   drawn) five times, scrolling the whole list in steps, ten searches, and
///   200 more events arriving at 20 a second while it is shown; the longest
///   main-thread stall of each part and the memory;
/// - the task time: five Claude-like sessions (fixture processes) with a task
///   open each (their `UserPromptSubmit` hooks), the app's CPU over 30 s with
///   one of them shown (its header and status bar count once a second), with
///   its Timeline tab shown too, and with a shell without a task shown; the
///   hidden ones have no view and so no timer.
@MainActor
final class PerfTimeline {
    struct Options {
        var output: URL
        var fixtures: URL
        var events: Int

        init?(arguments: [String]) {
            func value(_ name: String) -> String? {
                guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
                return arguments[index + 1]
            }
            guard let output = value("--perf-timeline"), let fixtures = value("--fixtures") else { return nil }
            self.output = URL(filePath: output)
            self.fixtures = URL(filePath: fixtures, directoryHint: .isDirectory)
            events = value("--timeline-events").flatMap(Int.init) ?? 5000
        }
    }

    private let model: AppModel
    private let options: Options
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "perf-timeline")
    private var stalls = StallMeter()
    private let clock = ContinuousClock()
    private var window: NSWindow?

    init(model: AppModel, options: Options) {
        self.model = model
        self.options = options
    }

    func run() async {
        var result: [String: Any] = [:]
        do {
            try await measure(into: &result)
        } catch {
            result["error"] = "\(error)"
            logger.error("perf-timeline failed: \(String(describing: error), privacy: .public)")
        }
        await model.stopAll(mode: .forced(.standard))
        do {
            let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: options.output)
        } catch {
            logger.error("result not written: \(String(describing: error), privacy: .public)")
        }
        RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    }

    private func measure(into result: inout [String: Any]) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "aidesk-perf-timeline-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let project = model.addProject(directory: folder.path).id
        window = await placeWindow()
        result["screen"] = window?.screen?.localizedName ?? "none"
        result["events"] = options.events

        // A long session, logged the way the app logs.
        guard let item = model.addRecord(title: "Long session", provider: .claude, in: project, visibility: .visible)
        else { throw PerfError.missing("session") }
        let start = clock.now
        seed(item, events: options.events)
        await model.persistence.flush()
        result["seedMs"] = milliseconds(clock.now - start)
        model.activate(item)
        model.shell.sidePanelTab = .files
        try await Task.sleep(for: .seconds(2))
        result["memoryBeforeMB"] = memoryMB()

        // Opening the tab: the log read, the rows built and drawn.
        stalls.start()
        var opens: [Double] = []
        for _ in 0..<5 {
            model.shell.sidePanelTab = .files
            try await until { model.timeline == nil }
            try await Task.sleep(for: .milliseconds(500))
            let begin = clock.now
            model.shell.sidePanelTab = .timeline
            try await until(timeout: .seconds(60)) {
                guard let timeline = model.timeline else { return false }
                return !timeline.isLoading && timeline.shownCount > 0
            }
            window?.displayIfNeeded()
            opens.append(milliseconds(clock.now - begin))
        }
        result["openMs"] = opens
        result["openMaxStallMs"] = stalls.take()
        result["rows"] = model.timeline?.timeline.entries.count ?? 0
        result["listedRows"] = model.timeline.map { $0.shownCount - $0.earlierCount } ?? 0
        result["buildMs"] = milliseconds(model.timeline?.lastBuild ?? .zero)
        result["memoryOpenMB"] = memoryMB()
        try await Task.sleep(for: .seconds(1))

        // Scrolling the whole list, top to bottom, a screen at a time, with
        // every row listed ("Earlier rows" until none are left).
        if let timeline = model.timeline {
            let begin = clock.now
            while timeline.earlierCount > 0 { timeline.showEarlierRows() }
            window?.displayIfNeeded()
            result["listAllRowsMs"] = milliseconds(clock.now - begin)
            try await Task.sleep(for: .seconds(1))
        }
        if let scroll = timelineScrollView() {
            let height = scroll.documentView?.frame.height ?? 0
            let step = max(scroll.contentView.bounds.height * 0.9, 100)
            var steps: [Double] = []
            _ = stalls.take()
            var y: CGFloat = 0
            while y < height {
                let begin = clock.now
                scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
                scroll.reflectScrolledClipView(scroll.contentView)
                window?.displayIfNeeded()
                steps.append(milliseconds(clock.now - begin))
                try await Task.sleep(for: .milliseconds(16))
                y += step
            }
            result["scrollSteps"] = steps.count
            result["scrollListHeight"] = Double(height)
            result["scrollStepMedianMs"] = Self.percentile(steps, 0.5)
            result["scrollStepP95Ms"] = Self.percentile(steps, 0.95)
            result["scrollStepMaxMs"] = steps.max() ?? 0
            result["scrollMaxStallMs"] = stalls.take()
        } else {
            result["scrollError"] = "the timeline's scroll view was not found"
        }

        // Searching, from the default list again.
        model.shell.sidePanelTab = .files
        try await until { model.timeline == nil }
        model.shell.sidePanelTab = .timeline
        try await until(timeout: .seconds(60)) { model.timeline.map { !$0.isLoading && $0.shownCount > 0 } ?? false }
        guard let timeline = model.timeline else { throw PerfError.missing("timeline") }
        var searches: [Double] = []
        _ = stalls.take()
        for query in ["task", "hook", "Stop", "note", "permission", "Output", "café", "nothing-matches", "run", ""] {
            let begin = clock.now
            timeline.query = query
            // The rows are searched after a pause in typing, on another thread.
            try await until { timeline.searchedQuery == query }
            window?.displayIfNeeded()
            searches.append(milliseconds(clock.now - begin))
            try await Task.sleep(for: .milliseconds(200))
        }
        result["searchMs"] = searches
        result["searchMaxStallMs"] = stalls.take()

        // Events arriving while it is shown.
        let before = timeline.timeline.entries.count
        let cpu = ResourceUsage.ownCPUTime()
        let liveStart = clock.now
        for index in 0..<200 {
            model.log(
                item.makeEvent(
                    index.isMultiple(of: 2) ? .taskStarted : .taskCompleted, id: model.ids.makeID(),
                    at: model.time.now().wall, source: .providerHook,
                    metadata: ["event": index.isMultiple(of: 2) ? "UserPromptSubmit" : "Stop"]))
            try await Task.sleep(for: .milliseconds(50))
        }
        try await until { timeline.timeline.entries.count >= before + 200 }
        result["liveEventsAppCPUPercent"] = percent(ResourceUsage.ownCPUTime() - cpu, of: clock.now - liveStart)
        result["liveMaxStallMs"] = stalls.take()
        stalls.stop()
        result["memoryAfterMB"] = memoryMB()

        try await measureTaskTimer(in: project, folder: folder, into: &result)
    }

    /// The task time's cost: five sessions with an open task each.
    private func measureTaskTimer(in project: ProjectID, folder: URL, into result: inout [String: Any]) async throws {
        var agents: [SessionItem] = []
        for number in 1...5 {
            let item = try model.addResolvedSession(title: "Agent \(number)", in: project, provider: .claude) { run in
                ResolvedLaunch(
                    executable: "/bin/zsh", arguments: ["-f", options.fixtures.appending(path: "silent.sh").path],
                    workingDirectory: folder.path,
                    environment: ChildEnvironment.make(
                        appEnvironment: ["HOME": NSHomeDirectory()], path: "/usr/bin:/bin:/usr/sbin:/sbin",
                        lang: "en_US.UTF-8", run: run))
            }
            agents.append(item)
        }
        try await until { agents.allSatisfy { $0.lifecycle.state == .running } }
        for item in agents {
            model.receiveHook(
                HookMessage(id: UUID(), run: item.run, provider: .claude, event: "UserPromptSubmit", sentAt: Date()))
        }
        result["openTasks"] = agents.filter(\.hasOpenTask).count
        let shell = try model.addResolvedSession(title: "Shell", in: project) { run in
            ResolvedLaunch(
                executable: "/bin/zsh", arguments: ["-f", options.fixtures.appending(path: "silent.sh").path],
                workingDirectory: folder.path,
                environment: ChildEnvironment.make(
                    appEnvironment: ["HOME": NSHomeDirectory()], path: "/usr/bin:/bin:/usr/sbin:/sbin",
                    lang: "en_US.UTF-8", run: run))
        }
        func sample(_ name: String, showing item: SessionItem, tab: SidePanelTab) async throws {
            model.activate(item)
            model.shell.sidePanelTab = tab
            try await Task.sleep(for: .seconds(5))
            let cpu = ResourceUsage.ownCPUTime()
            let begin = clock.now
            try await Task.sleep(for: .seconds(30))
            result["\(name)AppCPUPercent"] = percent(ResourceUsage.ownCPUTime() - cpu, of: clock.now - begin)
        }
        try await sample("taskShownFiles", showing: agents[0], tab: .files)
        try await sample("taskShownTimeline", showing: agents[0], tab: .timeline)
        try await sample("noTaskShownFiles", showing: shell, tab: .files)
        result["taskLabel"] = agents[0].agentDescription(withTaskTimeAt: model.time.now().monotonic) ?? ""
    }

    /// `count` events of a long agent session: runs, prompts, permissions,
    /// tools, ends, output reports and inputs, with notes now and then.
    private func seed(_ item: SessionItem, events count: Int) {
        let now = model.time.now().wall
        var date = now.addingTimeInterval(-Double(count) * 6)
        var run = RunID(UUID())
        var notes = 0
        for index in 0..<count {
            date = date.addingTimeInterval(6)
            let kind: SessionEvent.Kind
            var metadata: [String: String] = [:]
            var source = EventSource.providerHook
            switch index % 50 {
            case 0:
                run = RunID(UUID())
                kind = .runStarted
                source = .runtime
                metadata = ["pid": "\(1000 + index)"]
            case 49:
                kind = .runExited
                source = .runtime
                metadata = ["code": "0", TaskRules.Key.runMilliseconds: "294000"]
            default:
                switch index % 7 {
                case 0:
                    kind = .taskStarted
                    metadata = ["event": "UserPromptSubmit", TaskRules.Key.task: "started"]
                case 1:
                    kind = .inputRequired
                    metadata = ["event": "PermissionRequest", TaskRules.Key.state: "waitingForInput"]
                case 2:
                    kind = .agentStateReported
                    metadata = ["event": "PostToolUse", TaskRules.Key.state: "working"]
                case 3:
                    kind = .outputObserved
                    source = .runtime
                    metadata = ["bytes": "4096"]
                case 4:
                    kind = .inputSubmitted
                    source = .user
                    metadata = ["key": "Return"]
                case 5:
                    kind = .taskCompleted
                    metadata = ["event": "Stop", TaskRules.Key.state: "taskCompleted"]
                default:
                    kind = .attentionSignal
                    source = .terminalSignal
                    metadata = ["signal": "OSC 9"]
                }
            }
            model.log(
                item.makeEvent(kind, id: model.ids.makeID(), at: date, source: source, metadata: metadata, runID: run))
            if index.isMultiple(of: count / 50 + 1), notes < 50 {
                notes += 1
                let note = SessionNote(
                    id: model.ids.makeID(), sessionID: item.id, runID: run, text: "Note \(notes): café and the webhook",
                    createdAt: date)
                model.persistence.flushNow()
                model.persistence.writer.enqueue("a note") { store in try await store.save(note) }
            }
        }
    }

    private func timelineScrollView() -> NSScrollView? {
        func find(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, let table = scroll.documentView as? NSTableView,
                table.numberOfRows > 100
            {
                return scroll
            }
            for subview in view.subviews {
                if let found = find(subview) { return found }
            }
            return nil
        }
        return window?.contentView.flatMap(find)
    }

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

    private func until(timeout: Duration = .seconds(60), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline { throw PerfError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    private func memoryMB() -> Double {
        (Double(ResourceUsage.ownMemory()?.footprint ?? 0) / 1_048_576 * 10).rounded() / 10
    }

    private func milliseconds(_ duration: Duration) -> Double {
        let (seconds, attoseconds) = duration.components
        return ((Double(seconds) * 1000 + Double(attoseconds) / 1e15) * 10).rounded() / 10
    }

    private func percent(_ cpu: Duration, of wall: Duration) -> Double {
        func seconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }
        return (seconds(cpu) / max(seconds(wall), 0.001) * 10_000).rounded() / 100
    }

    static func percentile(_ values: [Double], _ fraction: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, Int((Double(sorted.count - 1) * fraction).rounded()))]
    }

    enum PerfError: Error {
        case missing(String)
        case timeout
    }
}
