import AIDeskCore
import AppKit

/// The activity log of the personal beta (phase 11, the user's request of
/// 2026-10-28): from the launch on, one JSON line every five minutes with
/// the load of AIDesk itself, of the terminals' programs and of the Mac,
/// and the counts of projects, sessions and runs; a line at the launch, at
/// the Mac's sleep and wake, and at Quit. A day's lines go to
/// `~/Library/Logs/dev.aidesk.AIDesk/activity-YYYY-MM-DD.jsonl` (0600), kept
/// `keptDays` days; Help → Show Activity Log opens the folder.
///
/// As Export Diagnostics: numbers, states and versions only — no project,
/// session or file names, no paths, no output, no environment. Nothing is
/// sent anywhere. Only the user's own launches keep it (not the tests, the
/// measurements or a `--data-root` launch). Its cost: a sample every five
/// minutes and, while the app is active, a 100 ms main-thread heartbeat (the
/// soak's), so its lateness says when the window hung.
@MainActor
final class ActivityLog {
    static let interval = Duration.seconds(300)
    static let keptDays = 30
    /// Local time with its zone ("2026-10-29T09:15:00+02:00").
    private static let wall: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        return formatter
    }()
    let folder: URL
    private let model: AppModel
    private let heartbeat = Heartbeat()
    private let clock = ContinuousClock()
    private let started = ContinuousClock.now
    private var sampling: Task<Void, Never>?
    private var last: Counters?
    private var observers: [(NotificationCenter, any NSObjectProtocol)] = []
    /// Lines written in this launch, for the tests.
    private(set) var written = 0

    init(model: AppModel, folder: URL) {
        self.model = model
        self.folder = folder
    }

    /// The folder of the user's own launches.
    static func standardFolder() -> URL? {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?
            .appending(path: "Logs/\(AppModel.bundleIdentifier)", directoryHint: .isDirectory)
    }

    /// Writes the launch line and samples until `stop()`.
    func start() {
        guard sampling == nil else { return }
        removeOld()
        write(launchLine())
        if NSApp.isActive { heartbeat.start(interval: .milliseconds(100)) }
        observe()
        sampling = Task { [weak self] in
            await self?.sample()
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.interval)
                guard !Task.isCancelled else { return }
                await self?.sample()
            }
        }
    }

    /// The Quit line (the counts only: the app is going).
    func stop() {
        sampling?.cancel()
        sampling = nil
        heartbeat.stop()
        for (center, observer) in observers { center.removeObserver(observer) }
        observers = []
        var line = event("quit")
        line["counts"] = counts()
        write(line)
    }

    /// One sample now: its line, with the rates since the one before.
    func sample() async {
        let now = await Counters.read(model: model)
        var line = event("sample")
        line["app"] = now.app(since: last)
        line["programs"] = now.programs(since: last)
        line["system"] = Self.system()
        var counts = counts()
        counts["recordingsMB"] = now.recordingsMB
        line["counts"] = counts
        line["mainThread"] = heartbeat.take()
        write(line)
        last = now
    }

    // MARK: Lines

    private func event(_ name: String) -> [String: Any] {
        [
            "event": name, "wall": Self.wall.string(from: Date()),
            "uptimeMin": Int((clock.now - started).timeInterval / 60),
        ]
    }

    private func launchLine() -> [String: Any] {
        var line = event("launch")
        let info = ProcessInfo.processInfo
        line["versions"] = [
            "aidesk": AppModel.appVersion, "macOS": info.operatingSystemVersionString,
            "machine": Self.sysctlString("hw.model") ?? "?",
            "cpu": Self.sysctlString("machdep.cpu.brand_string") ?? "?",
            "cores": info.activeProcessorCount, "memoryGB": Int(info.physicalMemory / 1_073_741_824),
        ]
        line["settings"] = [
            "recordingsLimitMB": Int(model.recordingSettings.totalLimitBytes / 1_048_576),
            "recordingsAgeDays": model.recordingSettings.maxAgeDays ?? 0,
            "notifications": model.attentionSettings.notifications,
            "claudeHooks": model.attentionSettings.hooksEnabled(for: .claude),
            "codexHooks": model.attentionSettings.hooksEnabled(for: .codex),
        ]
        line["counts"] = counts()
        return line
    }

    /// What the window holds now: no names, only how many.
    private func counts() -> [String: Any] {
        let sessions = model.sessions
        let live = sessions.filter(\.isLive)
        var byProvider: [String: Int] = [:]
        for item in live { byProvider[item.provider.rawValue, default: 0] += 1 }
        var agents: [String: Int] = [:]
        for item in live where item.provider != .shell { agents[item.agentStatus.state.rawValue, default: 0] += 1 }
        return [
            "projects": model.projects.projects.count, "sessions": sessions.count,
            "openTabs": sessions.filter(\.hasTab).count, "liveSessions": live.count, "liveByProvider": byProvider,
            "liveAgentsByState": agents, "waitingForYou": model.attention.items.count,
            "liveRuns": model.runtime.liveRuns.count, "runsStartedSinceLaunch": model.runsStarted,
            "openFiles": model.documents.documents.count, "unsavedFiles": model.documents.dirtyDocuments.count,
            "gitCommands": model.gitCommands.total, "fileChangeReports": model.fileChangeReports,
            "agentEventsAccepted": model.hub.accepted, "agentEventsRefused": model.hub.refused,
            "storeProblem": model.persistence.problem != nil,
        ]
    }

    /// The Mac's load: what else may have made AIDesk slow.
    private static func system() -> [String: Any] {
        var load = [Double](repeating: 0, count: 3)
        let loads = getloadavg(&load, 3) == 3 ? load.map { ($0 * 100).rounded() / 100 } : []
        let info = ProcessInfo.processInfo
        let thermal: String =
            switch info.thermalState {
            case .nominal: "nominal"
            case .fair: "fair"
            case .serious: "serious"
            case .critical: "critical"
            @unknown default: "unknown"
            }
        return [
            "loadAverage": loads, "memoryAvailablePercent": sysctlInt("kern.memorystatus_level") ?? -1,
            "thermalState": thermal, "lowPowerMode": info.isLowPowerModeEnabled, "appActive": NSApp.isActive,
        ]
    }

    // MARK: Sleep, wake, focus

    private func observe() {
        let workspace = NSWorkspace.shared.notificationCenter
        let app = NotificationCenter.default
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor () -> Void) {
            observers.append(
                (
                    center,
                    center.addObserver(forName: name, object: nil, queue: .main) { _ in
                        MainActor.assumeIsolated(action)
                    }
                ))
        }
        on(workspace, NSWorkspace.willSleepNotification) { [weak self] in
            guard let self else { return }
            self.heartbeat.stop()
            self.write(self.event("sleep"))
        }
        on(workspace, NSWorkspace.didWakeNotification) { [weak self] in
            guard let self else { return }
            self.write(self.event("wake"))
            // The time asleep is no lateness of the window.
            if NSApp.isActive { self.heartbeat.start(interval: .milliseconds(100)) }
        }
        // Only the active app's hangs count: a background app's timers are
        // coalesced by macOS on purpose.
        on(app, NSApplication.didBecomeActiveNotification) { [weak self] in
            self?.heartbeat.resume(interval: .milliseconds(100))
        }
        on(app, NSApplication.didResignActiveNotification) { [weak self] in
            self?.heartbeat.stop()
        }
    }

    // MARK: Files

    private func write(_ line: [String: Any]) {
        guard var data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) else { return }
        data.append(0x0A)
        let manager = FileManager.default
        do {
            try manager.createDirectory(
                at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let file = folder.appending(path: Self.fileName(for: Date()), directoryHint: .notDirectory)
            if !manager.fileExists(atPath: file.path) {
                manager.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
            }
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
            written += 1
        } catch {
            // A log that cannot be written must not trouble the work: nothing else happens.
        }
    }

    static func fileName(for date: Date) -> String {
        // The local day: a line after midnight goes to the next day's file.
        "activity-\(date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())).jsonl"
    }

    /// Days older than `keptDays` go.
    private func removeOld() {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: folder.path) else { return }
        let oldest = Self.fileName(for: Date().addingTimeInterval(-Double(Self.keptDays) * 86_400))
        for name in names where name.hasPrefix("activity-") && name.hasSuffix(".jsonl") && name < oldest {
            try? manager.removeItem(at: folder.appending(path: name, directoryHint: .notDirectory))
        }
    }

    // MARK: sysctl

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }
}

