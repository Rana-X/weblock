import Foundation

/// The 2-minute window a correct vault code opens (Screen Time build).
///
///  - One change, then it closes: remove a site / word / app, or turn blocking off.
///  - Or spend the one change on "allow app installs and deletes": that stays allowed
///    for the rest of the 2 minutes, then everything locks again.
///  - Timed on the monotonic clock. Changing the wall clock can't stretch it.
///    A reboot (monotonic went down) closes it. In memory only: relaunch = locked.
public struct UnlockWindow: Equatable, Sendable {
    public static let defaultDuration: TimeInterval = 2 * 60

    public enum Phase: Equatable, Sendable {
        case closed
        /// Open, the one change not used yet.
        case open
        /// The change was spent on allowing app installs and deletes.
        case appChanges
    }

    public let duration: TimeInterval
    public private(set) var openedAt: ClockReading?
    private var spentOnAppChanges = false

    public init(duration: TimeInterval = UnlockWindow.defaultDuration) {
        self.duration = duration
    }

    // MARK: - Read

    public func phase(at now: ClockReading) -> Phase {
        guard let openedAt, now.monotonic >= openedAt.monotonic else { return .closed }
        guard now.monotonic - openedAt.monotonic < duration else { return .closed }
        return spentOnAppChanges ? .appChanges : .open
    }

    /// A gated change is allowed right now.
    public func isOpen(at now: ClockReading) -> Bool { phase(at: now) == .open }

    /// App installs and deletes are allowed right now.
    public func allowsAppChanges(at now: ClockReading) -> Bool { phase(at: now) == .appChanges }

    public func remaining(at now: ClockReading) -> TimeInterval {
        guard phase(at: now) != .closed, let openedAt else { return 0 }
        return duration - (now.monotonic - openedAt.monotonic)
    }

    // MARK: - Write

    /// Right code entered.
    public mutating func open(at now: ClockReading) {
        openedAt = now
        spentOnAppChanges = false
    }

    /// One change made. Closes the window. `true` if it was open.
    @discardableResult
    public mutating func consume(at now: ClockReading) -> Bool {
        let wasOpen = isOpen(at: now)
        close()
        return wasOpen
    }

    /// Spends the one change on app installs and deletes. `true` if it was open.
    @discardableResult
    public mutating func spendOnAppChanges(at now: ClockReading) -> Bool {
        guard isOpen(at: now) else { return false }
        spentOnAppChanges = true
        return true
    }

    /// "Lock now".
    public mutating func close() {
        openedAt = nil
        spentOnAppChanges = false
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
