import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

/// Retry with backoff and "iOS / app changed since the last reload".
struct ReloadPolicyTests {
    struct Boom: LocalizedError { var errorDescription: String? { "helper unavailable" } }

    final class Log: @unchecked Sendable {
        var calls = 0
        var slept: [TimeInterval] = []
    }

    @Test
    func defaultBackoffIsThreeRetries() {
        #expect(ReloadPolicy.retryDelays == [3, 6, 15])
    }

    /// FB17959360: no two reload calls closer than 3 s, retries included.
    @Test
    func retriesNeverComeFasterThanTheMinimumGap() {
        #expect(ReloadPolicy.minimumGap >= 3)
        #expect(ReloadPolicy.retryDelays.allSatisfy { $0 >= ReloadPolicy.minimumGap })
    }

    @Test
    func firstTrySucceedsWithoutWaiting() async {
        let log = Log()
        let outcome = await ReloadPolicy.runWithRetry(sleep: { log.slept.append($0) }) { log.calls += 1 }
        #expect(outcome == .init(attempts: 1, errorMessage: nil))
        #expect(log.slept.isEmpty)
    }

    @Test
    func retriesUntilSuccess() async {
        let log = Log()
        let outcome = await ReloadPolicy.runWithRetry(sleep: { log.slept.append($0) }) {
            log.calls += 1
            if log.calls < 3 { throw Boom() }
        }
        #expect(outcome.succeeded)
        #expect(outcome.attempts == 3)
        #expect(log.slept == [3, 6])
    }

    @Test
    func givesUpAfterThreeRetriesWithLastError() async {
        let log = Log()
        let outcome = await ReloadPolicy.runWithRetry(sleep: { log.slept.append($0) }) {
            log.calls += 1
            throw Boom()
        }
        #expect(!outcome.succeeded)
        #expect(outcome.attempts == 4)
        #expect(outcome.errorMessage == "helper unavailable")
        #expect(log.slept == [3, 6, 15])
    }

    private func metadata(os: String?, build: String?, reloaded: Bool = true) -> ReloadMetadata {
        ReloadMetadata(
            lastSuccessfulReloadAt: reloaded ? Date() : nil,
            lastReloadErrorMessage: nil,
            lastKnownExtensionEnabled: true,
            lastSuccessfulReloadOSVersion: os,
            lastSuccessfulReloadBuild: build
        )
    }

    @Test
    func sameVersionAndBuildNeedsNoReload() {
        #expect(!ReloadPolicy.versionChanged(since: metadata(os: "27.3.0", build: "7"), osVersion: "27.3.0", build: "7"))
    }

    @Test(arguments: [
        ("27.2.0", "7"), // iOS updated
        ("27.3.0", "6"), // app updated
        (nil, nil),      // reloaded by build ≤6, which didn't record versions
    ] as [(String?, String?)])
    func changedVersionOrBuildNeedsReload(os: String?, build: String?) {
        #expect(ReloadPolicy.versionChanged(since: metadata(os: os, build: build), osVersion: "27.3.0", build: "7"))
    }

    @Test
    func neverReloadedNeedsReload() {
        #expect(ReloadPolicy.versionChanged(since: .empty, osVersion: "27.3.0", build: "7"))
    }

    @Test
    func oldMetadataWithoutNewFieldsStillDecodes() throws {
        let old = #"{"lastSuccessfulReloadAt":0,"lastKnownExtensionEnabled":true}"#
        let decoded = try JSONDecoder().decode(ReloadMetadata.self, from: Data(old.utf8))
        #expect(decoded.lastKnownExtensionEnabled == true)
        #expect(decoded.lastSuccessfulReloadOSVersion == nil)
        #expect(decoded.lastReloadAttempts == nil)
    }

    // MARK: Launch / foreground reload only when needed

    private func diagnostics(ran: Bool = true, runBuild: String? = "8", outdated: Bool = false) -> SafariDiagnostics {
        SafariDiagnostics(
            extensionRun: ran
                ? ExtensionRunRecord(ranAt: Date(), ruleCount: 21, byteCount: 1, source: .saved, buildNumber: runBuild)
                : nil,
            lastReloadAt: Date(),
            lastReloadError: nil,
            currentBuild: "8",
            reloadOutdated: outdated
        )
    }

    @Test
    func healthySameListNeedsNoReload() {
        #expect(ReloadPolicy.reloadReason(diagnostics: diagnostics(), lastListFingerprint: "a", currentListFingerprint: "a") == nil)
    }

    @Test
    func versionChangeWins() {
        #expect(ReloadPolicy.reloadReason(diagnostics: diagnostics(outdated: true), lastListFingerprint: "a", currentListFingerprint: "a") == .versionChanged)
    }

    @Test
    func extensionNotRunForThisBuildNeedsReload() {
        #expect(ReloadPolicy.reloadReason(diagnostics: diagnostics(ran: false), lastListFingerprint: "a", currentListFingerprint: "a") == .extensionNotRunThisBuild)
        #expect(ReloadPolicy.reloadReason(diagnostics: diagnostics(runBuild: "7"), lastListFingerprint: "a", currentListFingerprint: "a") == .extensionNotRunThisBuild)
    }

    @Test
    func listChangeNeedsReload() {
        #expect(ReloadPolicy.reloadReason(diagnostics: diagnostics(), lastListFingerprint: "a", currentListFingerprint: "b") == .listChanged)
        // Build 7 never stored a fingerprint.
        #expect(ReloadPolicy.reloadReason(diagnostics: diagnostics(), lastListFingerprint: nil, currentListFingerprint: "b") == .listChanged)
    }

    @Test
    func fingerprintIsStableAndSensitive() throws {
        let compiler = BlockRuleCompiler()
        let a = try compiler.compileJSONData(from: .defaultValue)
        let b = try compiler.compileJSONData(from: .defaultValue)
        var more = BlockSettings.defaultValue
        more.blockedDomains.append("example.org")
        let c = try compiler.compileJSONData(from: more)
        #expect(ReloadPolicy.fingerprint(a) == ReloadPolicy.fingerprint(b))
        #expect(ReloadPolicy.fingerprint(a) != ReloadPolicy.fingerprint(c))
        #expect(ReloadPolicy.fingerprint(Data()) == "cbf29ce484222325") // FNV-1a 64 offset basis
    }

    @Test
    func osVersionStringFormat() {
        let v = OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)
        #expect(ReloadPolicy.osVersionString(v) == "27.3.0")
    }
}
