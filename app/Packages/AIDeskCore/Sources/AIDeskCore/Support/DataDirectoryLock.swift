import Darwin
import Foundation

/// One AIDesk per data directory (phase 10, RISKS Q34, ADR-002).
///
/// Two copies on the same data (the Release app from Finder and a Debug run,
/// or `open -n`) both restored the same sessions, numbered their events from
/// the same saved maximum and marked each other's live runs interrupted. The
/// app takes this lock before it opens the store; a copy that cannot take it
/// writes nothing and quits.
///
/// The lock is `flock` on `<data root>/AIDesk.lock`. The kernel releases it
/// when the descriptor closes, so a crash or `kill -9` never leaves a stale
/// lock and no PID is trusted to decide. The PID written into the file only
/// tells the second copy which app to bring to the front. The file is never
/// deleted: deleting it while another copy opens it would let two copies
/// hold locks on two different files.
public final class DataDirectoryLock: Sendable {
    public enum Outcome: Sendable, Equatable {
        case acquired(DataDirectoryLock)
        /// Another process holds it; its PID when the file names one.
        case heldByAnother(pid: Int32?)
        /// The lock file could not be opened (the folder is not writable).
        case unavailable(String)

        public static func == (left: Outcome, right: Outcome) -> Bool {
            switch (left, right) {
            case (.acquired(let a), .acquired(let b)): a === b
            case (.heldByAnother(let a), .heldByAnother(let b)): a == b
            case (.unavailable(let a), .unavailable(let b)): a == b
            default: false
            }
        }
    }

    public static let fileName = "AIDesk.lock"

    /// The descriptor that holds the lock, open (close-on-exec) for the
    /// life of this object.
    private let descriptor: Int32
    public let url: URL

    private init(descriptor: Int32, url: URL) {
        self.descriptor = descriptor
        self.url = url
    }

    /// Whether a launched program would not inherit the descriptor (tests).
    public var isCloseOnExec: Bool { fcntl(descriptor, F_GETFD) & FD_CLOEXEC != 0 }

    deinit {
        // Closing the descriptor releases the lock.
        close(descriptor)
    }

    /// Takes the lock of `root`, creating the folder (0700) and the file
    /// (0600) when they do not exist. Never waits.
    public static func acquire(root: URL, pid: Int32 = getpid()) -> Outcome {
        do {
            try FileManager.default.createDirectory(
                at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            return .unavailable("The data folder could not be created: \(error.localizedDescription)")
        }
        let url = root.appending(path: fileName, directoryHint: .notDirectory)
        let descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            return .unavailable("The lock file could not be opened: \(String(cString: strerror(errno))).")
        }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let failure = errno
            let holder = readPID(descriptor)
            close(descriptor)
            if failure == EWOULDBLOCK { return .heldByAnother(pid: holder) }
            return .unavailable("The data folder could not be locked: \(String(cString: strerror(failure))).")
        }
        let text = Array("\(pid)\n".utf8)
        // The PID is a hint for the second copy; a failed write keeps the lock.
        if ftruncate(descriptor, 0) == 0 {
            _ = text.withUnsafeBytes { pwrite(descriptor, $0.baseAddress, $0.count, 0) }
        }
        return .acquired(DataDirectoryLock(descriptor: descriptor, url: url))
    }

    private static func readPID(_ descriptor: Int32) -> Int32? {
        var buffer = [UInt8](repeating: 0, count: 32)
        let count = buffer.withUnsafeMutableBytes { pread(descriptor, $0.baseAddress, $0.count, 0) }
        guard count > 0 else { return nil }
        let text = String(decoding: buffer.prefix(count), as: UTF8.self)
        return Int32(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
