import Foundation

// aidesk-hook: the hook command of AIDesk sessions (ADR-005, phase 04.3).
//
// A CLI runs it as `"$AIDESK_HOOK" <provider> <Event>` with the hook's JSON
// on stdin. It reads that JSON, keeps only the short fields that name what
// happened (never the prompt, the reply or a tool's input), adds the run's
// IDs from its environment and sends one line to the app's unix socket
// (`AIDESK_EVENTS_SOCKET`). The line format is `HookMessage` in AIDeskCore;
// the app's tests run this program against it.
//
// It never writes to stdout or stderr (a CLI may read hook output as
// instructions or context) and always exits with 0 within two seconds, so a
// closed app or a full socket cannot change or hold up what the CLI does.

enum Limits {
    /// The same list as `HookMessage.payloadFields`.
    static let payloadFields: Set<String> = [
        "hook_event_name", "session_id", "notification_type", "source", "reason", "tool_name", "turn_id", "error",
    ]
    static let maximumFieldLength = 200
    static let maximumInputBytes = 8 * 1024 * 1024
}

// Whatever happens, the CLI waits at most two seconds for this hook.
signal(SIGALRM) { _ in _exit(0) }
alarm(2)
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
    for (key, value) in object where Limits.payloadFields.contains(key) {
        let text: String
        switch value {
        case let string as String: text = string
        case let number as NSNumber: text = number.stringValue
        default: continue
        }
        fields[key] = String(text.prefix(Limits.maximumFieldLength))
    }
    return fields
}

func send(_ line: Data, to path: String) {
    let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else { return }
    defer { close(descriptor) }
    var noSigPipe: Int32 = 1
    setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return }
    withUnsafeMutableBytes(of: &address.sun_path) { raw in
        raw.copyBytes(from: bytes)
        raw[bytes.count] = 0
    }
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

let input = readInput(limit: Limits.maximumInputBytes)
let environment = ProcessInfo.processInfo.environment
let arguments = CommandLine.arguments
if arguments.count == 3, let socketPath = environment["AIDESK_EVENTS_SOCKET"],
    let session = environment["AIDESK_SESSION_ID"], let run = environment["AIDESK_RUN_ID"]
{
    let envelope: [String: Any] = [
        "v": 1, "id": UUID().uuidString, "session": session, "run": run, "provider": arguments[1],
        "event": arguments[2], "sentAt": Date().timeIntervalSince1970, "fields": summary(of: input),
    ]
    if let line = try? JSONSerialization.data(withJSONObject: envelope) {
        send(line, to: socketPath)
    }
}
exit(0)
