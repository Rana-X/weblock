import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

/// Fast hashing for tests (the real app uses `VaultCode.defaultIterations`).
private let testIterations = 1_000

/// Both clocks, moved by hand. `reboot()` drops the monotonic clock back near 0.
private final class FakeClocks {
    var monotonic: TimeInterval = 50_000
    var wall = Date(timeIntervalSince1970: 1_800_000_000)

    var reading: ClockReading { ClockReading(monotonic: monotonic, wall: wall) }

    /// Real time passes: both clocks move.
    func pass(_ seconds: TimeInterval) {
        monotonic += seconds
        wall = wall.addingTimeInterval(seconds)
    }

    /// The user moves the wall clock in Settings. Monotonic doesn't care.
    func setWallClock(by seconds: TimeInterval) {
        wall = wall.addingTimeInterval(seconds)
    }

    /// Phone restarts after `offFor` seconds switched off.
    func reboot(offFor: TimeInterval = 30) {
        wall = wall.addingTimeInterval(offFor)
        monotonic = 5
    }
}

private func pairedLock(_ code: String = "4821") throws -> VaultLock {
    var lock = VaultLock()
    let record = try #require(VaultCodeRecord.make(code: code, iterations: testIterations))
    let r1 = lock.pair(record)
    #expect(r1)
    return lock
}

/// Enters `n` wrong codes.
@discardableResult
private func failTimes(_ n: Int, _ lock: inout VaultLock, _ clocks: FakeClocks) -> VaultLock.AttemptResult? {
    var last: VaultLock.AttemptResult?
    for _ in 0..<n {
        last = lock.attempt("0000", at: clocks.reading)
    }
    return last
}

// MARK: - Code hash

struct VaultCodeHashTests {
    @Test(arguments: ["0000", "1234", "9999", "0420"])
    func acceptsFourDigits(code: String) {
        #expect(VaultCode.isValidFormat(code))
    }

    @Test(arguments: ["", "123", "12345", "12a4", "١٢٣٤", " 123", "12.4", "１２３４"])
    func rejectsAnythingElse(code: String) {
        #expect(!VaultCode.isValidFormat(code))
        #expect(VaultCodeRecord.make(code: code, iterations: testIterations) == nil)
    }

    @Test
    func pbkdf2MatchesKnownVector() {
        // RFC 7914 §11 PBKDF2-HMAC-SHA256 test vector ("passwd", "salt", c = 1, dkLen 32 prefix).
        let derived = VaultCode.derive(code: "passwd", salt: Data("salt".utf8), iterations: 1)
        let hex = derived.map { String(format: "%02x", $0) }.joined()
        #expect(hex == "55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc")
    }

    @Test
    func recordStoresSaltedHashNeverTheCode() throws {
        let record = try #require(VaultCodeRecord.make(code: "4821", iterations: testIterations))
        #expect(record.salt.count == VaultCode.saltLength)
        #expect(record.hash.count == VaultCode.hashLength)
        #expect(record.iterations == testIterations)
        let encoded = try JSONEncoder().encode(record)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("4821"))
        #expect(record.hash != Data("4821".utf8))
    }

    @Test
    func sameCodeGetsDifferentSaltAndHash() throws {
        let a = try #require(VaultCodeRecord.make(code: "4821", iterations: testIterations))
        let b = try #require(VaultCodeRecord.make(code: "4821", iterations: testIterations))
        #expect(a.salt != b.salt)
        #expect(a.hash != b.hash)
        #expect(a.matches("4821") && b.matches("4821"))
    }

    @Test
    func matchesOnlyTheRightCode() throws {
        let record = try #require(VaultCodeRecord.make(code: "4821", iterations: testIterations))
        #expect(record.matches("4821"))
        for wrong in ["4822", "1284", "0000", "482", "48210", ""] {
            #expect(!record.matches(wrong))
        }
    }

    @Test
    func defaultIterationsAreStrong() {
        #expect(VaultCode.defaultIterations >= 100_000)
    }

    @Test
    func constantTimeCompare() {
        #expect(VaultCode.constantTimeEquals(Data([1, 2, 3]), Data([1, 2, 3])))
        #expect(!VaultCode.constantTimeEquals(Data([1, 2, 3]), Data([1, 2, 4])))
        #expect(!VaultCode.constantTimeEquals(Data([1, 2, 3]), Data([1, 2])))
    }
}

// MARK: - Lockout + backoff

