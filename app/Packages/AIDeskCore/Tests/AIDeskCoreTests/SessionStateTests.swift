import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

struct SessionStateTests {
    private func makeSession() -> Session {
        let ids = SequentialIDSource()
        return Session(
            id: ids.makeID(), projectID: ids.makeID(), workspaceID: ids.makeID(), provider: .claude,
            title: "Claude", createdAt: ManualTimeSource().now().wall)
    }

    @Test func newSessionHasUnknownAgentStatus() {
        let session = makeSession()
        #expect(session.agentStatus == .unknown)
        #expect(session.agentStatus.source == nil)
        #expect(session.presentation == SessionPresentation(visibility: .visible, isUnread: false))
    }

    @Test func terminalTitleReplacesTheDefaultTitle() {
        var session = makeSession()
        session.observeTerminalTitle("MR 2370 code review")
        #expect(session.title == "MR 2370 code review")
        #expect(session.titleSource == .terminal)
    }

    @Test func userTitleIsNeverOverwrittenByTheTerminal() {
        var session = makeSession()
        session.rename(to: "Release notes")
        session.observeTerminalTitle("other topic")
        #expect(session.title == "Release notes")
        #expect(session.titleSource == .user)
        #expect(session.terminalTitle == "other topic")
    }

    /// Programs reset their title with an empty OSC 0 / 2, for example on exit.
    @Test func blankTerminalTitleKeepsTheName() {
        var session = makeSession()
        session.observeTerminalTitle("MR 2370 code review")
        session.observeTerminalTitle("")
        #expect(session.title == "MR 2370 code review")
        #expect(session.terminalTitle == "")
        session.observeTerminalTitle("  ")
        #expect(session.title == "MR 2370 code review")
        #expect(session.titleSource == .terminal)
    }

    @Test func knownAgentStateNeedsEvidence() {
        let time = ManualTimeSource().now().wall
        #expect(throws: AgentStatus.Problem.missingEvidence) {
            try AgentStatus(state: .waitingForInput, source: .providerHook, confidence: .unknown, since: time)
        }
    }

    @Test func heuristicIsNeverConfirmed() throws {
        let time = ManualTimeSource().now().wall
        #expect(throws: AgentStatus.Problem.heuristicCannotBeConfirmed) {
            try AgentStatus(state: .working, source: .heuristic, confidence: .confirmed, since: time)
        }
        let inferred = try AgentStatus(state: .working, source: .heuristic, confidence: .inferred, since: time)
        #expect(inferred.confidence == .inferred)
    }

    @Test func decodingKeepsValidStatuses() throws {
        let hook = try AgentStatus(
            state: .waitingForInput, source: .providerHook, confidence: .confirmed,
            since: ManualTimeSource().now().wall)
        for status in [AgentStatus.unknown, hook] {
            let data = try JSONEncoder().encode(status)
            #expect(try JSONDecoder().decode(AgentStatus.self, from: data) == status)
        }
    }

    /// A stored record goes through the same checks as the initializer.
    @Test(arguments: [
        #"{"state":"taskCompleted","source":"heuristic","confidence":"confirmed","since":0}"#,
        #"{"state":"working","source":"providerHook","confidence":"unknown","since":0}"#,
        #"{"state":"waitingForInput","confidence":"confirmed"}"#,
        #"{"state":"unknown","source":"runtime","confidence":"unknown"}"#,
    ])
    func decodingRejectsStatusesWithoutEvidence(json: String) {
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(AgentStatus.self, from: Data(json.utf8)) }
    }

    @Test func confirmedHookStatusIsAccepted() throws {
        let time = ManualTimeSource().now().wall
        let status = try AgentStatus(
            state: .waitingForInput, source: .providerHook, confidence: .confirmed, since: time)
        #expect(status.state == .waitingForInput)
        #expect(status.source == .providerHook)
    }
}
