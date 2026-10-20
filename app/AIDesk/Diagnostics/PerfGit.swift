import AIDeskCore
import AppKit
import Darwin
import OSLog

/// The Git measurements of phase 07, run by the Release app with
/// `--data-root <dir> --perf-git <result.json> --perf-repos <folder>`
/// (`Scripts/perf-git.sh` makes the repositories and starts the app like
/// Finder). `<folder>/big` is a repository of tens of thousands of files with
/// changes; `<folder>/other-1…5` are small ones.
///
/// - the status of the large repository in the Changes tab: the first one
///   and five more, with the longest main-thread stall;
/// - diffs: a small change, a 2 MB file (to its rows and its colours), a
///   file above the 4 MB limit;
/// - an agent at work: a process writes 20 files every 100 ms and runs
///   `git add` (which takes `index.lock`) every 2 s for 30 s while the
///   Changes tab shows the repository: the statuses run, the Git commands,
///   the app's and Git's CPU, and every `git add` the agent could not do;
/// - closed projects: the five small repositories were shown once, then
///   another project is shown with its Files tab; the same writer works in
///   all five for 30 s: the Git commands run meanwhile (none expected), the
///   app's CPU, then 30 s of quiet.
@MainActor
final class PerfGit {
    struct Options {
        var output: URL
        var repositories: URL

        init?(arguments: [String]) {
            func value(_ name: String) -> String? {
                guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
                return arguments[index + 1]
            }
            guard let output = value("--perf-git"), let repositories = value("--perf-repos") else { return nil }
            self.output = URL(filePath: output)
            self.repositories = URL(filePath: repositories, directoryHint: .isDirectory)
        }
    }

