import AIDeskCore
import Foundation
import Observation

/// A session as the window shows it: the domain session, its one run in this
/// build, what is known about the run's process and what its agent reported
/// (phase 04).
///
/// A session belongs to one project and works in the project's directory.
/// Its tab can be closed (hidden) or archived without touching the process
/// (`UX.md`, "Closing, archiving, stopping"). Relaunching a session as a new
/// run and saving sessions between launches come in later phases (05, 08).
@MainActor
@Observable
final class SessionItem: Identifiable {
    private(set) var session: Session
    let run: RunIdentity
    let workingDirectory: String
    /// The runtime's lifecycle of `run`, copied right after the start and on
    /// each of its events.
    var lifecycle = RunLifecycle()
    /// Set while the launch profile is being resolved (the first one probes
    /// the login shell, about 1.5 s).
    var isResolving: Bool
    /// Stop was pressed while the launch was being resolved: it never starts.
    var launchWasCancelled = false
    /// Why the launch did not start, as shown to the user.
    var problem: String?
    var providerSessionRef: ProviderSessionRef?
    /// Processes of the run's tree still running after its leader ended.
    var leftoverProcesses = 0
    /// When the runtime reported the run's start and end (UTC; shown in the
    /// system time zone).
    var startedAt: Date?
    var endedAt: Date?
    /// Whether the run has the app's hooks (phase 04).
    var hooks: HookAttachment = .none
    /// The agent event that set the current status. Only a change replaces
    /// it: a busy agent repeats its state several times a second, and every
    /// view that shows this would be redrawn for each repeat.
    private(set) var lastAgentEvent: SessionEvent?

    /// The agent status of the run, from its hooks and terminal signals.
    @ObservationIgnored private var agentMachine: AgentStatusMachine
    /// The run's agent events in memory, newest last; phase 05 stores them.
    @ObservationIgnored private(set) var agentEvents: [SessionEvent] = []
    @ObservationIgnored private var nextSequence: Int64 = 1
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

    nonisolated var id: SessionID { run.session }
    var projectID: ProjectID { session.projectID }
    var title: String { session.title }
    var provider: SessionProvider { session.provider }

    /// A session whose run starts now: it shows "starting…" until the
    /// launch is resolved.
    init(session: Session, run: RunIdentity, workingDirectory: String) {
        self.session = session
        self.run = run
        self.workingDirectory = workingDirectory
        isResolving = true
        agentMachine = AgentStatusMachine(run: run)
    }

    /// A session record without a run: it never starts by itself. Used for
    /// metadata-only test records; saved sessions of phase 05 look the same.
    init(record session: Session, run: RunIdentity, workingDirectory: String) {
        self.session = session
        self.run = run
        self.workingDirectory = workingDirectory
        isResolving = false
        agentMachine = AgentStatusMachine(run: run)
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
    func applyAgent(
        _ observation: AgentObservation, messageID: UUID?, receivedAt: Date, eventID: SessionEventID
    ) -> AgentStatusMachine.Outcome {
        let outcome = agentMachine.apply(observation, of: run, messageID: messageID, receivedAt: receivedAt)
        switch outcome {
        case .otherRun, .duplicate: return outcome
        case .changed: session.agentStatus = agentMachine.status
        case .unchanged, .stale: break
        }
        let event = SessionEvent(
            id: eventID, sessionID: session.id, runID: run.run, sequence: nextSequence, kind: observation.kind,
            occurredAt: observation.occurredAt ?? receivedAt, receivedAt: receivedAt, source: observation.source,
            confidence: observation.confidence, metadata: observation.metadata)
        nextSequence += 1
        agentEvents.append(event)
        if agentEvents.count > Self.keptAgentEvents { agentEvents.removeFirst() }
        if case .changed = outcome { lastAgentEvent = event }
        return outcome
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
        case .working: return "working"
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
            let signal = lifecycle.terminationSignal.map(Self.signalName) ?? "a signal"
            return lifecycle.stopWasRequested ? "stopped (\(signal))" : "ended by \(signal)"
        case .failed:
            return "failed to start: \(lifecycle.failureReason ?? "unknown reason")"
        case .unknown:
            return "ended, how is unknown"
        }
    }

    /// Something of the session may still run: Stop is offered instead of
    /// Archive and Delete.
    var isLive: Bool { isResolving || lifecycle.state.isLive || leftoverProcesses > 0 }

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
