import Foundation

// aidesk-hook: the hook command of AIDesk sessions (ADR-005, phase 04.3).
//
// A CLI runs it as `"$AIDESK_HOOK" <provider> <Event>` with the hook's JSON
// on stdin. It reads that JSON, keeps only the short fields that name what
// happened (never the prompt, the reply or a tool's input), adds the run's
// IDs from its environment and sends one line to the app's unix socket
// (`AIDESK_EVENTS_SOCKET`). The line format is `HookMessage` in AIDeskCore;
// the app's tests run this program against it. The fields it keeps and the
// socket address come from `HookWire.swift` of AIDeskCore, compiled into this
// target too.
//
// It never writes to stdout or stderr (a CLI may read hook output as
// instructions or context) and always exits with 0 within two seconds, so a
// closed app or a full socket cannot change or hold up what the CLI does.
//
// `claude StatusLine` (phase 16, F12) is Claude Code's status-line command, not
// a hook: it reports `rate_limits` and then runs the user's own status line with
// the same input, whose output and exit code are the status line's. A Codex
// hook adds the limits from the end of its session file. Only those numbers
// are read from either.

/// The most of the hook's JSON read; the fields kept are at its start.
let maximumInputBytes = 8 * 1024 * 1024

/// The most of a Codex session file read: its last report is near the end.
let maximumRolloutBytes = 512 * 1024
/// How long the user's status line may run.
let statusLineSeconds: UInt32 = 10

/// The user's status line while it runs: the leader of its process group.
nonisolated(unsafe) var statusLine: pid_t = 0

let arguments = CommandLine.arguments
let isStatusLine = arguments.count == 3 && arguments[1] == "claude" && arguments[2] == HookWire.statusLineEvent

// Whatever happens, the CLI waits at most two seconds for this hook. A status
// line replaced by a newer one is ended with SIGTERM, and its command with it.
let stop: @convention(c) (Int32) -> Void = { _ in
    if statusLine > 0 { kill(-statusLine, SIGTERM) }
    _exit(0)
}
signal(SIGALRM, stop)
signal(SIGTERM, stop)
alarm(isStatusLine ? statusLineSeconds : 2)
// A closed socket must not end the hook with a signal.
signal(SIGPIPE, SIG_IGN)

/// Reads stdin to its end, so the CLI never writes into a closed pipe, but
/// keeps at most `limit` bytes.
func readInput(limit: Int) -> Data {
    var kept = Data()
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    while true {
        let count = read(STDIN_FILENO, &buffer, buffer.count)
        if count < 0, errno == EINTR { continue }
        if count <= 0 { break }
        if kept.count < limit { kept.append(contentsOf: buffer[0..<min(count, limit - kept.count)]) }
    }
    return kept
}

/// The allowed fields of the hook's JSON, as short strings.
func summary(of input: Data) -> [String: String] {
    guard let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any] else { return [:] }
    var fields: [String: String] = [:]
    for (key, value) in object where HookWire.payloadFields.contains(key) {
        let text: String
        switch value {
        case let string as String: text = string
        case let number as NSNumber: text = number.stringValue
        // How many, never what: a list of tasks names their commands.
        case let list as [Any]: text = String(HookWire.count(of: list, in: key))
        default: continue
        }
        fields[key] = String(text.prefix(HookWire.maximumFieldLength))
    }
    return fields
}

func send(_ line: Data, to path: String) {
    let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else { return }
    defer { close(descriptor) }
    var noSigPipe: Int32 = 1
    setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
    guard var address = HookWire.socketAddress(path) else { return }
    let connected = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connected == 0 else { return }
    var message = line
    message.append(0x0A)
    _ = message.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
}

/// What the hook adds about the limits, if anything.
func usage(from input: Data, event: String) -> [String: String] {
    if isStatusLine { return HookWire.claudeUsage(statusLineInput: input) }
    guard arguments[1] == "codex", ["UserPromptSubmit", "PostToolUse", "Stop"].contains(event),
        let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
        let path = object["transcript_path"] as? String, path.hasSuffix(".jsonl"),
        let tail = HookWire.tail(ofFile: path, limit: maximumRolloutBytes)
    else { return [:] }
    return HookWire.codexUsage(rolloutTail: tail)
}

