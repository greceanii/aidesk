import Darwin
import Foundation
import Synchronization

/// How a fixture run ended and what it printed.
public struct FixtureResult: Sendable {
    public enum Termination: Hashable, Sendable {
        case exited(Int32)
        case signaled(Int32)
    }

    public let termination: Termination
    public let output: String
    public let errorOutput: String
    /// The fixture was killed because it ran longer than the timeout.
    public let timedOut: Bool
    /// The fixture's own process group; it equals the fixture's PID.
    public let processGroup: Int32
}

public struct FixtureLaunchError: Error, CustomStringConvertible {
    /// The C call that failed: `posix_spawn` or one of its setup calls.
    public let call: String
    public let code: Int32

    public var description: String { "\(call) failed: \(String(cString: strerror(code)))" }
}

/// The fixture could not be waited for, usually because something else in
/// the test process reaped it. Its group was not signalled: the group ID may
/// already belong to another process.
public struct FixtureWaitError: Error, CustomStringConvertible {
    public let code: Int32

    public var description: String { "waiting for the fixture failed: \(String(cString: strerror(code)))" }
}

/// Runs a deterministic fixture program for a test and always cleans up after it.
///
/// The fixture starts in its own process group. When it exits, or when the
/// timeout passes, every process still in that group is killed, so a fixture
/// that starts children cannot leak them into the next test. Only that group
/// is signalled; the runner never touches other processes.
///
/// The child gets exactly `environment` and three descriptors: stdin from
/// `/dev/null`, stdout and stderr to temporary files
/// (`POSIX_SPAWN_CLOEXEC_DEFAULT` closes everything else). Files instead of
/// pipes mean a process that escaped the group cannot block the test.
///
/// This is a test tool, not the terminal runtime: fixtures here have no PTY.
public enum FixtureProcessRunner {
    /// The PATH of an app launched from Finder (phase 00, 00.11).
    public static let finderEnvironment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]

    public static func run(
        _ executable: String, _ arguments: [String] = [], workingDirectory: String? = nil,
        environment: [String: String] = finderEnvironment, timeout: Duration = .seconds(10)
    ) async throws -> FixtureResult {
        let outputDirectory = try FixturePaths.makeTemporaryDirectory(named: "output")
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let outputPath = outputDirectory.appending(path: "stdout").path
        let errorPath = outputDirectory.appending(path: "stderr").path

        let pid = try spawn(
            executable, arguments, workingDirectory: workingDirectory, environment: environment,
            outputPath: outputPath, errorPath: errorPath)
        let state = ReapState()
        let timer = Task {
            try? await Task.sleep(for: timeout)
            if !Task.isCancelled { state.killIfRunning(group: pid) }
        }
        defer { timer.cancel() }
        let status = try await waitForExit(pid, state)

        return FixtureResult(
            termination: decode(status),
            output: readText(outputPath),
            errorOutput: readText(errorPath),
            timedOut: state.timedOut,
            processGroup: pid)
    }

    private static func spawn(
        _ executable: String, _ arguments: [String], workingDirectory: String?, environment: [String: String],
        outputPath: String, errorPath: String
    ) throws -> pid_t {
        // Every setup call is checked: a dropped chdir or open would start the
        // fixture in the wrong directory or without its output file.
        var actions: posix_spawn_file_actions_t?
        try check("posix_spawn_file_actions_init", posix_spawn_file_actions_init(&actions))
        defer { posix_spawn_file_actions_destroy(&actions) }
        try check(
            "posix_spawn_file_actions_addopen",
            posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0))
        try check(
            "posix_spawn_file_actions_addopen",
            posix_spawn_file_actions_addopen(&actions, 1, outputPath, O_WRONLY | O_CREAT | O_TRUNC, 0o600))
        try check(
            "posix_spawn_file_actions_addopen",
            posix_spawn_file_actions_addopen(&actions, 2, errorPath, O_WRONLY | O_CREAT | O_TRUNC, 0o600))
        if let workingDirectory {
            try check(
                "posix_spawn_file_actions_addchdir_np",
                posix_spawn_file_actions_addchdir_np(&actions, workingDirectory))
        }

        var attributes: posix_spawnattr_t?
        try check("posix_spawnattr_init", posix_spawnattr_init(&attributes))
        defer { posix_spawnattr_destroy(&attributes) }
        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF
        try check("posix_spawnattr_setflags", posix_spawnattr_setflags(&attributes, Int16(flags)))
        // Group 0 means a new group whose ID is the child's PID.
        try check("posix_spawnattr_setpgroup", posix_spawnattr_setpgroup(&attributes, 0))
        // The test process may block or ignore signals; the fixture must not inherit that.
        var noSignals = sigset_t()
        sigemptyset(&noSignals)
        try check("posix_spawnattr_setsigmask", posix_spawnattr_setsigmask(&attributes, &noSignals))
        var defaultSignals = sigset_t()
        sigemptyset(&defaultSignals)
        for signal in [SIGHUP, SIGINT, SIGQUIT, SIGPIPE, SIGTERM] {
            sigaddset(&defaultSignals, signal)
        }
        try check("posix_spawnattr_setsigdefault", posix_spawnattr_setsigdefault(&attributes, &defaultSignals))

        let argv = ([executable] + arguments).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            for pointer in argv + envp { free(pointer) }
        }
        var pid: pid_t = 0
        try check("posix_spawn", posix_spawn(&pid, executable, &actions, &attributes, argv, envp))
        return pid
    }

    /// The posix_spawn family returns an error number instead of setting errno.
    private static func check(_ call: String, _ result: Int32) throws(FixtureLaunchError) {
        guard result == 0 else { throw FixtureLaunchError(call: call, code: result) }
    }

    /// Waits for the fixture on a background thread, kills what it left in
    /// its group and reaps it. Returns the raw wait status.
    private static func waitForExit(_ pid: pid_t, _ state: ReapState) async throws -> Int32 {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {
                // Wait without reaping: while the exited fixture is a zombie,
                // its PID, which is also the group ID, cannot be reused, so
                // the group kill cannot reach an unrelated process.
                var info = siginfo_t()
                var result: Int32
                repeat {
                    result = waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT)
                } while result == -1 && errno == EINTR
                continuation.resume(
                    with: result == 0 ? state.killGroupAndReap(pid) : state.giveUp(error: errno))
            }
        }
    }

    private static func decode(_ status: Int32) -> FixtureResult.Termination {
        // The C macros WIFEXITED / WEXITSTATUS / WTERMSIG are not available in Swift.
        let signal = status & 0x7F
        return signal == 0 ? .exited((status >> 8) & 0xFF) : .signaled(signal)
    }

    private static func readText(_ path: String) -> String {
        let data = FileManager.default.contents(atPath: path) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}