struct VaultLockoutTests {
    @Test
    func notPairedNeverUnlocks() {
        var lock = VaultLock()
        let r2 = lock.attempt("1234", at: FakeClocks().reading)
        #expect(r2 == .notPaired)
    }

    @Test
    func rightCodeUnlocks() throws {
        var lock = try pairedLock()
        let r3 = lock.attempt("4821", at: FakeClocks().reading)
        #expect(r3 == .correct)
    }

    @Test
    func badFormatDoesNotCountAsATry() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        let r4 = lock.attempt("12", at: clocks.reading)
        #expect(r4 == .badFormat)
        #expect(lock.triesLeft == 5)
    }

    @Test
    func fourWrongShowTriesLeftThenFifthLocksOneHour() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        let r5 = lock.attempt("0000", at: clocks.reading)
        #expect(r5 == .wrong(triesLeft: 4))
        let r6 = lock.attempt("1111", at: clocks.reading)
        #expect(r6 == .wrong(triesLeft: 3))
        let r7 = lock.attempt("2222", at: clocks.reading)
        #expect(r7 == .wrong(triesLeft: 2))
        let r8 = lock.attempt("3333", at: clocks.reading)
        #expect(r8 == .wrong(triesLeft: 1))
        let r9 = lock.attempt("5555", at: clocks.reading)
        #expect(r9 == .lockedOut(remaining: 3600))
        #expect(lock.isLockedOut(at: clocks.reading))
    }

    @Test
    func rightCodeIsRefusedDuringLockout() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        clocks.pass(60)
        let r10 = lock.attempt("4821", at: clocks.reading)
        #expect(r10 == .lockedOut(remaining: 3540))
    }

    @Test
    func lockoutsDouble() throws {
        #expect(LockoutPolicy.duration(forLockout: 0) == 3600)
        #expect(LockoutPolicy.duration(forLockout: 1) == 7200)
        #expect(LockoutPolicy.duration(forLockout: 2) == 14400)
        #expect(LockoutPolicy.duration(forLockout: 3) == 28800)
        #expect(LockoutPolicy.duration(forLockout: 50) == LockoutPolicy.duration(forLockout: LockoutPolicy.maxDoublings))

        var lock = try pairedLock()
        let clocks = FakeClocks()
        let r11 = failTimes(5, &lock, clocks)
        #expect(r11 == .lockedOut(remaining: 3600))
        clocks.pass(3600)
        #expect(!lock.isLockedOut(at: clocks.reading))
        let r12 = failTimes(5, &lock, clocks)
        #expect(r12 == .lockedOut(remaining: 7200))
        clocks.pass(7200)
        let r13 = failTimes(5, &lock, clocks)
        #expect(r13 == .lockedOut(remaining: 14400))
    }

    @Test
    func lockoutEndsAfterTheWait() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        clocks.pass(3599)
        #expect(lock.lockoutRemaining(at: clocks.reading) == 1)
        clocks.pass(1)
        #expect(lock.lockoutRemaining(at: clocks.reading) == 0)
        let r14 = lock.attempt("4821", at: clocks.reading)
        #expect(r14 == .correct)
    }

    @Test
    func rightCodeResetsCountAndBackoff() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        clocks.pass(3600)
        failTimes(2, &lock, clocks)
        let r15 = lock.attempt("4821", at: clocks.reading)
        #expect(r15 == .correct)
        #expect(lock.lockout.failedAttempts == 0)
        #expect(lock.lockout.lockouts == 0)
        // Next lockout is back to 1 h.
        let r16 = failTimes(5, &lock, clocks)
        #expect(r16 == .lockedOut(remaining: 3600))
    }

    @Test
    func repairingClearsLockout() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        let r17 = lock.pair(VaultCodeRecord.make(code: "7777", iterations: testIterations))
        #expect(r17)
        #expect(!lock.isLockedOut(at: clocks.reading))
        let r18 = lock.attempt("7777", at: clocks.reading)
        #expect(r18 == .correct)
        let r19 = lock.pair(VaultCodeRecord.make(code: "77", iterations: testIterations))
        #expect(!r19)
    }
}

// MARK: - Clock tamper

