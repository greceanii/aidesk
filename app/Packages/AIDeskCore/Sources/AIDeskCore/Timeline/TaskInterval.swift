import Foundation

/// A length of time and how it was obtained (phase 08, 08.3).
///
/// Only a monotonic measurement of one launch is exact: the wall clock can be
/// changed by the user or by the time service while a task runs
/// (`DATA-MODEL.md`, "Contracts"). A length from two stored dates is an
/// estimate, and a negative one says the clock moved, so it is unknown.
public enum MeasuredDuration: Hashable, Sendable {
    /// On the monotonic clock of the launch that saw both ends; saved with the end.
    case measured(Duration)
    /// From the stored dates of the two ends.
    case estimated(Duration)
    /// Why there is no length.
    case unknown(String)

    public var value: Duration? {
        switch self {
        case .measured(let duration), .estimated(let duration): duration
        case .unknown: nil
        }
    }

    /// From the two dates: an estimate, or unknown when the clock went back.
    public static func between(_ start: Date, _ end: Date) -> MeasuredDuration {
        let seconds = end.timeIntervalSince(start)
        guard seconds >= 0 else { return .unknown("the clock was set back between its start and its end") }
        guard seconds < 1e12 else { return .unknown("its end time is not plausible") }
        return .estimated(.milliseconds(Int64((seconds * 1000).rounded())))
    }

    /// From metadata written at the end (`TaskTracker`): milliseconds.
    static func measured(milliseconds text: String?) -> MeasuredDuration? {
        guard let text, let value = Int64(text), value >= 0 else { return nil }
        return .measured(.milliseconds(value))
    }
}

/// One task of an agent: from a confirmed start to its end (08.3,
/// `DATA-MODEL.md` TaskInterval).
///
/// A task starts only with the agent's own report that a prompt was submitted
/// (Claude Code and Codex `UserPromptSubmit` hooks). Output, silence, keywords
/// or a process start never start one: without a confirmed start there is no
/// task, and so no task time. Task intervals are derived from the event log
/// (`TaskRules`), not stored on their own; the measured length is saved in the
/// metadata of the end event.
public struct TaskInterval: Identifiable, Hashable, Sendable {
    public enum Result: String, Hashable, Sendable {
        /// No end reported yet.
        case open
        /// The agent ended its turn (`Stop`, Claude's `done`).
        case completed
        /// The turn ended with an error (`StopFailure`).
        case failed
        /// The user interrupted it: the agent went back to its prompt.
        case interrupted
        /// The agent's session or its run ended while the task was open.
        case ended
        /// Another task started before this one reported an end.
        case superseded
    }

    public let runID: RunID?
    public let startSequence: Int64
    public let startedAt: Date
    public let startSource: EventSource
    public var endSequence: Int64?
    public var endedAt: Date?
    public var endSource: EventSource?
    public var result: Result
    public var duration: MeasuredDuration

    public var id: Int64 { startSequence }

    /// Confirmed for a measured length between two confirmed ends; inferred
    /// for an estimate from the dates; unknown without a length.
    public var reliability: Confidence {
        switch duration {
        case .measured: .confirmed
        case .estimated: .inferred
        case .unknown: .unknown
        }
    }

    init(runID: RunID?, startSequence: Int64, startedAt: Date, startSource: EventSource) {
        self.runID = runID
        self.startSequence = startSequence
        self.startedAt = startedAt
        self.startSource = startSource
        result = .open
        duration = .unknown("the task has not reported an end")
    }
}

/// What an event means for the task of its run (08.3). The live tracker of
/// a session (`TaskTracker`) and the timeline of a saved log
/// (`SessionTimeline`) use the same rules, so both show the same tasks.
public enum TaskRules {
    public enum Signal: Hashable, Sendable {
        case none
        case start
        case end(TaskInterval.Result)
    }

    /// The metadata keys the app writes on task events.
    public enum Key {
        /// On a start: `started`; on an end: the result.
        public static let task = "task"
        /// On an end: the sequence of the start event it ends.
        public static let start = "taskStart"
        /// On an end: the length on the monotonic clock, in milliseconds.
        public static let milliseconds = "taskMs"
        /// On a run's end: the process's length on the monotonic clock.
        public static let runMilliseconds = "runMs"
        /// The agent state an agent event reported (phase 08).
        public static let state = "state"
        public static let detail = "detail"
        /// Set on an event the status machine ignored: `stale`.
        public static let ignored = "ignored"
        /// Set on a task event older than the run's last task event: `stale`.
        public static let taskIgnored = "taskIgnored"
    }

    /// Whether a logged event's task signal was applied when it arrived, so
    /// the timeline applies it too. A report stale for the status still
    /// starts or ends a task when it is the newest task report: Claude Code's
    /// terminal status can be read after its `UserPromptSubmit` hook was sent
    /// and before it arrived (`task` metadata says it was applied). Logs
    /// written before that kept no task for a stale report, and neither does
    /// the timeline.
    public static func wasApplied(_ metadata: [String: String]) -> Bool {
        guard metadata[Key.taskIgnored] == nil else { return false }
        return metadata[Key.ignored] != "stale" || metadata[Key.task] != nil
    }

