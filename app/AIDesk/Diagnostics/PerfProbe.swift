import AIDeskCore
import Darwin
import Foundation

/// Marks the phase 09 measurements read to tell when an input reached the
/// screen. Off unless a measurement turns it on: then a view leaves what it
/// computed here, and the harness draws the window once it is there.
@MainActor
enum PerfProbe {
    static var isOn = false
    /// The query the session popup filtered its rows for last.
    private(set) static var popupQuery: String?

    static func popupFiltered(_ query: String) {
        if isOn { popupQuery = query }
    }
}

/// The app's own counters for the phase 09 measurements, from the kernel:
/// memory, wakeups, disk writes, descriptors and threads (CPU time is
/// `ResourceUsage`'s).
enum ProcessCounters {
    struct Usage {
        var footprint: UInt64
        /// Package idle wakeups plus interrupt wakeups since the start.
        var wakeups: UInt64
        var diskWritten: UInt64
    }

    static func usage(of pid: Int32 = getpid()) -> Usage? {
        var info = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        guard status == 0 else { return nil }
        return Usage(
            footprint: info.ri_phys_footprint, wakeups: info.ri_pkg_idle_wkups + info.ri_interrupt_wkups,
            diskWritten: info.ri_diskio_byteswritten)
    }

    static func threads(of pid: Int32 = getpid()) -> Int {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return -1 }
        return Int(info.pti_threadnum)
    }

    static func descriptors(of pid: Int32 = getpid()) -> Int {
        ProcessInspector.openDescriptors(of: pid)?.count ?? -1
    }

    /// The soft and hard limits on open files.
    static func fileLimits() -> (soft: UInt64, hard: UInt64) {
        var limit = rlimit()
        getrlimit(RLIMIT_NOFILE, &limit)
        return (UInt64(limit.rlim_cur), UInt64(limit.rlim_max))
    }
}
