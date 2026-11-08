import AIDeskCore
import AppKit
import OSLog
import SwiftTerm

/// `SessionRuntime` over SwiftTerm's terminal view and `LocalProcess` (phase 02;
/// `PTYTerminalView` since phase 05, so a run's output can be recorded).
///
/// The app creates one runtime for the whole launch (`AppModel`, ADR-002).
/// Each run has a `RunTerminal`: the PTY, the process and the terminal state.
/// Views only attach and detach a run's surface, so showing, hiding or
/// switching never starts, stops or blocks a process (02.5, 02.8).
///
/// How a run ends is decided from two reports: SwiftTerm's, which comes
/// after the last output was parsed but has only an exit code, and the
/// kernel's wait status from `ProcessExitWatcher`, which also names the
/// signal. The run is final when both arrived (02.12).
///
/// A run whose leader ended by itself may leave processes of its tree
/// running, such as MCP servers in their own group after the agent crashed.
/// They stay the run's leftovers until they end or the user stops them: the
/// run counts as live for Quit, and Stop ends them (ADR-002).
@MainActor
final class PTYSessionRuntime: SessionRuntime {
    private struct Entry {
        let terminal: RunTerminal
        let gracefulStop: GracefulStop
        var lifecycle = RunLifecycle()
        var leaderPID: Int32 = 0
        var exitStatus: ProcessExitStatus?
        /// Set when SwiftTerm reported the end: the exit code, or nil for a signal.
        var engineExit: Int32??
        var stopRequested = false
        /// The tree as last seen after the leader ended; `leftovers(of:)`
        /// reports the members still running.
        var leftovers: ProcessTreeSnapshot?
    }

