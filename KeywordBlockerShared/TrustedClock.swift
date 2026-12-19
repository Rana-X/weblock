import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// One reading of both clocks at the same moment.
public struct ClockReading: Codable, Equatable, Sendable {
    /// Seconds since boot, counting sleep (`CLOCK_MONOTONIC_RAW`). The user can't change it.
    /// Starts again near 0 after a reboot.
    public var monotonic: TimeInterval
    /// Wall clock. The user can move it in Settings, so it is never trusted alone.
    public var wall: Date

    public init(monotonic: TimeInterval, wall: Date) {
        self.monotonic = monotonic
        self.wall = wall
    }

    /// Both clocks, now.
    public static func now() -> ClockReading {
        ClockReading(
            monotonic: TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000,
            wall: Date()
        )
    }
}

/// Elapsed time the user can't fake by changing the clock.
public enum TrustedClock {
    /// Seconds that surely passed from `start` to `end`. Never more than really passed.
    ///
    ///  - **Same boot** (monotonic went up): the monotonic difference. The wall clock is
    ///    ignored, so moving it forward or back changes nothing.
    ///    (Even if a reboot happened in between, `end.monotonic - start.monotonic` is
    ///    ≤ time since that boot ≤ real elapsed time.)
    ///  - **After a reboot** (monotonic went down): the smaller of "time since boot" and
    ///    "wall time since `max(start.wall, wallFloor)`". Time before the reboot may be
    ///    lost; it is never gained. `wallFloor` is the latest wall time ever seen, so a
    ///    clock set backwards can't count the same hours twice.
    public static func elapsed(from start: ClockReading, to end: ClockReading, wallFloor: Date) -> TimeInterval {
        if end.monotonic >= start.monotonic {
            return end.monotonic - start.monotonic
        }
        let sinceBoot = max(0, end.monotonic)
        let wallElapsed = max(0, end.wall.timeIntervalSince(max(start.wall, wallFloor)))
        return min(sinceBoot, wallElapsed)
    }
}
