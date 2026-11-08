import AIDeskCore
import Foundation
import Observation

/// A session as the window shows it: the domain session, its current run,
/// what is known about the run's process and what its agent reported
/// (phase 04).
///
/// A session belongs to one project and works in the project's directory.
/// Its tab can be closed (hidden) or archived without touching the process
/// (`UX.md`, "Closing, archiving, stopping"). Since phase 05 it is saved and
/// restored (`SessionPersistence`), and a provider resume or a new run starts
/// another run of the same session (`beginRun`); `run` is always the newest.
@MainActor
@Observable
final class SessionItem: Identifiable {
    private(set) var session: Session {
        didSet {
            // The agent status is not saved: only a change of what is saved
            // (title, visibility, references, times) asks for a write.
            var old = oldValue
            old.agentStatus = .unknown
            var new = session
            new.agentStatus = .unknown
            if old != new { onSessionChange?(self) }
        }
    }
    /// The newest run: the live one, or the last that ended.
    private(set) var run: RunIdentity
    let workingDirectory: String
    /// When the current run was asked to start (UTC): its start time until
    /// the process started.
    private(set) var runRequestedAt: Date
    /// The grid the current run started with.
    private(set) var runSize = TerminalSize(columns: 100, rows: 30)
    /// The agent conversation this run continued (provider resume), if any.
    private(set) var resumed: ProviderSessionRef?
    /// The runtime's lifecycle of `run`, copied right after the start and on
    /// each of its events.
    var lifecycle = RunLifecycle()
    /// The current run was restored from an earlier launch: there is no
    /// terminal for it, only its recording (phase 05).
    private(set) var isFromEarlierLaunch = false
    /// The current run was live when the app ended: it is unknown now (a PID
    /// from an earlier launch proves nothing), shown as interrupted.
    private(set) var wasLostAtRestart = false
    /// The current run's terminal recording.
    var recording = RunRecording()
    /// Writes the current run's output (phase 05); nil once it finished.
    @ObservationIgnored var recorder: TranscriptRecorder?
    /// A saved field of the session changed: the persistence saves it.
    @ObservationIgnored var onSessionChange: ((SessionItem) -> Void)?
    /// Set while the launch profile is being resolved (the first one probes
    /// the login shell, about 1.5 s).
    var isResolving: Bool
    /// Stop was pressed while the launch was being resolved: it never starts.
    var launchWasCancelled = false
    /// Why the launch did not start, as shown to the user.
    var problem: String?
    /// The agent conversation to resume: the launch's reference, then the
    /// newest the agent reported. Kept in the session, so it survives a restart.
    var providerSessionRef: ProviderSessionRef? {
        get { session.providerSessionRef }
        set { session.providerSessionRef = newValue }
    }
    /// Processes of the run's tree still running after its leader ended.
    var leftoverProcesses = 0
    /// When the runtime reported the run's start and end (UTC; shown in the
    /// system time zone).
    var startedAt: Date?
    var endedAt: Date?
    /// Whether the run has the app's hooks (phase 04).
    var hooks: HookAttachment = .none
    /// A Codex tab started as "Codex — Full Access" (phase 21, F31): each of
    /// its runs, a resume too, starts without Codex's sandbox and approvals.
    /// Set when the tab is made or restored, never changed after.
    var fullAccess = false
    /// The agent event that set the current status. Only a change replaces
    /// it: a busy agent repeats its state several times a second, and every
    /// view that shows this would be redrawn for each repeat.
    private(set) var lastAgentEvent: SessionEvent?
    /// The current run's open task and the last one it finished, on the
    /// monotonic clock (phase 08): "working · 3m 12s". A task opens only with
    /// a confirmed hook start (`TaskRules`).
    private(set) var task = TaskTracker()
    /// When the current run's process started, on the monotonic clock: its
    /// measured length is logged with its end (phase 08).
    @ObservationIgnored var startedMonotonic: MonotonicInstant?
    /// When it ended, on the same clock.
    @ObservationIgnored var endedMonotonic: MonotonicInstant?
    /// The newest output of the current run as its recorder reported it
    /// (about once a second while it prints); not saved. The saved
    /// `lastOutputAt` follows the logged output reports (phase 08).
    private(set) var liveLastOutputAt: Date?
    /// The last output report logged for the current run, and the recorded
    /// bytes then: reports are at most `outputReportInterval` apart.
    @ObservationIgnored private var lastOutputReport: (date: Date, recordedBytes: Int64)?
    /// The last input report logged (`inputSubmitted`).
    @ObservationIgnored private var lastInputReport: Date?
    /// The order of the references the current run's agent named (its
    /// hooks' clock): the newest wins.
    @ObservationIgnored private var referenceOrder = ReportOrder()
    static let outputReportInterval: TimeInterval = 60
    static let inputReportInterval: TimeInterval = 1