struct VaultClockTamperTests {
    @Test
    func movingWallClockForwardDoesNotShortenLockout() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        clocks.pass(60)
        clocks.setWallClock(by: 2 * 24 * 3600) // +2 days
        #expect(lock.lockoutRemaining(at: clocks.reading) == 3540)
        let r20 = lock.attempt("4821", at: clocks.reading)
        #expect(r20 == .lockedOut(remaining: 3540))
    }

    @Test
    func movingWallClockBackDoesNotFreezeOrBreakIt() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        clocks.setWallClock(by: -30 * 24 * 3600)
        clocks.pass(600)
        #expect(lock.lockoutRemaining(at: clocks.reading) == 3000)
    }

    @Test
    func rebootPlusClockForwardGainsNothing() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        clocks.pass(600)
        lock.checkpoint(at: clocks.reading) // 3000 s left, banked
        clocks.reboot(offFor: 10)
        clocks.setWallClock(by: 5 * 3600)
        // Only the 5 s since boot can be trusted.
        #expect(lock.lockoutRemaining(at: clocks.reading) == 2995)
    }

    @Test
    func rebootWithClockSetBackGainsNothing() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        clocks.reboot(offFor: 10)
        clocks.setWallClock(by: -3600)
        #expect(lock.lockoutRemaining(at: clocks.reading) == 3600)
    }

    @Test
    func honestRebootCountsTimeSinceBootThenKeepsTicking() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        failTimes(5, &lock, clocks)
        clocks.pass(1000)
        lock.checkpoint(at: clocks.reading)
        clocks.reboot(offFor: 60)
        clocks.pass(100) // 105 s since boot
        #expect(lock.lockoutRemaining(at: clocks.reading) == 2600 - 105)
        lock.checkpoint(at: clocks.reading)
        clocks.pass(2495)
        #expect(lock.lockoutRemaining(at: clocks.reading) == 0)
    }

    @Test
    func wallFloorOnlyMovesForward() throws {
        var lock = try pairedLock()
        let clocks = FakeClocks()
        lock.checkpoint(at: clocks.reading)
        let floor = lock.lockout.wallFloor
        clocks.setWallClock(by: -86400)
        lock.checkpoint(at: clocks.reading)
        #expect(lock.lockout.wallFloor == floor)
        clocks.pass(10)
        clocks.setWallClock(by: 86400)
        lock.checkpoint(at: clocks.reading)
        #expect(lock.lockout.wallFloor > floor)
    }

    @Test
    func trustedElapsedRules() {
        let floor = Date(timeIntervalSince1970: 0)
        let start = ClockReading(monotonic: 1000, wall: Date(timeIntervalSince1970: 10_000))
        // Same boot: monotonic only.
        #expect(TrustedClock.elapsed(from: start, to: ClockReading(monotonic: 1060, wall: Date(timeIntervalSince1970: 99_999)), wallFloor: floor) == 60)
        // Reboot: min(since boot, wall since start).
        #expect(TrustedClock.elapsed(from: start, to: ClockReading(monotonic: 20, wall: Date(timeIntervalSince1970: 10_500)), wallFloor: floor) == 20)
        #expect(TrustedClock.elapsed(from: start, to: ClockReading(monotonic: 900, wall: Date(timeIntervalSince1970: 10_300)), wallFloor: floor) == 300)
        // Reboot with the wall clock behind the floor: nothing.
        #expect(TrustedClock.elapsed(from: start, to: ClockReading(monotonic: 900, wall: Date(timeIntervalSince1970: 10_300)), wallFloor: Date(timeIntervalSince1970: 20_000)) == 0)
    }
}

// MARK: - Persistence (Keychain stand-in)

struct VaultLockServiceTests {
    @Test
    func pairingSavesOnlyAHash() throws {
        let store = InMemorySecureStore()
        let service = VaultLockService(store: store, clock: { FakeClocks().reading }, iterations: testIterations)
        #expect(!service.isPaired)
        #expect(service.pair("4821"))
        #expect(service.isPaired)
        let saved = try #require(store.data(forKey: VaultLockService.recordKey))
        #expect(!String(decoding: saved, as: UTF8.self).contains("4821"))
        #expect(!service.pair("48"))
    }

    @Test
    func failedTriesSurviveRelaunch() throws {
        let store = InMemorySecureStore()
        let clocks = FakeClocks()
        let first = VaultLockService(store: store, clock: { clocks.reading }, iterations: testIterations)
        first.pair("4821")
        for _ in 0..<4 { _ = first.attempt("0000") }

        // App killed and opened again: the count is still 4.
        let second = VaultLockService(store: store, clock: { clocks.reading }, iterations: testIterations)
        #expect(second.isPaired)
        #expect(second.triesLeft == 1)
        #expect(second.attempt("0000") == .lockedOut(remaining: 3600))

        clocks.pass(1800)
        second.checkpoint()
        let third = VaultLockService(store: store, clock: { clocks.reading }, iterations: testIterations)
        #expect(third.lockoutRemaining() == 1800)
        #expect(third.attempt("4821") == .lockedOut(remaining: 1800))
    }

