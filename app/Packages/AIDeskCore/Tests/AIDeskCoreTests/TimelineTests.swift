import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

/// The session timeline of phase 08: task intervals from confirmed events,
/// durations on the monotonic clock, dates in any zone, DST, a clock that
/// jumps, stale events, a failed resume and the three kinds of "going back"
/// (history, resume, reattach). Every clock and zone is injected: the Mac's
/// own time and zone are never changed (08.8).
@Suite struct TimelineTests {
    private let session = SessionID(UUID(uuidString: "00000000-0000-0000-0000-00000000005E")!)
    private let run = RunID(UUID(uuidString: "00000000-0000-0000-0000-000000000052")!)

    /// A log written the way the app writes it: the live tracker adds the
    /// task metadata to each event before it is logged.
    private struct LogWriter {
        let session: SessionID
        let run: RunID
        let time: ManualTimeSource
        var tracker = TaskTracker()
        var events: [SessionEvent] = []

        mutating func add(
            _ kind: SessionEvent.Kind, source: EventSource = .providerHook, confidence: Confidence = .confirmed,
            state: AgentState? = nil, detail: AgentStatusDetail? = nil, metadata: [String: String] = [:],
            occurredAt: Date? = nil, run: RunID? = nil
        ) {
            let now = time.now()
            let sequence = Int64(events.count + 1)
            var metadata = metadata
            if let state { metadata[TaskRules.Key.state] = state.rawValue }
            if let detail { metadata[TaskRules.Key.detail] = detail.rawValue }
            let signal = TaskRules.signal(
                kind: kind, source: source, confidence: confidence, state: state, detail: detail, metadata: metadata)
            metadata.merge(
                tracker.apply(
                    signal, run: run ?? self.run, sequence: sequence, occurredAt: occurredAt ?? now.wall,
                    source: source,
                    at: now)
            ) { _, new in new }
            events.append(
                SessionEvent(
                    id: SessionEventID(UUID()), sessionID: session, runID: run ?? self.run, sequence: sequence,
                    kind: kind, occurredAt: occurredAt ?? now.wall, receivedAt: now.wall, source: source,
                    confidence: confidence, metadata: metadata))
        }

        /// The run ends; an open task ends with it.
        mutating func runExited(code: Int32, runMilliseconds: Int64? = nil) {
            var metadata = tracker.runEnded(at: time.now())
            metadata["code"] = "\(code)"
            if let runMilliseconds { metadata[TaskRules.Key.runMilliseconds] = "\(runMilliseconds)" }
            add(.runExited, source: .runtime, metadata: metadata)
        }
    }

    private func writer(_ time: ManualTimeSource = ManualTimeSource()) -> LogWriter {
        LogWriter(session: session, run: run, time: time)
    }

    // MARK: Task intervals

