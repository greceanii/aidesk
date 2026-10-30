import Foundation

/// One row of a session's timeline (phase 08, 08.1): an event of the saved
/// log, a group of output reports, or a note.
///
/// Every row says where it came from and how far it can be trusted
/// (`source`, `confidence`). The timeline is the app's own layer: nothing of
/// it is ever written into the terminal stream (`AGENTS.md`, rule 7).
public struct TimelineEntry: Identifiable, Hashable, Sendable {
    public enum ID: Hashable, Sendable {
        /// The event with this sequence.
        case event(Int64)
        /// Consecutive output reports, named by the first one's sequence.
        case output(Int64)
        case note(NoteID)
    }

    /// What the row is about: its icon and colour in the window.
    public enum Category: String, Hashable, Sendable, CaseIterable {
        case session
        case run
        case input
        case output
        case task
        case agent
        case attention
        case history
        case resume
        case reattach
        case note
        case other
    }

    public let id: ID
    public let category: Category
    public let title: String
    public let detail: String?
    /// When it happened: the source's clock when the source reports one.
    public let date: Date
    /// When the app received it, if that differs from `date` by more than
    /// a moment (a late hook message, a stale report).
    public let receivedAt: Date?
    /// The last report of an output group.
    public let endDate: Date?
    /// The reports an output group holds; 1 for any other row.
    public let count: Int
    public let source: EventSource
    public let confidence: Confidence
    public let runID: RunID?
    /// Things the user must know about this row: a report that changed
    /// nothing because it was older than the status, a date before the row
    /// above (the clock changed).
    public let warnings: [String]
    /// The task this row starts or ends, as the whole log tells it: a start
    /// row's task has its end too.
    public internal(set) var task: TaskInterval?
    /// The note of a note row.
    public let note: SessionNote?

    public var sequence: Int64? {
        switch id {
        case .event(let sequence), .output(let sequence): sequence
        case .note: nil
        }
    }

    /// The text the timeline's search looks in.
    var searchText: String {
        ([title, detail ?? "", source.displayName, note?.text ?? ""] + warnings).joined(separator: "\n")
    }
}

/// A run as the log tells it: when it started and ended, how long it ran,
/// whether it resumed a conversation and whether that resume failed (08.6).
public struct RunSpan: Identifiable, Hashable, Sendable {
    public let runID: RunID
    public var startedAt: Date?
    public var endedAt: Date?
    /// The conversation it continued (provider resume).
    public var resumed: String?
    /// The process's length: measured, estimated, unknown; nil while it runs.
    public var duration: MeasuredDuration?
    /// "exit code 1", "stopped (SIGHUP)".
    public var ending: String?
    /// Hook events the run's agent sent, `SessionEnd` not counted.
    public var hookEvents = 0
    /// A resume that ended at once with an error, before the agent reported
    /// anything: the CLI refused it (`isFailedResume`).
    public var exitCode: Int32?
    public var failedToStart = false

    public var id: RunID { runID }

    /// A resumed run that ended with an error within `failedResumeWindow`,
    /// before the agent sent any hook event but `SessionEnd`: the CLI did not take the
    /// conversation (it was deleted, or belongs to another folder). Said from
    /// runtime facts only (the exit code, the time, no hook), never from the
    /// words the CLI printed; the CLI's own message is in the run's output.
    public var isFailedResume: Bool {
        guard resumed != nil, hookEvents == 0 else { return false }
        if failedToStart { return true }
        guard let exitCode, exitCode != 0, let length = duration?.value else { return false }
        return length <= Self.failedResumeWindow
    }

    public static let failedResumeWindow = Duration.seconds(30)
}

/// A session's timeline built from its saved event log and its notes
/// (08.1–08.3, 08.7): the rows, the task intervals and the runs.
///
/// Rows follow the log's order (the sequence), not the dates: a clock set
/// back does not reorder what happened, the row then says its date is
/// before the row above. Consecutive output reports become one row.
public struct SessionTimeline: Hashable, Sendable {
    public private(set) var entries: [TimelineEntry]
    public private(set) var tasks: [TaskInterval]
    public private(set) var runs: [RunSpan]
    /// The last output the log has (an output report or a run's end with
    /// output), the last input the user submitted, and the last task event:
    /// three different things (`UX.md`, "Time and context").
    public private(set) var lastOutput: Date?
    public private(set) var lastInput: Date?
    public private(set) var lastTaskEvent: TimelineEntry?

