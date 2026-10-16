import Foundation

/// One launch of a session's program.
///
/// A run is never restarted: a relaunch or a provider resume is a new run of
/// the same session. The view appearing again does not create a run (02.8).
public struct Run: Identifiable, Hashable, Sendable, Codable {
    public let id: RunID
    public let sessionID: SessionID
    public let startedAt: Date
    public var lifecycle: RunLifecycle
    public var endedAt: Date?
    /// The leader process, checked by PID and start time (PID reuse).
    public var leader: ProcessIdentity?
    public var workingDirectory: String
    public var size: TerminalSize
    public var cliVersion: String?
    /// The agent's session reference this run worked in (phase 05): the
    /// launch's or the one it resumed, then the newest its hooks reported.
    public var providerSessionRef: ProviderSessionRef?
    /// The run continued an earlier agent conversation (provider resume).
    public var resumed: ProviderSessionRef?
    /// The terminal recording of the run's output (phase 05).
    public var recording: RunRecording

    public init(
        id: RunID, sessionID: SessionID, startedAt: Date, workingDirectory: String, size: TerminalSize
    ) {
        self.id = id
        self.sessionID = sessionID
        self.startedAt = startedAt
        self.lifecycle = RunLifecycle()
        self.workingDirectory = workingDirectory
        self.size = size
        self.recording = RunRecording()
    }

    public var identity: RunIdentity { RunIdentity(session: sessionID, run: id) }
}