    @Test func aConfirmedTaskIsMeasuredOnTheMonotonicClockAndSavedWithItsEnd() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.runStarted, source: .runtime, metadata: ["pid": "42"])
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        time.advance(by: .seconds(100))
        #expect(log.tracker.elapsed(at: time.now().monotonic) == .seconds(100))
        time.advance(by: .seconds(92))
        log.add(.taskCompleted, state: .taskCompleted, metadata: ["event": "Stop"])
        #expect(log.tracker.open == nil)
        #expect(log.tracker.lastFinished?.duration == .seconds(192))

        let timeline = SessionTimeline.build(events: log.events)
        let task = try #require(timeline.tasks.first)
        #expect(task.result == .completed)
        #expect(task.duration == .measured(.seconds(192)))
        #expect(task.reliability == .confirmed)
        #expect(task.startSource == .providerHook)
        let end = try #require(timeline.entries.last)
        #expect(end.title == "Task finished")
        #expect(end.detail?.contains("3m 12s (measured)") == true)
        #expect(timeline.lastTaskEvent == end)
        // The start row's details show the task as it ended, not as it was then.
        let startRow = try #require(timeline.entries.first { $0.title == "Task started" })
        #expect(timeline.task(containing: startRow)?.result == .completed)
        #expect(timeline.task(containing: startRow)?.duration == .measured(.seconds(192)))
    }

    /// Hooks off: Claude Code's terminal status says it works and is done,
    /// but nothing confirms a task start, so there is no task and no time.
    @Test func withoutAHookStartThereIsNoTaskAndNoTime() {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.agentStateReported, source: .terminalSignal, state: .working, metadata: ["signal": "OSC 7501"])
        // A task start from the terminal would be any program printing OSC 7501.
        log.add(.taskStarted, source: .terminalSignal, state: .working)
        log.add(.taskStarted, source: .providerHook, confidence: .inferred, state: .working)
        time.advance(by: .seconds(30))
        #expect(log.tracker.elapsed(at: time.now().monotonic) == nil)
        log.add(.taskCompleted, source: .terminalSignal, state: .taskCompleted, metadata: ["signal": "OSC 7501"])
        let timeline = SessionTimeline.build(events: log.events)
        #expect(timeline.tasks.isEmpty)
        #expect(log.tracker.lastFinished == nil)
        #expect(timeline.entries.allSatisfy { $0.task == nil })
        #expect(timeline.entries[1].detail?.contains("no task time") == true)
    }

    /// The user sets the clock back an hour in the middle of a task: the
    /// measured length is right; the dates alone would be negative, so a log
    /// without the measurement says unknown, never a wrong or zero time.
    @Test func aClockSetBackDoesNotChangeTheMeasuredLength() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        time.advance(by: .seconds(5))
        time.setWallClock(time.now().wall.addingTimeInterval(-3600))
        time.advance(by: .seconds(5))
        log.add(.taskCompleted, state: .taskCompleted, metadata: ["event": "Stop"])

        let timeline = SessionTimeline.build(events: log.events)
        #expect(timeline.tasks.first?.duration == .measured(.seconds(10)))
        // The end is dated before the start: the row says the clock changed,
        // and the rows stay in the log's order.
        #expect(timeline.entries.map(\.sequence) == [1, 2])
        #expect(timeline.entries[1].warnings.contains { $0.contains("clock was changed") })

        // The same log written before phase 08 (no measurement): unknown.
        let unmeasured = log.events.map { event in
            SessionEvent(
                id: event.id, sessionID: event.sessionID, runID: event.runID, sequence: event.sequence,
                kind: event.kind, occurredAt: event.occurredAt, receivedAt: event.receivedAt, source: event.source,
                confidence: event.confidence, metadata: ["event": event.metadata["event"] ?? ""])
        }
        let old = try #require(SessionTimeline.build(events: unmeasured).tasks.first)
        guard case .unknown(let reason) = old.duration else {
            Issue.record("expected an unknown length, got \(old.duration)")
            return
        }
        #expect(reason.contains("clock was set back"))
        #expect(old.reliability == .unknown)
    }

    /// An old log without the measurement, with a sane clock: an estimate,
    /// labelled as such.
    @Test func anUnmeasuredLengthIsAnEstimate() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let events = [
            SessionEvent(
                id: SessionEventID(UUID()), sessionID: session, runID: run, sequence: 1, kind: .taskStarted,
                occurredAt: start, receivedAt: start, source: .providerHook, confidence: .confirmed),
            SessionEvent(
                id: SessionEventID(UUID()), sessionID: session, runID: run, sequence: 2, kind: .taskCompleted,
                occurredAt: start.addingTimeInterval(65), receivedAt: start.addingTimeInterval(65),
                source: .providerHook, confidence: .confirmed, metadata: ["event": "Stop"]),
        ]
        let task = try #require(SessionTimeline.build(events: events).tasks.first)
        #expect(task.duration == MeasuredDuration.estimated(.seconds(65)))
        #expect(task.reliability == Confidence.inferred)
        #expect(DurationText.text(task.duration) == "about 1m 5s (from the clock)")
    }

    @Test func interruptionsFailuresRunEndsAndANewPromptEndATask() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        // Claude's Esc: its terminal status goes back to idle.
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        time.advance(by: .seconds(3))
        log.add(.agentStateReported, source: .terminalSignal, state: .idle, metadata: ["signal": "OSC 7501"])
        // A failed turn.
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        time.advance(by: .seconds(4))
        log.add(.taskCompleted, state: .error, metadata: ["event": "StopFailure"])
        // Codex's SessionStart comes with a prompt: it does not end a task.
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        log.add(.agentStateReported, state: .idle, metadata: ["event": "SessionStart"])
        // A second prompt before an end: the first one's length is unknown.
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        time.advance(by: .seconds(6))
        log.runExited(code: 0, runMilliseconds: 13_000)

        let tasks = SessionTimeline.build(events: log.events).tasks
        #expect(tasks.map(\.result) == [.interrupted, .failed, .superseded, .ended])
        #expect(tasks.map(\.duration.value) == [.seconds(3), .seconds(4), nil, .seconds(6)])
        let timeline = SessionTimeline.build(events: log.events)
        #expect(timeline.run(run)?.duration == .measured(.seconds(13)))
        #expect(timeline.entries.contains { $0.title == "Turn failed" })
        #expect(timeline.entries.contains { $0.title == "Interrupted · task ended" })
    }

    /// A run that was live when the app ended is found interrupted at the
    /// next launch: that time is not the task's end, so its length is unknown.
    @Test func aTaskOfARunLostWithTheAppHasNoLength() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.runStarted, source: .runtime)
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        time.advance(by: .seconds(3600 * 9))
        log.add(.runInterrupted, source: .runtime, metadata: ["reason": TaskRules.lostAtRestartReason])
        let timeline = SessionTimeline.build(events: log.events)
        let task = try #require(timeline.tasks.first)
        #expect(task.result == .ended)
        #expect(task.duration == .unknown("the app ended while the task ran"))
        #expect(timeline.run(run)?.duration == .unknown("the app ended while it ran"))
    }

    /// The runtime lost track of a live process: its end is unknown, and it
    /// is not said to be a restart of the app.
    @Test func aRunTheRuntimeLostIsNotSaidToBeARestart() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.runStarted, source: .runtime)
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        log.add(.runInterrupted, source: .runtime, metadata: ["reason": "lost"])
        let timeline = SessionTimeline.build(events: log.events)
        #expect(timeline.run(run)?.ending == "interrupted: the app lost track of the process while it ran")
        #expect(timeline.tasks.first?.duration == .unknown("the app lost track of the process while the task ran"))
    }

    // MARK: Stale and late events

    /// A late Stop older than the task it would end: logged, shown with a
    /// warning, and it ends nothing.
    @Test func aStaleEventIsShownButEndsNothing() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        let sent = time.now().wall.addingTimeInterval(-30)
        time.advance(by: .seconds(1))
        // What `SessionItem.applyAgent` writes for a `.stale` outcome.
        log.add(
            .taskCompleted, state: .taskCompleted, metadata: ["event": "Stop", TaskRules.Key.ignored: "stale"],
            occurredAt: sent)
        #expect(log.events.last?.metadata[TaskRules.Key.taskIgnored] == "stale")
        let timeline = SessionTimeline.build(events: log.events)
        #expect(timeline.tasks.first?.result == .open)
        let stale = try #require(timeline.entries.last)
        #expect(stale.task == nil)
        #expect(stale.warnings.contains { $0.contains("Arrived late") })
        #expect(stale.receivedAt == time.now().wall)
        #expect(log.tracker.open != nil)
    }

    /// Claude Code's terminal status said "working" after its
    /// `UserPromptSubmit` hook was sent and before it arrived: the hook is
    /// stale for the status, but it is the newest task report, so the task
    /// it confirms starts, live and in the timeline.
    @Test func aHookStartStaleForTheStatusStillStartsTheTask() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        let sent = time.now().wall
        time.advance(by: .milliseconds(300))
        log.add(
            .taskStarted, state: .working, metadata: ["event": "UserPromptSubmit", TaskRules.Key.ignored: "stale"],
            occurredAt: sent)
        #expect(log.tracker.open != nil)
        time.advance(by: .seconds(10))
        log.add(.taskCompleted, state: .taskCompleted, metadata: ["event": "Stop"])
        let timeline = SessionTimeline.build(events: log.events)
        #expect(timeline.tasks.map(\.result) == [.completed])
        #expect(timeline.tasks.first?.duration == .measured(.seconds(10)))
        #expect(timeline.entries.first?.warnings.contains { $0.contains("Arrived late") } == true)
        // A log written before: the stale start kept no task.
        var old = log.events
        old[0] = SessionEvent(
            id: old[0].id, sessionID: session, runID: run, sequence: 1, kind: .taskStarted, occurredAt: sent,
            receivedAt: sent, source: .providerHook, confidence: .confirmed,
            metadata: ["event": "UserPromptSubmit", TaskRules.Key.ignored: "stale"])
        #expect(SessionTimeline.build(events: old).tasks.isEmpty)
    }

    // MARK: History, resume, reattach

    @Test func historyResumeAndReattachAreDifferentRows() {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.historyOpened, source: .user, metadata: ["loadedBytes": "2048"])
        log.add(.providerResumed, source: .user, metadata: ["providerSession": "abc"])
        log.add(.runtimeReattached, source: .runtime)
        let entries = SessionTimeline.build(events: log.events).entries
        #expect(entries.map(\.category) == [.history, .resume, .reattach])
        #expect(Set(entries.map(\.title)).count == 3)
        #expect(entries[0].title == "History opened · read-only")
        #expect(entries[0].detail?.contains("no process was started") == true)
        #expect(entries[1].title == "Resume requested · new run")
        #expect(entries[2].detail == "the same process, not a new run")
    }

    /// A resume the CLI refused: it exits with an error at once, before its
    /// agent sends a hook. Facts only: the exit code, the time, no hook.
    @Test func aResumeThatEndsAtOnceWithAnErrorIsAFailedResume() {
        func span(code: Int32, milliseconds: Int64, hook: Bool) -> RunSpan? {
            var log = writer()
            log.add(.providerResumed, source: .user, metadata: ["providerSession": "gone"])
            log.add(.runStarted, source: .runtime, metadata: ["pid": "7", "resumed": "gone"])
            if hook { log.add(.agentStateReported, state: .idle, metadata: ["event": "SessionStart"]) }
            log.runExited(code: code, runMilliseconds: milliseconds)
            return SessionTimeline.build(events: log.events).run(run)
        }
        #expect(span(code: 1, milliseconds: 1200, hook: false)?.isFailedResume == true)
        // Claude Code 2.1.304 sends SessionEnd when it refuses the conversation.
        var refused = writer()
        refused.add(.providerResumed, source: .user, metadata: ["providerSession": "gone"])
        refused.add(.runStarted, source: .runtime, metadata: ["pid": "7", "resumed": "gone"])
        refused.add(.agentStateReported, state: .unknown, detail: .ended, metadata: ["event": "SessionEnd"])
        refused.add(.agentStateReported, state: .unknown, detail: .ended, metadata: ["event": "SessionEnd"])
        refused.runExited(code: 1, runMilliseconds: 900)
        let refusedTimeline = SessionTimeline.build(events: refused.events)
        #expect(refusedTimeline.run(run)?.isFailedResume == true)
        #expect(refusedTimeline.entries.last?.title == "Resume failed · exit code 1")
        #expect(span(code: 1, milliseconds: 1200, hook: true)?.isFailedResume == false)
        #expect(span(code: 0, milliseconds: 1200, hook: false)?.isFailedResume == false)
        #expect(span(code: 1, milliseconds: 120_000, hook: false)?.isFailedResume == false)
        // A run that is not a resume never is.
        var log = writer()
        log.add(.runStarted, source: .runtime, metadata: ["pid": "7"])
        log.runExited(code: 1, runMilliseconds: 100)
        #expect(SessionTimeline.build(events: log.events).run(run)?.isFailedResume == false)
    }

    // MARK: Output, input, notes, search

    @Test func outputInputAndTaskEventsAreKeptApart() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.outputObserved, source: .runtime)
        time.advance(by: .seconds(60))
        log.add(.outputObserved, source: .runtime)
        time.advance(by: .seconds(60))
        log.add(.outputObserved, source: .runtime)
        let lastOutput = time.now().wall
        time.advance(by: .seconds(5))
        log.add(.inputSubmitted, source: .user)
        let lastInput = time.now().wall
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        time.advance(by: .seconds(5))
        log.add(.outputObserved, source: .runtime)
        let timeline = SessionTimeline.build(events: log.events)
        #expect(timeline.entries.map(\.category) == [.output, .input, .task, .output])
        #expect(timeline.entries[0].count == 3)
        #expect(timeline.entries[0].endDate == lastOutput)
        #expect(timeline.lastInput == lastInput)
        #expect(timeline.lastOutput == time.now().wall)
        #expect(timeline.lastTaskEvent?.title == "Task started")
        #expect(timeline.entries[1].detail?.contains("never stored") == true)
    }

    /// The clock is set back while the run prints: the report joins the
    /// output row, and the row keeps its warning.
    @Test func anOutputGroupKeepsTheWarningOfALaterReport() {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.outputObserved, source: .runtime)
        time.advance(by: .seconds(60))
        log.add(.outputObserved, source: .runtime)
        time.setWallClock(time.now().wall.addingTimeInterval(-3600))
        time.advance(by: .seconds(60))
        log.add(.outputObserved, source: .runtime)
        let timeline = SessionTimeline.build(events: log.events)
        #expect(timeline.entries.count == 1)
        #expect(timeline.entries[0].count == 3)
        #expect(timeline.entries[0].warnings.contains { $0.contains("clock was changed") })
    }

    @Test func notesSitAtTheirTimeAndAreSearchedWithoutCaseOrDiacritics() throws {
        let time = ManualTimeSource()
        var log = writer(time)
        log.add(.taskStarted, state: .working, metadata: ["event": "UserPromptSubmit"])
        let noteTime = time.now().wall.addingTimeInterval(1)
        time.advance(by: .seconds(10))
        log.add(.taskCompleted, state: .taskCompleted, metadata: ["event": "Stop"])
        let note = SessionNote(
            id: NoteID(UUID()), sessionID: session, runID: run, taskSequence: 1, eventSequence: 1,
            text: "  Проверить КЭШ корзины\nи café  ", createdAt: noteTime)
        let timeline = SessionTimeline.build(events: log.events, notes: [note])
        #expect(timeline.entries.map(\.category) == [TimelineEntry.Category.task, .note, .task])
        #expect(timeline.entries[1].note?.text == "Проверить КЭШ корзины\nи café")
        #expect(timeline.task(containing: timeline.entries[1])?.startSequence == 1)
        #expect(timeline.entries(matching: "кэш cafe").map(\.category) == [TimelineEntry.Category.note])
        #expect(timeline.entries(matching: "hook").count == 2)
        #expect(timeline.entries(matching: "").count == 3)
        #expect(TextSearch.snippet(note.text) == "Проверить КЭШ корзины")
    }

    // MARK: Dates, zones, DST

    /// The stored moment is UTC; the zone is only how it is shown. Another
    /// zone shows the same moment with its own offset and the same UTC time.
    @Test func theSameMomentInTwoZones() throws {
        let moment = Date(timeIntervalSince1970: 1_792_494_192)  // 2026-10-20 11:03:12 UTC
        let chisinau = try format(zone: "Europe/Chisinau")
        let tokyo = try format(zone: "Asia/Tokyo")
        #expect(chisinau.time(moment) == "14:03:12")
        #expect(chisinau.zone(moment) == "GMT+3")
        #expect(chisinau.day(moment) == "Tuesday, 20 October 2026")
        #expect(tokyo.time(moment) == "20:03:12")
        #expect(tokyo.zone(moment) == "GMT+9")
        #expect(chisinau.exact(moment) == "20 October 2026 at 14:03:12 GMT+3 · 11:03:12 UTC")
        #expect(tokyo.exact(moment).hasSuffix("· 11:03:12 UTC"))
        // The zero offset is the system's own words: "GMT" up to macOS 26,
        // "GMT+0" from macOS 27.2 (its ICU); the app shows what macOS says.
        let utc = try format(zone: "UTC")
        #expect(["GMT", "GMT+0"].contains(utc.zone(moment)))
        let now = moment.addingTimeInterval(3600)
        #expect(chisinau.shortAndFull(moment, now: now) == "Today, 14:03 (20 October 2026 at 14:03:12 GMT+3)")
    }

    /// The hour DST repeats in autumn: two moments an hour apart show the
    /// same clock time, told apart by their offsets; their order and the
    /// length between them stay right.
    @Test func theHourRepeatedAtTheEndOfDSTIsToldApart() throws {
        let format = try format(zone: "Europe/Chisinau")
        let zone = format.calendar.timeZone
        let summer = Date(timeIntervalSince1970: 1_792_494_192)
        let change = try #require(zone.nextDaylightSavingTimeTransition(after: summer))
        let before = change.addingTimeInterval(-30 * 60)
        let after = change.addingTimeInterval(30 * 60)
        #expect(format.time(before) == format.time(after))
        #expect(format.zone(before) == "GMT+3")
        #expect(format.zone(after) == "GMT+2")
        #expect(format.full(before) != format.full(after))
        #expect(MeasuredDuration.between(before, after) == .estimated(.seconds(3600)))
        // And the spring change skips an hour: the length is still the UTC one.
        let spring = try #require(zone.nextDaylightSavingTimeTransition(after: change))
        #expect(
            MeasuredDuration.between(spring.addingTimeInterval(-60), spring.addingTimeInterval(60))
                == .estimated(.seconds(120)))
        #expect(format.zone(spring.addingTimeInterval(60)) == "GMT+3")
    }

    @Test func durationsInWords() {
        #expect(DurationText.text(.seconds(0)) == "0s")
        #expect(DurationText.text(.seconds(45)) == "45s")
        #expect(DurationText.text(.seconds(192)) == "3m 12s")
        #expect(DurationText.text(.seconds(3720)) == "1h 02m")
        #expect(DurationText.text(.seconds(3 * 86_400 + 7200)) == "3d 2h")
        #expect(DurationText.text(.milliseconds(999)) == "0s")
        #expect(DurationText.text(MeasuredDuration.unknown("no start")) == "unknown: no start")
    }

    private func format(zone identifier: String) throws -> ActivityTimeFormat {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: identifier))
        return ActivityTimeFormat(calendar: calendar, locale: Locale(identifier: "en_GB"))
    }
}
