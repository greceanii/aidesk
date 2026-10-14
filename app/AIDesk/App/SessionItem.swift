import AIDeskCore
import Foundation
import Observation

/// A session as the window shows it: the domain session, its one run in this
/// build, and what is known about the run's process.
///
/// Phase 02 has one run per session and no tabs; phase 03 brings tabs and
/// new runs of a session.
@MainActor
@Observable
final class SessionItem: Identifiable {
    private(set) var session: Session
    let run: RunIdentity
    let workingDirectory: String
    /// Mirrors the runtime's lifecycle events of `run`.
    var lifecycle = RunLifecycle()
    /// Set while the launch profile is being resolved (the first one probes
    /// the login shell, about 1.5 s).
    var isResolving = true
    /// Why the launch did not start, as shown to the user.
    var problem: String?
    var providerSessionRef: ProviderSessionRef?

    nonisolated var id: SessionID { run.session }

    init(session: Session, run: RunIdentity, workingDirectory: String) {
        self.session = session
        self.run = run
        self.workingDirectory = workingDirectory
    }

    func observeTerminalTitle(_ title: String) {
        session.observeTerminalTitle(title)
    }

    /// What the process is doing, in words. Only process facts: the agent's
    /// own state (working, waiting) is unknown until phase 04 (02.12).
    var stateDescription: String {
        if isResolving { return "starting…" }
        if let problem { return "failed: \(problem)" }
        switch lifecycle.state {
        case .notStarted, .starting:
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

    var isLive: Bool { isResolving || lifecycle.state.isLive }

    static func signalName(_ signal: Int32) -> String {
        let names: [Int32: String] = [
            SIGHUP: "SIGHUP", SIGINT: "SIGINT", SIGQUIT: "SIGQUIT", SIGKILL: "SIGKILL", SIGTERM: "SIGTERM",
            SIGSEGV: "SIGSEGV", SIGABRT: "SIGABRT", SIGBUS: "SIGBUS", SIGPIPE: "SIGPIPE",
        ]
        return names[signal] ?? "signal \(signal)"
    }
}
