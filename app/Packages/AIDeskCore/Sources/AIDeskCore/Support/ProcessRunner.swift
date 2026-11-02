import Darwin
import Foundation
import Synchronization

/// How a run of `ProcessRunner` ended and what it printed.
public struct ProcessRunResult: Sendable {
    public let termination: ProcessExitStatus
    /// What the program printed, as it printed it: a name in Git's
    /// configuration is bytes, not text (SEC-01).
    public let outputBytes: Data
    /// The same as text; bytes that are not UTF-8 become U+FFFD.
    public var output: String { String(decoding: outputBytes, as: UTF8.self) }
    public let errorOutput: String
    /// The program was killed because it ran longer than the timeout.
    public let timedOut: Bool
    /// The program's own process group; it equals the program's PID.
    public let processGroup: Int32
    /// The output was longer than the caller's `outputLimit`; `output` is its start.
    public var outputTruncated = false
}

public struct ProcessLaunchError: Error, CustomStringConvertible {
    /// The C call that failed: `posix_spawn` or one of its setup calls.
    public let call: String
    public let code: Int32

    public init(call: String, code: Int32) {
        self.call = call
        self.code = code
    }

    public var description: String { "\(call) failed: \(String(cString: strerror(code)))" }
}

/// The program could not be waited for, usually because something else in
/// the process reaped it. Its group was not signalled: the group ID may
/// already belong to another process.
public struct ProcessWaitError: Error, CustomStringConvertible {
    public let code: Int32

    public var description: String { "waiting for the program failed: \(String(cString: strerror(code)))" }
}