/// Makes the timeout kill and the final reap exclusive: once the fixture is
/// reaped, its group ID may belong to someone else and must not be signalled.
private final class ReapState: Sendable {
    private struct State {
        var reaped = false
        var timedOut = false
    }

    private let state = Mutex(State())

    var timedOut: Bool { state.withLock { $0.timedOut } }

    func killIfRunning(group: pid_t) {
        state.withLock { state in
            guard !state.reaped else { return }
            state.timedOut = true
            kill(-group, SIGKILL)
        }
    }

    func killGroupAndReap(_ pid: pid_t) -> Result<Int32, FixtureWaitError> {
        state.withLock { state in
            // Children the fixture left behind; the fixture itself is already a zombie.
            kill(-pid, SIGKILL)
            var status: Int32 = 0
            var result: pid_t
            repeat {
                result = waitpid(pid, &status, 0)
            } while result == -1 && errno == EINTR
            state.reaped = true
            return result == pid ? .success(status) : .failure(FixtureWaitError(code: errno))
        }
    }

    /// The fixture is gone from under the runner: from now on nothing is
    /// signalled, because its group ID may belong to another process.
    func giveUp(error code: Int32) -> Result<Int32, FixtureWaitError> {
        state.withLock { state in
            state.reaped = true
            return .failure(FixtureWaitError(code: code))
        }
    }
}
