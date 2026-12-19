import Foundation

/// The 2-minute window a correct vault code opens (Screen Time build).
///
///  - One change, then it closes: remove a site / word / app, or turn WebLock off.
///  - Or spend the one change on "allow app installs" (updates, new apps): a fresh
///    2-minute installs window, then installs are denied again. Deleting apps is never
///    allowed while blocking is on; to delete WebLock, turn it off.
///  - Timed on the monotonic clock. Changing the wall clock can't stretch it.
///    A reboot (monotonic went down) closes it. In memory only: relaunch = locked.
public struct UnlockWindow: Equatable, Sendable {
    public static let defaultDuration: TimeInterval = 2 * 60

    public enum Phase: Equatable, Sendable {
        case closed
        /// Open, the one change not used yet.
        case open
        /// The change was spent on allowing app installs (2 min).
        case installs
    }

    public let duration: TimeInterval
    public private(set) var openedAt: ClockReading?
    private var spentOnInstalls = false

    public init(duration: TimeInterval = UnlockWindow.defaultDuration) {
        self.duration = duration
    }

    // MARK: - Read

    public func phase(at now: ClockReading) -> Phase {
        guard let openedAt, now.monotonic >= openedAt.monotonic else { return .closed }
        guard now.monotonic - openedAt.monotonic < duration else { return .closed }
        return spentOnInstalls ? .installs : .open
    }

    /// A gated change is allowed right now.
    public func isOpen(at now: ClockReading) -> Bool { phase(at: now) == .open }

    /// App installs are allowed right now.
    public func allowsInstalls(at now: ClockReading) -> Bool { phase(at: now) == .installs }

    public func remaining(at now: ClockReading) -> TimeInterval {
        guard phase(at: now) != .closed, let openedAt else { return 0 }
        return duration - (now.monotonic - openedAt.monotonic)
    }

    // MARK: - Write

    /// Right code entered.
    public mutating func open(at now: ClockReading) {
        openedAt = now
        spentOnInstalls = false
    }

    /// One change made. Closes the window. `true` if it was open.
    @discardableResult
    public mutating func consume(at now: ClockReading) -> Bool {
        let wasOpen = isOpen(at: now)
        close()
        return wasOpen
    }

    /// Spends the one change on app installs: a fresh 2-minute installs window starts
    /// now. `true` if the window was open.
    @discardableResult
    public mutating func spendOnInstalls(at now: ClockReading) -> Bool {
        guard isOpen(at: now) else { return false }
        openedAt = now
        spentOnInstalls = true
        return true
    }

    /// "Lock now".
    public mutating func close() {
        openedAt = nil
        spentOnInstalls = false
    }

    /// Drops a timed-out window. `true` if it just closed by time (caller re-applies
    /// Screen Time).
    @discardableResult
    public mutating func expireIfNeeded(at now: ClockReading) -> Bool {
        guard openedAt != nil, phase(at: now) == .closed else { return false }
        close()
        return true
    }
}