    /// A date this much before the row above says the clock changed. Smaller
    /// differences are normal: a hook is dated by its own process.
    public static let clockTolerance: TimeInterval = 2

    public static let empty = SessionTimeline(entries: [], tasks: [], runs: [])

    init(entries: [TimelineEntry], tasks: [TaskInterval], runs: [RunSpan]) {
        self.entries = entries
        self.tasks = tasks
        self.runs = runs
    }

    /// Builds the timeline of one session.
    /// - Parameters:
    ///   - events: the session's log in any order; it is sorted by sequence.
    ///   - notes: the session's notes.
    public static func build(events: [SessionEvent], notes: [SessionNote] = []) -> SessionTimeline {
        var builder = Builder()
        for event in events.sorted(by: { $0.sequence < $1.sequence }) { builder.add(event) }
        return builder.finish(notes: notes)
    }

    /// The rows whose text has every word of `query` (titles, details, the
    /// source, notes), ignoring case and diacritics; every row for an empty query.
    public func entries(matching query: String) -> [TimelineEntry] {
        guard query.contains(where: { !$0.isWhitespace }) else { return entries }
        return entries.filter { TextSearch.matches($0.searchText, query: query) }
    }

    public func entry(_ id: TimelineEntry.ID) -> TimelineEntry? {
        entries.first { $0.id == id }
    }

    public func run(_ id: RunID) -> RunSpan? {
        runs.first { $0.runID == id }
    }

    /// The task a row belongs to: the one it starts or ends, or the one
    /// open at that point of the log.
    public func task(containing entry: TimelineEntry) -> TaskInterval? {
        if let task = entry.task { return task }
        guard let sequence = entry.sequence else {
            return entry.note?.taskSequence.flatMap { start in tasks.first { $0.startSequence == start } }
        }
        return tasks.last { task in
            task.startSequence <= sequence && (task.endSequence.map { sequence <= $0 } ?? true)
        }
    }
}

// MARK: - Building