    @Test
    func keychainWriteFailureRefusesPairing() {
        let store = InMemorySecureStore()
        store.failWrites = true
        let service = VaultLockService(store: store, clock: { FakeClocks().reading }, iterations: testIterations)
        #expect(!service.pair("4821"))
        #expect(!service.isPaired)
        #expect(service.lastSaveError != nil)
    }

    @Test
    func corruptLockoutBlobFallsBackToFreshState() throws {
        let store = InMemorySecureStore()
        let clocks = FakeClocks()
        VaultLockService(store: store, clock: { clocks.reading }, iterations: testIterations).pair("4821")
        try store.setData(Data("garbage".utf8), forKey: VaultLockService.lockoutKey)
        let service = VaultLockService(store: store, clock: { clocks.reading }, iterations: testIterations)
        #expect(service.isPaired)
        #expect(service.attempt("4821") == .correct)
    }
}

// MARK: - Unlock window

struct UnlockWindowTests {
    @Test
    func opensForTwoMinutes() {
        let clocks = FakeClocks()
        var window = UnlockWindow()
        #expect(window.phase(at: clocks.reading) == .closed)
        window.open(at: clocks.reading)
        #expect(window.isOpen(at: clocks.reading))
        #expect(window.remaining(at: clocks.reading) == 120)
        clocks.pass(119)
        #expect(window.isOpen(at: clocks.reading))
        clocks.pass(1)
        #expect(!window.isOpen(at: clocks.reading))
        let r21 = window.expireIfNeeded(at: clocks.reading)
        #expect(r21)
        let r22 = window.expireIfNeeded(at: clocks.reading)
        #expect(!r22)
    }

    @Test
    func oneChangeClosesIt() {
        let clocks = FakeClocks()
        var window = UnlockWindow()
        window.open(at: clocks.reading)
        let r23 = window.consume(at: clocks.reading)
        #expect(r23)
        #expect(!window.isOpen(at: clocks.reading))
        let r24 = window.consume(at: clocks.reading)
        #expect(!r24)
        // Closing by use is not an expiry.
        let r25 = window.expireIfNeeded(at: clocks.reading)
        #expect(!r25)
    }

    @Test
    func wallClockCannotStretchIt() {
        let clocks = FakeClocks()
        var window = UnlockWindow()
        window.open(at: clocks.reading)
        clocks.setWallClock(by: -3600)
        clocks.pass(121)
        #expect(!window.isOpen(at: clocks.reading))
    }

    @Test
    func rebootClosesIt() {
        let clocks = FakeClocks()
        var window = UnlockWindow()
        window.open(at: clocks.reading)
        clocks.reboot(offFor: 1)
        #expect(window.phase(at: clocks.reading) == .closed)
    }

    @Test
    func installsUseTheOneChangeAndGetAFreshTwoMinutes() {
        let clocks = FakeClocks()
        var window = UnlockWindow()
        let refused = window.spendOnInstalls(at: clocks.reading)
        #expect(!refused) // closed: refused
        window.open(at: clocks.reading)
        clocks.pass(30)
        let spent = window.spendOnInstalls(at: clocks.reading)
        #expect(spent)
        #expect(window.allowsInstalls(at: clocks.reading))
        #expect(!window.isOpen(at: clocks.reading)) // no second change
        #expect(window.remaining(at: clocks.reading) == 120)
        let again = window.spendOnInstalls(at: clocks.reading)
        #expect(!again) // one installs window at a time
        clocks.pass(119)
        #expect(window.allowsInstalls(at: clocks.reading))
        clocks.pass(1)
        #expect(!window.allowsInstalls(at: clocks.reading))
        let expired = window.expireIfNeeded(at: clocks.reading)
        #expect(expired) // caller re-denies installs
    }

    @Test
    func wallClockCannotStretchInstalls() {
        let clocks = FakeClocks()
        var window = UnlockWindow()
        window.open(at: clocks.reading)
        window.spendOnInstalls(at: clocks.reading)
        clocks.setWallClock(by: -86_400)
        clocks.pass(121)
        #expect(!window.allowsInstalls(at: clocks.reading))
    }

    @Test
    func lockNowClosesEverything() {
        let clocks = FakeClocks()
        var window = UnlockWindow()
        window.open(at: clocks.reading)
        window.spendOnInstalls(at: clocks.reading)
        window.close()
        #expect(window.phase(at: clocks.reading) == .closed)
    }
}
