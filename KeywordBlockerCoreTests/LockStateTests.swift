import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

struct CooldownTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let hour: TimeInterval = 3600

    @Test
    func newStateIsLockedWithNoRequest() {
        let state = LockState.locked
        #expect(!state.isUnlocked(at: start))
        #expect(state.cooldownStatus(at: start) == .none)
        #expect(state.claimingCooldown(at: start) == nil)
    }

    @Test
    func requestWaits24Hours() {
        let state = LockState.locked.requestingCooldown(at: start)
        #expect(state.cooldownStatus(at: start) == .waiting(remaining: 24 * hour))
        #expect(state.cooldownStatus(at: start + 23 * hour) == .waiting(remaining: hour))
        #expect(state.claimingCooldown(at: start + 23.99 * hour) == nil)
    }

    @Test
    func readyAfter24HoursThenUnlocksForASession() throws {
        let state = LockState.locked.requestingCooldown(at: start)
        let readyAt = start + 24 * hour
        #expect(state.cooldownStatus(at: readyAt) == .ready(expiresIn: hour))

        let unlocked = try #require(state.claimingCooldown(at: readyAt + 60))
        #expect(unlocked.isUnlocked(at: readyAt + 60))
        #expect(unlocked.cooldownRequestedAt == nil)
        #expect(unlocked.isUnlocked(at: readyAt + 60 + AppConfiguration.unlockSessionDuration - 1))
        #expect(!unlocked.isUnlocked(at: readyAt + 60 + AppConfiguration.unlockSessionDuration))
    }

    @Test
    func readyRequestExpiresAfterClaimWindow() {
        let state = LockState.locked.requestingCooldown(at: start)
        let late = start + 25 * hour + 1
        #expect(state.cooldownStatus(at: late) == .expired)
        #expect(state.claimingCooldown(at: late) == nil)
        #expect(state.pruned(at: late).cooldownRequestedAt == nil)
    }

    @Test
    func cancelClearsTheRequest() {
        let state = LockState.locked.requestingCooldown(at: start).cancellingCooldown()
        #expect(state.cooldownStatus(at: start + 30 * hour) == .none)
    }

    @Test
    func requestingAgainDoesNotResetTheTimer() {
        let first = LockState.locked.requestingCooldown(at: start)
        let again = first.requestingCooldown(at: start + 10 * hour)
        #expect(again.cooldownRequestedAt == start)
    }

    @Test
    func clockMovedBackwardsCannotShortenTheWait() {
        let state = LockState.locked.requestingCooldown(at: start)
        // User sets the clock back a day, then forward again: the wait restarts from "now".
        #expect(state.cooldownStatus(at: start - 24 * hour) == .waiting(remaining: 24 * hour))
        let reset = state.requestingCooldown(at: start - 24 * hour)
        #expect(reset.cooldownRequestedAt == start - 24 * hour)
    }

    @Test
    func claimedSessionRelocks() throws {
        let readyAt = start + 24 * hour
        let unlocked = try #require(LockState.locked.requestingCooldown(at: start).claimingCooldown(at: readyAt))
        #expect(unlocked.isUnlocked(at: readyAt + 5 * 60))
        #expect(unlocked.cooldownRequestedAt == nil)
        #expect(unlocked.unlockRemaining(at: readyAt + 60) == AppConfiguration.unlockSessionDuration - 60)
        #expect(!unlocked.relocked().isUnlocked(at: readyAt + 60))
        #expect(!unlocked.isUnlocked(at: readyAt - 60))
    }

    @Test
    func lockStateRoundTripsThroughStorage() throws {
        let suiteName = "LockStateTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let storage = StorageService(suiteName: suiteName) { _ in defaults }
        #expect(storage.loadLockState() == .locked)

        let state = LockState(cooldownRequestedAt: start, unlockedUntil: start + 600)
        try storage.saveLockState(state)
        #expect(storage.loadLockState() == state)
        defaults.removePersistentDomain(forName: suiteName)
    }
}