    /// The agent status of the run, from its hooks and terminal signals.
    @ObservationIgnored private var agentMachine: AgentStatusMachine
    /// Waits for the next report of the agent's background work.
    @ObservationIgnored var backgroundSilence: Task<Void, Never>?
    /// The processes of the run's tree that are not background work (F30):
    /// those running when the first task started and after each finished
    /// one — the agent itself, the shell around it, an MCP or language server.
    @ObservationIgnored var helperProcesses: Set<ProcessIdentity>?
    /// The processes the agent's background work runs in: of the run's tree,
    /// those that are not helpers, when the turn that left the work paused.
    @ObservationIgnored var backgroundProcesses: [ProcessIdentity] = []
    /// The run's tree is read one look after another, in the order of the reports.
    @ObservationIgnored var treeLook: Task<Void, Never>?
    /// The run's newest agent events in memory, newest last; the event log
    /// keeps them all (`SessionPersistence`).
    @ObservationIgnored private(set) var agentEvents: [SessionEvent] = []
    /// The sequence of the session's next event: continues after the saved
    /// log across restarts.
    @ObservationIgnored private var nextSequence: Int64
    static let keptAgentEvents = 200

    // Title suggestions (04.10, RISKS Q14).
    @ObservationIgnored private var appliedTitle: String?
    @ObservationIgnored private var titleAppliedAt: ContinuousClock.Instant?
    @ObservationIgnored private var pendingTitle: String?
    @ObservationIgnored private var titleTask: Task<Void, Never>?
    /// At most two title changes a second reach the tab, whatever the program sends.
    static let titleInterval = Duration.milliseconds(500)
    /// Title changes that reached the session (perf-smoke counts them).
    @ObservationIgnored private(set) var appliedTitleCount = 0
    /// The clock of the title interval; tests move it on without waiting.
    @ObservationIgnored var titleClock: @MainActor () -> ContinuousClock.Instant = { .now }

    /// The session's ID; every run of it has the same.
    nonisolated let id: SessionID
    var projectID: ProjectID { session.projectID }
    var title: String { session.title }
    var provider: SessionProvider { session.provider }

    /// A session whose run starts now: it shows "starting…" until the
    /// launch is resolved.
    init(session: Session, run: RunIdentity, workingDirectory: String, requestedAt: Date) {
        id = session.id
        self.session = session
        self.run = run
        self.workingDirectory = workingDirectory
        runRequestedAt = requestedAt
        isResolving = true
        agentMachine = AgentStatusMachine(run: run)
        nextSequence = 1
    }

    /// A session record without a run: it never starts by itself. Used for
    /// metadata-only test records.
    init(record session: Session, run: RunIdentity, workingDirectory: String) {
        id = session.id
        self.session = session
        self.run = run
        self.workingDirectory = workingDirectory
        runRequestedAt = session.createdAt
        isResolving = false
        agentMachine = AgentStatusMachine(run: run)
        nextSequence = 1
    }

