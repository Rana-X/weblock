// App-hosted only (xcodebuild test, Debug = Screen Time build). Empty under `swift test`.
#if canImport(KeywordBlockerApp) && !canImport(KeywordBlockerCore) && SCREEN_TIME
import Foundation
import Testing
@testable import KeywordBlockerApp

/// The Screen Time build's lock: vault code → 2-min, one-change window. No tap path.
@MainActor
struct VaultViewModelTests {
    final class Clocks {
        var reading = ClockReading(monotonic: 10_000, wall: Date(timeIntervalSince1970: 1_800_000_000))
        func pass(_ seconds: TimeInterval) {
            reading = ClockReading(monotonic: reading.monotonic + seconds, wall: reading.wall.addingTimeInterval(seconds))
        }
    }

    private func makeModel(paired: Bool = true, setUp: Bool = true) throws -> (BlockerViewModel, Clocks, () -> Void) {
        let suite = "VaultViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let storage = StorageService(suiteName: suite) { _ in defaults }
        try storage.save(BlockSettings(
            blockedDomains: AppConfiguration.defaultBlockedDomains,
            blockedKeywords: ["shorts"],
            isBlockingEnabled: true
        ))
        storage.isOnboardingComplete = setUp
        let clocks = Clocks()
        let vault = VaultLockService(store: InMemorySecureStore(), clock: { clocks.reading }, iterations: 1_000)
        if paired { vault.pair("4821") }
        let model = BlockerViewModel(
            storageService: storage,
            vaultService: vault,
            reloadAction: {},
            stateLookupAction: { false }
        )
        return (model, clocks, { defaults.removePersistentDomain(forName: suite) })
    }

    @Test
    func lockedRemoveIsRefused() throws {
        let (model, _, cleanup) = try makeModel()
        defer { cleanup() }
        #expect(!model.isUnlocked)
        model.removeDomain("hianime.to")
        #expect(model.blockedDomains.contains("hianime.to"))
    }

    @Test
    func addingIsFreeWhileLocked() throws {
        let (model, _, cleanup) = try makeModel()
        defer { cleanup() }
        model.newDomain = "example.org"
        model.addDomain()
        #expect(model.blockedDomains.contains("example.org"))
    }

    @Test
    func rightCodeAllowsExactlyOneChange() throws {
        let (model, _, cleanup) = try makeModel()
        defer { cleanup() }
        #expect(model.enterVaultCode("4821") == .correct)
        #expect(model.isUnlocked)
        model.removeDomain("hianime.to")
        #expect(!model.blockedDomains.contains("hianime.to"))
        #expect(!model.isUnlocked)
        model.removeDomain("zoro.to")
        #expect(model.blockedDomains.contains("zoro.to"))
    }

    @Test
    func windowRelocksAfterTwoMinutes() throws {
        let (model, clocks, cleanup) = try makeModel()
        defer { cleanup() }
        model.enterVaultCode("4821")
        clocks.pass(119)
        model.tick()
        #expect(model.isUnlocked)
        clocks.pass(2)
        model.tick()
        #expect(!model.isUnlocked)
        #expect(model.message == "Locked again.")
    }

    @Test
    func turningOffNeedsTheCode() throws {
        let (model, _, cleanup) = try makeModel()
        defer { cleanup() }
        model.setBlockingEnabled(false)
        #expect(model.isBlockingEnabled)
        model.enterVaultCode("4821")
        model.setBlockingEnabled(false)
        #expect(!model.isBlockingEnabled)
        #expect(!model.isUnlocked)
    }

    @Test
    func fiveWrongCodesLockOutForAnHour() throws {
        let (model, clocks, cleanup) = try makeModel()
        defer { cleanup() }
        #expect(model.enterVaultCode("0000") == .wrong(triesLeft: 4))
        for _ in 0..<3 { model.enterVaultCode("0000") }
        #expect(model.enterVaultCode("0000") == .lockedOut(remaining: 3600))
        #expect(model.isLockedOut)
        #expect(model.lockoutRemaining == 3600)
        clocks.pass(600)
        #expect(model.enterVaultCode("4821") == .lockedOut(remaining: 3000))
        #expect(!model.isUnlocked)
    }

    @Test
    func appChangesSpendTheOneChangeAndEndWithTheWindow() throws {
        let (model, clocks, cleanup) = try makeModel()
        defer { cleanup() }
        model.allowAppChanges()
        #expect(!model.areAppChangesAllowed)

        model.enterVaultCode("4821")
        model.allowAppChanges()
        #expect(model.areAppChangesAllowed)
        #expect(!model.isUnlocked)
        model.removeDomain("hianime.to")
        #expect(model.blockedDomains.contains("hianime.to"))

        clocks.pass(121)
        model.tick()
        #expect(!model.areAppChangesAllowed)
    }

    @Test
    func lockNowClosesTheWindow() throws {
        let (model, _, cleanup) = try makeModel()
        defer { cleanup() }
        model.enterVaultCode("4821")
        model.lockNow()
        #expect(!model.isUnlocked)
    }

    @Test
    func codeCanOnlyBePairedDuringSetup() throws {
        let (done, _, cleanupDone) = try makeModel()
        defer { cleanupDone() }
        #expect(done.isSetUp)
        #expect(!done.pairVaultCode("1111"))
        #expect(done.enterVaultCode("1111") != .correct)

        // Updating from the Safari-only 1.1: onboarding done, no code → setup again.
        let (upgrader, _, cleanupUpgrader) = try makeModel(paired: false, setUp: true)
        defer { cleanupUpgrader() }
        #expect(!upgrader.isSetUp)
        #expect(upgrader.pairVaultCode("1111"))
        #expect(upgrader.isSetUp)
    }

    @Test
    func onboardingWontLockWithoutACode() async throws {
        let (model, _, cleanup) = try makeModel(paired: false, setUp: false)
        defer { cleanup() }
        await model.completeOnboarding()
        #expect(!model.isOnboardingComplete)
        #expect(model.pairVaultCode("2580"))
        await model.completeOnboarding()
        #expect(model.isOnboardingComplete)
        #expect(model.isSetUp)
        #expect(model.isBlockingEnabled)
        #expect(model.blockedDomains.contains("crunchyroll.com"))
    }
}
#endif
