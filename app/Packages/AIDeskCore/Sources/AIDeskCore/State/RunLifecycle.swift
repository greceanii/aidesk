/// The process state of one run (`DATA-MODEL.md`, "Three independent states").
///
/// `running` does not mean the agent is working: the agent state is separate.
public enum ProcessState: String, Hashable, Sendable, Codable {
    case notStarted
    case starting
    case running
    /// The program ended by itself with an exit code, zero or not.
    case exited
    /// The program never ran: the launch failed.
    case failed
    /// The program was ended by a signal, including an explicit stop.
    case interrupted
    /// The app lost track of the process, for example after a UI crash.
    case unknown

    /// The run may still hold a process; Quit must ask before stopping it (ADR-002).
    public var isLive: Bool { self == .starting || self == .running }

    /// Nothing can happen to this run any more; a relaunch is a new run.
    public var isFinal: Bool { self == .exited || self == .failed || self == .interrupted }
}

/// What the runtime reports about a run's process.
public enum RunLifecycleEvent: Hashable, Sendable, Codable {
    case launchRequested
    case started(ProcessIdentity)
    case failedToStart(reason: String)
    case exited(code: Int32)
    /// `requestedStop` is true when the user stopped the run; false when the
    /// process got a signal from somewhere else.
    case terminated(signal: Int32, requestedStop: Bool)
    case lost
}

/// The process state machine of a run.
///
/// It accepts only transitions that can really happen, so a late or repeated
/// event cannot bring a finished run back to life. A rejected event leaves the
/// state unchanged.
///
/// A process may end before the runtime learns its identity (an immediate
/// exit, a stop during a slow launch), and a lost process may still report how
/// it ended, so an exit or a signal is accepted from `starting` and `unknown`
/// as well as from `running`.
public struct RunLifecycle: Hashable, Sendable, Codable {
    public private(set) var state: ProcessState = .notStarted
    public private(set) var leader: ProcessIdentity?
    public private(set) var exitCode: Int32?
    public private(set) var terminationSignal: Int32?
    public private(set) var stopWasRequested = false
    public private(set) var failureReason: String?

    public init() {}

    public struct InvalidTransition: Error, Hashable, Sendable {
        public let from: ProcessState
        public let event: RunLifecycleEvent
    }

    public mutating func apply(_ event: RunLifecycleEvent) throws(InvalidTransition) {
        switch (state, event) {
        case (.notStarted, .launchRequested):
            state = .starting
        case (.starting, .started(let identity)):
            leader = identity
            state = .running
        case (.starting, .failedToStart(let reason)):
            failureReason = reason
            state = .failed
        case (.starting, .exited(let code)), (.running, .exited(let code)), (.unknown, .exited(let code)):
            exitCode = code
            state = .exited
        case (.starting, .terminated(let signal, let requestedStop)),
            (.running, .terminated(let signal, let requestedStop)),
            (.unknown, .terminated(let signal, let requestedStop)):
            terminationSignal = signal
            stopWasRequested = requestedStop
            state = .interrupted
        case (.starting, .lost), (.running, .lost):
            state = .unknown
        default:
            throw InvalidTransition(from: state, event: event)
        }
    }

    /// A lifecycle as it was saved (phase 05). Fails, like decoding, when the
    /// fields are not ones `apply` could have produced.
    public init(
        restoring state: ProcessState, leader: ProcessIdentity?, exitCode: Int32?, terminationSignal: Int32?,
        stopWasRequested: Bool, failureReason: String?
    ) throws(InvalidRecord) {
        self.state = state
        self.leader = leader
        self.exitCode = exitCode
        self.terminationSignal = terminationSignal
        self.stopWasRequested = stopWasRequested
        self.failureReason = failureReason
        guard fieldsMatchState else { throw InvalidRecord(state: state) }
    }

    /// Saved fields that do not fit their state.
    public struct InvalidRecord: Error, Hashable, Sendable {
        public let state: ProcessState
    }

    /// The app lost the process this lifecycle followed: it ran when the
    /// app ended (a crash, a forced quit). A PID from an earlier launch
    /// proves nothing (`ARCHITECTURE.md`, "Processes and Quit"), so a run
    /// that was live is unknown now; a final run stays as it is.
    public mutating func markLostAfterRestart() {
        guard state.isLive else { return }
        state = .unknown
    }

    /// Decoding checks that the fields are ones `apply` could have produced,
    /// so a damaged record cannot become, say, an exit without a code.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        state = try container.decode(ProcessState.self, forKey: .state)
        leader = try container.decodeIfPresent(ProcessIdentity.self, forKey: .leader)
        exitCode = try container.decodeIfPresent(Int32.self, forKey: .exitCode)
        terminationSignal = try container.decodeIfPresent(Int32.self, forKey: .terminationSignal)
        stopWasRequested = try container.decode(Bool.self, forKey: .stopWasRequested)
        failureReason = try container.decodeIfPresent(String.self, forKey: .failureReason)
        guard fieldsMatchState else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "run fields do not match the state \(state)"))
        }
    }

    private var fieldsMatchState: Bool {
        let noExit = exitCode == nil && terminationSignal == nil && !stopWasRequested
        switch state {
        case .notStarted, .starting:
            return leader == nil && noExit && failureReason == nil
        case .running:
            return leader != nil && noExit && failureReason == nil
        case .unknown:
            return noExit && failureReason == nil
        case .exited:
            return exitCode != nil && terminationSignal == nil && !stopWasRequested && failureReason == nil
        case .interrupted:
            return terminationSignal != nil && exitCode == nil && failureReason == nil
        case .failed:
            return failureReason != nil && leader == nil && noExit
        }
    }
}