    private var entries: [RunIdentity: Entry] = [:]
    /// Start order, so lists are stable.
    private var order: [RunIdentity] = []
    private var runsByPID: [Int32: RunIdentity] = [:]
    /// Runs being stopped, with how many stops of each are under way. A stop
    /// records what survived only after its leader ended, so the run must not
    /// be discarded in between: its survivors would be lost to Stop and Quit.
    private var stopsUnderWay: [RunIdentity: Int] = [:]
    private var eventStreams: [UUID: AsyncStream<RunEvent>.Continuation] = [:]
    private let processTree: any ProcessTreeController
    /// Reads a started process's facts (`ProcessInspector.identity`); a test
    /// gives one that comes late, as a busy main thread does, or none.
    private let identity: (Int32) -> ProcessIdentity?
    private let time: any TimeSource
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "runtime")
    private var exitWatcher: ProcessExitWatcher?

    /// Option as the Meta key in every terminal (a setting, phase 02.6).
    var optionAsMeta = true {
        didSet {
            for entry in entries.values { entry.terminal.view.optionAsMetaKey = optionAsMeta }
        }
    }

    /// The colours of the current theme in every terminal, hidden ones and
    /// those of finished runs included (14.10).
    var palette = TerminalPalette.current() {
        didSet {
            guard palette != oldValue else { return }
            for entry in entries.values { palette.install(in: entry.terminal.view, notify: true) }
        }
    }

    /// The terminal font size of every terminal (phase 15).
    var fontSize = DesignTokens.terminalFontSize {
        didSet {
            guard fontSize != oldValue else { return }
            for entry in entries.values { entry.terminal.setFontSize(fontSize) }
        }
    }

    init(
        processTree: any ProcessTreeController = DarwinProcessTreeController(),
        time: any TimeSource = SystemTimeSource(),
        identity: @escaping (Int32) -> ProcessIdentity? = ProcessInspector.identity(of:)
    ) {
        self.processTree = processTree
        self.identity = identity
        self.time = time
        exitWatcher = ProcessExitWatcher { [weak self] pid, status in
            Task { @MainActor in self?.processExited(pid: pid, status: status) }
        }
    }

    // MARK: SessionRuntime

    var liveRuns: [RunIdentity] {
        order.filter { entries[$0]?.lifecycle.state.isLive == true || !leftovers(of: $0).isEmpty }
    }

    func start(_ launch: ResolvedLaunch, as run: RunIdentity, size: TerminalSize) throws(LaunchProblem) {
        try start(launch, as: run, size: size, recorder: nil)
    }

    /// - Parameter recorder: where the run's output is recorded (phase 05);
    ///   the caller finishes it when the run ended.
    func start(
        _ launch: ResolvedLaunch, as run: RunIdentity, size: TerminalSize, recorder: TranscriptRecorder?
    ) throws(LaunchProblem) {
        // One start per run: a view that appears again attaches to the run it has (02.8).
        guard entries[run] == nil else { throw .spawnFailed(errno: EBUSY) }
        // The launch was resolved before an await (the PATH probe), so the
        // directory may be gone. The engine ignores a failed chdir and would
        // start the program in the app's directory; a CLI's wrapper also
        // changes to the directory again and fails if it is gone.
        try LoginShellLaunchProfileResolver.checkWorkingDirectory(launch.workingDirectory)
        let terminal = RunTerminal(
            run: run, size: size, optionAsMeta: optionAsMeta, palette: palette, fontSize: fontSize,
            recorder: recorder)
        terminal.view.pastesImagesWithControlV = launch.pastesImagesWithControlV
        if launch.findsSuggestedCommands { terminal.view.findSuggestedCommands() }
        entries[run] = Entry(terminal: terminal, gracefulStop: launch.gracefulStop)
        order.append(run)
        apply(.launchRequested, to: run)

        let environment = launch.environment.map { "\($0.key)=\($0.value)" }.sorted()
        // `forkpty` passes every descriptor without the close-on-exec flag to
        // the child, including files system frameworks opened (ADR-002).
        let marked = DescriptorHygiene.markAllCloseOnExec()
        if marked > 0 {
            logger.debug("marked \(marked, privacy: .public) descriptors close-on-exec before a launch")
        }
        let result = terminal.view.process.startProcessChecked(
            executable: launch.executable, args: launch.arguments, environment: environment, execName: nil,
            currentDirectory: launch.workingDirectory)
        if case .failure(let error) = result {
            apply(.failedToStart(reason: "\(error)"), to: run)
            terminal.finishSignals()
            throw .spawnFailed(errno: Self.errorNumber(error))
        }

        // SwiftTerm makes only its own copy of the PTY primary close-on-exec;
        // without this, every later run would inherit this run's PTY. The
        // sweep above would catch it at the next launch too; this closes the
        // gap for any other code that forks in between.
        let primary = terminal.view.process.childfd
        if primary >= 0 {
            _ = fcntl(primary, F_SETFD, fcntl(primary, F_GETFD) | FD_CLOEXEC)
        }
        let pid = terminal.view.process.shellPid
        entries[run]?.leaderPID = pid
        runsByPID[pid] = run
        // The engine reaps the child only after its exit event reaches the
        // main queue, so the child cannot be reaped before this watch.
        if exitWatcher?.watch(pid) != true {
            logger.error("run \(run.run, privacy: .public): the exit of pid \(pid, privacy: .public) is not watched")
        }
        terminal.onTerminated = { [weak self] exitCode in self?.engineFinished(run, exitCode: exitCode) }
        if let identity = identity(pid) {
            apply(.started(identity), to: run)
        } else if ProcessInspector.hasExited(pid) {
            // A program that already exited (a zombie until the engine reaps
            // it) gives no facts: the kernel refuses them. It still started
            // (phase 09, a busy main thread): its identity carries this moment
            // as the start, which no process can match, as the PID is not
            // reused before the reap. So it is never signalled and its tree
            // is empty.
            let identity = ProcessIdentity(
                pid: pid, startTimeMicroseconds: Int64(time.now().wall.timeIntervalSince1970 * 1_000_000))
            apply(.started(identity), to: run)
        } else {
            // A live program whose facts the kernel refuses, such as one of
            // another user (set-user-ID). An identity no process matches
            // would make it look gone, so Stop would never signal it: it
            // stays without a leader, and Stop uses the engine's own SIGTERM.
            logger.error("run \(run.run, privacy: .public): the facts of pid \(pid, privacy: .public) cannot be read")
            return
        }
        logger.notice("run \(run.run, privacy: .public) started, pid \(pid, privacy: .public)")
    }

    func write(_ bytes: [UInt8], to run: RunIdentity) {
        guard let entry = entries[run], entry.lifecycle.state.isLive else { return }
        // Through the view's input path, so the bytes keep their order with keys the user typed.
        entry.terminal.view.send(bytes)
    }

    func resize(_ run: RunIdentity, to size: TerminalSize) {
        entries[run]?.terminal.resize(to: size)
    }

    func stop(_ run: RunIdentity, mode: StopMode) async -> StopOutcome {
        stopsUnderWay[run, default: 0] += 1
        defer {
            let left = (stopsUnderWay[run] ?? 1) - 1
            stopsUnderWay[run] = left > 0 ? left : nil
        }
        return await performStop(run, mode: mode)
    }

    private func performStop(_ run: RunIdentity, mode: StopMode) async -> StopOutcome {
        guard let entry = entries[run] else { return StopOutcome(lifecycle: RunLifecycle(), survivors: []) }
        guard entry.lifecycle.state.isLive else {
            // The leader already ended; what it left of its tree is stopped now.
            let survivors = await stopLeftovers(of: run, policy: mode.escalation)
            return StopOutcome(lifecycle: entry.lifecycle, survivors: survivors)
        }
        entries[run]?.stopRequested = true
        let terminal = entry.terminal
        guard let leader = entry.lifecycle.leader else {
            // The identity was never read: the process ended at once. The
            // engine's own SIGTERM is PID-safe.
            terminal.view.process.terminate()
            await waitUntilFinal(run, within: .seconds(3))
            return StopOutcome(lifecycle: entries[run]?.lifecycle ?? entry.lifecycle, survivors: [])
        }
        // Before the leader is signalled: once it exits, its children are
        // re-parented and only the session still finds them (ADR-002).
        var snapshot = await snapshotOrEmpty(leader)

        let policy = mode.escalation
        var needsForce: Bool
        switch mode {
        case .graceful(let timeout, _):
            // The timeout covers the whole graceful part, the Ctrl+C presses included.
            let deadline = ContinuousClock.now.advanced(by: timeout)
            await askToExit(entry.gracefulStop, leader: leader, terminal: terminal, before: deadline)
            needsForce = !(await waitUntilGone(leader, before: deadline))
        case .forced:
            needsForce = true
        }
        if needsForce {
            snapshot = snapshot.merging(await snapshotOrEmpty(leader))
            // SIGHUP ends an interactive shell, which ignores SIGTERM; SIGTERM
            // ends the rest. The leader is the app's unreaped child, and the
            // engine reaps it only after its exit reaches the main actor, so
            // a live leader's PID cannot have been reused here.
            if processTree.isAlive(leader) { kill(leader.pid, SIGHUP) }
            terminal.view.process.terminate()
            if !(await waitUntilGone(leader, within: policy.terminateGrace)) {
                if processTree.isAlive(leader) { kill(leader.pid, SIGKILL) }
                _ = await waitUntilGone(leader, within: policy.killGrace)
            }
        }
        // What the leader left behind: Codex leaves MCP servers in their own
        // group after a signal (phase 00, 00.9).
        snapshot = snapshot.merging(await snapshotOrEmpty(leader))
        let survivors = await processTree.terminate(snapshot, policy: policy)
        // Survivors stay the run's: Quit still asks about them, Stop tries again.
        entries[run]?.leftovers = snapshot
        if !survivors.isEmpty {
            logger.error(
                "run \(run.run, privacy: .public): \(survivors.count, privacy: .public) processes survived the stop")
        }
        await waitUntilFinal(run, within: .seconds(3))
        return StopOutcome(lifecycle: entries[run]?.lifecycle ?? entry.lifecycle, survivors: survivors)
    }

    func events() -> AsyncStream<RunEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: RunEvent.self, bufferingPolicy: .bufferingNewest(1024))
        let id = UUID()
        eventStreams[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.eventStreams[id] = nil }
        }
        return stream
    }

    // MARK: For the app

    func terminal(for run: RunIdentity) -> RunTerminal? {
        entries[run]?.terminal
    }

    func lifecycle(of run: RunIdentity) -> RunLifecycle? {
        entries[run]?.lifecycle
    }

    /// Processes of the run's tree still running after its leader ended.
    func leftovers(of run: RunIdentity) -> [ProcessIdentity] {
        entries[run]?.leftovers?.descendants.filter(processTree.isAlive) ?? []
    }

    /// Runs whose terminal is in a window: the renderers (`PERFORMANCE.md`).
    var renderingTerminalCount: Int {
        entries.values.filter { $0.terminal.view.window != nil }.count
    }

    /// What the runtime holds, for the phase 09 leak checks: the runs it
    /// keeps (live and finished, not discarded) and the processes whose
    /// exit it still waits for.
    var heldCounts: (runs: Int, pids: Int) {
        (entries.count, runsByPID.count)
    }

    /// Whether `discard` would release the run: it is known, finished, left
    /// nothing running, and no stop is still recording what survived.
    func canDiscard(_ run: RunIdentity) -> Bool {
        guard let entry = entries[run], stopsUnderWay[run] == nil else { return false }
        return !entry.lifecycle.state.isLive && leftovers(of: run).isEmpty
    }

    /// Releases the terminal of a finished run: its view, grid and scrollback.
    /// A live run, or one with leftovers, is never discarded: it would lose
    /// track of its processes, and stopping them is a separate action.
    @discardableResult
    func discard(_ run: RunIdentity) -> Bool {
        guard canDiscard(run), let entry = entries[run] else { return false }
        entry.terminal.finishSignals()
        entries[run] = nil
        order.removeAll { $0 == run }
        return true
    }

    /// Stops every live run, for Quit after the user confirmed it.
    func stopAll(mode: StopMode) async {
        // The stops run side by side: each mostly waits for its process.
        let stops = liveRuns.map { run in Task { _ = await self.stop(run, mode: mode) } }
        for stop in stops { await stop.value }
    }

    // MARK: Exit

    private func processExited(pid: Int32, status: ProcessExitStatus) {
        guard let run = runsByPID.removeValue(forKey: pid), entries[run] != nil else { return }
        entries[run]?.exitStatus = status
        finishIfReady(run)
        // The engine reports the end after its output drain (at most 0.5 s);
        // if that report never comes, the run must not stay "running".
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            self?.finishIfReady(run, force: true)
        }
    }

    private func engineFinished(_ run: RunIdentity, exitCode: Int32?) {
        guard entries[run] != nil else { return }
        entries[run]?.engineExit = .some(exitCode)
        finishIfReady(run)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.finishIfReady(run, force: true)
        }
    }

    /// The final state, once both reports arrived, or with what is known after a timeout.
    private func finishIfReady(_ run: RunIdentity, force: Bool = false) {
        guard let entry = entries[run], !entry.lifecycle.state.isFinal, entry.lifecycle.state != .unknown else {
            return
        }
        guard force || (entry.exitStatus != nil && entry.engineExit != nil) else { return }
        let event: RunLifecycleEvent
        switch entry.exitStatus {
        case .exited(let code):
            event = .exited(code: code)
        case .signaled(let signal):
            event = .terminated(signal: signal, requestedStop: entry.stopRequested)
        case .unknown, nil:
            // Without the kernel's status a nil exit code could be a signal
            // or a failed wait: the end is known, how it ended is not.
            if case .some(.some(let code)) = entry.engineExit {
                event = .exited(code: code)
            } else {
                event = .lost
            }
        }
        apply(event, to: run)
        runsByPID[entry.leaderPID] = nil
        logger.notice("run \(run.run, privacy: .public) ended: \(String(describing: event), privacy: .public)")
        // A stop ends the tree itself and records what survived.
        if !entry.stopRequested, let leader = entry.lifecycle.leader {
            recordLeftovers(of: run, leader: leader)
        }
    }

    /// What a leader that ended by itself left running in its session. One
    /// scan of the process table, on the main actor, so Quit right after the
    /// end already counts the run.
    private func recordLeftovers(of run: RunIdentity, leader: ProcessIdentity) {
        guard let snapshot = try? processTree.snapshot(leader: leader), !snapshot.descendants.isEmpty else { return }
        entries[run]?.leftovers = snapshot
        logger.notice(
            "run \(run.run, privacy: .public) ended with \(snapshot.descendants.count, privacy: .public) processes of its tree"
        )
    }

    private func stopLeftovers(of run: RunIdentity, policy: EscalationPolicy) async -> [ProcessIdentity] {
        guard var snapshot = entries[run]?.leftovers else { return [] }
        let running = leftovers(of: run)
        guard !running.isEmpty else { return [] }
        // While a recorded member is still in the leader's session, no other
        // session can have its ID, so a new scan safely adds what the
        // leftovers started since.
        let session = snapshot.leader.pid
        if running.contains(where: { ProcessInspector.record(of: $0.pid)?.session == session }) {
            snapshot = snapshot.merging(await snapshotOrEmpty(snapshot.leader))
        }
        let survivors = await processTree.terminate(snapshot, policy: policy)
        entries[run]?.leftovers = snapshot
        logger.notice(
            "run \(run.run, privacy: .public): stopped its leftovers, \(survivors.count, privacy: .public) survived")
        return survivors
    }

    // MARK: Helpers

    private func apply(_ event: RunLifecycleEvent, to run: RunIdentity) {
        guard var entry = entries[run] else { return }
        do {
            try entry.lifecycle.apply(event)
        } catch {
            logger.error("run \(run.run, privacy: .public): ignored \(String(describing: event), privacy: .public)")
            return
        }
        entries[run] = entry
        let change = RunEvent(run: run, change: event, at: time.now())
        for continuation in eventStreams.values {
            continuation.yield(change)
        }
    }

    private func askToExit(
        _ graceful: GracefulStop, leader: ProcessIdentity, terminal: RunTerminal,
        before deadline: ContinuousClock.Instant
    ) async {
        switch graceful {
        case .interruptKeys(let times):
            // With text in the input field the first Ctrl+C clears it; the
            // next ones exit (Claude Code, Codex).
            for _ in 0..<times {
                guard processTree.isAlive(leader), ContinuousClock.now < deadline else { return }
                terminal.sendInterrupt()
                let pause = min(ContinuousClock.now.advanced(by: .milliseconds(700)), deadline)
                if await waitUntilGone(leader, before: pause) { return }
            }
        case .hangUp:
            if processTree.isAlive(leader) { kill(leader.pid, SIGHUP) }
        }
    }

    /// A scan reads the whole process table, so it runs off the main actor:
    /// Quit stops every run at once, and each stop scans up to three times.
    private func snapshotOrEmpty(_ leader: ProcessIdentity) async -> ProcessTreeSnapshot {
        let processTree = processTree
        return await Task.detached {
            (try? processTree.snapshot(leader: leader))
                ?? ProcessTreeSnapshot(leader: leader, descendants: [], processGroups: [])
        }.value
    }

    /// True when the process ended within the time (a zombie counts as ended).
    private func waitUntilGone(_ process: ProcessIdentity, within limit: Duration) async -> Bool {
        await waitUntilGone(process, before: ContinuousClock.now.advanced(by: limit))
    }

    private func waitUntilGone(_ process: ProcessIdentity, before deadline: ContinuousClock.Instant) async -> Bool {
        while processTree.isAlive(process) {
            if ContinuousClock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return true
    }

    private func waitUntilFinal(_ run: RunIdentity, within limit: Duration) async {
        let deadline = ContinuousClock.now.advanced(by: limit)
        while let state = entries[run]?.lifecycle.state, !state.isFinal, state != .unknown,
            ContinuousClock.now < deadline
        {
            try? await Task.sleep(for: .milliseconds(25))
        }
    }

    private static func errorNumber(_ error: LocalProcessError) -> Int32 {
        switch error {
        case .forkFailed(let code), .writeChannelFailed(let code): code
        case .writeFailed(let code, _): code
        case .alreadyRunning: EBUSY
        case .notRunning: ESRCH
        }
    }
}

extension StopMode {
    /// How the forced part of a stop escalates.
    fileprivate var escalation: EscalationPolicy {
        switch self {
        case .graceful(_, let then): then
        case .forced(let policy): policy
        }
    }
}
