import AIDeskCore
import AIDeskTestSupport
import Darwin
import Foundation
import Synchronization
import Testing

/// The process tree of a run and its stop (phase 02.9, ADR-002), on a fixture
/// that starts as a session leader like a PTY run.
@Suite(.serialized)
struct ProcessTreeTests {
    private let controller = DarwinProcessTreeController()
    private let quick = EscalationPolicy(terminateGrace: .seconds(2), killGrace: .seconds(1))

    private func startTree(_ arguments: [String] = []) async throws -> SessionFixture {
        let fixture = try SessionFixture(FixturePaths.fixture("own-group-tree.sh"), arguments)
        try #require(await fixture.waitForLine("TREE-READY"), "the fixture did not start its tree: \(fixture.output)")
        return fixture
    }

    private func printed(_ fixture: SessionFixture) throws -> (child: Int32, grandchild: Int32, ownGroup: Int32) {
        (
            try #require(fixture.printedPID("CHILD")), try #require(fixture.printedPID("GRANDCHILD")),
            try #require(fixture.printedPID("OWN-GROUP"))
        )
    }

    @Test func snapshotHasDescendantsAndTheirGroups() async throws {
        let fixture = try await startTree()
        defer { fixture.cleanUp() }
        let (child, grandchild, ownGroup) = try printed(fixture)

        let snapshot = try controller.snapshot(leader: fixture.identity)
        let pids = Set(snapshot.descendants.map(\.pid))
        #expect(pids.isSuperset(of: [child, grandchild, ownGroup]))
        #expect(!pids.contains(fixture.pid))
        // The leader's group and the group the python process made for itself.
        #expect(snapshot.processGroups.contains(fixture.pid))
        #expect(snapshot.processGroups.contains(ownGroup))
        #expect(!snapshot.processGroups.contains(getpgrp()))
        // Nothing outside the fixture's session and tree.
        for member in snapshot.descendants {
            #expect(ProcessInspector.record(of: member.pid)?.session == fixture.pid)
        }
    }

    /// After the leader dies its children belong to launchd; the session still finds them.
    @Test func sessionFindsDescendantsAfterTheLeaderExits() async throws {
        let fixture = try await startTree()
        defer { fixture.cleanUp() }
        let (child, grandchild, ownGroup) = try printed(fixture)
        kill(fixture.pid, SIGKILL)
        for _ in 0..<100 where ProcessInspector.record(of: child)?.parent != 1 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(ProcessInspector.record(of: child)?.parent == 1, "the child was not re-parented")

        let snapshot = try controller.snapshot(leader: fixture.identity)
        #expect(Set(snapshot.descendants.map(\.pid)).isSuperset(of: [child, grandchild, ownGroup]))
    }

    @Test func terminateEndsTheWholeTreeIncludingTheOwnGroup() async throws {
        let fixture = try await startTree()
        defer { fixture.cleanUp() }
        let snapshot = try controller.snapshot(leader: fixture.identity)

        let survivors = await controller.terminate(snapshot, policy: quick)
        #expect(survivors.isEmpty)
        for member in [snapshot.leader] + snapshot.descendants {
            #expect(!controller.isAlive(member))
        }
        #expect(ProcessInspector.allProcesses().allSatisfy { $0.session != fixture.pid })
    }

    /// A leader that ignores SIGTERM is killed after the grace period.
    @Test func terminateEscalatesToKill() async throws {
        let fixture = try await startTree(["--ignore-term"])
        defer { fixture.cleanUp() }
        let snapshot = try controller.snapshot(leader: fixture.identity)
        let policy = EscalationPolicy(terminateGrace: .milliseconds(500), killGrace: .seconds(1))

        let clock = ContinuousClock()
        let start = clock.now
        let survivors = await controller.terminate(snapshot, policy: policy)
        #expect(survivors.isEmpty)
        #expect(clock.now - start >= .milliseconds(500))
        #expect(!controller.isAlive(fixture.identity))
        let status = try #require(fixture.reapIfExited())
        #expect(ProcessExitStatus(waitStatus: status) == .signaled(SIGKILL))
    }

