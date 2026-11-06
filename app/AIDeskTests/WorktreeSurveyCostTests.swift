import AIDeskCore
import AIDeskStore
import Darwin
import Foundation
import Testing

@testable import AIDesk

/// F25's cost with 20+ projects (phase 20): 24 repositories saved as
/// projects, 8 of them with two worktrees made outside AIDesk, 16 without;
/// a launch on that database. Measured: the time until every tree is known,
/// the Git processes by subcommand, the main thread's longest stall while
/// the survey runs, the app's CPU during it and over 30 s of idle after.
/// Off unless `AIDESK_PERF_WORKTREES=1` reaches the test process
/// (`Scripts/test.sh perf-worktrees`); the result is printed as one
/// `PERF-WORKTREES` line.
@MainActor
@Suite(.serialized, .enabled(if: WorktreeSurveyCost.enabled, "set AIDESK_PERF_WORKTREES=1"))
struct WorktreeSurveyCostTests {
    @Test func twentyFourProjectsAtLaunch() async throws {
        var repositories: [GitRepoFixture] = []
        defer { for repository in repositories { repository.remove() } }
        for index in 0..<24 {
            let repository = try await GitRepoFixture(name: "f25-cost-\(index)")
            try repository.write("README.md", "# \(index)\n")
            try await repository.commitAll()
            if index % 3 == 0 {
                for name in ["one", "two"] {
                    try await repository.run("worktree", "add", "-q", "-b", name, repository.sibling("wt-\(name)"))
                }
            }
            repositories.append(repository)
        }
        let database = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-tests-\(UUID())-f25-cost/metadata.sqlite")
        defer { try? FileManager.default.removeItem(at: database.deletingLastPathComponent()) }
        let tool = repositories[0].tool
        let first = AppModel(store: try SQLiteSessionStore(url: database), gitTool: tool)
        await first.loadProjects()
        let ids = repositories.map { first.addProject(directory: $0.root).id }
        // A project without worktrees is shown at the next launch: all eight trees come from the survey.
        first.selectProject(ids[1])
        await first.projects.flush()
        await first.persistence.flush()

        let model = AppModel(store: try SQLiteSessionStore(url: database), gitTool: tool)
        let stalls = StallMeter()
        stalls.start()
        let cpuStart = WorktreeSurveyCost.cpuSeconds()
        let started = ContinuousClock.now
        await model.loadProjects()
        let loaded = ContinuousClock.now - started
        let withTrees = ids.enumerated().filter { $0.offset % 3 == 0 }.map(\.element)
        let known = await eventually(.seconds(10)) {
            withTrees.allSatisfy { model.worktreeEntries(of: $0).count == 3 }
        }
        let surveyed = ContinuousClock.now - started
        let cpuSurvey = WorktreeSurveyCost.cpuSeconds() - cpuStart
        stalls.stop()
        #expect(known)
        let commands = model.gitCommands.bySubcommand
        // Idle from 10 s after the launch, the launch's own work done: nothing changes in any repository.
        try await Task.sleep(until: started + .seconds(10), clock: .continuous)
        let idleCommands = model.gitCommands.total
        let idleReads = model.worktreeLists.surveyReads
        let idleEvents = model.worktreeLists.recordsEvents
        let idleStart = WorktreeSurveyCost.cpuSeconds()
        try await Task.sleep(for: .seconds(30))
        let idleCPU = (WorktreeSurveyCost.cpuSeconds() - idleStart) / 30 * 100
        #expect(model.gitCommands.total == idleCommands, "no Git while idle")
        let line =
            "PERF-WORKTREES projects 24 (8 with 2 worktrees), shown 1; loadProjects \(WorktreeSurveyCost.ms(loaded)) ms; "
            + "all trees known after \(WorktreeSurveyCost.ms(surveyed)) ms; Git \(commands.sorted { $0.key < $1.key }); "
            + "survey reads \(model.worktreeLists.surveyReads); main thread longest stall "
            + "\(WorktreeSurveyCost.ms(stalls.longest)) ms; app CPU until known \(String(format: "%.3f", cpuSurvey)) s; "
            + "idle 30 s from 10 s after the launch: \(model.gitCommands.total - idleCommands) Git, "
            + "\(model.worktreeLists.surveyReads - idleReads) survey reads, "
            + "\(model.worktreeLists.recordsEvents - idleEvents) record events, app CPU \(String(format: "%.2f", idleCPU))%"
        print(line)
        await model.persistence.flush()
    }
}

enum WorktreeSurveyCost {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.environment["AIDESK_PERF_WORKTREES"] == "1" }

    /// User and system CPU of this process (the test host is the app).
    static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    static func ms(_ duration: Duration) -> String {
        String(
            format: "%.1f", Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15)
    }
}

/// The main thread's longest delay past a 5 ms tick.
@MainActor
private final class StallMeter {
    private(set) var longest: Duration = .zero
    private var task: Task<Void, Never>?

    func start() {
        task = Task { @MainActor [weak self] in
            var last = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
                let now = ContinuousClock.now
                if let self { self.longest = max(self.longest, now - last - .milliseconds(5)) }
                last = now
            }
        }
    }

    func stop() {
        task?.cancel()
    }
}
