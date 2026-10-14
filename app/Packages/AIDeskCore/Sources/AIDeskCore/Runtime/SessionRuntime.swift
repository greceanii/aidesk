/// How a run is stopped. Ctrl-C typed by the user is terminal input, not a
/// stop; stopping is always a separate, explicit user action (`AGENTS.md`,
/// rule 10).
public enum StopMode: Hashable, Sendable {
    /// The program's own exit: for Claude Code and Codex, Ctrl+C twice, which
    /// also ends their MCP servers. If the run is still alive `timeout` after
    /// the stop began (the key presses included), the stop continues as `forced`.
    case graceful(timeout: Duration, then: EscalationPolicy)
    /// Snapshot the descendant tree, SIGTERM / SIGHUP the leader, then end the
    /// remaining process groups with SIGTERM and SIGKILL (ADR-002).
    case forced(EscalationPolicy)
}

/// The result of a stop.
public struct StopOutcome: Hashable, Sendable {
    public let lifecycle: RunLifecycle
    /// Processes from the run's tree still alive after SIGKILL; normally empty.
    public let survivors: [ProcessIdentity]

    public init(lifecycle: RunLifecycle, survivors: [ProcessIdentity]) {
        self.lifecycle = lifecycle
        self.survivors = survivors
    }
}

/// A change of a run's process, as the runtime saw it.
public struct RunEvent: Hashable, Sendable {
    public let run: RunIdentity
    public let change: RunLifecycleEvent
    public let at: Timestamp

    public init(run: RunIdentity, change: RunLifecycleEvent, at: Timestamp) {
        self.run = run
        self.change = change
        self.at = at
    }
}

/// Starts and controls the processes of runs (phase 02).
///
/// Ownership (ADR-002): the app creates one runtime at launch and keeps it
/// until the app quits. The runtime owns the PTY, the process group and the
/// descendant tree of every run. Views never create or own it, so hiding a
/// tab, closing a split or closing the window does not touch a process.
/// Closing the window is not Quit; Quit with live runs asks first
/// (`QuitPolicy`). After a UI crash the processes are lost and the agent is
/// continued by provider resume in a new run.
///
/// Descriptors (ADR-002, phase 02.9): every descriptor the app opens is
/// created with `FD_CLOEXEC`, so a child gets only its PTY.
///
/// The PTY of a hidden session keeps being read and parsed: an unread PTY
/// would block the agent (`ARCHITECTURE.md`, "Lifetime").
@MainActor
public protocol SessionRuntime: AnyObject {
    /// Runs that are starting or running, and finished runs whose leader
    /// left processes of its tree running: Quit asks before stopping them.
    var liveRuns: [RunIdentity] { get }

    /// Starts a new run. Exactly one call per launch: a view that appears
    /// again attaches to the existing run (02.8).
    func start(_ launch: ResolvedLaunch, as run: RunIdentity, size: TerminalSize) throws(LaunchProblem)

    /// Writes text on behalf of the user, such as a paste or dropped paths.
    /// Keys typed in the terminal go through the terminal engine instead.
    func write(_ bytes: [UInt8], to run: RunIdentity)

    func resize(_ run: RunIdentity, to size: TerminalSize)

    /// Stops a live run, or what a finished run left of its tree.
    func stop(_ run: RunIdentity, mode: StopMode) async -> StopOutcome

    /// Lifecycle events of all runs from now on, in the order they happened.
    /// Each call returns a new stream.
    func events() -> AsyncStream<RunEvent>
}