    /// A PID that now belongs to another process (a different start time) is
    /// never signalled, and its session is not taken for the run's.
    @Test func reusedPIDIsNeverSignalled() async throws {
        let fixture = try await startTree()
        defer { fixture.cleanUp() }
        let stale = ProcessIdentity(pid: fixture.pid, startTimeMicroseconds: fixture.identity.startTimeMicroseconds - 1)

        let snapshot = try controller.snapshot(leader: stale)
        #expect(snapshot.descendants.isEmpty)
        #expect(snapshot.processGroups.isEmpty)
        let staleMembers = ProcessTreeSnapshot(
            leader: stale, descendants: [ProcessIdentity(pid: getpid(), startTimeMicroseconds: 1)],
            processGroups: [])
        #expect(await controller.terminate(staleMembers, policy: quick).isEmpty)
        #expect(controller.isAlive(fixture.identity), "a stale identity reached the live fixture")
    }

    @Test func mergingKeepsMembersOfBothSnapshots() {
        let leader = ProcessIdentity(pid: 10, startTimeMicroseconds: 1)
        let early = ProcessTreeSnapshot(
            leader: leader, descendants: [.init(pid: 11, startTimeMicroseconds: 2)], processGroups: [10])
        let late = ProcessTreeSnapshot(
            leader: leader,
            descendants: [.init(pid: 11, startTimeMicroseconds: 2), .init(pid: 12, startTimeMicroseconds: 3), leader],
            processGroups: [12])
        let merged = early.merging(late)
        #expect(merged.descendants.map(\.pid) == [11, 12])
        #expect(merged.processGroups == [10, 12])
    }
}

