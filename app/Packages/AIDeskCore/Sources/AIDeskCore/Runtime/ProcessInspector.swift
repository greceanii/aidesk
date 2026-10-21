import Darwin

/// What the kernel reports about one live process.
public struct ProcessRecord: Hashable, Sendable {
    public let identity: ProcessIdentity
    public let parent: Int32
    public let processGroup: Int32
    /// The session: for a run, the PID of its leader, which `forkpty` makes a
    /// session leader. A process stays in its session when its parent exits,
    /// so the session finds descendants that were re-parented to launchd.
    public let session: Int32

    public init(identity: ProcessIdentity, parent: Int32, processGroup: Int32, session: Int32) {
        self.identity = identity
        self.parent = parent
        self.processGroup = processGroup
        self.session = session
    }
}

/// Reads the kernel's process table (libproc, sysctl).
///
/// Only processes of the current user are visible in full; that is enough,
/// because a run's processes are the user's. A process that has exited and
/// not been reaped (a zombie) is not reported as live: nothing can be signalled
/// in it any more.
public enum ProcessInspector {
    /// The live process with this PID, or nil.
    public static func record(of pid: Int32) -> ProcessRecord? {
        guard pid > 0 else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        // pbi_status is SZOMB for a process that exited; the kernel already
        // refuses PROC_PIDTBSDINFO for most of them.
        guard info.pbi_status != UInt32(SZOMB) else { return nil }
        let session = getsid(pid)
        guard session > 0 else { return nil }
        let start = Int64(info.pbi_start_tvsec) * 1_000_000 + Int64(info.pbi_start_tvusec)
        return ProcessRecord(
            identity: ProcessIdentity(pid: pid, startTimeMicroseconds: start),
            parent: Int32(info.pbi_ppid), processGroup: Int32(info.pbi_pgid), session: session)
    }

    public static func identity(of pid: Int32) -> ProcessIdentity? {
        record(of: pid)?.identity
    }

    /// Whether the process with this PID has exited: it is gone or a zombie.
    /// sysctl lists every process, zombies and other users' included, where
    /// `record(of:)` sees neither. False when the table cannot be read.
    public static func hasExited(_ pid: Int32) -> Bool {
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        guard sysctl(&name, UInt32(name.count), &info, &size, nil, 0) == 0 else { return false }
        return size == 0 || info.kp_proc.p_stat == CChar(SZOMB)
    }

    /// True while the process with this PID is the same process: a reused
    /// PID has a different start time.
    public static func isAlive(_ process: ProcessIdentity) -> Bool {
        record(of: process.pid)?.identity == process
    }

    /// Every live process the kernel lists.
    public static func allProcesses() -> [ProcessRecord] {
        allPIDs().compactMap(record(of:))
    }

    /// The PIDs of all processes, live or not.
    public static func allPIDs() -> [Int32] {
        // The table can grow between the size query and the read; ask for room.
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let count = pids.withUnsafeMutableBytes { buffer in
            proc_listallpids(buffer.baseAddress, Int32(buffer.count))
        }
        guard count > 0 else { return [] }
        return pids.prefix(Int(count)).filter { $0 > 0 }
    }

    /// The open descriptor numbers of a process, or nil when it cannot be read.
    public static func openDescriptors(of pid: Int32) -> [Int32]? {
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return nil }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var entries = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 16)
        let used = entries.withUnsafeMutableBytes { buffer in
            proc_pidinfo(pid, PROC_PIDLISTFDS, 0, buffer.baseAddress, Int32(buffer.count))
        }
        guard used >= 0 else { return nil }
        return entries.prefix(Int(used) / stride).map(\.proc_fd).sorted()
    }

    /// The current directory of a process, or nil when it cannot be read.
    public static func workingDirectory(of pid: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafeBytes(of: info.pvi_cdir.vip_path) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Resident memory of a process in bytes (`ps -o rss` reports the same).
    public static func residentBytes(of pid: Int32) -> UInt64? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return nil }
        return info.pti_resident_size
    }

    /// Children of `parent` that exited and were not reaped. The process
    /// table lists zombies only through sysctl.
    public static func zombieChildren(of parent: Int32) -> [Int32] {
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        guard sysctl(&name, UInt32(name.count), nil, &size, nil, 0) == 0, size > 0 else { return [] }
        let stride = MemoryLayout<kinfo_proc>.stride
        var entries = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 32)
        var used = entries.count * stride
        let result = entries.withUnsafeMutableBytes { buffer in
            sysctl(&name, UInt32(name.count), buffer.baseAddress, &used, nil, 0)
        }
        guard result == 0 else { return [] }
        return entries.prefix(used / stride)
            .filter { $0.kp_eproc.e_ppid == parent && $0.kp_proc.p_stat == CChar(SZOMB) }
            .map(\.kp_proc.p_pid)
    }
}

/// Keeps the app's descriptors out of the programs it starts (ADR-002).
public enum DescriptorHygiene {
    /// Marks every open descriptor of this process above stderr close-on-exec.
    ///
    /// The terminal engine starts a run with `forkpty`, which does not close
    /// descriptors, and system frameworks open files without the flag (the
    /// window's saved state, the Metal shader cache, seen in phase 02); a run
    /// would inherit all of them. The flag matters only when a child calls
    /// exec, so the app itself is not affected, and `posix_spawn` file
    /// actions (`ProcessRunner`) open their own descriptors in the child.
    /// Call it right before a launch on the thread that launches.
    /// Returns how many descriptors had to be marked.
    @discardableResult
    public static func markAllCloseOnExec() -> Int {
        var marked = 0
        for descriptor in ProcessInspector.openDescriptors(of: getpid()) ?? [] where descriptor > 2 {
            let flags = fcntl(descriptor, F_GETFD)
            guard flags >= 0, flags & FD_CLOEXEC == 0 else { continue }
            if fcntl(descriptor, F_SETFD, flags | FD_CLOEXEC) == 0 { marked += 1 }
        }
        return marked
    }
}
