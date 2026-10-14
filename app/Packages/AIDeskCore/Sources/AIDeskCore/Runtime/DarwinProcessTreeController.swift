import Darwin

/// The process table could not be read, so nothing can be stopped safely.
public struct ProcessTableUnavailable: Error, Hashable, Sendable {}

/// `ProcessTreeController` over the kernel's process table (phase 02.9, ADR-002).
///
/// The processes of a run are found two ways, because each misses some:
/// - descendants by parent: children, grandchildren and so on. They include a
///   descendant that started its own session, such as a daemonized helper;
/// - members of the leader's session. `forkpty` makes the leader a session
///   leader, and a process stays in its session after its parent exits, so
///   this finds orphans already re-parented to launchd, such as the MCP
///   servers Codex leaves in their own process group (phase 00, 00.9).
///
/// Every signal goes to a process or a group only after the PID and the
/// start time of a snapshot member still match: a reused PID is never signalled.
public struct DarwinProcessTreeController: ProcessTreeController {
    public let pollInterval: Duration

    public init(pollInterval: Duration = .milliseconds(50)) {
        self.pollInterval = pollInterval
    }

    public func snapshot(leader: ProcessIdentity) throws -> ProcessTreeSnapshot {
        let all = ProcessInspector.allProcesses()
        guard !all.isEmpty else { throw ProcessTableUnavailable() }
        let byPID = Dictionary(all.map { ($0.identity.pid, $0) }, uniquingKeysWith: { first, _ in first })
        let leaderRecord = byPID[leader.pid].flatMap { $0.identity == leader ? $0 : nil }
        // A live process with the leader's PID but another start time means
        // the PID was reused: its session is someone else's.
        let pidWasReused = byPID[leader.pid] != nil && leaderRecord == nil

        var members: [Int32: ProcessRecord] = [:]
        if let leaderRecord {
            let children = Dictionary(grouping: all, by: \.parent)
            var queue = [leaderRecord.identity.pid]
            while let parent = queue.popLast() {
                for child in children[parent] ?? [] where members[child.identity.pid] == nil {
                    guard child.identity.pid != leader.pid else { continue }
                    members[child.identity.pid] = child
                    queue.append(child.identity.pid)
                }
            }
        }
        // The kernel does not reuse a PID while a session with that ID exists,
        // so with the PID free, members of session `leader.pid` are the run's.
        let isSessionLeader = leaderRecord.map { $0.session == leader.pid } ?? !pidWasReused
        if isSessionLeader {
            for record in all where record.session == leader.pid && record.identity.pid != leader.pid {
                members[record.identity.pid] = record
            }
        }

        var groups = Set(members.values.map(\.processGroup))
        if let leaderRecord { groups.insert(leaderRecord.processGroup) }
        // Never the app's own group, even if a snapshot were built wrongly.
        groups.remove(getpgrp())
        groups.remove(0)
        groups.remove(1)
        let descendants = members.values.map(\.identity).sorted { $0.pid < $1.pid }
        return ProcessTreeSnapshot(leader: leader, descendants: descendants, processGroups: groups)
    }

    public func terminate(_ snapshot: ProcessTreeSnapshot, policy: EscalationPolicy) async -> [ProcessIdentity] {
        if await signalAndWait(snapshot, SIGTERM, grace: policy.terminateGrace) { return [] }
        if await signalAndWait(snapshot, SIGKILL, grace: policy.killGrace) { return [] }
        return liveMembers(of: snapshot).map(\.identity)
    }

    public func isAlive(_ process: ProcessIdentity) -> Bool {
        ProcessInspector.isAlive(process)
    }

    /// Signals what is left and waits; true when nothing is left.
    private func signalAndWait(_ snapshot: ProcessTreeSnapshot, _ signal: Int32, grace: Duration) async -> Bool {
        let live = liveMembers(of: snapshot)
        guard !live.isEmpty else { return true }
        // A group is signalled only while one of its verified members lives:
        // a group ID is not reused while the group has a member.
        let groups = Set(live.map(\.processGroup)).intersection(snapshot.processGroups)
        for group in groups {
            kill(-group, signal)
        }
        for record in live where !groups.contains(record.processGroup) {
            kill(record.identity.pid, signal)
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: grace)
        while clock.now < deadline {
            if liveMembers(of: snapshot).isEmpty { return true }
            try? await Task.sleep(for: pollInterval)
        }
        return liveMembers(of: snapshot).isEmpty
    }

    private func liveMembers(of snapshot: ProcessTreeSnapshot) -> [ProcessRecord] {
        ([snapshot.leader] + snapshot.descendants).compactMap { member in
            guard member.pid > 1, let record = ProcessInspector.record(of: member.pid), record.identity == member
            else { return nil }
            return record
        }
    }
}

extension ProcessTreeSnapshot {
    /// This snapshot and a later one of the same leader together: the later
    /// one may hold processes started after the first, and the first holds
    /// descendants a later scan can no longer find from an exited leader.
    public func merging(_ other: ProcessTreeSnapshot) -> ProcessTreeSnapshot {
        let members = Set(descendants + other.descendants).subtracting([leader])
        return ProcessTreeSnapshot(
            leader: leader,
            descendants: members.sorted { ($0.pid, $0.startTimeMicroseconds) < ($1.pid, $1.startTimeMicroseconds) },
            processGroups: processGroups.union(other.processGroups))
    }
}