    /// A saved session (phase 05): its newest run as it was saved, nothing
    /// started. A run that was live when the app ended is unknown now.
    init(restoring session: Session, latestRun: Run?, workingDirectory: String, lastSequence: Int64?) {
        id = session.id
        self.session = session
        let run = latestRun?.identity ?? RunIdentity(session: session.id, run: RunID(UUID()))
        self.run = run
        self.workingDirectory = latestRun?.workingDirectory ?? workingDirectory
        runRequestedAt = latestRun?.startedAt ?? session.createdAt
        isResolving = false
        isFromEarlierLaunch = true
        agentMachine = AgentStatusMachine(run: run)
        nextSequence = (lastSequence ?? 0) + 1
        guard let latestRun else { return }
        lifecycle = latestRun.lifecycle
        runSize = latestRun.size
        resumed = latestRun.resumed
        recording = latestRun.recording
        startedAt = latestRun.lifecycle.leader != nil ? latestRun.startedAt : nil
        endedAt = latestRun.endedAt
        if lifecycle.state.isLive {
            lifecycle.markLostAfterRestart()
            wasLostAtRestart = true
        }
        if recording.state == .recording { recording.state = .interrupted }
    }

    /// Starts the session's next run: a provider resume or a new launch
    /// (phase 05). The previous run stays in the log and on disk.
    func beginRun(_ next: RunIdentity, at date: Date, resuming reference: ProviderSessionRef?) {
        run = next
        runRequestedAt = date
        runSize = TerminalSize(columns: 100, rows: 30)
        resumed = reference
        lifecycle = RunLifecycle()
        isResolving = true
        launchWasCancelled = false
        problem = nil
        leftoverProcesses = 0
        startedAt = nil
        endedAt = nil
        hooks = .none
        recording = RunRecording()
        recorder = nil
        isFromEarlierLaunch = false
        wasLostAtRestart = false
        agentMachine = AgentStatusMachine(run: next)
        // The previous run's tree is gone: its helpers, its background work
        // and a look at it still under way say nothing of this run's (F30).
        backgroundSilence?.cancel()
        backgroundSilence = nil
        treeLook?.cancel()
        treeLook = nil
        helperProcesses = nil
        backgroundProcesses = []
        agentEvents = []
        lastAgentEvent = nil
        task = TaskTracker()
        referenceOrder = ReportOrder()
        startedMonotonic = nil
        endedMonotonic = nil
        liveLastOutputAt = nil
        lastOutputReport = nil
        session.agentStatus = .unknown
    }

    /// The run started with the launch's reference (Claude's preset session
    /// ID, the conversation a resume continues). A new conversation without
    /// one (Codex until its hook names it) has none yet: Resume must not
    /// reopen the previous conversation. A launch that never started keeps it.
    func adoptLaunchReference(_ reference: ProviderSessionRef?) {
        if let reference {
            providerSessionRef = reference
        } else if resumed == nil {
            providerSessionRef = nil
        }
    }

    /// The current run as the store keeps it.
    var runValue: Run {
        var value = Run(
            id: run.run, sessionID: run.session, startedAt: startedAt ?? runRequestedAt,
            workingDirectory: workingDirectory, size: runSize)
        value.lifecycle = lifecycle
        value.leader = lifecycle.leader
        value.endedAt = endedAt
        value.providerSessionRef = providerSessionRef
        value.resumed = resumed
        value.recording = recording
        return value
    }

    /// A new event of the session with the next sequence number.
    func makeEvent(
        _ kind: SessionEvent.Kind, id: SessionEventID, at date: Date, source: EventSource = .runtime,
        confidence: Confidence = .confirmed, metadata: [String: String] = [:], runID: RunID? = nil
    ) -> SessionEvent {
        defer { nextSequence += 1 }
        return SessionEvent(
            id: id, sessionID: session.id, runID: runID ?? run.run, sequence: nextSequence, kind: kind,
            occurredAt: date, receivedAt: date, source: source, confidence: confidence, metadata: metadata)
    }

