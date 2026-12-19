import Foundation

/// Lockout rules for the 4-digit vault code.
///  - 5 wrong codes → locked out for 1 h.
///  - Each later lockout doubles: 2 h, 4 h, 8 h … (capped at 2^9 h ≈ 21 days).
///  - A correct code resets everything.
public enum LockoutPolicy {
    public static let triesPerRound = 5
    public static let baseDuration: TimeInterval = 60 * 60
    public static let maxDoublings = 9

    /// Length of lockout number `index` (0 = first → 1 h).
    public static func duration(forLockout index: Int) -> TimeInterval {
        baseDuration * pow(2, Double(min(max(0, index), maxDoublings)))
    }
}

/// Saved brute-force state (Keychain, this device only).
public struct LockoutState: Codable, Equatable, Sendable {
    /// Wrong codes since the last lockout or correct code.
    public var failedAttempts: Int
    /// Lockouts so far. Sets the next length.
    public var lockouts: Int
    /// Lockout time left, measured at `anchor`.
    public var remaining: TimeInterval
    /// When `remaining` was measured. `nil` = not locked out.
    public var anchor: ClockReading?
    /// Latest wall-clock time ever seen. Setting the clock back never goes below it.
    public var wallFloor: Date

    public init(
        failedAttempts: Int = 0,
        lockouts: Int = 0,
        remaining: TimeInterval = 0,
        anchor: ClockReading? = nil,
        wallFloor: Date = .distantPast
    ) {
        self.failedAttempts = failedAttempts
        self.lockouts = lockouts
        self.remaining = remaining
        self.anchor = anchor
        self.wallFloor = wallFloor
    }
}

/// Pure vault-code gate: pairing, checking a code, lockout with backoff.
/// Clock readings are passed in, so tests drive time (and tamper with it) by hand.
public struct VaultLock: Equatable, Sendable {
    public enum AttemptResult: Equatable, Sendable {
        /// Right code. Open the unlock window.
        case correct
        /// Wrong code. Tries left before a lockout.
        case wrong(triesLeft: Int)
        /// Too many wrong codes. Wait this long. (Also returned when this attempt
        /// caused the lockout.)
        case lockedOut(remaining: TimeInterval)
        /// No code paired yet.
        case notPaired
        /// Not 4 digits. Doesn't count as a try.
        case badFormat
    }

    public private(set) var record: VaultCodeRecord?
    public private(set) var lockout: LockoutState

    public init(record: VaultCodeRecord? = nil, lockout: LockoutState = LockoutState()) {
        self.record = record
        self.lockout = lockout
    }

    public var isPaired: Bool { record != nil }

    /// Wrong tries left before the next lockout.
    public var triesLeft: Int { max(0, LockoutPolicy.triesPerRound - lockout.failedAttempts) }

    // MARK: - Read

    /// Lockout time left at `now` (0 = not locked out). Doesn't write.
    public func lockoutRemaining(at now: ClockReading) -> TimeInterval {
        guard lockout.remaining > 0, let anchor = lockout.anchor else { return 0 }
        let served = TrustedClock.elapsed(from: anchor, to: now, wallFloor: lockout.wallFloor)
        return max(0, lockout.remaining - served)
    }

    public func isLockedOut(at now: ClockReading) -> Bool {
        lockoutRemaining(at: now) > 0
    }

    // MARK: - Write

    /// Banks the time served so far and re-anchors at `now`. Call on launch, foreground,
    /// background and every attempt, so a reboot loses as little as possible.
    public mutating func checkpoint(at now: ClockReading) {
        let left = lockoutRemaining(at: now)
        lockout.remaining = left
        lockout.anchor = left > 0 ? now : nil
        lockout.wallFloor = max(lockout.wallFloor, now.wall)
    }

    /// Stores a new code (onboarding only). Clears any lockout. `false` if not 4 digits.
    @discardableResult
    public mutating func pair(_ record: VaultCodeRecord?) -> Bool {
        guard let record else { return false }
        self.record = record
        let floor = lockout.wallFloor
        lockout = LockoutState(wallFloor: floor)
        return true
    }

    /// Checks a code. The try is counted before the hash is compared.
    public mutating func attempt(_ code: String, at now: ClockReading) -> AttemptResult {
        checkpoint(at: now)
        guard let record else { return .notPaired }
        if lockout.remaining > 0 {
            return .lockedOut(remaining: lockout.remaining)
        }
        guard VaultCode.isValidFormat(code) else { return .badFormat }

        if record.matches(code) {
            lockout = LockoutState(wallFloor: lockout.wallFloor)
            return .correct
        }

        lockout.failedAttempts += 1
        guard lockout.failedAttempts >= LockoutPolicy.triesPerRound else {
            return .wrong(triesLeft: triesLeft)
        }

        lockout.failedAttempts = 0
        lockout.remaining = LockoutPolicy.duration(forLockout: lockout.lockouts)
        lockout.lockouts += 1
        lockout.anchor = now
        return .lockedOut(remaining: lockout.remaining)
    }
}

/// `VaultLock` + Keychain. Every change is saved before the result is returned,
/// so killing the app never resets the count.
public final class VaultLockService {
    public static let recordKey = "vault-code-record"
    public static let lockoutKey = "vault-code-lockout"

    private let store: SecureStore
    private let clock: () -> ClockReading
    private let iterations: Int
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public private(set) var lock: VaultLock
    /// Last Keychain write error, if any (shown as a calm message).
    public private(set) var lastSaveError: Error?

    public init(
        store: SecureStore = KeychainSecureStore(),
        clock: @escaping () -> ClockReading = ClockReading.now,
        iterations: Int = VaultCode.defaultIterations
    ) {
        self.store = store
        self.clock = clock
        self.iterations = iterations
        let record = store.data(forKey: Self.recordKey).flatMap { try? JSONDecoder().decode(VaultCodeRecord.self, from: $0) }
        let lockout = store.data(forKey: Self.lockoutKey).flatMap { try? JSONDecoder().decode(LockoutState.self, from: $0) }
        lock = VaultLock(record: record, lockout: lockout ?? LockoutState())
    }

    public var isPaired: Bool { lock.isPaired }
    public var triesLeft: Int { lock.triesLeft }

    public func now() -> ClockReading { clock() }

    public func lockoutRemaining() -> TimeInterval {
        lock.lockoutRemaining(at: clock())
    }

    /// Saves a new code (salted hash only). `false` if not 4 digits or the Keychain failed.
    @discardableResult
    public func pair(_ code: String) -> Bool {
        guard let record = VaultCodeRecord.make(code: code, iterations: iterations) else { return false }
        var next = lock
        next.pair(record)
        guard save(next, includeRecord: true) else { return false }
        lock = next
        return true
    }

    public func attempt(_ code: String) -> VaultLock.AttemptResult {
        let result = lock.attempt(code, at: clock())
        save(lock, includeRecord: false)
        return result
    }

    /// Banks served lockout time (see `VaultLock.checkpoint`).
    public func checkpoint() {
        lock.checkpoint(at: clock())
        save(lock, includeRecord: false)
    }

    @discardableResult
    private func save(_ value: VaultLock, includeRecord: Bool) -> Bool {
        do {
            if includeRecord {
                try store.setData(value.record.map { try encoder.encode($0) }, forKey: Self.recordKey)
            }
            try store.setData(try encoder.encode(value.lockout), forKey: Self.lockoutKey)
            lastSaveError = nil
            return true
        } catch {
            lastSaveError = error
            return false
        }
    }
}