/// Runs `command` as the CLI would, with `input` on stdin and this program's
/// stdout and stderr, and returns its exit code. In its own process group, so
/// that ending it ends what it started; signals as a child of the CLI has them.
func runStatusLine(_ command: String, input: Data) -> Int32 {
    var ends: [Int32] = [0, 0]
    guard pipe(&ends) == 0 else { return 0 }
    _ = fcntl(ends[1], F_SETFD, FD_CLOEXEC)
    var actions: posix_spawn_file_actions_t?
    posix_spawn_file_actions_init(&actions)
    defer { posix_spawn_file_actions_destroy(&actions) }
    posix_spawn_file_actions_adddup2(&actions, ends[0], STDIN_FILENO)
    var attributes: posix_spawnattr_t?
    posix_spawnattr_init(&attributes)
    defer { posix_spawnattr_destroy(&attributes) }
    var defaults = sigset_t()
    sigemptyset(&defaults)
    for number in [SIGPIPE, SIGALRM, SIGTERM] { sigaddset(&defaults, number) }
    posix_spawnattr_setsigdefault(&attributes, &defaults)
    posix_spawnattr_setpgroup(&attributes, 0)
    // `stop` must not run between the spawn and `statusLine`, or the command
    // would outlive this program. The child gets the mask this program had.
    var ending = sigset_t()
    sigemptyset(&ending)
    sigaddset(&ending, SIGALRM)
    sigaddset(&ending, SIGTERM)
    var mask = sigset_t()
    sigprocmask(SIG_BLOCK, &ending, &mask)
    posix_spawnattr_setsigmask(&attributes, &mask)
    posix_spawnattr_setflags(
        &attributes, Int16(POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK))
    var child: pid_t = 0
    let shell = ["/bin/sh", "-c", command]
    var argv: [UnsafeMutablePointer<CChar>?] = shell.map { strdup($0) } + [nil]
    defer {
        for argument in argv { free(argument) }
    }
    let spawned = posix_spawn(&child, "/bin/sh", &actions, &attributes, &argv, environ)
    close(ends[0])
    if spawned == 0 { statusLine = child }
    sigprocmask(SIG_SETMASK, &mask, nil)
    guard spawned == 0 else {
        close(ends[1])
        return 0
    }
    // A blocked write ends with the child or with the alarm.
    input.withUnsafeBytes { raw in
        var offset = 0
        while offset < raw.count {
            let count = write(ends[1], raw.baseAddress?.advanced(by: offset), raw.count - offset)
            if count < 0, errno == EINTR { continue }
            if count <= 0 { break }
            offset += count
        }
    }
    close(ends[1])
    var status: Int32 = 0
    while waitpid(child, &status, 0) < 0, errno == EINTR {}
    statusLine = 0
    let signalled = status & 0x7F
    return signalled == 0 ? (status >> 8) & 0xFF : 128 + signalled
}

let input = readInput(limit: maximumInputBytes)
let environment = ProcessInfo.processInfo.environment
if arguments.count == 3, let socketPath = environment["AIDESK_EVENTS_SOCKET"],
    let session = environment["AIDESK_SESSION_ID"], let run = environment["AIDESK_RUN_ID"]
{
    let limits = usage(from: input, event: arguments[2])
    // A status line says nothing to the app until it has the limits.
    if !isStatusLine || !limits.isEmpty {
        let envelope: [String: Any] = [
            "v": 1, "id": UUID().uuidString, "session": session, "run": run, "provider": arguments[1],
            "event": arguments[2], "sentAt": Date().timeIntervalSince1970,
            "fields": summary(of: input).merging(limits) { _, new in new },
        ]
        if let line = try? JSONSerialization.data(withJSONObject: envelope) {
            send(line, to: socketPath)
        }
    }
}
if isStatusLine, let command = environment[HookWire.userStatusLineVariable], !command.isEmpty {
    exit(runStatusLine(command, input: input))
}
exit(0)
