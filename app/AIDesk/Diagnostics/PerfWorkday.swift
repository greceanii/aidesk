import AIDeskCore
import AppKit

/// P-F, the workday profile of phase 09 (the soak): hours of a working day
/// on fixture projects, with a sample of the app and its runs every
/// interval written as one JSON line (`--samples`), until `--duration`.
///
/// The day: 50 saved projects with 1000 sessions (the store seed); four
/// fixture projects (one a Git repository when the script made one), three
/// agents (`workday-agent.sh`: a task of about 90 s with hooks, a spinner and
/// tool output, then a pause of about 4 minutes), a server log printing a
/// line every 2 s, six agents waiting for the user, every run recorded. On
/// schedules (first at a few minutes, then repeated):
///
/// | Every | First | Action |
/// |---|---|---|
/// | 2 min | 1 min | show the next session (projects and tabs in turn) |
/// | 10 min | 3 min | the session popup: a query typed, then closed |
/// | 15 min | 4 min | an agent's Timeline tab for a minute, then the Files tab |
/// | 20 min | 5 min | a 1 MB PHP file in the editor, highlighted, for 2 minutes, then hidden (RISKS Q36) |
/// | 30 min | 7 min | the Changes tab of the Git project for 3 minutes |
/// | 30 min | 9 min | one agent stopped and archived, a new agent started; archived ones beyond six deleted |
/// | 15 min | 11 min | a short-lived shell: prints and exits; deleted a minute later |
///
/// The recordings' total limit can be lowered for the run
/// (`--recording-limit-mb`), so their rotation happens within hours.
@MainActor
final class PerfWorkday {
    private let scale: PerfScale
    private var model: AppModel { scale.model }
    private let clock = ContinuousClock()
    private var start = ContinuousClock.now
    private var projects: [ProjectID] = []
    private var agents: [SessionItem] = []
    private var shownIndex = 0
    private var agentNumber = 0
    private var shortLived: [(item: SessionItem, at: ContinuousClock.Instant)] = []
    private var actions: [String] = []
    private var counts: [String: Int] = [:]
    private var removedRecordings = 0
    private var editorMemory: [[String: Any]] = []
    private var samplesWritten = 0

    init(scale: PerfScale) {
        self.scale = scale
    }

    private struct Schedule {
        let name: String
        let every: Duration
        let first: Duration
        var next: Duration

        init(_ name: String, every minutes: Int, first: Int) {
            self.name = name
            self.every = .seconds(minutes * 60)
            self.first = .seconds(first * 60)
            next = self.first
        }
    }

    func run(into result: inout [String: Any]) async throws {
        try setUp()
        let removed = model.persistence.onRecordingRemoved
        model.persistence.onRecordingRemoved = { [weak self] run, date, problem in
            self?.removedRecordings += 1
            removed?(run, date, problem)
        }
        // A 100 ms heartbeat: about 10 wakeups a second of the measurement's own.
        scale.heartbeat.start(interval: .milliseconds(100))
        defer { scale.heartbeat.stop() }
        start = clock.now
        var schedules = [
            Schedule("switch", every: 2, first: 1), Schedule("popup", every: 10, first: 3),
            Schedule("timeline", every: 15, first: 4), Schedule("editor", every: 20, first: 5),
            Schedule("changes", every: 30, first: 7), Schedule("agent", every: 30, first: 9),
            Schedule("short", every: 15, first: 11),
        ]
        let output = scale.options.samples.flatMap { try? FileHandle(forWritingTo: create($0)) }
        // The samples keep their pace beside the actions, some of which take
        // minutes (the Changes tab is shown for three).
        // The sampler closes the file after its last line, so a thrown
        // action never leaves it writing to a closed file.
        let sampler = Task {
            await sample(into: output)
            try? output?.close()
        }
        defer { sampler.cancel() }
        while clock.now - start < scale.options.duration {
            let elapsed = clock.now - start
            for index in schedules.indices where elapsed >= schedules[index].next {
                schedules[index].next += schedules[index].every
                try await perform(schedules[index].name)
            }
            try await deleteShortLived()
            try await Task.sleep(for: .seconds(1))
        }
        sampler.cancel()
        await sampler.value
        result["seconds"] = scale.seconds(clock.now - start)
        result["samples"] = samplesWritten
        result["actions"] = counts
        result["removedRecordings"] = removedRecordings
        result["editorMemory"] = editorMemory
        result["final"] = scale.snapshot()
        result["recordingsMB"] = scale.megabytes(UInt64(scale.recordingBytes()))
        result["databaseMB"] = scale.megabytes(databaseBytes())
    }

