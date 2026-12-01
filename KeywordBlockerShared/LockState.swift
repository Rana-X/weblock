import Foundation

/// Anti-cheat lock. Everything that makes blocking weaker needs an unlock.
/// Two ways to unlock:
///  1. A friend types their passcode.
///  2. Ask for a 24h wait. After 24h you get a 1h window to use it.
/// An unlock lasts a short session (10 min), then it locks again.
public struct LockState: Codable, Equatable, Sendable {
    public var cooldownRequestedAt: Date?
    public var unlockedUntil: Date?

    public init(cooldownRequestedAt: Date? = nil, unlockedUntil: Date? = nil) {
        self.cooldownRequestedAt = cooldownRequestedAt
        self.unlockedUntil = unlockedUntil
    }

    public static let locked = LockState()

    public enum CooldownStatus: Equatable, Sendable {
        case none
        case waiting(remaining: TimeInterval)
        case ready(expiresIn: TimeInterval)
        case expired
    }

    public func isUnlocked(
        at now: Date
    ) -> Bool {
        guard let unlockedUntil else { return false }
        // If the clock moved backwards past the moment we unlocked, do not trust it.
        let sessionStart = unlockedUntil.addingTimeInterval(-AppConfiguration.unlockSessionDuration)
        return now < unlockedUntil && now >= sessionStart
    }

    public func unlockRemaining(at now: Date) -> TimeInterval {
        guard isUnlocked(at: now), let unlockedUntil else { return 0 }
        return unlockedUntil.timeIntervalSince(now)
    }

    public func cooldownStatus(
        at now: Date,
        duration: TimeInterval = AppConfiguration.cooldownDuration,
        claimWindow: TimeInterval = AppConfiguration.cooldownClaimWindow
    ) -> CooldownStatus {
        guard let requestedAt = cooldownRequestedAt else { return .none }

        let elapsed = now.timeIntervalSince(requestedAt)
        if elapsed < 0 {
            // Clock went backwards. Treat as a fresh wait from "now" so it can't be gamed.
            return .waiting(remaining: duration)
        }
        if elapsed < duration {
            return .waiting(remaining: duration - elapsed)
        }
        if elapsed < duration + claimWindow {
            return .ready(expiresIn: duration + claimWindow - elapsed)
        }
        return .expired
    }

    // MARK: - Transitions (pure; return a new state)

    /// Starts a 24h wait. If one is already running, it keeps the original start time.
    public func requestingCooldown(at now: Date) -> LockState {
        var copy = self
        switch cooldownStatus(at: now) {
        case .none, .expired:
            copy.cooldownRequestedAt = now
        case .waiting, .ready:
            if let requestedAt = cooldownRequestedAt, requestedAt > now {
                copy.cooldownRequestedAt = now
            }
        }
        return copy
    }

    public func cancellingCooldown() -> LockState {
        var copy = self
        copy.cooldownRequestedAt = nil
        return copy
    }

    /// Uses a finished wait to unlock. Returns nil if the wait is not ready.
    public func claimingCooldown(
        at now: Date,
        sessionDuration: TimeInterval = AppConfiguration.unlockSessionDuration
    ) -> LockState? {
        guard case .ready = cooldownStatus(at: now) else { return nil }
        return LockState(cooldownRequestedAt: nil, unlockedUntil: now.addingTimeInterval(sessionDuration))
    }

    /// Unlock after a correct friend passcode.
    public func unlockedByPasscode(
        at now: Date,
        sessionDuration: TimeInterval = AppConfiguration.unlockSessionDuration
    ) -> LockState {
        LockState(cooldownRequestedAt: nil, unlockedUntil: now.addingTimeInterval(sessionDuration))
    }

    public func relocked() -> LockState {
        var copy = self
        copy.unlockedUntil = nil
        return copy
    }

    /// Drops expired requests and sessions.
    public func pruned(at now: Date) -> LockState {
        var copy = self
        if !isUnlocked(at: now) {
            copy.unlockedUntil = nil
        }
        if case .expired = cooldownStatus(at: now) {
            copy.cooldownRequestedAt = nil
        }
        return copy
    }
}
