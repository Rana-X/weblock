import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

/// Upgrades from builds that had the 24h wait: the old saved lock state must not matter.
struct LegacyLockStateTests {
    private func makeStorage() throws -> (StorageService, UserDefaults, String) {
        let suiteName = "StorageServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        return (StorageService(suiteName: suiteName) { _ in defaults }, defaults, suiteName)
    }

    @Test
    func oldWaitStateIsRemovedAndSettingsSurvive() throws {
        let (storage, defaults, suiteName) = try makeStorage()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = BlockSettings(blockedDomains: ["youtube.com"], blockedKeywords: ["shorts"], isBlockingEnabled: true)
        try storage.save(settings)
        // Shape written by builds 1–3: {"cooldownRequestedAt": <date>, "unlockedUntil": <date>}.
        let old = #"{"cooldownRequestedAt":786000000,"unlockedUntil":786000600}"#
        defaults.set(Data(old.utf8), forKey: AppConfiguration.legacyLockStateKey)

        storage.removeLegacyLockState()

        #expect(defaults.object(forKey: AppConfiguration.legacyLockStateKey) == nil)
        #expect(storage.load() == settings.normalized())
    }

    @Test
    func corruptOrMissingOldStateIsHarmless() throws {
        let (storage, defaults, suiteName) = try makeStorage()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        storage.removeLegacyLockState() // nothing saved: no-op
        defaults.set("not json", forKey: AppConfiguration.legacyLockStateKey)
        storage.removeLegacyLockState()
        #expect(defaults.object(forKey: AppConfiguration.legacyLockStateKey) == nil)
    }
}
