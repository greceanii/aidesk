import Darwin
import Dispatch

/// How a process ended, decoded from its wait status.
public enum ProcessExitStatus: Hashable, Sendable {
    case exited(code: Int32)
    case signaled(Int32)
    /// The status was lost: the process was reaped before it could be read.
    case unknown

    /// Decodes a raw `waitpid` status. The C macros `WIFEXITED`,
    /// `WEXITSTATUS` and `WTERMSIG` are not available in Swift.
    public init(waitStatus status: Int32) {
        let signal = status & 0x7F
        self = signal == 0 ? .exited(code: (status >> 8) & 0xFF) : .signaled(signal)
    }
}

/// Reports how child processes of the app ended (phase 02.12).
///
/// The terminal engine reaps a run's leader and reports only an exit code,
/// or nil for a signal. The kernel attaches the full wait status to the
/// process exit event (`NOTE_EXITSTATUS`) before the process is reaped, so a
/// kqueue watch learns the signal too, without racing the engine's reap.
///
/// One watcher serves all runs: one kqueue and one dispatch source, no
/// thread per run. Handlers run on the watcher's own serial queue.
public final class ProcessExitWatcher: Sendable {
    public typealias Handler = @Sendable (_ pid: Int32, _ status: ProcessExitStatus) -> Void

    private let queue = DispatchQueue(label: "dev.aidesk.process-exit-watcher")
    private let descriptor: Int32
    private let source: any DispatchSourceRead
    private let handler: Handler

    public init(handler: @escaping Handler) {
        self.handler = handler
        let descriptor = kqueue()
        // A kqueue is not inherited across fork, but every app descriptor is
        // close-on-exec all the same (ADR-002).
        if descriptor >= 0 {
            _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        }
        self.descriptor = descriptor
        source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler { [descriptor, handler] in
            Self.drain(descriptor, handler: handler)
        }
        source.setCancelHandler { [descriptor] in
            if descriptor >= 0 { close(descriptor) }
        }
        source.activate()
    }

    deinit {
        source.cancel()
    }

    /// Starts watching a child of this process. Call it before the child can
    /// be reaped: for a run, right after the launch, on the main actor, where
    /// the engine's own exit handling also runs.
    ///
    /// Returns false when the end of the process will not be reported: the
    /// kqueue could not be created or the kernel refused the watch of a live
    /// process (out of memory). The caller then has only its own report of
    /// the end, without the signal.
    @discardableResult
    public func watch(_ pid: Int32) -> Bool {
        var change = kevent(
            ident: UInt(pid), filter: Int16(EVFILT_PROC), flags: UInt16(EV_ADD | EV_ONESHOT),
            fflags: NOTE_EXIT | UInt32(NOTE_EXITSTATUS), data: 0, udata: nil)
        if descriptor >= 0, kevent(descriptor, &change, 1, nil, 0, nil) == 0 { return true }
        // A process that already exited cannot be watched, but its status
        // can still be read without reaping it. A failed watch of a live
        // process is not an exit.
        guard let status = Self.statusOfEndedChild(pid) else { return false }
        let handler = handler
        queue.async { handler(pid, status) }
        return true
    }

    private static func drain(_ descriptor: Int32, handler: Handler) {
        var events = Array(repeating: kevent(), count: 16)
        var timeout = timespec(tv_sec: 0, tv_nsec: 0)
        while true {
            let count = kevent(descriptor, nil, 0, &events, Int32(events.count), &timeout)
            guard count > 0 else { return }
            for event in events.prefix(Int(count)) where event.filter == Int16(EVFILT_PROC) {
                let pid = Int32(event.ident)
                if event.fflags & NOTE_EXIT != 0 {
                    handler(pid, ProcessExitStatus(waitStatus: Int32(truncatingIfNeeded: event.data)))
                }
            }
        }
    }

    /// How the child ended, or nil while it is still running. A child that
    /// was already reaped ended in an unknown way.
    private static func statusOfEndedChild(_ pid: Int32) -> ProcessExitStatus? {
        var info = siginfo_t()
        guard waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT | WNOHANG) == 0 else {
            return errno == ECHILD ? .unknown : nil
        }
        // WNOHANG with a running child succeeds and leaves si_pid zero.
        guard info.si_pid == pid else { return nil }
        switch info.si_code {
        case CLD_EXITED: return .exited(code: info.si_status)
        case CLD_KILLED, CLD_DUMPED: return .signaled(info.si_status)
        default: return .unknown
        }
    }
}
