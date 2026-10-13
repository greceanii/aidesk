import Foundation

// Hook command for Claude / Codex hooks.
//
// Usage: AIDeskHook <provider> <event>
// Reads the hook JSON from stdin, adds AIDESK_SESSION_ID / AIDESK_RUN_ID from
// the environment, and sends one line to AIDESK_EVENTS_SOCKET. It never
// writes to stdout (CLIs may treat hook stdout as instructions) and always
// exits 0, so a delivery failure cannot change what the CLI does.

let maxInputBytes = 1024 * 1024
let environment = ProcessInfo.processInfo.environment
let arguments = CommandLine.arguments
let provider = arguments.count > 1 ? arguments[1] : "unknown"
let event = arguments.count > 2 ? arguments[2] : "unknown"

let input = FileHandle.standardInput.readData(ofLength: maxInputBytes)
let payload = (try? JSONSerialization.jsonObject(with: input)) ?? [String: Any]()
let envelope: [String: Any] = [
    "sessionID": environment["AIDESK_SESSION_ID"] ?? "",
    "runID": environment["AIDESK_RUN_ID"] ?? "",
    "provider": provider,
    "event": event,
    "sentAt": Date().timeIntervalSince1970,
    "payload": payload,
]

func send(_ line: Data, to path: String) {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return }
    defer { close(fd) }
    var timeout = timeval(tv_sec: 1, tv_usec: 0)
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    var noSigPipe: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(path.utf8)
    guard pathBytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return }
    withUnsafeMutableBytes(of: &address.sun_path) { raw in
        raw.copyBytes(from: pathBytes)
        raw[pathBytes.count] = 0
    }
    let connected = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connected == 0 else { return }
    var message = line
    message.append(0x0A)
    _ = message.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    var acknowledgement = [UInt8](repeating: 0, count: 64)
    _ = read(fd, &acknowledgement, acknowledgement.count)
}

if let path = environment["AIDESK_EVENTS_SOCKET"],
    let line = try? JSONSerialization.data(withJSONObject: envelope)
{
    send(line, to: path)
}
exit(0)
