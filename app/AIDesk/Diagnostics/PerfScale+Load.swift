import AIDeskCore
import AppKit

/// P-D (60 PTYs) and P-E (100 cycles) of `PerfScale`.
extension PerfScale {
    // MARK: P-D — 60 fixture PTYs with a defined, recorded stream

    /// Three projects of 20 runs: 9 tickers at 10 lines a second (810 B/s
    /// each), 2 at 100 lines a second (8.1 KB/s each), 3 busy agents (title
    /// spinners and a hook event every half second through the real hook
    /// command), 46 waiting; every run recorded. Then whether the hidden
    /// tickers kept their pace (a terminal that stops reading blocks its
    /// program), what reached the disk, the hooks taken, the descriptors
    /// against the limit; then one hidden run prints a million lines while
    /// the 60 run on.
    func wideLoad(into result: inout [String: Any]) async throws {
        let projects = try (1...3).map { try fixtureProject("wide-\($0)") }
        model.selectProject(projects[0])
        try await Task.sleep(for: .seconds(5))
        result["before"] = snapshot()
        var tickers: [(item: SessionItem, interval: Double)] = []
        var started = 0
        var failed: [String] = []
        for number in 0..<60 {
            let project = projects[number % 3]
            do {
                switch number {
                case 0..<9:
                    tickers.append(
                        (try startFixture("ticker.sh", ["0.1"], title: "ticker \(number)", in: project), 0.1))
                case 9..<11:
                    tickers.append(
                        (try startFixture("ticker.sh", ["0.01"], title: "fast \(number)", in: project), 0.01))
                case 11..<14:
                    try startFixture(
                        "agent-load.sh", ["codex"], title: "agent \(number)", in: project, provider: .codex, hooks: true
                    )
                default:
                    try startFixture("silent.sh", title: "silent \(number)", in: project)
                }
                started += 1
            } catch {
                failed.append("\(number): \(error)")
            }
        }
        let startedAt = clock.now
        result["started"] = started
        result["failedStarts"] = failed
        // A waiting run is shown: the hidden runs are what is measured.
        if let shown = model.tabs(of: projects[0]).last { model.activate(shown) }
        try await Task.sleep(for: .seconds(30))
        let disk = recordingBytes()
        let diskAt = clock.now
        let accepted = model.hub.accepted
        let refused = model.hub.refused
        let before = snapshot()
        var stage = try await stage(over: .seconds(120))
        // Over the time between the two readings: the stage measures the
        // main thread for 20 s after its 120.
        let written = Double(recordingBytes() - disk) / 1024
        stage["recordingsKBPerSecond"] = (written / seconds(clock.now - diskAt) * 10).rounded() / 10
        stage["hookMessages"] = model.hub.accepted - accepted
        stage["hookRefusals"] = model.hub.refused - refused
        stage["snapshotBefore"] = before
        result["load"] = stage
        result["drain"] = drain(tickers, since: startedAt)

        // A million lines in one more hidden run while the 60 keep going.
        let burstStart = clock.now
        heartbeat.start(interval: .milliseconds(10))
        let burst = try startFixture("burst.sh", ["1000000"], title: "burst", in: projects[1])
        guard let terminal = model.runtime.terminal(for: burst.run) else { throw PerfScaleError.missing("terminal") }
        var peak = ResourceUsage.ownMemory()?.footprint ?? 0
        while !terminal.view.visibleRowsText(0..<30).contains(where: { $0.contains("BURST-DONE 1000000") }) {
            guard clock.now - burstStart < .seconds(600) else { throw PerfScaleError.timeout("burst") }
            try await Task.sleep(for: .milliseconds(250))
            peak = max(peak, ResourceUsage.ownMemory()?.footprint ?? 0)
        }
        result["burst"] = [
            "seconds": (seconds(clock.now - burstStart) * 100).rounded() / 100, "mainThread": heartbeatTaken(),
            "footprintPeakMB": megabytes(peak), "drainAfter": drain(tickers, since: startedAt),
        ]
        model.runtime.write([13], to: burst.run)
        try await Task.sleep(for: .seconds(5))
        result["after"] = snapshot()
        result["recordingsMB"] = megabytes(UInt64(recordingBytes()))
    }

    /// Each ticker's newest line number against the lines its interval
    /// allows since the start: about 1 while the terminal keeps reading.
    /// A ticker prints a little slower than its interval (zsh's own time
    /// per line), so the ratio of the shown one is the reference.
    private func drain(_ tickers: [(item: SessionItem, interval: Double)], since start: ContinuousClock.Instant)
        -> [String: Any]
    {
        let elapsed = seconds(clock.now - start)
        var ratios: [String: [Double]] = [:]
        for (item, interval) in tickers {
            guard let terminal = model.runtime.terminal(for: item.run) else { continue }
            let newest =
                terminal.view.visibleRowsText(0..<30).compactMap { row -> Int? in
                    let parts = row.split(separator: " ")
                    return parts.count >= 2 && parts[0] == "tick" ? Int(parts[1]) : nil
                }.max() ?? 0
            let expected = elapsed / interval
            ratios[interval == 0.1 ? "slow" : "fast", default: []].append(
                (Double(newest) / expected * 1000).rounded() / 1000)
        }
        return ratios.mapValues { values -> [String: Any] in
            ["min": values.min() ?? 0, "max": values.max() ?? 0, "all": values]
        }
    }

