import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

/// On-device self-diagnosis: the extension records each run, Home shows it.
struct SafariDiagnosticsTests {
    private func makeStorage() throws -> (StorageService, UserDefaults, String) {
        let suiteName = "SafariDiagnosticsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        return (StorageService(suiteName: suiteName) { _ in defaults }, defaults, suiteName)
    }

    @Test
    func nothingSavedGivesDefaultsWithOneRulePerDomain() throws {
        let (storage, defaults, suite) = try makeStorage()
        defer { defaults.removePersistentDomain(forName: suite) }
        let output = ContentBlockerRules.output(storage: storage)
        #expect(output.source == .defaults)
        #expect(output.ruleCount == AppConfiguration.defaultBlockedDomains.count)
        #expect(output.data == ContentBlockerRules.jsonData(storage: storage))
    }

    @Test
    func savedListIsReportedAsSaved() throws {
        let (storage, defaults, suite) = try makeStorage()
        defer { defaults.removePersistentDomain(forName: suite) }
        try storage.save(BlockSettings(blockedDomains: ["example.com"], blockedKeywords: ["shorts"], isBlockingEnabled: true))
        let output = ContentBlockerRules.output(storage: storage)
        #expect(output.source == .saved)
        #expect(output.ruleCount == 2)
    }

    @Test
    func pausedIsReportedAsPlaceholder() throws {
        let (storage, defaults, suite) = try makeStorage()
        defer { defaults.removePersistentDomain(forName: suite) }
        try storage.save(BlockSettings(blockedDomains: ["example.com"], blockedKeywords: [], isBlockingEnabled: false))
        let output = ContentBlockerRules.output(storage: storage)
        #expect(output.source == .placeholder)
        #expect(output.ruleCount == 1)
    }

    @Test
    func corruptSavedBlobFallsBackToDefaults() throws {
        let (storage, defaults, suite) = try makeStorage()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not json".utf8), forKey: AppConfiguration.storageKey)
        #expect(storage.loadSaved() == nil)
        #expect(ContentBlockerRules.output(storage: storage).source == .defaults)
    }

    @Test
    func extensionRunRoundTrips() throws {
        let (storage, defaults, suite) = try makeStorage()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(storage.loadExtensionRun() == nil)
        let record = ExtensionRunRecord(ranAt: Date(timeIntervalSince1970: 1_000), ruleCount: 42, byteCount: 10_273, source: .defaults, buildNumber: "6")
        storage.saveExtensionRun(record)
        #expect(storage.loadExtensionRun() == record)
    }

    private let time: (Date) -> String = { _ in "3:04 PM" }

    @Test
    func neverRanSaysSo() {
        let diag = SafariDiagnostics(extensionRun: nil, lastReloadAt: nil, lastReloadError: nil, currentBuild: "6")
        #expect(!diag.looksHealthy)
        #expect(diag.lines(formatTime: time) == ["Safari has not asked WebLock for its list yet."])
    }

    @Test
    func healthyRunShowsRulesBuildAndReload() {
        let run = ExtensionRunRecord(ranAt: Date(), ruleCount: 42, byteCount: 1, source: .defaults, buildNumber: "6")
        let diag = SafariDiagnostics(extensionRun: run, lastReloadAt: Date(), lastReloadError: nil, currentBuild: "6")
        #expect(diag.looksHealthy)
        #expect(!diag.isStale)
        #expect(diag.lines(formatTime: time) == [
            "Safari loaded 42 rules at 3:04 PM · build 6.",
            "Last reload OK at 3:04 PM.",
        ])
    }

    @Test
    func olderBuildIsStale() {
        let run = ExtensionRunRecord(ranAt: Date(), ruleCount: 42, byteCount: 1, source: .saved, buildNumber: "5")
        let diag = SafariDiagnostics(extensionRun: run, lastReloadAt: nil, lastReloadError: nil, currentBuild: "6")
        #expect(diag.isStale)
        #expect(!diag.looksHealthy)
        #expect(diag.lines(formatTime: time).contains("That was an older build. This is build 6."))
    }

    @Test
    func reloadErrorIsShownAndUnhealthy() {
        let run = ExtensionRunRecord(ranAt: Date(), ruleCount: 42, byteCount: 1, source: .saved, buildNumber: "6")
        let diag = SafariDiagnostics(extensionRun: run, lastReloadAt: nil, lastReloadError: "Boom", currentBuild: "6")
        #expect(!diag.looksHealthy)
        #expect(diag.lines(formatTime: time).last == "Last reload failed: Boom")
    }

    @Test
    func fallbackPrefersBundledListOverLastResort() throws {
        let bundled = try ContentBlockerRules.defaultListJSON()
        let output = ContentBlockerRules.fallbackOutput(bundled: bundled)
        #expect(output.source == .bundled)
        #expect(output.data == bundled)
        #expect(output.ruleCount == AppConfiguration.defaultBlockedDomains.count)
    }

    @Test(arguments: [nil, Data(), Data("[]".utf8), Data("not json".utf8)] as [Data?])
    func unreadableBundledListFallsToLastResort(bundled: Data?) {
        let output = ContentBlockerRules.fallbackOutput(bundled: bundled)
        #expect(output.source == .lastResort)
        #expect(output.ruleCount == 1)
    }

    @Test
    func bundledRunIsShownAndNotHealthy() {
        let run = ExtensionRunRecord(ranAt: Date(), ruleCount: 21, byteCount: 1, source: .bundled, buildNumber: "7")
        let diag = SafariDiagnostics(extensionRun: run, lastReloadAt: nil, lastReloadError: nil, currentBuild: "7")
        #expect(!diag.looksHealthy)
        #expect(diag.lines(formatTime: time).contains("It used the built-in default list. Tap Reload to load yours."))
    }

    @Test
    func retriedReloadShowsTries() {
        let run = ExtensionRunRecord(ranAt: Date(), ruleCount: 21, byteCount: 1, source: .defaults, buildNumber: "7")
        let ok = SafariDiagnostics(extensionRun: run, lastReloadAt: Date(), lastReloadError: nil, currentBuild: "7", lastReloadAttempts: 2)
        #expect(ok.looksHealthy)
        #expect(ok.lines(formatTime: time).last == "Last reload OK at 3:04 PM after 2 tries.")
        let failed = SafariDiagnostics(extensionRun: run, lastReloadAt: nil, lastReloadError: "Boom", currentBuild: "7", lastReloadAttempts: 4)
        #expect(!failed.looksHealthy)
        #expect(failed.lines(formatTime: time).last == "Last reload failed after 4 tries: Boom")
    }

    @Test
    func outdatedReloadIsNotHealthy() {
        let run = ExtensionRunRecord(ranAt: Date(), ruleCount: 21, byteCount: 1, source: .defaults, buildNumber: "7")
        let diag = SafariDiagnostics(extensionRun: run, lastReloadAt: Date(), lastReloadError: nil, currentBuild: "7", reloadOutdated: true)
        #expect(!diag.looksHealthy)
        #expect(diag.lines(formatTime: time).last == "iOS or WebLock changed since then. Reload needed.")
    }

    @Test
    func placeholderIsNotHealthy() {
        let run = ExtensionRunRecord(ranAt: Date(), ruleCount: 1, byteCount: 1, source: .placeholder, buildNumber: "6")
        let diag = SafariDiagnostics(extensionRun: run, lastReloadAt: nil, lastReloadError: nil, currentBuild: "6")
        #expect(!diag.looksHealthy)
        #expect(diag.lines(formatTime: time).contains("Blocking is paused, so the list is empty."))
    }
}
