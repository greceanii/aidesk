import Darwin

/// The limit on open files (RISKS Q33). A GUI app starts with a soft limit
/// of 256 (`launchctl limit maxfiles`), and each live run holds about six
/// descriptors (the PTY, the engine's pipes, more while it ends), so at
/// about 40 runs `accept()` of the hook socket failed. Some system
/// frameworks raise the limit to 2560 the first time they are used, so it
/// depended on what ran first (phase 09). The app raises it at launch.
///
/// Programs started in a run inherit it, as in the terminal of a JetBrains
/// IDE (10240); the hard limit is not changed.
public enum FileLimit {
    /// The soft limit the app sets at launch.
    public static let standard: UInt64 = 10240

    /// Raises the soft limit to `target`, never above the hard limit and
    /// never lower than it is. Returns the soft limit afterwards.
    @discardableResult
    public static func raise(to target: UInt64 = standard) -> UInt64 {
        var limit = rlimit()
        guard getrlimit(RLIMIT_NOFILE, &limit) == 0 else { return 0 }
        let wanted = min(target, UInt64(limit.rlim_max))
        if UInt64(limit.rlim_cur) < wanted {
            var raised = limit
            raised.rlim_cur = rlim_t(wanted)
            if setrlimit(RLIMIT_NOFILE, &raised) == 0 { return wanted }
        }
        return UInt64(limit.rlim_cur)
    }
}
