import AIDeskCore
import AIDeskTestSupport
import Darwin
import Foundation
import Testing

/// One AIDesk per data directory (phase 10, RISKS Q34).
struct DataDirectoryLockTests {
    @Test func aSecondHolderIsRefusedAndToldWhoHoldsIt() throws {
        let root = try FixturePaths.makeTemporaryDirectory(named: "lock").appending(path: "data with space")
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }

        guard case .acquired(let first) = DataDirectoryLock.acquire(root: root, pid: 4242) else {
            Issue.record("the first copy did not get the lock")
            return
        }
        #expect(DataDirectoryLock.acquire(root: root, pid: 777) == .heldByAnother(pid: 4242))
        // The folder and the file are the user's only.
        let folder = try FileManager.default.attributesOfItem(atPath: root.path)
        let file = try FileManager.default.attributesOfItem(atPath: first.url.path)
        #expect((folder[.posixPermissions] as? Int) == 0o700)
        #expect((file[.posixPermissions] as? Int) == 0o600)
        withExtendedLifetime(first) {}
    }

    @Test func theLockGoesWithItsHolder() throws {
        let root = try FixturePaths.makeTemporaryDirectory(named: "lock")
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            guard case .acquired(let lock) = DataDirectoryLock.acquire(root: root) else {
                Issue.record("no lock")
                return
            }
            withExtendedLifetime(lock) {}
        }
        // Released with the object; the file stays (never deleted).
        guard case .acquired(let again) = DataDirectoryLock.acquire(root: root) else {
            Issue.record("the lock was not released")
            return
        }
        #expect(FileManager.default.fileExists(atPath: again.url.path))
        withExtendedLifetime(again) {}
    }

    /// The kernel releases the lock of a process that is killed: a crash or
    /// `kill -9` never leaves a lock that blocks the next launch.
    @Test func aKilledHolderLeavesNoStaleLock() async throws {
        let root = try FixturePaths.makeTemporaryDirectory(named: "lock")
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appending(path: DataDirectoryLock.fileName).path
        let holder = Process()
        holder.executableURL = URL(filePath: "/usr/bin/python3")
        holder.arguments = [
            "-I", "-c",
            """
            import fcntl, os, sys, time
            fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o600)
            fcntl.flock(fd, fcntl.LOCK_EX)
            os.ftruncate(fd, 0); os.write(fd, b"%d\\n" % os.getpid())
            print("locked", flush=True)
            time.sleep(60)
            """,
            path,
        ]
        let output = Pipe()
        holder.standardOutput = output
        try holder.run()
        defer { if holder.isRunning { kill(holder.processIdentifier, SIGKILL) } }
        let line = output.fileHandleForReading.availableData
        #expect(String(decoding: line, as: UTF8.self).contains("locked"))

        #expect(DataDirectoryLock.acquire(root: root) == .heldByAnother(pid: holder.processIdentifier))
        kill(holder.processIdentifier, SIGKILL)
        holder.waitUntilExit()
        guard case .acquired(let lock) = DataDirectoryLock.acquire(root: root) else {
            Issue.record("a killed holder left its lock")
            return
        }
        withExtendedLifetime(lock) {}
    }

    /// A launched program never inherits the lock (it would keep it after
    /// the app ended); the runtime's `DescriptorHygiene` does it again
    /// before each launch.
    @Test func theLockDescriptorIsCloseOnExec() throws {
        let root = try FixturePaths.makeTemporaryDirectory(named: "lock")
        defer { try? FileManager.default.removeItem(at: root) }
        guard case .acquired(let lock) = DataDirectoryLock.acquire(root: root) else {
            Issue.record("no lock")
            return
        }
        #expect(lock.isCloseOnExec)
    }

    @Test func aFolderThatCannotBeMadeIsReported() throws {
        let parent = try FixturePaths.makeTemporaryDirectory(named: "lock")
        defer {
            chmod(parent.path, 0o700)
            try? FileManager.default.removeItem(at: parent)
        }
        chmod(parent.path, 0o500)
        let outcome = DataDirectoryLock.acquire(root: parent.appending(path: "data"))
        guard case .unavailable = outcome else {
            Issue.record("expected unavailable, got \(outcome)")
            return
        }
    }
}