    /// A title the program set (OSC 0 / 2). The progress mark CLIs animate
    /// in front of it is dropped (`TerminalTitle`), so a spinner alone changes
    /// nothing; real changes reach the session at most every `titleInterval`,
    /// the latest one last.
    func observeTerminalTitle(_ title: String) {
        let suggestion = TerminalTitle.suggestion(from: title)
        guard suggestion != (pendingTitle ?? appliedTitle) else { return }
        if let applied = titleAppliedAt, titleClock() - applied < Self.titleInterval {
            pendingTitle = suggestion
            guard titleTask == nil else { return }
            titleTask = Task { [weak self] in
                try? await Task.sleep(until: applied.advanced(by: Self.titleInterval), clock: .continuous)
                // A newer title was applied directly in the meantime.
                guard !Task.isCancelled else { return }
                self?.applyPendingTitle()
            }
            return
        }
        applyTitle(suggestion)
    }

    private func applyPendingTitle() {
        titleTask = nil
        guard let pending = pendingTitle else { return }
        pendingTitle = nil
        if pending != appliedTitle { applyTitle(pending) }
    }

    /// Applies the newest title; an older one still waiting is dropped, so
    /// it can never follow this one.
    private func applyTitle(_ suggestion: String) {
        pendingTitle = nil
        titleTask?.cancel()
        titleTask = nil
        appliedTitleCount += 1
        appliedTitle = suggestion
        titleAppliedAt = titleClock()
        session.observeTerminalTitle(suggestion)
    }

    // MARK: Agent status

    var agentStatus: AgentStatus { session.agentStatus }

    /// Applies an adapter's observation of this session's run and keeps the
    /// event. Only the status machine decides what it changes. That the
    /// observation belongs to this run is checked before: a hook message by
    /// its run (`AppModel.receiveHook`), a terminal signal by its terminal.
    /// Returns the event too (nil for a duplicate or another run's).
    ///
    /// The event also carries the state it reported and, since phase 08,
    /// what it means for the run's task (`TaskRules`): a stale report is
    /// marked; a start and an end of a task get the task metadata, the end
    /// with its length on the monotonic clock. Tasks have their own order
    /// (`TaskTracker`): a hook's start that is stale for the status, because
    /// the terminal's status was read after the hook was sent and before it
    /// arrived, still starts the task the hook confirmed.
    func applyAgent(
        _ observation: AgentObservation, messageID: UUID?, received: Timestamp, eventID: SessionEventID
    ) -> (outcome: AgentStatusMachine.Outcome, event: SessionEvent?) {
        let receivedAt = received.wall
        let outcome = agentMachine.apply(observation, of: run, messageID: messageID, receivedAt: receivedAt)
        switch outcome {
        case .otherRun, .duplicate: return (outcome, nil)
        case .changed: session.agentStatus = agentMachine.status
        case .unchanged, .stale: break
        }
        var metadata = observation.metadata
        if let state = observation.state { metadata[TaskRules.Key.state] = state.rawValue }
        if let detail = observation.detail { metadata[TaskRules.Key.detail] = detail.rawValue }
        let occurredAt = observation.occurredAt ?? receivedAt
        if case .stale = outcome { metadata[TaskRules.Key.ignored] = "stale" }
        let signal = TaskRules.signal(
            kind: observation.kind, source: observation.source, confidence: observation.confidence,
            state: observation.state, detail: observation.detail, metadata: observation.metadata)
        // Only a task signal touches the tracker: views that show the task
        // are not redrawn for every report of a busy agent. Once the run
        // ended, the status machine says stale and the run's end ended the task.
        if signal != .none, !agentMachine.hasEnded {
            metadata.merge(
                task.apply(
                    signal, run: run.run, sequence: nextSequence, occurredAt: occurredAt,
                    source: observation.source, at: received)
            ) { _, task in task }
        }
        let event = SessionEvent(
            id: eventID, sessionID: session.id, runID: run.run, sequence: nextSequence, kind: observation.kind,
            occurredAt: occurredAt, receivedAt: receivedAt, source: observation.source,
            confidence: observation.confidence, metadata: metadata)
        nextSequence += 1
        agentEvents.append(event)
        if agentEvents.count > Self.keptAgentEvents { agentEvents.removeFirst() }
        if case .changed = outcome { lastAgentEvent = event }
        return (outcome, event)
    }

