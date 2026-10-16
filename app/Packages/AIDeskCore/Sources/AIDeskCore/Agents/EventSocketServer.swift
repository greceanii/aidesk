import Darwin
import Dispatch
import Foundation
import Synchronization

/// The app's end of the hook transport (ADR-005, 04.3): a unix stream socket
/// in a directory only the user can enter (0700), the socket itself 0600.
/// There is no network listener. A connection from another user is closed
/// unread (`getpeereid`).
///
/// The hook command connects, writes one JSON line and closes. Each
/// connection is read on a background queue with a 1 s timeout and a size
/// limit, so a stuck or flooding client cannot hold the server; every complete
/// line goes to `onLine` on that queue.
///
/// Descriptors are close-on-exec, so no run inherits the socket.
public final class EventSocketServer: Sendable {
    public enum Problem: Error, Hashable, Sendable, CustomStringConvertible {
        case pathTooLong(String)
        case directory(String)
        case socket(call: String, code: Int32)

        public var description: String {
            switch self {
            case .pathTooLong(let path): "the socket path is too long: \(path)"
            case .directory(let reason): "the socket directory is unusable: \(reason)"
            case .socket(let call, let code): "\(call) failed: \(String(cString: strerror(code)))"
            }
        }
    }

    /// The longest path a socket address holds (`sockaddr_un.sun_path`, 104
    /// bytes with the terminating zero).
    public static let maximumPathBytes = MemoryLayout.size(ofValue: sockaddr_un().sun_path) - 1

    public let path: String
    private let onLine: @Sendable (Data) -> Void
    /// A connection could not be accepted (the app ran out of descriptors):
    /// the reason, at most once a minute. Hook commands then give up silently
    /// after their timeout, so the app has to say it.
    public var onAcceptFailure: (@Sendable (String) -> Void)? {
        get { failureHandler.withLock { $0.handler } }
        set { failureHandler.withLock { $0.handler = newValue } }
    }
    private let failureHandler = Mutex<(handler: (@Sendable (String) -> Void)?, last: ContinuousClock.Instant?)>(
        (nil, nil))
    private let maximumLineBytes: Int
    private let queue = DispatchQueue(label: "dev.aidesk.events.accept")
    private let listener = Mutex<(descriptor: Int32, source: DispatchSourceRead?)>((-1, nil))

    public init(
        path: String, maximumLineBytes: Int = HookMessage.maximumLineBytes, onLine: @escaping @Sendable (Data) -> Void
    ) {
        self.path = path
        self.maximumLineBytes = maximumLineBytes
        self.onLine = onLine
    }

    deinit {
        stop()
    }

    public var isListening: Bool { listener.withLock { $0.descriptor >= 0 } }

