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
        case (.running, .exited(let code)):
            exitCode = code
            state = .exited
        case (.running, .terminated(let signal, let requestedStop)):
            terminationSignal = signal
            stopWasRequested = requestedStop
            state = .interrupted
        case (.starting, .lost), (.running, .lost):
            state = .unknown
        default:
            throw InvalidTransition(from: state, event: event)
        }
    }
}