    /// The agent reported its own session reference (phase 05: Claude after
    /// `/clear`, Codex after `/new`). Returns whether it changed and the
    /// reference it replaced.
    ///
    /// The newest is the one the agent named last by its own clock
    /// (`occurredAt`), whether or not the report changed the status: Claude
    /// Code's terminal status after `/clear` can be read after the new
    /// session's hook was sent and before it arrived, which makes the hook
    /// stale for the status but not for the reference (found in phase 08 with
    /// Claude Code 2.1.304). The order is the run's own and copes with a
    /// clock set back (`ReportOrder`); a new run starts it again.
    func adoptProviderSession(
        _ reference: ProviderSessionRef, reportedAt occurredAt: Date? = nil, receivedAt: Date
    ) -> (changed: Bool, previous: ProviderSessionRef?) {
        let previous = providerSessionRef
        if occurredAt != nil, !referenceOrder.acceptIfNewest(occurredAt: occurredAt, receivedAt: receivedAt) {
            return (false, previous)
        }
        guard previous != reference else { return (false, previous) }
        providerSessionRef = reference
        return (true, previous)
    }

    /// The run's process ended at `time`: the metadata of its end event,
    /// the process's length and an open task's end, both on the monotonic
    /// clock (phase 08). An open task ends with the run.
    func runEndMetadata(at time: Timestamp) -> [String: String] {
        var metadata = task.runEnded(at: time)
        if let startedMonotonic {
            metadata[TaskRules.Key.runMilliseconds] =
                "\(time.monotonic.duration(since: startedMonotonic).wholeMilliseconds)"
        }
        return metadata
    }

    /// How long the current run's process ran, measured in this launch.
    var runLength: Duration? {
        guard let startedMonotonic, let endedMonotonic else { return nil }
        return endedMonotonic.duration(since: startedMonotonic)
    }

    /// The current run resumed a conversation and ended with an error
    /// within `RunSpan.failedResumeWindow`, before its agent sent a hook
    /// event: the CLI did not take the conversation (08.6). The same rule
    /// as the timeline's (`RunSpan.isFailedResume`), on this launch's facts.
    var isFailedResume: Bool {
        // Claude Code 2.1.304 sends `SessionEnd` when it refuses the
        // conversation: only another hook says the agent started its session.
        guard resumed != nil, !isLive,
            !agentEvents.contains(where: { $0.source == .providerHook && $0.metadata["event"] != "SessionEnd" })
        else { return false }
        if lifecycle.state == .failed { return true }
        guard lifecycle.state == .exited, let code = lifecycle.exitCode, code != 0, let runLength else { return false }
        return runLength <= RunSpan.failedResumeWindow
    }

    /// Nil when the status did not change; else the event for the log.
    func backgroundWorkWentSilent(at time: Date, eventID: SessionEventID) -> SessionEvent? {
        guard case .changed = agentMachine.backgroundWorkWentSilent(at: time) else { return nil }
        session.agentStatus = agentMachine.status
        let event = makeEvent(
            .agentStateReported, id: eventID, at: time, confidence: .unknown,
            metadata: [TaskRules.Key.state: AgentState.unknown.rawValue])
        agentEvents.append(event)
        if agentEvents.count > Self.keptAgentEvents { agentEvents.removeFirst() }
        lastAgentEvent = event
        return event
    }