/// Runs a short program without a terminal and always cleans up after it:
/// the login shell probe of the launch profile (phase 02.3) and the fixtures
/// of the tests.
///
/// The program starts in its own process group. When it exits, or when the
/// timeout passes, every process still in that group is killed, so a program
/// that starts children cannot leak them. Only that group is signalled; the
/// runner never touches other processes.
///
/// The child gets exactly `environment` and three descriptors: stdin from
/// `/dev/null` (or a FIFO for `input`), stdout and stderr to temporary files
/// (`POSIX_SPAWN_CLOEXEC_DEFAULT` closes everything else, ADR-002). Files
/// instead of pipes mean the app opens no descriptor a concurrent PTY launch
/// could inherit, and a process that escaped the group cannot block the caller.
///
/// This is not the terminal runtime: programs here have no PTY.
public enum ProcessRunner {
    public static func run(
        _ executable: String, _ arguments: [String] = [], workingDirectory: String? = nil,
        environment: [String: String], timeout: Duration = .seconds(10), input: ProcessInput? = nil,
        outputLimit: Int? = nil
    ) async throws -> ProcessRunResult {
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: "aidesk-run-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: outputDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let outputPath = outputDirectory.appending(path: "stdout").path
        let errorPath = outputDirectory.appending(path: "stderr").path
        let stdin = try input.map { _ in try InputFIFO(in: outputDirectory) }
        defer { stdin?.close() }

        let pid = try spawn(
            executable, arguments, workingDirectory: workingDirectory, environment: environment,
            inputPath: stdin?.path ?? "/dev/null", outputPath: outputPath, errorPath: errorPath)
        let state = ReapState()
        let timer = Task {
            try? await Task.sleep(for: timeout)
            if !Task.isCancelled { state.killIfRunning(group: pid) }
        }
        defer { timer.cancel() }
        var watcher: Task<Void, Never>?
        if let stdin, let input {
            stdin.write(input.text)
            // Some servers end at the end of their input before they answer,
            // so the input stays open until the answer is there.
            watcher = Task {
                while !Task.isCancelled {
                    let soFar = readBytes(outputPath, limit: nil).bytes
                    if input.isComplete(String(decoding: soFar, as: UTF8.self)) {
                        stdin.close()
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
        }
        defer { watcher?.cancel() }
        let status = try await waitForExit(pid, state)

        let output = readBytes(outputPath, limit: outputLimit)
        var result = ProcessRunResult(
            termination: ProcessExitStatus(waitStatus: status),
            outputBytes: output.bytes,
            errorOutput: String(decoding: readBytes(errorPath, limit: 64 * 1024).bytes, as: UTF8.self),
            timedOut: state.timedOut,
            processGroup: pid)
        result.outputTruncated = output.truncated
        return result
    }

    private static func spawn(
        _ executable: String, _ arguments: [String], workingDirectory: String?, environment: [String: String],
        inputPath: String, outputPath: String, errorPath: String
    ) throws -> pid_t {
        // Every setup call is checked: a dropped chdir or open would start the
        // program in the wrong directory or without its output file.
        var actions: posix_spawn_file_actions_t?
        try check("posix_spawn_file_actions_init", posix_spawn_file_actions_init(&actions))
        defer { posix_spawn_file_actions_destroy(&actions) }
        try check(
            "posix_spawn_file_actions_addopen",
            posix_spawn_file_actions_addopen(&actions, 0, inputPath, O_RDONLY, 0))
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
        // The caller may block or ignore signals; the program must not inherit that.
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
    private static func check(_ call: String, _ result: Int32) throws(ProcessLaunchError) {
        guard result == 0 else { throw ProcessLaunchError(call: call, code: result) }
    }

    /// Waits for the program on a background thread, kills what it left in
    /// its group and reaps it. Returns the raw wait status.
    private static func waitForExit(_ pid: pid_t, _ state: ReapState) async throws -> Int32 {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {
                // Wait without reaping: while the exited program is a zombie,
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

    /// The file's bytes, or only its first `limit`: a caller with a limit (a
    /// large Git diff) never holds more than that in memory.
    private static func readBytes(_ path: String, limit: Int?) -> (bytes: Data, truncated: Bool) {
        guard let limit else { return (FileManager.default.contents(atPath: path) ?? Data(), false) }
        guard let handle = FileHandle(forReadingAtPath: path) else { return (Data(), false) }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: limit + 1)) ?? Data()
        return (data.prefix(limit), data.count > limit)
    }
}

/// Text for the program's standard input. The input stays open until the
/// output so far satisfies `isComplete` (or the timeout), then it closes, so
/// the program sees the end of its input.
public struct ProcessInput: Sendable {
    public let text: String
    public let isComplete: @Sendable (String) -> Bool

    public init(text: String, isComplete: @escaping @Sendable (String) -> Bool) {
        self.text = text
        self.isComplete = isComplete
    }
}

/// The program's stdin for `ProcessInput`: a FIFO in the runner's private
/// directory. The runner opens it read-write with close-on-exec in one call,
/// so its open never blocks and no other launch can inherit it (a pipe's
/// descriptors would be inheritable until marked); the program opens the read
/// end itself.
private final class InputFIFO: Sendable {
    let path: String
    private let descriptor: Mutex<Int32>

    init(in directory: URL) throws {
        path = directory.appending(path: "stdin").path
        guard mkfifo(path, 0o600) == 0 else { throw ProcessLaunchError(call: "mkfifo", code: errno) }
        let fd = open(path, O_RDWR | O_CLOEXEC)
        guard fd >= 0 else { throw ProcessLaunchError(call: "open", code: errno) }
        descriptor = Mutex(fd)
    }

    /// The text is small (a few requests); a FIFO buffers far more.
    func write(_ text: String) {
        descriptor.withLock { fd in
            guard fd >= 0 else { return }
            var bytes = Array(text.utf8)[...]
            while !bytes.isEmpty {
                let written = bytes.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
                if written < 0 {
                    if errno == EINTR { continue }
                    return
                }
                bytes = bytes.dropFirst(written)
            }
        }
    }

    func close() {
        descriptor.withLock { fd in
            guard fd >= 0 else { return }
            Darwin.close(fd)
            fd = -1
        }
    }
}

/// Makes the timeout kill and the final reap exclusive: once the program is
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

    func killGroupAndReap(_ pid: pid_t) -> Result<Int32, ProcessWaitError> {
        state.withLock { state in
            // Children the program left behind; the program itself is already a zombie.
            kill(-pid, SIGKILL)
            var status: Int32 = 0
            var result: pid_t
            repeat {
                result = waitpid(pid, &status, 0)
            } while result == -1 && errno == EINTR
            state.reaped = true
            return result == pid ? .success(status) : .failure(ProcessWaitError(code: errno))
        }
    }

    /// The program is gone from under the runner: from now on nothing is
    /// signalled, because its group ID may belong to another process.
    func giveUp(error code: Int32) -> Result<Int32, ProcessWaitError> {
        state.withLock { state in
            state.reaped = true
            return .failure(ProcessWaitError(code: code))
        }
    }
}