    private let model: AppModel
    private let options: Options
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "perf-git")
    private var stalls = StallMeter()
    private let clock = ContinuousClock()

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
            logger.error("perf-git failed: \(String(describing: error), privacy: .public)")
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: options.output)
        } catch {
            logger.error("result not written: \(String(describing: error), privacy: .public)")
        }
        RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    }

    private func measure(into result: inout [String: Any]) async throws {
        let bigPath = options.repositories.appending(path: "big").path
        let big = model.addProject(directory: bigPath)
        let others = (1...5).map {
            model.addProject(directory: options.repositories.appending(path: "other-\($0)").path)
        }
        result["git"] = model.gitExecutable ?? "none"
        model.shell.sidePanelTab = .session
        model.selectProject(big.id)
        let window = await placeWindow()
        result["screen"] = window?.screen?.localizedName ?? "none"
        try await Task.sleep(for: .seconds(2))
        guard let git = model.shownGit else { throw PerfError.noGit }
        try await until { git.location != nil }
        result["bigTrackedFiles"] = try await Self.count(["ls-files"], in: bigPath)

        // The status of the large repository.
        stalls.start()
        var start = clock.now
        model.showChanges()
        try await until(timeout: .seconds(120)) { git.status != nil && !git.isRefreshing }
        window?.displayIfNeeded()
        result["statusFirstMs"] = milliseconds(clock.now - start)
        result["statusChanges"] = (git.status?.changes.count ?? 0) + (git.status?.omittedChanges ?? 0)
        var durations: [Double] = []
        for _ in 0..<5 {
            let runs = git.statusRuns
            git.refreshNow()
            try await until(timeout: .seconds(120)) { git.statusRuns > runs && !git.isRefreshing }
            durations.append(milliseconds(git.lastStatusDuration ?? .zero))
            try await Task.sleep(for: .milliseconds(1200))
        }
        result["statusMs"] = durations
        result["statusMaxStallMs"] = stalls.take()

        // Diffs.
        guard let status = git.status else { throw PerfError.noGit }
        for (key, path, group) in [
            ("diffSmall", "src/Module0/Class0.php", GitChangeGroup.unstaged),
            ("diffLarge", "big/Report.php", GitChangeGroup.unstaged),
            ("diffTooLarge", "big/dump.sql", GitChangeGroup.unstaged),
        ] {
            guard let change = status.changes(in: group).first(where: { $0.path == path }) else {
                result["\(key)Error"] = "no change \(path)"
                continue
            }
            start = clock.now
            model.openDiff(change, in: group)
            guard let diff = model.documents.selectedDiff(of: git.workspace) else { continue }
            try await until(timeout: .seconds(60)) { diff.content != .loading }
            window?.displayIfNeeded()
            result["\(key)Ms"] = milliseconds(clock.now - start)
            if case .rows(let rows) = diff.content {
                result["\(key)Rows"] = rows.rows.count
                if diff.language != nil {
                    try await until(timeout: .seconds(60)) { !diff.spans.isEmpty }
                    result["\(key)ColouredMs"] = milliseconds(clock.now - start)
                }
            } else {
                result["\(key)Content"] = "\(diff.content)"
            }
            result["\(key)MaxStallMs"] = stalls.take()
        }
        model.closeDiff()
        result["memoryAfterDiffsMB"] = memoryMB()

        // An agent at work in the shown repository.
        let agentLog = options.output.deletingLastPathComponent().appending(path: "agent-big.log")
        var counters = Snapshot(model: model, git: git)
        let agent = try Self.startWriter(
            in: [bigPath], seconds: 30, gitAdd: model.gitExecutable, log: agentLog)
        try await finish(agent)
        try await Task.sleep(for: .seconds(2))
        await git.settled()
        let busy = counters.delta(model: model, git: git)
        result["agent"] = busy.json
        let adds = ((try? String(contentsOf: agentLog, encoding: .utf8)) ?? "").components(separatedBy: "\n")
        result["agentAdds"] = adds.filter { $0.hasPrefix("add ok") }.count
        result["agentAddFailures"] = adds.filter { $0.hasPrefix("add failed") }.count
        result["agentMaxStallMs"] = stalls.take()

        // Closed projects: shown once each, then left.
        for project in others {
            model.selectProject(project.id)
            try await until { model.shownGit?.location != nil }
            try await Task.sleep(for: .milliseconds(500))
        }
        let control = model.addProject(directory: options.repositories.appending(path: "plain").path)
        model.shell.sidePanelTab = .files
        model.selectProject(control.id)
        model.showFileTree()
        try await Task.sleep(for: .seconds(2))
        counters = Snapshot(model: model, git: nil)
        let paths = (1...5).map { options.repositories.appending(path: "other-\($0)").path }
        let writer = try Self.startWriter(in: paths, seconds: 30, gitAdd: nil, log: nil)
        try await finish(writer)
        try await Task.sleep(for: .seconds(2))
        result["closedProjects"] = counters.delta(model: model, git: nil).json
        counters = Snapshot(model: model, git: nil)
        try await Task.sleep(for: .seconds(30))
        result["quiet30s"] = counters.delta(model: model, git: nil).json
        result["gitCommandsBySubcommand"] = model.gitCommands.bySubcommand
        stalls.stop()
    }

    /// Counters at one moment; `delta` is what happened since.
    private struct Snapshot {
        let start = ContinuousClock.now
        let cpu = ResourceUsage.ownCPUTime()
        let childCPU = PerfGit.childrenCPU()
        let commands: Int
        let statuses: Int
        let reports: Int

        @MainActor
        init(model: AppModel, git: WorkspaceGit?) {
            commands = model.gitCommands.total
            statuses = git?.statusRuns ?? 0
            reports = model.fileChangeReports
        }

        @MainActor
        func delta(model: AppModel, git: WorkspaceGit?) -> (json: [String: Any], commands: Int) {
            let wall = ContinuousClock.now - start
            let seconds = Double(wall.components.seconds) + Double(wall.components.attoseconds) / 1e18
            let appCPU = ResourceUsage.ownCPUTime() - cpu
            let gitCPU = PerfGit.childrenCPU() - childCPU
            func percent(_ duration: Duration) -> Double {
                let value = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
                return (value / max(seconds, 0.001) * 10_000).rounded() / 100
            }
            let commands = model.gitCommands.total - self.commands
            return (
                [
                    "seconds": (seconds * 10).rounded() / 10, "gitCommands": commands,
                    "statusRuns": (git?.statusRuns ?? 0) - statuses,
                    "watcherReports": model.fileChangeReports - reports,
                    "appCPUPercent": percent(appCPU), "childCPUPercent": percent(gitCPU),
                ], commands
            )
        }
    }

    /// CPU of the reaped child processes: the app's Git commands and the
    /// writer with its `sleep` and `git add` (no session runs here); the
    /// closed-projects stage runs no Git, so it shows the writer's own share.
    nonisolated static func childrenCPU() -> Duration {
        var usage = rusage()
        getrusage(RUSAGE_CHILDREN, &usage)
        let micros =
            Int64(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) * 1_000_000
            + Int64(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec)
        return .microseconds(micros)
    }

    /// A shell that writes 20 files in each folder every 100 ms; with
    /// `gitAdd` (a `git` executable), it stages one of them every 2 s as an
    /// agent would, and logs every `git add` that failed (an `index.lock`
    /// held by someone else). It plays the agent, in perf-git's own
    /// repositories: its `git add` is the agent's, not the app's, so it is
    /// not run through `GitTool`, whose commands never write.
    private static func startWriter(in folders: [String], seconds: Int, gitAdd: String?, log: URL?) throws
        -> Process
    {
        let script = """
            end=$((SECONDS + \(seconds)))
            i=0
            while (( SECONDS < end )); do
              for folder in "$@"; do
                for n in {1..20}; do print -r -- "<?php // $i" > "$folder/src/Module$n/Agent$n.php"; done
              done
              if [[ -n "$GIT_ADD" && $((i % 20)) -eq 0 ]]; then
                for folder in "$@"; do
                  if "$GIT_ADD" -C "$folder" add src/Module1/Agent1.php 2>/dev/null; then
                    print "add ok $i" >> "$LOG"
                  else
                    print "add failed $i" >> "$LOG"
                  fi
                done
              fi
              i=$((i + 1))
              sleep 0.1
            done
            """
        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = ["-f", "-c", script, "writer"] + folders
        var environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "LOG": log?.path ?? "/dev/null"]
        if let gitAdd { environment["GIT_ADD"] = gitAdd }
        process.environment = environment
        try process.run()
        return process
    }

    /// Waits for a writer without blocking the main actor: the refreshes
    /// being measured run on it meanwhile.
    private func finish(_ process: Process) async throws {
        while process.isRunning { try await Task.sleep(for: .milliseconds(100)) }
    }

    /// The lines a read-only Git command prints, through a `GitTool` of its
    /// own: it is not counted with the app's commands.
    private static func count(_ arguments: [String], in folder: String) async throws -> Int {
        guard let tool = GitTool.locate() else { throw PerfError.noGit }
        let output = try await tool.run(arguments, in: folder, timeout: .seconds(60))
        guard output.exitCode == 0 else {
            throw GitProblem.failed(command: arguments.first ?? "", message: output.firstErrorLine)
        }
        return output.output.split(separator: "\n").count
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
        Double(ResourceUsage.ownMemory()?.footprint ?? 0) / 1_048_576
    }

    private func milliseconds(_ duration: Duration) -> Double {
        let (seconds, attoseconds) = duration.components
        return ((Double(seconds) * 1000 + Double(attoseconds) / 1e15) * 10).rounded() / 10
    }

    enum PerfError: Error {
        case noGit
        case timeout
    }
}