extension SessionTimeline {
    fileprivate struct Builder {
        var entries: [TimelineEntry] = []
        var tasks: [TaskInterval] = []
        var openTask: [RunID?: Int] = [:]
        var runs: [RunID: RunSpan] = [:]
        var runOrder: [RunID] = []
        var lastDate: Date?
        var lastOutput: Date?
        var lastInput: Date?

        mutating func add(_ event: SessionEvent) {
            var warnings: [String] = []
            if event.metadata[TaskRules.Key.ignored] == "stale" {
                warnings.append(
                    "Arrived late: it was older than the status it would replace, so it changed nothing.")
            }
            if let lastDate, event.occurredAt.timeIntervalSince(lastDate) < -SessionTimeline.clockTolerance {
                warnings.append(
                    "Dated before the row above: the Mac's clock was changed, or the source's clock differs.")
            }
            lastDate = max(lastDate ?? event.occurredAt, event.occurredAt)
            trackRun(event)
            let task = TaskRules.wasApplied(event.metadata) ? trackTask(event) : nil
            switch event.kind {
            case .outputObserved:
                lastOutput = max(lastOutput ?? event.occurredAt, event.occurredAt)
                if let last = entries.last, case .output = last.id {
                    entries[entries.count - 1] = Self.outputGroup(last, adding: event, warnings: warnings)
                    return
                }
            case .inputSubmitted:
                lastInput = max(lastInput ?? event.occurredAt, event.occurredAt)
            default:
                break
            }
            var (category, title, detail) = Self.describe(event, task: task)
            if event.kind == .runExited || event.kind == .runInterrupted, let run = event.runID,
                runs[run]?.isFailedResume == true
            {
                category = .resume
                title = "Resume failed · \(Self.ending(of: event))"
                detail = "the agent ended before it reported the conversation; its message is in the run's output"
            }
            let late = event.receivedAt.timeIntervalSince(event.occurredAt) > SessionTimeline.clockTolerance
            entries.append(
                TimelineEntry(
                    id: event.kind == .outputObserved ? .output(event.sequence) : .event(event.sequence),
                    category: category, title: title, detail: detail, date: event.occurredAt,
                    receivedAt: late ? event.receivedAt : nil, endDate: nil, count: 1, source: event.source,
                    confidence: event.confidence, runID: event.runID, warnings: warnings, task: task, note: nil))
        }

        /// The task this event starts or ends, after applying it.
        mutating func trackTask(_ event: SessionEvent) -> TaskInterval? {
            if event.kind == .runExited || event.kind == .runInterrupted {
                guard let index = openTask[event.runID] else { return nil }
                openTask[event.runID] = nil
                return end(index, by: event, as: .ended)
            }
            let signal = TaskRules.signal(
                kind: event.kind, source: event.source, confidence: event.confidence, state: nil, detail: nil,
                metadata: event.metadata)
            switch signal {
            case .none:
                return nil
            case .start:
                if let previous = openTask[event.runID] {
                    var replaced = tasks[previous]
                    replaced.result = .superseded
                    replaced.endSequence = event.sequence
                    replaced.duration = .unknown("another task started before this one reported an end")
                    tasks[previous] = replaced
                }
                tasks.append(
                    TaskInterval(
                        runID: event.runID, startSequence: event.sequence, startedAt: event.occurredAt,
                        startSource: event.source))
                openTask[event.runID] = tasks.count - 1
                return tasks.last
            case .end(let result):
                guard let index = openTask[event.runID] else { return nil }
                openTask[event.runID] = nil
                return end(index, by: event, as: result)
            }
        }

        mutating func end(_ index: Int, by event: SessionEvent, as result: TaskInterval.Result) -> TaskInterval {
            var task = tasks[index]
            task.result = result
            task.endSequence = event.sequence
            task.endedAt = event.occurredAt
            task.endSource = event.source
            if let lost = TaskRules.lostRunEnd(event) {
                task.duration = .unknown("\(lost) while the task ran")
            } else if event.metadata[TaskRules.Key.start] == "\(task.startSequence)",
                let measured = MeasuredDuration.measured(milliseconds: event.metadata[TaskRules.Key.milliseconds])
            {
                task.duration = measured
            } else {
                task.duration = .between(task.startedAt, event.occurredAt)
            }
            tasks[index] = task
            return task
        }

        mutating func trackRun(_ event: SessionEvent) {
            guard let run = event.runID else { return }
            if runs[run] == nil {
                guard [.runStarted, .providerResumed, .runExited, .runInterrupted].contains(event.kind) else {
                    if Self.startsAgentSession(event) { runs[run]?.hookEvents += 1 }
                    return
                }
                runs[run] = RunSpan(runID: run)
                runOrder.append(run)
            }
            switch event.kind {
            case .providerResumed:
                runs[run]?.resumed = event.metadata["providerSession"]
            case .runStarted:
                runs[run]?.startedAt = event.occurredAt
                if let resumed = event.metadata["resumed"] { runs[run]?.resumed = resumed }
            case .runExited, .runInterrupted:
                guard var span = runs[run] else { return }
                span.endedAt = event.occurredAt
                span.ending = Self.ending(of: event)
                span.exitCode = event.metadata["code"].flatMap { Int32($0) }
                span.failedToStart = event.metadata["failed"] == "true"
                if let lost = TaskRules.lostRunEnd(event) {
                    span.duration = .unknown("\(lost) while it ran")
                } else if let measured = MeasuredDuration.measured(
                    milliseconds: event.metadata[TaskRules.Key.runMilliseconds])
                {
                    span.duration = measured
                } else if let started = span.startedAt {
                    span.duration = .between(started, event.occurredAt)
                } else {
                    span.duration = .unknown("its start is not in the log")
                }
                runs[run] = span
            default:
                if Self.startsAgentSession(event) { runs[run]?.hookEvents += 1 }
            }
        }

        /// A hook of the run's agent other than `SessionEnd`: Claude Code
        /// 2.1.304 sends `SessionEnd` when it refuses a conversation, so only
        /// another hook says the agent took it.
        static func startsAgentSession(_ event: SessionEvent) -> Bool {
            event.source == .providerHook && event.metadata["event"] != "SessionEnd"
        }

        mutating func finish(notes: [SessionNote]) -> SessionTimeline {
            // A row keeps its task as it was at that row: a start row's task
            // was open then. Its details show the task as it ended.
            let byStart = Dictionary(tasks.map { ($0.startSequence, $0) }, uniquingKeysWith: { _, last in last })
            for index in entries.indices {
                if let start = entries[index].task?.startSequence { entries[index].task = byStart[start] }
            }
            var merged: [TimelineEntry] = []
            var pending = notes.sorted { $0.createdAt < $1.createdAt }[...]
            for entry in entries {
                while let note = pending.first, note.createdAt < entry.date {
                    merged.append(Self.noteEntry(note, tasks: tasks))
                    pending = pending.dropFirst()
                }
                merged.append(entry)
            }
            merged += pending.map { Self.noteEntry($0, tasks: tasks) }
            var timeline = SessionTimeline(
                entries: merged, tasks: tasks, runs: runOrder.compactMap { runs[$0] })
            timeline.lastOutput = lastOutput
            timeline.lastInput = lastInput
            timeline.lastTaskEvent = merged.last { $0.category == .task }
            return timeline
        }

        // MARK: Rows

        /// The group with one more report; a warning of the report (the
        /// clock changed while the run printed) is kept on the group.
        static func outputGroup(_ group: TimelineEntry, adding event: SessionEvent, warnings: [String])
            -> TimelineEntry
        {
            let reports = group.count + 1
            return TimelineEntry(
                id: group.id, category: .output, title: group.title,
                detail: "\(reports) reports while the run printed, at most one a minute", date: group.date,
                receivedAt: nil, endDate: event.occurredAt, count: reports, source: group.source,
                confidence: group.confidence, runID: group.runID,
                warnings: group.warnings + warnings.filter { !group.warnings.contains($0) }, task: nil, note: nil)
        }

        static func noteEntry(_ note: SessionNote, tasks: [TaskInterval]) -> TimelineEntry {
            let task = note.taskSequence.flatMap { start in tasks.first { $0.startSequence == start } }
            var detail: String?
            if note.updatedAt > note.createdAt.addingTimeInterval(1) { detail = "edited" }
            if task != nil { detail = ["about a task", detail].compactMap { $0 }.joined(separator: " · ") }
            return TimelineEntry(
                id: .note(note.id), category: .note, title: "Note", detail: detail, date: note.createdAt,
                receivedAt: nil, endDate: nil, count: 1, source: .user, confidence: .confirmed, runID: note.runID,
                warnings: [], task: task, note: note)
        }

        static func ending(of event: SessionEvent) -> String {
            if event.metadata["failed"] == "true" { return "failed to start" }
            if let code = event.metadata["code"] { return "exit code \(code)" }
            if let lost = TaskRules.lostRunEnd(event) { return "interrupted: \(lost) while it ran" }
            if let signal = event.metadata["signal"] {
                return event.metadata["stopRequested"] == "true" ? "stopped by you (\(signal))" : "ended by \(signal)"
            }
            return "ended"
        }

        /// The row's category, title and detail. Titles name the event, not
        /// what it may mean: "Return pressed", not "the user asked".
        static func describe(_ event: SessionEvent, task: TaskInterval?) -> (TimelineEntry.Category, String, String?) {
            let metadata = event.metadata
            let hook = metadata["event"].map { "\($0) hook" }
            let signal = metadata["signal"]
            func joined(_ parts: String?...) -> String? {
                let text = parts.compactMap { $0 }.joined(separator: " · ")
                return text.isEmpty ? nil : text
            }
            switch event.kind {
            case .sessionCreated:
                return (.session, "Session created", metadata["provider"].map { "agent: \($0)" })
            case .runStarted:
                let title = metadata["resumed"] != nil ? "Resumed run started" : "Run started"
                return (
                    .run, title,
                    joined(metadata["pid"].map { "pid \($0)" }, metadata["resumed"].map { "conversation \($0)" })
                )
            case .runExited, .runInterrupted:
                let measured = MeasuredDuration.measured(milliseconds: metadata[TaskRules.Key.runMilliseconds])
                let length = measured.map { "process ran \(DurationText.text($0))" }
                let title = event.kind == .runExited && metadata["failed"] != "true" ? "Run exited" : "Run ended"
                return (.run, "\(title) · \(ending(of: event))", joined(length, taskText(task)))
            case .inputSubmitted:
                return (.input, "Input · Return pressed", "in the terminal; what was typed is never stored")
            case .outputObserved:
                return (.output, "Output", "the run printed; how much and what is in its recording")
            case .taskStarted:
                return (.task, "Task started", joined(hook, task == nil ? "no task time: not a confirmed hook" : nil))
            case .taskCompleted:
                let failed = metadata["event"] == "StopFailure" || metadata[TaskRules.Key.state] == "error"
                return (.task, failed ? "Turn failed" : "Task finished", joined(hook ?? signal, taskText(task)))
            case .inputRequired:
                let title =
                    metadata[TaskRules.Key.detail] == "question" ? "Waiting for an answer" : "Waiting for permission"
                return (.agent, title, hook ?? signal)
            case .agentStateReported:
                let state = metadata[TaskRules.Key.state]
                let detail = metadata[TaskRules.Key.detail]
                let title: String
                switch (state, detail, metadata["event"]) {
                case ("idle", "interrupted", _), (_, _, "Interrupt"): title = "Interrupted"
                case ("idle", _, _), (_, _, "SessionStart"): title = "Agent ready"
                case ("working", _, _), (_, _, "PostToolUse"), (_, _, "PostToolUseFailure"): title = "Working"
                case (_, "ended", _), (_, _, "SessionEnd"): title = "Agent session ended"
                case ("unknown", _, _): title = "Status unknown"
                default: title = "Agent state"
                }
                if let task, task.endSequence == event.sequence {
                    let ended = task.result == .interrupted ? "Interrupted" : "Agent session ended"
                    return (.task, "\(ended) · task ended", joined(hook ?? signal, taskText(task)))
                }
                return (.agent, title, hook ?? signal)
            case .attentionSignal:
                return (.attention, "Attention requested", signal)
            case .attentionRead:
                return (.attention, "Marked as read", nil)
            case .historyOpened:
                let loaded = metadata["loadedBytes"].flatMap(Int64.init).map {
                    "\(ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)) of recorded output shown"
                }
                return (.history, "History opened · read-only", joined(loaded, "no process was started"))
            case .providerResumed:
                return (
                    .resume, "Resume requested · new run",
                    joined(metadata["providerSession"].map { "conversation \($0)" }, "the agent's own resume")
                )
            case .runtimeReattached:
                return (.reattach, "Reattached to the live process", "the same process, not a new run")
            case .providerSessionChanged:
                let change = [metadata["previous"], metadata["providerSession"]].compactMap { $0 }.joined(
                    separator: " → ")
                return (.agent, "Conversation changed", joined(change, "Resume follows the newest"))
            case .titleChanged, .terminalTitleObserved:
                return (.other, "Title changed", metadata["title"])
            case .cwdReported:
                return (.other, "Folder reported", metadata["path"])
            case .workspaceUnavailable:
                return (.other, "Folder unavailable", metadata["path"])
            }
        }

        static func taskText(_ task: TaskInterval?) -> String? {
            guard let task, task.result != .open else { return nil }
            return "task \(DurationText.text(task.duration))"
        }
    }
}

extension EventSource {
    /// The source in words, as rows and tooltips say it.
    public var displayName: String {
        switch self {
        case .providerHook: "hook"
        case .terminalSignal: "terminal signal"
        case .runtime: "AIDesk"
        case .providerStructuredEvent: "provider event"
        case .user: "you"
        case .heuristic: "guess"
        }
    }
}

extension Confidence {
    /// The reliability in words.
    public var displayName: String {
        switch self {
        case .confirmed: "confirmed"
        case .inferred: "inferred"
        case .unknown: "unknown"
        }
    }
}