    private func heartbeatTaken() -> [String: Any] {
        defer { heartbeat.stop() }
        return heartbeat.take()
    }

    /// Bytes of the recordings on disk (the folders, not the index).
    func recordingBytes() -> Int64 {
        guard let paths = model.persistence.paths else { return 0 }
        return TranscriptArchive.storedBytes(in: paths.transcripts)
    }

    // MARK: P-E — 100 create / run / close cycles

    /// Each cycle starts a session printing ten lines a second, shows it
    /// (its terminal is drawn), waits for its output, stops it, waits until
    /// it ended and deletes it. Every ten cycles: descriptors, threads,
    /// zombies, the runtime's entries, the sessions, the objects of the
    /// deleted cycles still alive (weak references) and the memory.
    func cycles(into result: inout [String: Any]) async throws {
        let project = try fixtureProject("cycles")
        model.selectProject(project)
        try await Task.sleep(for: .seconds(5))
        var items: [WeakBox<SessionItem>] = []
        var terminals: [WeakBox<RunTerminal>] = []
        var samples: [[String: Any]] = [["cycle": 0, "snapshot": snapshot()]]
        let start = clock.now
        for cycle in 1...options.cycles {
            let archives = options.archivesCycles
            // Archived cycles print 6000 lines: a full scrollback of 5000.
            let item = try startFixture(
                archives ? "burst.sh" : "ticker.sh", archives ? ["6000"] : ["0.1"], title: "cycle \(cycle)",
                in: project)
            items.append(WeakBox(item))
            guard let terminal = model.runtime.terminal(for: item.run) else { throw PerfScaleError.missing("terminal") }
            terminals.append(WeakBox(terminal))
            model.activate(item)
            let begun = clock.now
            let ready = archives ? "BURST-DONE 6000" : "tick 3 "
            // The whole screen: a shown terminal has the window's grid, not 30 rows.
            while !terminal.view.visibleRowsText(0..<terminal.size.rows).contains(where: { $0.contains(ready) }) {
                guard clock.now - begun < .seconds(30) else {
                    throw PerfScaleError.timeout("cycle output: \(terminal.view.visibleRowsText(0..<30).suffix(3))")
                }
                try await Task.sleep(for: .milliseconds(20))
            }
            if archives {
                model.runtime.write([13], to: item.run)
            } else {
                _ = await model.runtime.stop(item.run, mode: .graceful(timeout: .seconds(2), then: .standard))
            }
            while model.runtime.lifecycle(of: item.run)?.state.isFinal != true {
                guard clock.now - begun < .seconds(20) else { throw PerfScaleError.timeout("cycle stop") }
                try await Task.sleep(for: .milliseconds(20))
            }
            model.copyLifecycle(to: item)
            if archives {
                guard model.archive(item) else { throw PerfScaleError.missing("archivable cycle \(cycle)") }
            } else {
                guard model.delete(item) else { throw PerfScaleError.missing("deletable cycle \(cycle)") }
            }
            if cycle.isMultiple(of: 10) {
                // Views and tasks let go of a deleted session on the next turns.
                try await Task.sleep(for: .seconds(1))
                samples.append([
                    "cycle": cycle, "seconds": (seconds(clock.now - start) * 10).rounded() / 10,
                    "itemsAlive": items.filter { $0.value != nil }.count,
                    "terminalsAlive": terminals.filter { $0.value != nil }.count, "snapshot": snapshot(),
                ])
            }
        }
        try await Task.sleep(for: .seconds(5))
        result["cycles"] = options.cycles
        result["cycleEnd"] = options.archivesCycles ? "archive" : "delete"
        result["samples"] = samples
        result["settled"] = [
            "itemsAlive": items.filter { $0.value != nil }.count,
            "terminalsAlive": terminals.filter { $0.value != nil }.count, "snapshot": snapshot(),
            "recordingFolders": recordingFolders(),
        ]
    }

    /// Run folders left under the recordings' directory.
    private func recordingFolders() -> Int {
        guard let paths = model.persistence.paths else { return -1 }
        let root = paths.transcripts
        let sessions = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return sessions.map { session in
            (try? FileManager.default.contentsOfDirectory(atPath: root.appending(path: session).path))?.count ?? 0
        }.reduce(0, +)
    }
}

/// A weak reference, to see whether an object outlived its use.
final class WeakBox<Value: AnyObject> {
    weak var value: Value?

    init(_ value: Value) { self.value = value }
}
