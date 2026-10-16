import AIDeskCore
import AppKit
import OSLog

/// The launch measurement of phase 05 (`PERFORMANCE.md` P-A, at the scale of
/// the phase): the Release app started like Finder with `--data-root <dir>
/// --perf-launch <result.json>` restores the saved state of `<dir>` (50
/// projects and 1000 sessions written by `--seed-store 50x20` in an earlier
/// launch) and records how long it took from the process start until the
/// state was restored and the window drawn, and the memory, then quits.
/// `Scripts/perf-store.sh` runs it; nothing starts a CLI.
@MainActor
struct PerfLaunch {
    let output: URL

    /// `--perf-launch <result.json>`; nil without it.
    init?(arguments: [String]) {
        guard let index = arguments.firstIndex(of: "--perf-launch"), index + 1 < arguments.count else { return nil }
        output = URL(filePath: arguments[index + 1])
    }

    /// Called after the saved state was restored (`AppDelegate`).
    /// - Parameter restore: how long `loadProjects` took.
    func finish(model: AppModel, restore: Duration) async {
        let restored = Self.sinceProcessStart()
        let window = await MainWindow.ensure(using: model)
        window?.displayIfNeeded()
        let drawn = Self.sinceProcessStart()
        // The window settles; the memory is read after the first frames.
        try? await Task.sleep(for: .seconds(2))
        let memory = ResourceUsage.ownMemory()
        let result: [String: Any] = [
            "projects": model.projects.projects.count, "sessions": model.sessions.count,
            "tabs": model.sessions.filter(\.hasTab).count, "liveRuns": model.runtime.liveRuns.count,
            "runsStarted": model.runsStarted, "renderers": model.runtime.renderingTerminalCount,
            "restoreMilliseconds": Self.milliseconds(restore),
            "processStartToRestoredMilliseconds": restored.map(Self.milliseconds) ?? -1,
            "processStartToWindowDrawnMilliseconds": drawn.map(Self.milliseconds) ?? -1,
            "residentMB": Double(memory?.resident ?? 0) / 1_048_576,
            "footprintMB": Double(memory?.footprint ?? 0) / 1_048_576,
            "problem": model.persistence.problem ?? "",
        ]
        do {
            let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: output)
        } catch {
            Logger(subsystem: AppModel.bundleIdentifier, category: "perf-launch")
                .error("result not written: \(String(describing: error), privacy: .public)")
        }
        // From the run loop, not from this main-actor job: Quit waits for the
        // last writes on the main actor (`AppDelegate.finishSaving`).
        RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    }

    /// The time since the kernel started this process (its start time from
    /// the process table, as `ProcessIdentity` keeps it).
    private static func sinceProcessStart() -> Duration? {
        guard let identity = ProcessInspector.identity(of: getpid()) else { return nil }
        let now = Date().timeIntervalSince1970 * 1_000_000
        return .microseconds(Int64(now) - identity.startTimeMicroseconds)
    }

    private static func milliseconds(_ duration: Duration) -> Double {
        let (seconds, attoseconds) = duration.components
        return ((Double(seconds) * 1000 + Double(attoseconds) / 1e15) * 10).rounded() / 10
    }
}
