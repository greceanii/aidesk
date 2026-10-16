import Darwin
import Testing

@testable import AIDeskCore

/// What the event socket does after a failed `accept` (phase 05 review): a
/// connection that went away is skipped, only a lack of resources pauses it.
@Suite struct EventSocketAcceptTests {
    @Test func aConnectionThatWentAwayIsSkippedAndALackOfResourcesPauses() {
        #expect(EventSocketServer.acceptFailure(ECONNABORTED) == .retry)
        #expect(EventSocketServer.acceptFailure(EINTR) == .retry)
        #expect(EventSocketServer.acceptFailure(EAGAIN) == .drained)
        #expect(EventSocketServer.acceptFailure(EMFILE) == .pause)
        #expect(EventSocketServer.acceptFailure(ENFILE) == .pause)
        #expect(EventSocketServer.acceptFailure(ENOMEM) == .pause)
    }
}