    // MARK: The day

    private func setUp() throws {
        for name in ["web-shop", "api", "infra", "docs"] {
            projects.append(try scale.fixtureProject(name))
        }
        try writeLargePHP(in: projects[0])
        for number in 0..<3 {
            agents.append(try startAgent(in: projects[number]))
        }
        try scale.startFixture("ticker.sh", ["2"], title: "server log", in: projects[1])
        for number in 0..<6 {
            try scale.startFixture("silent.sh", title: "waiting \(number + 1)", in: projects[number % projects.count])
        }
        model.activate(agents[0])
    }

    private func startAgent(in project: ProjectID) throws -> SessionItem {
        agentNumber += 1
        let provider: SessionProvider = agentNumber.isMultiple(of: 3) ? .codex : .claude
        return try scale.startFixture(
            "workday-agent.sh", [provider.rawValue, "\(agentNumber)", "90", "240"], title: "agent \(agentNumber)",
            in: project, provider: provider, hooks: true)
    }

    private func perform(_ action: String) async throws {
        counts[action, default: 0] += 1
        actions.append(action)
        switch action {
        case "switch":
            let tabs = projects.flatMap { model.tabs(of: $0) }
            guard !tabs.isEmpty else { return }
            shownIndex = (shownIndex + 1) % tabs.count
            model.activate(tabs[shownIndex])
        case "popup":
            _ = try await scale.popupSearch()
        case "timeline":
            guard let agent = agents.last else { return }
            model.activate(agent)
            model.showTimeline(of: agent)
            try await Task.sleep(for: .seconds(60))
            model.showFileTree()
        case "editor":
            try await showLargeFile()
        case "changes":
            guard let git = projects.first(where: isRepository) else { return }
            model.selectProject(git)
            model.showChanges()
            try await Task.sleep(for: .seconds(180))
            model.showFileTree()
        case "agent":
            let old = agents.removeFirst()
            _ = await model.runtime.stop(old.run, mode: .graceful(timeout: .seconds(4), then: .standard))
            model.copyLifecycle(to: old)
            model.archive(old)
            agents.append(try startAgent(in: old.projectID))
            let archived = model.sessions.filter {
                $0.visibility == .archived && projects.contains($0.projectID) && !$0.isLive
            }
            for item in archived.dropLast(6) { model.delete(item) }
        case "short":
            let item = try scale.startFixture(
                "exit-with.sh", ["0"], title: "short \(counts["short"] ?? 0)", in: projects[3])
            shortLived.append((item, clock.now))
        default:
            break
        }
    }

    private func deleteShortLived() async throws {
        while let first = shortLived.first, clock.now - first.at > .seconds(60) {
            shortLived.removeFirst()
            model.copyLifecycle(to: first.item)
            model.delete(first.item)
        }
    }

    /// The 1 MB PHP file shown highlighted for two minutes, then the editor
    /// hidden: the memory before, while shown and after (RISKS Q36: a tree
    /// is kept only while a view shows its document).
    private func showLargeFile() async throws {
        let project = projects[0]
        guard let root = model.projects.project(project)?.rootPath else { return }
        if let tab = model.tabs(of: project).first { model.activate(tab) }
        model.showFileTree()
        try await Task.sleep(for: .seconds(2))
        let before = ResourceUsage.ownMemory()?.footprint ?? 0
        guard let document = model.openFile(LocalFileWorkspace.join(root, "src/Large.php")) else { return }
        try await Task.sleep(for: .seconds(120))
        let shown = ResourceUsage.ownMemory()?.footprint ?? 0
        model.closeDiscarding(document)
        try await Task.sleep(for: .seconds(10))
        let after = ResourceUsage.ownMemory()?.footprint ?? 0
        editorMemory.append([
            "minute": Int(scale.seconds(clock.now - start) / 60), "beforeMB": scale.megabytes(before),
            "shownMB": scale.megabytes(shown), "afterMB": scale.megabytes(after),
        ])
    }

