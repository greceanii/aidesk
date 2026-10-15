import AIDeskCore
import Foundation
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

    /// An immediate exit or a stop during a slow launch can end the process
    /// before its identity is read; the run must still end, not stay live.
    @Test func processCanEndBeforeItsIdentityIsKnown() throws {
        var exited = RunLifecycle()
        try exited.apply(.launchRequested)
        try exited.apply(.exited(code: 127))
        #expect(exited.state == .exited)
        #expect(exited.exitCode == 127)
        #expect(exited.leader == nil)
        #expect(!exited.state.isLive)

        var stopped = RunLifecycle()
        try stopped.apply(.launchRequested)
        try stopped.apply(.terminated(signal: 15, requestedStop: true))
        #expect(stopped.state == .interrupted)
        #expect(stopped.stopWasRequested)
        #expect(!stopped.state.isLive)
    }

    @Test func lostProcessCanStillReportHowItEnded() throws {
        var lifecycle = RunLifecycle()
        try lifecycle.apply(.launchRequested)
        try lifecycle.apply(.started(leader))
        try lifecycle.apply(.lost)
        try lifecycle.apply(.terminated(signal: 9, requestedStop: false))
        #expect(lifecycle.state == .interrupted)
        #expect(lifecycle.leader == leader)
        #expect(throws: RunLifecycle.InvalidTransition.self) { try lifecycle.apply(.lost) }
    }

    @Test func decodingKeepsRealRuns() throws {
        var lifecycle = RunLifecycle()
        try lifecycle.apply(.launchRequested)
        try lifecycle.apply(.started(leader))
        try lifecycle.apply(.exited(code: 3))
        let data = try JSONEncoder().encode(lifecycle)
        #expect(try JSONDecoder().decode(RunLifecycle.self, from: data) == lifecycle)
    }

    @Test(arguments: [
        #"{"state":"exited","stopWasRequested":false}"#,
        #"{"state":"running","stopWasRequested":false}"#,
        #"{"state":"failed","stopWasRequested":false}"#,
        #"{"state":"starting","stopWasRequested":false,"exitCode":0}"#,
        #"{"state":"exited","stopWasRequested":false,"exitCode":0,"terminationSignal":9}"#,
    ])
    func decodingRejectsRunsTheStateMachineCannotProduce(json: String) {
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(RunLifecycle.self, from: Data(json.utf8)) }
    }

    /// A saved run comes back as it was; fields that do not fit are refused,
    /// as in decoding (phase 05).
    @Test func restoringKeepsRealRunsAndRefusesOthers() throws {
        let restored = try RunLifecycle(
            restoring: .interrupted, leader: leader, exitCode: nil, terminationSignal: SIGTERM, stopWasRequested: true,
            failureReason: nil)
        #expect(restored.state == .interrupted)
        #expect(restored.stopWasRequested)
        #expect(throws: RunLifecycle.InvalidRecord.self) {
            try RunLifecycle(
                restoring: .exited, leader: leader, exitCode: nil, terminationSignal: nil, stopWasRequested: false,
                failureReason: nil)
        }
    }

    /// A run that was live when the app ended is unknown after a restart:
    /// an old PID proves nothing. A finished run stays as it was.
    @Test func aLiveRunIsLostAfterARestart() throws {
        var live = try RunLifecycle(
            restoring: .running, leader: leader, exitCode: nil, terminationSignal: nil, stopWasRequested: false,
            failureReason: nil)
        live.markLostAfterRestart()
        #expect(live.state == .unknown)
        #expect(!live.state.isLive)
        var starting = RunLifecycle()
        try starting.apply(.launchRequested)
        starting.markLostAfterRestart()
        #expect(starting.state == .unknown)
        var ended = RunLifecycle()
        try ended.apply(.launchRequested)
        try ended.apply(.exited(code: 0))
        ended.markLostAfterRestart()
        #expect(ended.state == .exited)
    }

    @Test func quitAsksOnlyWhenRunsAreLive() {
        #expect(QuitPolicy.decide(liveRuns: 0) == .quitNow)
        #expect(QuitPolicy.decide(liveRuns: 2) == .confirmStopping(runs: 2))
    }
}
