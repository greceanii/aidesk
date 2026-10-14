/// A process named by its PID and its start time.
///
/// A PID alone does not prove that a process is still the one the app
/// started: PIDs are reused. The start time (from the kernel's process
/// table) tells a reused PID apart (`ARCHITECTURE.md`, "Processes and Quit").
public struct ProcessIdentity: Hashable, Sendable, Codable {
    public let pid: Int32
    /// Microseconds since 1970 when the kernel started the process.
    public let startTimeMicroseconds: Int64

    public init(pid: Int32, startTimeMicroseconds: Int64) {
        self.pid = pid
        self.startTimeMicroseconds = startTimeMicroseconds
    }
}

/// The size of a terminal grid in character cells.
public struct TerminalSize: Hashable, Sendable, Codable {
    public let columns: Int
    public let rows: Int

    public init(columns: Int, rows: Int) {
        self.columns = columns
        self.rows = rows
    }
}
