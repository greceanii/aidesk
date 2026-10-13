import Foundation

/// A minimal line-oriented server on a Unix domain socket.
///
/// Each received line is passed to `handler`; its result is written back as
/// one line. The socket file is created with mode 0600, so only the current
/// user can connect. Connections are served on background threads; the
/// handler decides where the work runs.
final class UnixSocketServer: Sendable {
    let path: String
    private let handler: @Sendable (Data) -> Data
    private static let maxLineBytes = 4 * 1024 * 1024

    init(path: String, handler: @escaping @Sendable (Data) -> Data) {
        self.path = path
        self.handler = handler
    }

    enum ServerError: Error {
        case pathTooLong
        case socket(Int32)
        case bind(Int32)
        case listen(Int32)
    }

    func start() throws {
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ServerError.socket(errno) }
        // Children started in a PTY must not inherit the app's sockets.
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(path.utf8)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard pathBytes.count < capacity else { throw ServerError.pathTooLong }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: pathBytes)
            raw[pathBytes.count] = 0
        }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0 else { throw ServerError.bind(errno) }
        chmod(path, 0o600)
        guard listen(fd, 32) == 0 else { throw ServerError.listen(errno) }
        let thread = Thread { [self] in acceptLoop(fd) }
        thread.name = "socket-accept \(path)"
        thread.start()
    }

    private func acceptLoop(_ listener: Int32) {
        while true {
            let client = accept(listener, nil, nil)
            if client < 0 {
                if errno == EINTR { continue }
                return
            }
            _ = fcntl(client, F_SETFD, FD_CLOEXEC)
            var noSigPipe: Int32 = 1
            setsockopt(
                client, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
            let thread = Thread { [self] in serve(client) }
            thread.start()
        }
    }

    private func serve(_ client: Int32) {
        defer { close(client) }
        var pending = Data()
        var chunk = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = read(client, &chunk, chunk.count)
            if count <= 0 { break }
            pending.append(contentsOf: chunk[0..<count])
            while let newline = pending.firstIndex(of: 0x0A) {
                let line = pending[pending.startIndex..<newline]
                pending.removeSubrange(pending.startIndex...newline)
                guard !line.isEmpty else { continue }
                var response = handler(Data(line))
                response.append(0x0A)
                let ok = response.withUnsafeBytes { raw in
                    write(client, raw.baseAddress, raw.count) == raw.count
                }
                if !ok { return }
            }
            if pending.count > Self.maxLineBytes { return }
        }
    }
}
