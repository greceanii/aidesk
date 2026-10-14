/// The processes that belong to a run at one moment: the leader, its
/// descendants and every process group they are in.
///
/// It is taken before the leader is signalled: once the leader exits, its
/// children are re-parented and can no longer be found from it (ADR-002).
public struct ProcessTreeSnapshot: Hashable, Sendable {
    public let leader: ProcessIdentity
    public let descendants: [ProcessIdentity]
    /// Includes groups that descendants created for themselves; Codex starts
    /// MCP servers in their own group, and they survive a SIGHUP of the PTY.
    public let processGroups: Set<Int32>

    public init(leader: ProcessIdentity, descendants: [ProcessIdentity], processGroups: Set<Int32>) {
        self.leader = leader
        self.descendants = descendants
        self.processGroups = processGroups
    }
}

/// How long each step of a forced stop waits.
public struct EscalationPolicy: Hashable, Sendable {
    /// After SIGTERM, before SIGKILL.
    public var terminateGrace: Duration
    /// After SIGKILL, before a process is reported as a survivor.
    public var killGrace: Duration

    public init(terminateGrace: Duration, killGrace: Duration) {
        self.terminateGrace = terminateGrace
        self.killGrace = killGrace
    }

    public static let standard = EscalationPolicy(terminateGrace: .seconds(3), killGrace: .seconds(1))
}

/// Finds and ends the descendant tree of a run (phase 02.9).
///
/// It signals only processes from the snapshot whose identity (PID and start
/// time) still matches, so a reused PID of an unrelated process is never
/// touched.
public protocol ProcessTreeController: Sendable {
    func snapshot(leader: ProcessIdentity) throws -> ProcessTreeSnapshot

    /// SIGTERM to the remaining groups and processes, SIGKILL after the
    /// grace period. Returns the processes that are still alive afterwards;
    /// an empty result means the tree is gone.
    func terminate(_ snapshot: ProcessTreeSnapshot, policy: EscalationPolicy) async -> [ProcessIdentity]

    func isAlive(_ process: ProcessIdentity) -> Bool
}
