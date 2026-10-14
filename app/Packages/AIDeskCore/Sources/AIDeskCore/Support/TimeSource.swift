import Foundation

/// A point on the monotonic clock: nanoseconds since the Mac booted,
/// including sleep. It never jumps when the user changes the clock, so it
/// measures durations within one app launch. It is meaningless after a
/// reboot and is never compared across launches (`DATA-MODEL.md`, "Contracts").
public struct MonotonicInstant: Hashable, Comparable, Sendable, Codable {
    public let nanoseconds: UInt64

    public init(nanoseconds: UInt64) {
        self.nanoseconds = nanoseconds
    }

    public static func < (lhs: MonotonicInstant, rhs: MonotonicInstant) -> Bool {
        lhs.nanoseconds < rhs.nanoseconds
    }

    /// The time from `earlier` to `self`; zero if `earlier` is later.
    public func duration(since earlier: MonotonicInstant) -> Duration {
        guard nanoseconds > earlier.nanoseconds else { return .zero }
        return .nanoseconds(Int64(clamping: nanoseconds - earlier.nanoseconds))
    }

    /// Stops at the ends of the clock instead of overflowing, so a huge
    /// duration such as `.seconds(Int64.max)`, used as "no deadline", gives
    /// the latest instant rather than a crash.
    public func advanced(by duration: Duration) -> MonotonicInstant {
        let (seconds, attoseconds) = duration.components
        let (wholeSeconds, secondsOverflow) = seconds.multipliedReportingOverflow(by: 1_000_000_000)
        let (delta, sumOverflow) = wholeSeconds.addingReportingOverflow(attoseconds / 1_000_000_000)
        if secondsOverflow || sumOverflow {
            return MonotonicInstant(nanoseconds: seconds < 0 ? 0 : .max)
        }
        if delta >= 0 {
            let (sum, overflow) = nanoseconds.addingReportingOverflow(delta.magnitude)
            return MonotonicInstant(nanoseconds: overflow ? .max : sum)
        }
        return MonotonicInstant(nanoseconds: nanoseconds > delta.magnitude ? nanoseconds - delta.magnitude : 0)
    }
}

/// When something happened: the wall clock for storage and display, the
/// monotonic clock for durations.
public struct Timestamp: Hashable, Sendable, Codable {
    /// An absolute moment; stored as UTC, displayed in the system time zone.
    public let wall: Date
    public let monotonic: MonotonicInstant

    public init(wall: Date, monotonic: MonotonicInstant) {
        self.wall = wall
        self.monotonic = monotonic
    }
}

/// The clocks the app reads. Injected, so tests control time.
public protocol TimeSource: Sendable {
    func now() -> Timestamp
}

/// The real clocks of the Mac.
public struct SystemTimeSource: TimeSource {
    public init() {}

    public func now() -> Timestamp {
        // On Darwin CLOCK_MONOTONIC keeps counting while the Mac sleeps,
        // unlike CLOCK_UPTIME_RAW: a task that spans a sleep has its real length.
        Timestamp(wall: Date(), monotonic: MonotonicInstant(nanoseconds: clock_gettime_nsec_np(CLOCK_MONOTONIC)))
    }
}