    /// About 1 MB of PHP: one class repeated with numbered names.
    private func writeLargePHP(in project: ProjectID) throws {
        guard let root = model.projects.project(project)?.rootPath else { return }
        var text = "<?php\n\nnamespace App\\Large;\n\n"
        var number = 0
        while text.utf8.count < 1_000_000 {
            number += 1
            text += """
                final class Service\(number) extends BaseService implements Contract\(number % 7)
                {
                    private array $items = ['alpha' => \(number), 'beta' => "value \(number)", 'gamma' => null];

                    public function handle(Request $request, int $limit = \(number % 100)): ?Response
                    {
                        // Collect the items above the limit.
                        $result = array_filter($this->items, fn ($item) => $item !== null && $item > $limit);
                        return count($result) > 0 ? new Response($result, status: 200) : null;
                    }
                }


                """
        }
        try Data(text.utf8).write(to: URL(filePath: LocalFileWorkspace.join(root, "src/Large.php")))
    }

    private func isRepository(_ project: ProjectID) -> Bool {
        guard let root = model.projects.project(project)?.rootPath else { return false }
        return FileManager.default.fileExists(atPath: LocalFileWorkspace.join(root, ".git"))
    }

    // MARK: Samples

    /// One line every interval until cancelled, and a last one then.
    private func sample(into output: FileHandle?) async {
        var last = Sample(scale: scale)
        write(last.line(since: last, at: .zero, extra: sampleExtra()), to: output)
        var next = scale.options.interval
        while !Task.isCancelled {
            try? await Task.sleep(until: start + next, clock: clock)
            let sample = Sample(scale: scale)
            write(sample.line(since: last, at: clock.now - start, extra: sampleExtra()), to: output)
            last = sample
            next += scale.options.interval
        }
    }

    private func sampleExtra() -> [String: Any] {
        defer { actions.removeAll() }
        return [
            "actions": actions, "removedRecordings": removedRecordings,
            "recordingsMB": scale.megabytes(UInt64(scale.recordingBytes())),
            "databaseMB": scale.megabytes(databaseBytes()), "mainThread": scale.heartbeat.take(),
        ]
    }

    private func databaseBytes() -> UInt64 {
        guard let paths = model.persistence.paths else { return 0 }
        let base = paths.metadataDatabase.path
        return [base, base + "-wal", base + "-shm"].compactMap {
            (try? FileManager.default.attributesOfItem(atPath: $0)[.size] as? NSNumber)?.uint64Value
        }.reduce(0, +)
    }

    private func create(_ url: URL) -> URL {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return url
    }

    private func write(_ line: [String: Any], to output: FileHandle?) {
        guard let output, var data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) else {
            return
        }
        data.append(0x0A)
        output.write(data)
        samplesWritten += 1
    }
}

/// One sample of the workday: the app's counters and its runs' processes.
@MainActor
private struct Sample {
    let ownCPU: Duration
    let descendantsCPU: Duration
    let usage: ProcessCounters.Usage?
    let at: ContinuousClock.Instant
    let snapshot: [String: Any]

    init(scale: PerfScale) {
        ownCPU = ResourceUsage.ownCPUTime()
        descendantsCPU = scale.descendantCPU(of: scale.runLeaders())
        usage = ProcessCounters.usage()
        at = .now
        snapshot = scale.snapshot()
    }

    /// The line: this sample's snapshot and the rates since `previous`.
    func line(since previous: Sample, at elapsed: Duration, extra: [String: Any]) -> [String: Any] {
        let interval = at - previous.at
        let seconds = interval.timeInterval
        var line = snapshot.merging(extra) { _, new in new }
        line["t"] = elapsed.components.seconds
        line["wall"] = ISO8601DateFormatter().string(from: Date())
        if let usage { line["physFootprintMB"] = (Double(usage.footprint) / 1_048_576 * 10).rounded() / 10 }
        // The first line has no interval behind it: no rates.
        guard seconds >= 1 else { return line }
        func rate(_ used: Duration) -> Double {
            (used.timeInterval / seconds * 10_000).rounded() / 100
        }
        line["appCPUPercentOfCore"] = rate(ownCPU - previous.ownCPU)
        // Runs that ended between the samples take their CPU with them: not negative.
        line["descendantsCPUPercentOfCore"] = max(0, rate(descendantsCPU - previous.descendantsCPU))
        if let usage, let before = previous.usage {
            line["wakeupsPerSecond"] = (Double(usage.wakeups - before.wakeups) / seconds * 10).rounded() / 10
            line["diskWrittenKBPerSecond"] = (Double(usage.diskWritten - before.diskWritten) / 1024 / seconds).rounded()
        }
        return line
    }
}