/// The kernel's process table and the exit status of a child.
@Suite(.serialized)
struct ProcessInspectorTests {
    @Test func describesTheTestProcess() throws {
        let record = try #require(ProcessInspector.record(of: getpid()))
        #expect(record.parent == getppid())
        #expect(record.processGroup == getpgrp())
        #expect(record.session == getsid(0))
        #expect(ProcessInspector.isAlive(record.identity))
        #expect(
            !ProcessInspector.isAlive(
                ProcessIdentity(pid: getpid(), startTimeMicroseconds: record.identity.startTimeMicroseconds + 1)))
        #expect(try #require(ProcessInspector.openDescriptors(of: getpid())).starts(with: [0, 1, 2]))
        #expect(try #require(ProcessInspector.residentBytes(of: getpid())) > 1_000_000)
        let directory = try #require(ProcessInspector.workingDirectory(of: getpid()))
        #expect(directory == FileManager.default.currentDirectoryPath)
        #expect(ProcessInspector.record(of: 0) == nil)
    }

    @Test func resourceUsageOfThisAndAnotherProcess() async throws {
        let memory = try #require(ResourceUsage.ownMemory())
        #expect(memory.resident > 1_000_000)
        #expect(memory.footprint > 0)
        let before = ResourceUsage.ownCPUTime()
        var spin = 0
        for value in 0..<2_000_000 { spin &+= value }
        #expect(spin != 0)
        #expect(ResourceUsage.ownCPUTime() > before)
        // A child that burns CPU for a moment, measured from outside.
        let fixture = try SessionFixture(
            "/bin/zsh", ["-f", "-c", "for (( i = 0; i < 300000; i++ )); do :; done; sleep 5"])
        defer { fixture.cleanUp() }
        try await Task.sleep(for: .milliseconds(1500))
        let used = try #require(ResourceUsage.cpuTime(of: fixture.pid))
        #expect(used > .milliseconds(50))
        #expect(used < .seconds(5))
    }

    @Test func descriptorsAreMarkedCloseOnExec() throws {
        let descriptor = open("/dev/null", O_RDONLY)
        try #require(descriptor > 2)
        defer { close(descriptor) }
        #expect(fcntl(descriptor, F_GETFD) & FD_CLOEXEC == 0)
        #expect(DescriptorHygiene.markAllCloseOnExec() >= 1)
        #expect(fcntl(descriptor, F_GETFD) & FD_CLOEXEC != 0)
        // stdin, stdout and stderr stay inheritable.
        for standard: Int32 in 0...2 {
            #expect(fcntl(standard, F_GETFD) & FD_CLOEXEC == 0)
        }
    }

    @Test func zombiesAreNotLiveAndAreListed() async throws {
        let fixture = try SessionFixture(FixturePaths.fixture("exit-with.sh"), ["0"])
        defer { fixture.cleanUp() }
        for _ in 0..<200 where !ProcessInspector.zombieChildren(of: getpid()).contains(fixture.pid) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(ProcessInspector.zombieChildren(of: getpid()).contains(fixture.pid))
        #expect(ProcessInspector.record(of: fixture.pid) == nil)
        #expect(fixture.reapIfExited() != nil)
        #expect(!ProcessInspector.zombieChildren(of: getpid()).contains(fixture.pid))
    }

    @Test(arguments: [(["3"], ProcessExitStatus.exited(code: 3)), (["0"], ProcessExitStatus.exited(code: 0))])
    func watcherReportsTheExitCode(arguments: [String], expected: ProcessExitStatus) async throws {
        let statuses = StatusBox()
        let watcher = ProcessExitWatcher { pid, status in statuses.add(pid, status) }
        let fixture = try SessionFixture(FixturePaths.fixture("exit-with.sh"), arguments)
        defer { fixture.cleanUp() }
        watcher.watch(fixture.pid)
        // A watcher released early closes its kqueue; keep it until the event.
        let status = await statuses.wait(for: fixture.pid)
        withExtendedLifetime(watcher) {}
        #expect(status == expected)
    }

    @Test func watcherReportsTheSignal() async throws {
        let statuses = StatusBox()
        let watcher = ProcessExitWatcher { pid, status in statuses.add(pid, status) }
        let fixture = try SessionFixture("/bin/sleep", ["100"])
        defer { fixture.cleanUp() }
        watcher.watch(fixture.pid)
        kill(fixture.pid, SIGTERM)
        // A watcher released early closes its kqueue; keep it until the event.
        let status = await statuses.wait(for: fixture.pid)
        withExtendedLifetime(watcher) {}
        #expect(status == .signaled(SIGTERM))
    }

    /// A child that already exited cannot be watched with kqueue; its status
    /// is read without reaping it.
    @Test func watcherReadsAZombieWithoutReapingIt() async throws {
        let statuses = StatusBox()
        let watcher = ProcessExitWatcher { pid, status in statuses.add(pid, status) }
        let fixture = try SessionFixture(FixturePaths.fixture("exit-with.sh"), ["7"])
        defer { fixture.cleanUp() }
        for _ in 0..<200 where !ProcessInspector.zombieChildren(of: getpid()).contains(fixture.pid) {
            try await Task.sleep(for: .milliseconds(10))
        }
        watcher.watch(fixture.pid)
        // A watcher released early closes its kqueue; keep it until the event.
        let status = await statuses.wait(for: fixture.pid)
        withExtendedLifetime(watcher) {}
        #expect(status == .exited(code: 7))
        let reaped = try #require(fixture.reapIfExited(), "the watcher reaped the child")
        #expect(ProcessExitStatus(waitStatus: reaped) == .exited(code: 7))
    }
}

/// Collects statuses from the watcher's queue for a test to await.
private final class StatusBox: Sendable {
    private let statuses = Mutex<[Int32: ProcessExitStatus]>([:])

    func add(_ pid: Int32, _ status: ProcessExitStatus) {
        statuses.withLock { $0[pid] = status }
    }

    func wait(for pid: Int32) async -> ProcessExitStatus? {
        for _ in 0..<500 {
            if let status = statuses.withLock({ $0[pid] }) { return status }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return nil
    }
}

/// The open-file limit the app raises at launch (phase 09, RISKS Q33).
struct FileLimitTests {
    private func limits() -> (soft: UInt64, hard: UInt64) {
        var limit = rlimit()
        getrlimit(RLIMIT_NOFILE, &limit)
        return (UInt64(limit.rlim_cur), UInt64(limit.rlim_max))
    }

    @Test func theSoftLimitIsRaisedButNeverLoweredOrAboveTheHardOne() {
        let raised = FileLimit.raise()
        let now = limits()
        #expect(raised == now.soft)
        #expect(now.soft >= min(FileLimit.standard, now.hard))
        #expect(now.soft <= now.hard)
        // A smaller target leaves it as it is.
        #expect(FileLimit.raise(to: 64) == now.soft)
        #expect(limits().soft == now.soft)
    }
}
