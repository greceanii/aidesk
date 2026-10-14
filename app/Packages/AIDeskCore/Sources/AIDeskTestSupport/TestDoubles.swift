import AIDeskCore
import Foundation
import Synchronization

/// A clock that moves only when a test moves it.
public final class ManualTimeSource: TimeSource {
    private let current: Mutex<Timestamp>

    public init(
        wall: Date = Date(timeIntervalSince1970: 1_800_000_000),
        monotonic: MonotonicInstant = MonotonicInstant(nanoseconds: 1_000_000_000)
    ) {
        current = Mutex(Timestamp(wall: wall, monotonic: monotonic))
    }

    public func now() -> Timestamp {
        current.withLock { $0 }
    }

    /// Both clocks move forward together.
    public func advance(by duration: Duration) {
        current.withLock { time in
            let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
            time = Timestamp(
                wall: time.wall.addingTimeInterval(seconds), monotonic: time.monotonic.advanced(by: duration))
        }
    }

    /// Only the wall clock jumps, as when the user changes the time.
    public func setWallClock(_ wall: Date) {
        current.withLock { time in time = Timestamp(wall: wall, monotonic: time.monotonic) }
    }
}

/// UUIDs 00000000-0000-0000-0000-000000000001, …002, … in order.
public final class SequentialIDSource: IDSource {
    private let counter = Mutex<UInt64>(0)

    public init() {}

    public func makeUUID() -> UUID {
        let value = counter.withLock { count in
            count += 1
            return count
        }
        return UUID(uuidString: String(format: "00000000-0000-0000-0000-%012llX", value))!
    }
}