    public func start() throws(Problem) {
        guard var address = HookWire.socketAddress(path) else { throw .pathTooLong(path) }
        // A socket file left by an app that crashed with this PID.
        unlink(path)
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw .socket(call: "socket", code: errno) }
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        _ = fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL) | O_NONBLOCK)
        // The umask covers the moment between bind and chmod: the socket is
        // never open to others, even briefly.
        let previousMask = umask(0o077)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        let bindError = errno
        umask(previousMask)
        guard bound == 0 else {
            close(descriptor)
            throw .socket(call: "bind", code: bindError)
        }
        chmod(path, 0o600)
        guard listen(descriptor, 64) == 0 else {
            let code = errno
            close(descriptor)
            unlink(path)
            throw .socket(call: "listen", code: code)
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler { [weak self] in self?.acceptPending(descriptor) }
        source.setCancelHandler { close(descriptor) }
        listener.withLock { $0 = (descriptor, source) }
        source.resume()
    }

    /// The pending connection stays queued and would wake the source again at
    /// once: accepting stops for a second instead of spinning, and the
    /// failure is reported.
    private func pauseAccepting(after code: Int32) {
        let reason = "accept failed: \(String(cString: strerror(code)))"
        let report = failureHandler.withLock { state -> (@Sendable (String) -> Void)? in
            let now = ContinuousClock.now
            if let last = state.last, now - last < .seconds(60) { return nil }
            state.last = now
            return state.handler
        }
        report?(reason)
        guard let source = listener.withLock({ $0.source }) else { return }
        source.suspend()
        queue.asyncAfter(deadline: .now() + 1) { source.resume() }
    }

    /// What a failed `accept` means for the connections still queued.
    enum AcceptFailure: Equatable {
        /// Interrupted, or one connection that went away before it was
        /// accepted (a hook command that timed out): the next one is accepted.
        case retry
        /// Nothing more is queued.
        case drained
        /// The app cannot take a connection now (out of descriptors or
        /// memory): the queued one would wake the listener again at once.
        case pause
    }

    static func acceptFailure(_ code: Int32) -> AcceptFailure {
        switch code {
        case EINTR, ECONNABORTED, EPROTO: .retry
        case EAGAIN, EWOULDBLOCK: .drained
        default: .pause
        }
    }

    /// Stops listening and removes the socket file. Connections being read finish.
    public func stop() {
        let source = listener.withLock { state -> DispatchSourceRead? in
            defer { state = (-1, nil) }
            return state.source
        }
        guard let source else { return }
        source.cancel()
        unlink(path)
    }

    private func acceptPending(_ descriptor: Int32) {
        while true {
            let client = accept(descriptor, nil, nil)
            if client < 0 {
                let code = errno
                switch Self.acceptFailure(code) {
                case .retry: continue
                case .drained: return
                case .pause:
                    pauseAccepting(after: code)
                    return
                }
            }
            _ = fcntl(client, F_SETFD, FD_CLOEXEC)
            // An accepted socket inherits the listener's non-blocking mode on Darwin.
            _ = fcntl(client, F_SETFL, fcntl(client, F_GETFL) & ~O_NONBLOCK)
            var noSigPipe: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
            var user: uid_t = 0
            var group: gid_t = 0
            guard getpeereid(client, &user, &group) == 0, user == getuid() else {
                close(client)
                continue
            }
            let limit = maximumLineBytes
            let onLine = onLine
            DispatchQueue.global(qos: .utility).async {
                Self.read(client, limit: limit, onLine: onLine)
            }
        }
    }

    /// Reads one connection to its end: lines up to `limit` bytes; a longer
    /// line ends the connection unread.
    private static func read(_ client: Int32, limit: Int, onLine: @Sendable (Data) -> Void) {
        defer { close(client) }
        var timeout = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var pending = Data()
        var chunk = [UInt8](repeating: 0, count: 16 * 1024)
        while true {
            let count = Darwin.read(client, &chunk, chunk.count)
            if count < 0, errno == EINTR { continue }
            if count <= 0 { break }
            pending.append(contentsOf: chunk[0..<count])
            while let newline = pending.firstIndex(of: 0x0A) {
                let line = pending[pending.startIndex..<newline]
                guard line.count <= limit else { return }
                if !line.isEmpty { onLine(Data(line)) }
                pending.removeSubrange(pending.startIndex...newline)
            }
            if pending.count > limit { return }
        }
        if !pending.isEmpty, pending.count <= limit { onLine(pending) }
    }
}

/// Where the event socket lives (`ARCHITECTURE.md`, "Data files").
///
/// `<data root>/sockets/events-<pid>.sock`: a socket per app process, so two
/// instances (the app and a test run with its own data root) never take each
/// other's. When that path is longer than a socket address holds, the user's
/// private temporary directory is used instead. Sockets of processes that are
/// gone are removed when the next one starts.
public enum EventSocketLocation {
    public static func path(
        root: URL, temporary: URL = FileManager.default.temporaryDirectory, pid: Int32 = getpid()
    ) throws(EventSocketServer.Problem) -> String {
        let name = "events-\(pid).sock"
        for directory in [
            root.appending(path: "sockets", directoryHint: .isDirectory),
            temporary.appending(path: "aidesk-sockets", directoryHint: .isDirectory),
        ] {
            let candidate = directory.appending(path: name, directoryHint: .notDirectory).path
            guard candidate.utf8.count <= EventSocketServer.maximumPathBytes else { continue }
            try prepare(directory)
            removeStaleSockets(in: directory)
            return candidate
        }
        throw .pathTooLong(root.path)
    }

    /// Creates the directory 0700, or checks that an existing one belongs to
    /// the user and is closed to others.
    static func prepare(_ directory: URL) throws(EventSocketServer.Problem) {
        let path = directory.path
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            throw .directory("\(path): \(error.localizedDescription)")
        }
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else {
            throw .directory("\(path) is not a directory")
        }
        guard info.st_uid == getuid() else { throw .directory("\(path) belongs to another user") }
        if info.st_mode & 0o077 != 0, chmod(path, 0o700) != 0 {
            throw .directory("\(path) cannot be closed to other users")
        }
    }

    static func removeStaleSockets(in directory: URL) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasPrefix("events-") && name.hasSuffix(".sock") {
            guard let pid = Int32(name.dropFirst("events-".count).dropLast(".sock".count)), pid != getpid() else {
                continue
            }
            if kill(pid, 0) != 0 && errno == ESRCH {
                unlink(directory.appending(path: name).path)
            }
        }
    }
}