/// The programs of the live runs, apart from the app (A27): each run's leader
/// starts a session of its own, and every process in it (the CLI, node, MCP
/// servers, shells) counts here, never in the app's line.
struct TerminalProgramLoad {
    let count: Int
    let resident: UInt64
    let cpu: Duration

    @MainActor
    static func read(model: AppModel) async -> TerminalProgramLoad {
        let leaders = Set(model.runtime.liveRuns.compactMap { model.runtime.lifecycle(of: $0)?.leader?.pid })
        return await Task.detached(priority: .utility) {
            let pids = ProcessInspector.allProcesses().filter { leaders.contains($0.session) }.map(\.identity.pid)
            return TerminalProgramLoad(
                count: pids.count, resident: pids.compactMap { ProcessInspector.residentBytes(of: $0) }.reduce(0, +),
                cpu: pids.compactMap { ResourceUsage.cpuTime(of: $0) }.reduce(Duration.zero, +))
        }.value
    }
}

/// The cumulative counters of one sample; the rates come from two.
private struct Counters {
    let at: ContinuousClock.Instant
    let ownCPU: Duration
    let usage: ProcessCounters.Usage?
    let resident: UInt64?
    let threads: Int
    let descriptors: Int
    let programCount: Int
    let programResident: UInt64
    let programCPU: Duration
    let recordingsMB: Double