    /// The task signal of an agent observation or a logged agent event.
    public static func signal(
        kind: SessionEvent.Kind, source: EventSource, confidence: Confidence, state: AgentState?,
        detail: AgentStatusDetail?, metadata: [String: String]
    ) -> Signal {
        guard confidence == .confirmed else { return .none }
        switch kind {
        case .taskStarted:
            // Only the agent's own report: a hook bound to the run (ADR-005).
            return source == .providerHook ? .start : .none
        case .taskCompleted:
            let failed =
                state == .error || metadata[Key.state] == AgentState.error.rawValue
                || metadata["event"] == "StopFailure"
            return .end(failed ? .failed : .completed)
        case .agentStateReported:
            // `SessionStart` reports a ready agent at its start, not the end of
            // a task (Codex sends it with the first prompt).
            guard metadata["event"] != "SessionStart" else { return .none }
            let state = state ?? metadata[Key.state].flatMap(AgentState.init(rawValue:))
            let detail = detail ?? metadata[Key.detail].flatMap(AgentStatusDetail.init(rawValue:))
            switch (state, detail) {
            case (.idle?, _): return .end(.interrupted)
            case (.unknown?, .ended?): return .end(.ended)
            default: return .none
            }
        default:
            return .none
        }
    }

    /// Why a run-end event's time is not when the run ended, in words, or
    /// nil when it is: the run was found interrupted at the next launch
    /// (`AppModel.restoreSavedState`), or the runtime lost track of its
    /// process (`reason: lost`).
    static func lostRunEnd(_ event: SessionEvent) -> String? {
        guard event.kind == .runInterrupted else { return nil }
        switch event.metadata["reason"] {
        case lostAtRestartReason: return "the app ended"
        case "lost": return "the app lost track of the process"
        default: return nil
        }
    }

    /// The reason a run of an earlier launch is logged as interrupted.
    public static let lostAtRestartReason = "the app ended while the run was live"
}

/// The open task of a live run, on the monotonic clock (08.3): what the pane
/// header and the status bar count ("Working · 3m 12s"), and the metadata
/// that saves the measured length with the task's end.
public struct TaskTracker: Hashable, Sendable {
    public struct OpenTask: Hashable, Sendable {
        public let runID: RunID
        public let startSequence: Int64
        /// The start event's time (the hook's clock).
        public let startedAt: Date
        /// When the app received the start: the elapsed time counts from here.
        public let startedMonotonic: MonotonicInstant
        public let source: EventSource
    }

    /// The task that ended last in this run, with its measured length.
    public struct Finished: Hashable, Sendable {
        public let result: TaskInterval.Result
        public let duration: Duration
        public let endedAt: Date
    }

    public private(set) var open: OpenTask?
    public private(set) var lastFinished: Finished?
    /// The order of the task events: a start or an end older than the last
    /// one applied changes nothing, whatever the status machine made of it.
    private var order = ReportOrder()

    public init() {}

    /// Applies the signal of an event that is logged with `sequence` and
    /// returns the metadata to add to it. `now` is when the app received it.
    public mutating func apply(
        _ signal: TaskRules.Signal, run: RunID, sequence: Int64, occurredAt: Date, source: EventSource,
        at now: Timestamp
    ) -> [String: String] {
        guard signal != .none else { return [:] }
        guard order.acceptIfNewest(occurredAt: occurredAt, receivedAt: now.wall) else {
            return [TaskRules.Key.taskIgnored: "stale"]
        }
        switch signal {
        case .none:
            return [:]
        case .start:
            var metadata = [TaskRules.Key.task: "started"]
            if let previous = open {
                // Its end was never reported: its length is unknown.
                metadata["taskReplaced"] = "\(previous.startSequence)"
                lastFinished = nil
            }
            open = OpenTask(
                runID: run, startSequence: sequence, startedAt: occurredAt, startedMonotonic: now.monotonic,
                source: source)
            return metadata
        case .end(let result):
            return finish(as: result, at: now)
        }
    }

    /// The run ended: an open task ends with it.
    public mutating func runEnded(at now: Timestamp) -> [String: String] {
        finish(as: .ended, at: now)
    }

    /// How long the open task has run, on the monotonic clock; nil without one.
    public func elapsed(at now: MonotonicInstant) -> Duration? {
        open.map { now.duration(since: $0.startedMonotonic) }
    }

    private mutating func finish(as result: TaskInterval.Result, at now: Timestamp) -> [String: String] {
        guard let task = open else { return [:] }
        open = nil
        let duration = now.monotonic.duration(since: task.startedMonotonic)
        lastFinished = Finished(result: result, duration: duration, endedAt: now.wall)
        return [
            TaskRules.Key.task: result.rawValue, TaskRules.Key.start: "\(task.startSequence)",
            TaskRules.Key.milliseconds: "\(duration.wholeMilliseconds)",
        ]
    }
}

extension Duration {
    /// Whole milliseconds, for metadata.
    public var wholeMilliseconds: Int64 {
        components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000
    }
}
