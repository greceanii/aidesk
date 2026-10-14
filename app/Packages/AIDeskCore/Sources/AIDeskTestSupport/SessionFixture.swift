import AIDeskCore
import Darwin
import Foundation

/// A fixture started as the leader of a new session, the way `forkpty` starts
/// a run, so process tree tests see the same session and groups as the
/// runtime does. Its output goes to a file the test reads.
///
/// The test owns it: `cleanUp()` kills whatever is left of its session and
/// reaps the leader. Nothing outside the fixture's session is touched.
public final class SessionFixture {
    public let pid: Int32
    public let identity: ProcessIdentity
    private let directory: URL
    private let outputPath: String
    /// When the leader was reaped (wall clock, microseconds), or nil.
    private var reapedAt: Int64?
    private var cleanedUp = false

    public init(
        _ executable: String, _ arguments: [String] = [],
        environment: [String: String] = FixtureProcessRunner.finderEnvironment
    ) throws {
        directory = try FixturePaths.makeTemporaryDirectory(named: "session")
        outputPath = directory.appending(path: "output").path
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 1, outputPath, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
        posix_spawn_file_actions_adddup2(&actions, 1, 2)
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        let flags = POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF
        posix_spawnattr_setflags(&attributes, Int16(flags))
        // The test runner ignores or blocks some signals (SIGTERM among them);
        // the fixture must get the defaults, as a PTY child does.
        var noSignals = sigset_t()
        sigemptyset(&noSignals)
        posix_spawnattr_setsigmask(&attributes, &noSignals)
        var allSignals = sigset_t()
        sigfillset(&allSignals)
        posix_spawnattr_setsigdefault(&attributes, &allSignals)
        let argv = ([executable] + arguments).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            for pointer in argv + envp { free(pointer) }
        }
        var pid: pid_t = 0
        let result = posix_spawn(&pid, executable, &actions, &attributes, argv, envp)
        guard result == 0 else {
            try? FileManager.default.removeItem(at: directory)
            throw ProcessLaunchError(call: "posix_spawn", code: result)
        }
        self.pid = pid
        guard let identity = ProcessInspector.identity(of: pid) else {
            // A throwing initializer never reaches deinit: clean up here.
            kill(pid, SIGKILL)
            var status: Int32 = 0
            waitpid(pid, &status, 0)
            try? FileManager.default.removeItem(at: directory)
            throw ProcessLaunchError(call: "proc_pidinfo", code: ESRCH)
        }
        self.identity = identity
    }

    deinit {
        cleanUp()
    }

    public var output: String {
        String(decoding: FileManager.default.contents(atPath: outputPath) ?? Data(), as: UTF8.self)
    }

    /// Waits until the output has a line equal to `line`.
    public func waitForLine(_ line: String, timeout: Duration = .seconds(10)) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while ContinuousClock.now < deadline {
            if output.split(separator: "\n").contains(where: { $0 == line }) { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    /// The PID printed on the line `<label> <pid>`.
    public func printedPID(_ label: String) -> Int32? {
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ")
            if parts.count == 2, parts[0] == label { return Int32(parts[1]) }
        }
        return nil
    }

    /// Reaps the leader if it exited; returns its raw wait status.
    public func reapIfExited() -> Int32? {
        guard reapedAt == nil else { return nil }
        var status: Int32 = 0
        guard waitpid(pid, &status, WNOHANG) == pid else { return nil }
        reapedAt = Self.now()
        return status
    }

    /// Kills every process left in the fixture's session and reaps the leader;
    /// it runs once, so the test's own call and deinit do not both sweep.
    ///
    /// While the leader or a member of its session exists, the kernel does not
    /// give the leader's PID to another process. Once a test reaped the leader
    /// and the session emptied, the PID is free, and a new session with that
    /// ID (a new terminal tab's shell) would start after the reap: such
    /// processes are left alone.
    public func cleanUp() {
        guard !cleanedUp else { return }
        cleanedUp = true
        for record in ProcessInspector.allProcesses() where record.session == pid {
            if let reapedAt, record.identity.startTimeMicroseconds >= reapedAt { continue }
            kill(record.identity.pid, SIGKILL)
        }
        if reapedAt == nil {
            kill(pid, SIGKILL)
            var status: Int32 = 0
            waitpid(pid, &status, 0)
            reapedAt = Self.now()
        }
        try? FileManager.default.removeItem(at: directory)
    }

    /// The wall clock in the unit of `ProcessIdentity.startTimeMicroseconds`.
    private static func now() -> Int64 {
        var time = timeval()
        gettimeofday(&time, nil)
        return Int64(time.tv_sec) * 1_000_000 + Int64(time.tv_usec)
    }
}
