import Darwin

/// CPU time and memory of this process and of other processes, for
/// perf-smoke and diagnostics (`PERFORMANCE.md`). The app and its descendants
/// are measured separately, as the plan requires.
public enum ResourceUsage {
    /// Memory of this process in bytes: resident size (what `ps -o rss`
    /// reports) and the physical footprint (what Activity Monitor shows).
    public struct Memory: Hashable, Sendable {
        public let resident: UInt64
        public let footprint: UInt64
    }

    public static func ownMemory() -> Memory? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Memory(resident: info.resident_size, footprint: info.phys_footprint)
    }

    /// User plus system CPU time of this process.
    public static func ownCPUTime() -> Duration {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return duration(usage.ru_utime) + duration(usage.ru_stime)
    }

    /// User plus system CPU time of another process of this user, or nil.
    public static func cpuTime(of pid: Int32) -> Duration? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        guard result == 0 else { return nil }
        // The times are in Mach absolute time units, not nanoseconds.
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let ticks = info.ri_user_time + info.ri_system_time
        let nanoseconds = ticks.multipliedFullWidth(by: UInt64(timebase.numer))
        let (scaled, _) = UInt64(timebase.denom).dividingFullWidth(nanoseconds)
        return .nanoseconds(Int64(clamping: scaled))
    }

    private static func duration(_ time: timeval) -> Duration {
        .seconds(Int64(time.tv_sec)) + .microseconds(Int64(time.tv_usec))
    }
}
