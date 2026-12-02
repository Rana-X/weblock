import CoreGraphics
import Foundation

/// "Tap Disable 1000 times" unlock. Friction, not a friend.
///
/// Rules:
///  - A tap counts only if it comes at least `minTapInterval` (250 ms) after the last counted tap.
///  - No counted tap for more than `idleReset` (10 s) → the count drops to 0.
///  - App goes to the background → the count drops to 0.
///  - At `target` (1000) an unlock window opens for `windowDuration` (2 min).
///  - The window closes after one gated action (remove / turn off) or when time runs out.
///
/// Pure: the clock and the random number generator are injected, so tests can drive it.
public struct TapUnlock {
    public static let defaultTarget = 1000
    public static let defaultMinTapInterval: TimeInterval = 0.25
    public static let defaultIdleReset: TimeInterval = 10
    public static let defaultWindowDuration: TimeInterval = 2 * 60

    public enum TapResult: Equatable, Sendable {
        /// Tap counted. Payload = new count.
        case counted(Int)
        /// Came too soon after the last counted tap. Not counted.
        case tooFast
        /// This tap hit the target. The unlock window is now open.
        case windowOpened
        /// The window is already open. Taps do nothing.
        case alreadyOpen
    }

    public let target: Int
    public let minTapInterval: TimeInterval
    public let idleReset: TimeInterval
    public let windowDuration: TimeInterval

    private let clock: () -> Date
    private var rng: AnyRandomNumberGenerator

    private var rawCount = 0
    private var lastCountedTapAt: Date?
    public private(set) var windowOpenedAt: Date?

    public init(
        target: Int = TapUnlock.defaultTarget,
        minTapInterval: TimeInterval = TapUnlock.defaultMinTapInterval,
        idleReset: TimeInterval = TapUnlock.defaultIdleReset,
        windowDuration: TimeInterval = TapUnlock.defaultWindowDuration,
        clock: @escaping () -> Date = Date.init,
        rng: some RandomNumberGenerator = SystemRandomNumberGenerator()
    ) {
        self.target = max(1, target)
        self.minTapInterval = minTapInterval
        self.idleReset = idleReset
        self.windowDuration = windowDuration
        self.clock = clock
        self.rng = AnyRandomNumberGenerator(rng)
    }

    // MARK: - Read

    /// Current count, already reset to 0 if the user went idle too long.
    public var count: Int {
        isIdle(at: clock()) ? 0 : rawCount
    }

    public var isWindowOpen: Bool {
        guard let windowOpenedAt else { return false }
        let elapsed = clock().timeIntervalSince(windowOpenedAt)
        // Negative elapsed = clock moved backwards. Do not trust it; treat as closed.
        return elapsed >= 0 && elapsed < windowDuration
    }

    public var windowRemaining: TimeInterval {
        guard isWindowOpen, let windowOpenedAt else { return 0 }
        return windowDuration - clock().timeIntervalSince(windowOpenedAt)
    }

    // MARK: - Write

    @discardableResult
    public mutating func tap() -> TapResult {
        let now = clock()
        if isWindowOpen { return .alreadyOpen }

        if isIdle(at: now) {
            resetCount()
        }

        if let last = lastCountedTapAt {
            let gap = now.timeIntervalSince(last)
            if gap < 0 {
                // Clock went backwards. Start over from this tap.
                resetCount()
            } else if gap < minTapInterval {
                return .tooFast
            }
        }

        rawCount += 1
        lastCountedTapAt = now

        if rawCount >= target {
            resetCount()
            windowOpenedAt = now
            return .windowOpened
        }
        return .counted(rawCount)
    }

    /// App left the screen. Progress is lost; an open window stays.
    public mutating func appDidEnterBackground() {
        resetCount()
    }

    /// Uses up the window after one gated action. Returns true if a window was open.
    @discardableResult
    public mutating func consumeAction() -> Bool {
        let wasOpen = isWindowOpen
        windowOpenedAt = nil
        return wasOpen
    }

    /// Closes the window now (e.g. "Lock now").
    public mutating func close() {
        windowOpenedAt = nil
        resetCount()
    }

    /// Drops a timed-out window. Returns true if a window was just closed by time.
    @discardableResult
    public mutating func expireIfNeeded() -> Bool {
        guard windowOpenedAt != nil, !isWindowOpen else { return false }
        windowOpenedAt = nil
        return true
    }

    // MARK: - Button position

    /// Random center for a button of `buttonSize` so it stays fully inside `area`.
    public mutating func nextButtonCenter(in area: CGSize, buttonSize: CGSize) -> CGPoint {
        CGPoint(
            x: randomAxis(length: area.width, item: buttonSize.width),
            y: randomAxis(length: area.height, item: buttonSize.height)
        )
    }

    // MARK: - Private

    private func isIdle(at now: Date) -> Bool {
        guard let last = lastCountedTapAt else { return false }
        return now.timeIntervalSince(last) > idleReset
    }

    private mutating func resetCount() {
        rawCount = 0
        lastCountedTapAt = nil
    }

    private mutating func randomAxis(length: CGFloat, item: CGFloat) -> CGFloat {
        let half = item / 2
        let low = half
        let high = length - half
        guard high > low else { return length / 2 }
        return CGFloat.random(in: low...high, using: &rng)
    }
}

/// Type-erased RNG so `TapUnlock` can hold any generator (seeded in tests).
public struct AnyRandomNumberGenerator: RandomNumberGenerator {
    private var base: any RandomNumberGenerator

    public init(_ base: some RandomNumberGenerator) {
        self.base = base
    }

    public mutating func next() -> UInt64 {
        base.next()
    }
}