    @MainActor
    static func read(model: AppModel) async -> Counters {
        let programs = await TerminalProgramLoad.read(model: model)
        let stored = (try? await model.persistence.store.recordingsStoredBytes()) ?? -1
        return Counters(
            at: .now, ownCPU: ResourceUsage.ownCPUTime(), usage: ProcessCounters.usage(),
            resident: ResourceUsage.ownMemory().map { UInt64($0.resident) }, threads: ProcessCounters.threads(),
            descriptors: ProcessCounters.descriptors(), programCount: programs.count,
            programResident: programs.resident, programCPU: programs.cpu,
            recordingsMB: stored < 0 ? -1 : megabytes(UInt64(stored)))
    }

    func app(since previous: Counters?) -> [String: Any] {
        var app: [String: Any] = [
            "footprintMB": usage.map { Self.megabytes($0.footprint) } ?? -1,
            "residentMB": resident.map(Self.megabytes) ?? -1, "threads": threads, "descriptors": descriptors,
        ]
        guard let previous, let seconds = seconds(since: previous) else { return app }
        app["cpuPercentOfCore"] = Self.percent(ownCPU - previous.ownCPU, over: seconds)
        if let usage, let before = previous.usage {
            app["wakeupsPerSecond"] = (Double(usage.wakeups - before.wakeups) / seconds * 10).rounded() / 10
            app["diskWrittenKBPerSecond"] = (Double(usage.diskWritten - before.diskWritten) / 1024 / seconds).rounded()
        }
        return app
    }

    func programs(since previous: Counters?) -> [String: Any] {
        var programs: [String: Any] = ["processes": programCount, "residentMB": Self.megabytes(programResident)]
        guard let previous, let seconds = seconds(since: previous) else { return programs }
        // Programs that ended between the samples take their CPU time with them: never negative.
        programs["cpuPercentOfCore"] = max(0, Self.percent(programCPU - previous.programCPU, over: seconds))
        return programs
    }

    private func seconds(since previous: Counters) -> Double? {
        let seconds = (at - previous.at).timeInterval
        return seconds >= 1 ? seconds : nil
    }

    static func megabytes(_ bytes: UInt64) -> Double {
        (Double(bytes) / 1_048_576 * 10).rounded() / 10
    }

    static func percent(_ used: Duration, over seconds: Double) -> Double {
        (used.timeInterval / seconds * 10_000).rounded() / 100
    }
}
