import AIDeskCore
import Foundation
import Observation

/// A session as the window shows it: the domain session, its one run in this
/// build, and what is known about the run's process.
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
    }

    /// A session record without a run: it never starts by itself. Used for
    /// metadata-only test records; saved sessions of phase 05 look the same.
    init(record session: Session, run: RunIdentity, workingDirectory: String) {
        self.session = session
        self.run = run
        self.workingDirectory = workingDirectory
        isResolving = false
    }

    func observeTerminalTitle(_ title: String) {
        session.observeTerminalTitle(title)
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

    /// The latest thing the runtime reported, with what it was: the label
    /// names the event, so it is not taken for the agent's last work
    /// (`UX.md`, "Time and context").
    var lastActivity: (label: String, date: Date) {
        if let endedAt { return ("Ended", endedAt) }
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