    /// The run ended: the agent is gone, its status is unknown.
    func agentRunEnded(at time: Date) -> AgentStatusMachine.Outcome {
        let outcome = agentMachine.runEnded(at: time)
        if case .changed = outcome { session.agentStatus = agentMachine.status }
        return outcome
    }

    /// The agent's state in words, as tabs, rows and the pane header show it;
    /// nil when there is nothing to say (a shell, a run that ended).
    var agentDescription: String? {
        let status = agentStatus
        switch status.state {
        case .unknown:
            guard provider != .shell, lifecycle.state.isLive, !isResolving else { return nil }
            switch hooks {
            case .off: return "status unknown (hooks off)"
            case .unavailable: return "status unknown (no hooks)"
            case .none, .attached: return "status unknown"
            }
        case .idle: return status.detail == .interrupted ? "interrupted" : "ready"
        case .working: return status.detail == .background ? "working in the background" : "working"
        case .waitingForInput:
            switch status.detail {
            case .permission: return "waiting for permission"
            case .question: return "waiting for an answer"
            default: return "waiting for input"
            }
        case .taskCompleted: return "task finished"
        case .error: return "turn failed"
        }
    }

    /// The agent's state and the process's, as one line: "waiting for
    /// permission · running · pid 123".
    var statusLine: String {
        [agentDescription, stateDescription].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Task time (phase 08)

    /// Whether the run has a task open that the header and the status bar
    /// count: its start was confirmed by a hook and the run is alive.
    var hasOpenTask: Bool {
        guard lifecycle.state.isLive, let open = task.open else { return false }
        return open.runID == run.run
    }

    /// The agent's state with the task's time: "working · 3m 12s" while a
    /// confirmed task is open (counted on the monotonic clock at `now`),
    /// "task finished · took 3m 12s" after it ended. Without a confirmed
    /// start there is no time at all, never a zero.
    func agentDescription(withTaskTimeAt now: MonotonicInstant) -> String? {
        guard let agent = agentDescription else { return nil }
        if hasOpenTask, let elapsed = task.elapsed(at: now) {
            return "\(agent) · \(DurationText.text(elapsed))"
        }
        if let finished = task.lastFinished, lifecycle.state.isLive,
            [.taskCompleted, .error, .idle].contains(agentStatus.state)
        {
            return "\(agent) · took \(DurationText.text(finished.duration))"
        }
        return agent
    }

    /// Where the task time comes from, or why there is none.
    func taskTimeHelp(format: ActivityTimeFormat) -> String {
        if hasOpenTask, let open = task.open {
            return "Task started \(format.exact(open.startedAt)) (\(open.source.displayName), confirmed). "
                + "The time is counted on the Mac's monotonic clock, so a change of the clock does not move it."
        }
        if let finished = task.lastFinished, lifecycle.state.isLive {
            return "The last task took \(DurationText.text(finished.duration)), measured on the monotonic clock; "
                + "it ended \(format.exact(finished.endedAt))."
        }
        switch agentStatus.state {
        case .working, .waitingForInput:
            return "No task time: no hook confirmed the start of this work"
                + (hooks == .attached ? "." : " (the run has no hooks; terminal signals do not start a task).")
        default:
            return agentStatus.source.map { "From the \(Self.sourceDescription($0))" } ?? "No agent event yet"
        }
    }

    /// The agent's state in at most two short words, for narrow columns:
    /// "needs permission", "finished".
    var agentShortDescription: String? {
        switch agentStatus.state {
        case .waitingForInput:
            switch agentStatus.detail {
            case .permission: return "needs permission"
            case .question: return "needs an answer"
            default: return "needs input"
            }
        case .taskCompleted: return "finished"
        default: return agentDescription
        }
    }

    /// The status's evidence in words: "hook" or "terminal signal".
    var agentSourceDescription: String? {
        agentStatus.source.map(Self.sourceDescription)
    }

    static func sourceDescription(_ source: EventSource) -> String {
        switch source {
        case .providerHook: return "hook"
        case .terminalSignal: return "terminal signal"
        case .runtime: return "process"
        case .providerStructuredEvent: return "provider event"
        case .user: return "you"
        case .heuristic: return "guess"
        }
    }

    /// What the dot of a tab, a row and the pane header shows
    /// (`DESIGN-SYSTEM.md`, "Session states").
    var indicator: SessionIndicator {
        switch processStatus {
        case .failed: return .launchFailed
        case .ended, .notStarted, .unknown: return .ended
        case .starting: return .running
        case .running: break
        }
        switch agentStatus.state {
        case .unknown: return .running
        case .idle: return .idle
        case .working: return .working
        case .waitingForInput: return .waiting
        case .taskCompleted: return .finished
        case .error: return .turnFailed
        }
    }

    /// The run printed its last output at `date` (from its recorder).
    func noteOutput(at date: Date) {
        session.lastOutputAt = date
        liveLastOutputAt = date
    }

    /// The recorder reported output up to `date` (phase 08). Returns the
    /// bytes printed since the last report when an output report is due:
    /// the run's first output, then at most one a minute, so a busy agent
    /// adds about 60 rows an hour.
    func observeOutput(at date: Date, recordedBytes: Int64) -> Int64? {
        guard liveLastOutputAt != date else { return nil }
        liveLastOutputAt = date
        if let last = lastOutputReport, date.timeIntervalSince(last.date) < Self.outputReportInterval,
            date >= last.date
        {
            return nil
        }
        let printed = recordedBytes - (lastOutputReport?.recordedBytes ?? 0)
        lastOutputReport = (date, recordedBytes)
        // The saved `lastOutputAt` is not touched here: a change of `session`
        // redraws every view of the session (its tab included) and writes
        // its row. The log has the report; the run's end saves the exact time.
        return max(printed, 0)
    }

    /// The user pressed Return in the run's terminal at `date` (phase 08).
    /// It is logged and saved at most once a second: a change of `session`
    /// redraws every view of the session and writes its row, so the saved
    /// last input can be up to a second older than the last Return. What
    /// was typed is never seen here, only that Return was pressed.
    func observeInput(at date: Date) -> Bool {
        if let last = lastInputReport, abs(date.timeIntervalSince(last)) < Self.inputReportInterval { return false }
        lastInputReport = date
        session.lastInteractionAt = date
        return true
    }

    /// A manual name; terminal titles no longer replace it. A blank name is ignored.
    func rename(to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        session.rename(to: trimmed)
    }

    /// Tab (visible), closed tab (hidden) or archived. Independent of the process.
    var visibility: SessionPresentation.Visibility { session.presentation.visibility }

    func setVisibility(_ visibility: SessionPresentation.Visibility, at date: Date) {
        session.presentation.visibility = visibility
        session.archivedAt = visibility == .archived ? (session.archivedAt ?? date) : nil
    }

    var hasTab: Bool { visibility == .visible }

    /// What the process is doing, in words. Only process facts: the agent's
    /// own state (working, waiting) is unknown until phase 04 (02.12).
    var stateDescription: String {
        if isResolving { return "starting…" }
        if launchWasCancelled { return "stopped before it started" }
        if let problem { return "failed: \(problem)" }
        guard leftoverProcesses > 0 else { return processDescription }
        let processes = leftoverProcesses == 1 ? "1 process" : "\(leftoverProcesses) processes"
        return "\(processDescription) · \(processes) it started still running"
    }

    private var processDescription: String {
        Self.describe(lifecycle, lostAtRestart: wasLostAtRestart)
    }

    /// A run's process in words, for this session's run or a saved one.
    static func describe(_ lifecycle: RunLifecycle, lostAtRestart: Bool) -> String {
        switch lifecycle.state {
        case .notStarted:
            return "not started"
        case .starting:
            return "starting…"
        case .running:
            return lifecycle.leader.map { "running · pid \($0.pid)" } ?? "running"
        case .exited:
            return "exited with code \(lifecycle.exitCode ?? -1)"
        case .interrupted:
            let signal = lifecycle.terminationSignal.map(signalName) ?? "a signal"
            return lifecycle.stopWasRequested ? "stopped (\(signal))" : "ended by \(signal)"
        case .failed:
            return "failed to start: \(lifecycle.failureReason ?? "unknown reason")"
        case .unknown:
            return lostAtRestart ? "interrupted: the app ended while it ran" : "ended, how is unknown"
        }
    }

    /// Something of the session may still run: Stop is offered instead of
    /// Archive and Delete.
    var isLive: Bool { isResolving || lifecycle.state.isLive || leftoverProcesses > 0 }

    /// The current run started and ended (or was lost): its output is read-only.
    var hasEndedRun: Bool {
        !isLive && (lifecycle.state.isFinal || lifecycle.state == .unknown)
    }

    /// The short state of a tab, a popup row and a project (03.11). Runtime
    /// facts only; agent statuses come in phase 04.
    var processStatus: ProcessStatus {
        if isResolving { return .starting }
        if launchWasCancelled { return .ended }
        // The launch failed before or at the start: no run, or a failed one.
        if problem != nil { return .failed }
        switch lifecycle.state {
        case .notStarted: return .notStarted
        case .starting: return .starting
        case .running: return .running
        case .exited, .interrupted: return leftoverProcesses > 0 ? .running : .ended
        case .failed: return .failed
        case .unknown: return .unknown
        }
    }

    /// The latest thing the runtime or the agent reported, with what it
    /// was: the label names the event, so the start of a wait is not taken
    /// for the agent's last work (`UX.md`, "Time and context").
    var lastActivity: (label: String, date: Date) {
        if let endedAt { return ("Ended", endedAt) }
        let status = agentStatus
        if let since = status.since, status.source != .runtime, since >= (startedAt ?? .distantPast) {
            switch status.state {
            case .working: return ("Working since", since)
            case .waitingForInput: return ("Waiting since", since)
            case .taskCompleted: return ("Finished", since)
            case .error: return ("Failed", since)
            case .idle: return ("Ready since", since)
            case .unknown: break
            }
        }
        if let startedAt { return ("Started", startedAt) }
        return ("Created", session.createdAt)
    }

    static func signalName(_ signal: Int32) -> String {
        let names: [Int32: String] = [
            SIGHUP: "SIGHUP", SIGINT: "SIGINT", SIGQUIT: "SIGQUIT", SIGKILL: "SIGKILL", SIGTERM: "SIGTERM",
            SIGSEGV: "SIGSEGV", SIGABRT: "SIGABRT", SIGBUS: "SIGBUS", SIGPIPE: "SIGPIPE",
        ]
        return names[signal] ?? "signal \(signal)"
    }
}

/// The state a session's dot shows: the agent's own report while it has
/// one (filled), otherwise only the process (a ring). Phase 04 decided the
/// tokens (`DESIGN-SYSTEM.md`, "Session states").
enum SessionIndicator: String, CaseIterable {
    case working
    case waiting
    case finished
    case turnFailed
    case idle
    /// Starting, or running with no agent status (a shell, hooks off).
    case running
    case launchFailed
    /// Ended, never started, or lost.
    case ended

    /// Filled for an agent's report, a ring for process facts only.
    var isFilled: Bool {
        switch self {
        case .working, .waiting, .finished, .turnFailed, .idle: true
        case .running, .launchFailed, .ended: false
        }
    }
}

/// What a session's process is doing, in one word, for the tab, the popup and
/// the project sidebar.
enum ProcessStatus: String {
    case notStarted = "not started"
    case starting
    case running
    case ended
    case failed
    /// The app lost track of the process.
    case unknown
}
