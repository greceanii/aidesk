import AIDeskCore
import Testing

struct RunLifecycleTests {
    private let leader = ProcessIdentity(pid: 4242, startTimeMicroseconds: 1_700_000_000_000_000)

    @Test func normalRunExitsWithItsCode() throws {
        var lifecycle = RunLifecycle()
        #expect(lifecycle.state == .notStarted)
        try lifecycle.apply(.launchRequested)
        #expect(lifecycle.state == .starting)
        #expect(lifecycle.state.isLive)
        try lifecycle.apply(.started(leader))
        #expect(lifecycle.state == .running)
        #expect(lifecycle.leader == leader)
        try lifecycle.apply(.exited(code: 3))
        #expect(lifecycle.state == .exited)
        #expect(lifecycle.exitCode == 3)
        #expect(lifecycle.state.isFinal)
        #expect(!lifecycle.state.isLive)
    }

    @Test func launchFailureIsFailedNotExited() throws {
        var lifecycle = RunLifecycle()
        try lifecycle.apply(.launchRequested)
        try lifecycle.apply(.failedToStart(reason: "executable not found"))
        #expect(lifecycle.state == .failed)
        #expect(lifecycle.failureReason == "executable not found")
        #expect(lifecycle.leader == nil)
    }

    @Test func stopRequestedByUserIsRecorded() throws {
        var lifecycle = RunLifecycle()
        try lifecycle.apply(.launchRequested)
        try lifecycle.apply(.started(leader))
        try lifecycle.apply(.terminated(signal: 15, requestedStop: true))
        #expect(lifecycle.state == .interrupted)
        #expect(lifecycle.terminationSignal == 15)
        #expect(lifecycle.stopWasRequested)
    }

    @Test func lostProcessBecomesUnknown() throws {
        var lifecycle = RunLifecycle()
        try lifecycle.apply(.launchRequested)
        try lifecycle.apply(.started(leader))
        try lifecycle.apply(.lost)
        #expect(lifecycle.state == .unknown)
        #expect(!lifecycle.state.isLive)
        #expect(!lifecycle.state.isFinal)
    }

    @Test func finishedRunCannotComeBack() throws {
        var lifecycle = RunLifecycle()
        try lifecycle.apply(.launchRequested)
        try lifecycle.apply(.started(leader))
        try lifecycle.apply(.exited(code: 0))
        let finished = lifecycle
        for late in [RunLifecycleEvent.started(leader), .launchRequested, .exited(code: 1), .lost] {
            #expect(throws: RunLifecycle.InvalidTransition.self) { try lifecycle.apply(late) }
            #expect(lifecycle == finished)
        }
    }

    @Test func exitBeforeStartIsRejected() {
        var lifecycle = RunLifecycle()
        let error = #expect(throws: RunLifecycle.InvalidTransition.self) { try lifecycle.apply(.exited(code: 0)) }
        #expect(error?.from == .notStarted)
        #expect(error?.event == .exited(code: 0))
        #expect(lifecycle.state == .notStarted)
    }

    @Test func quitAsksOnlyWhenRunsAreLive() {
        #expect(QuitPolicy.decide(liveRuns: 0) == .quitNow)
        #expect(QuitPolicy.decide(liveRuns: 2) == .confirmStopping(runs: 2))
    }
}
