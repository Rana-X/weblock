// App-hosted only (xcodebuild test): exercises BlockerViewModel. Empty under `swift test`.
#if canImport(KeywordBlockerApp) && !canImport(KeywordBlockerCore)
import Foundation
import Testing
@testable import KeywordBlockerApp

/// Regression: build 5 on device. Safari compiles a content blocker on its own only once;
/// after a failed first compile (build 4's empty list) only `reloadContentBlocker` loads
/// the list. "Check again" / the switch turning on must trigger that reload.
@MainActor
struct SafariReloadTests {
    struct HelperError: LocalizedError { var errorDescription: String? { "Couldn't communicate with a helper application." } }

    final class Counter {
        var reloads = 0
        var enabled = false
        /// Reloads that throw before one succeeds (Int.max = always fail).
        var failuresLeft = 0
        var slept: [TimeInterval] = []
    }

    private func makeModel(
        _ counter: Counter,
        extensionRan: Bool = false,
        storageSuite: String? = nil,
        osVersion: String = "27.3.0"
    ) throws -> (BlockerViewModel, UserDefaults, String) {
        let suite = storageSuite ?? "SafariReloadTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let storage = StorageService(suiteName: suite) { _ in defaults }
        if extensionRan {
            storage.saveExtensionRun(ExtensionRunRecord(
                ranAt: Date(), ruleCount: 42, byteCount: 1, source: .defaults,
                buildNumber: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
            ))
        }
        let model = BlockerViewModel(
            storageService: storage,
            reloadAction: {
                counter.reloads += 1
                if counter.failuresLeft > 0 {
                    counter.failuresLeft -= 1
                    throw HelperError()
                }
            },
            stateLookupAction: { counter.enabled },
            retrySleep: { counter.slept.append($0) },
            osVersion: osVersion
        )
        return (model, defaults, suite)
    }

    @Test
    func switchTurningOnReloadsSafari() async throws {
        let counter = Counter()
        let (model, defaults, suite) = try makeModel(counter)
        defer { defaults.removePersistentDomain(forName: suite) }

        await model.refreshExtensionState() // off
        #expect(counter.reloads == 0)

        counter.enabled = true // user flips "Allow Extension"
        await model.refreshExtensionState()
        #expect(counter.reloads == 1)
        #expect(model.safariStatus == .on)
    }

    @Test
    func onButSafariNeverRanExtensionReloads() async throws {
        let counter = Counter()
        counter.enabled = true
        let (model, defaults, suite) = try makeModel(counter)
        defer { defaults.removePersistentDomain(forName: suite) }

        await model.refreshExtensionState() // first look: off→on
        await model.refreshExtensionState() // still on, extension still never ran
        #expect(counter.reloads == 2)
        #expect(model.safariNeedsList)
    }

    @Test
    func onAndHealthyDoesNotReloadAgain() async throws {
        let counter = Counter()
        counter.enabled = true
        let (model, defaults, suite) = try makeModel(counter, extensionRan: true)
        defer { defaults.removePersistentDomain(forName: suite) }

        await model.refreshExtensionState() // off→on: reload once
        await model.refreshExtensionState() // on, this build ran: no reload
        #expect(counter.reloads == 1)
        #expect(!model.safariNeedsList)
    }

    @Test
    func overlappingRefreshesShareOneReload() async throws {
        let counter = Counter()
        counter.enabled = true
        let (model, defaults, suite) = try makeModel(counter, extensionRan: true)
        defer { defaults.removePersistentDomain(forName: suite) }

        async let a: Void = model.refreshAll()
        async let b: Void = model.refreshAll()
        _ = await (a, b)
        #expect(counter.reloads <= 2)
        #expect(counter.reloads >= 1)
    }

    @Test
    func transientFailureIsRetriedWithBackoff() async throws {
        let counter = Counter()
        counter.enabled = true
        counter.failuresLeft = 2
        let (model, defaults, suite) = try makeModel(counter, extensionRan: true)
        defer { defaults.removePersistentDomain(forName: suite) }

        await model.refreshAll()
        #expect(counter.reloads == 3)
        #expect(counter.slept == [1, 4])
        #expect(model.safariDiagnostics.lastReloadError == nil)
        #expect(model.safariDiagnostics.lastReloadAttempts == 3)
        #expect(model.safariDiagnostics.lines(formatTime: { _ in "t" }).contains("Last reload OK at t after 3 tries."))
    }

    @Test
    func finalFailureIsShownOnHome() async throws {
        let counter = Counter()
        counter.enabled = true
        counter.failuresLeft = .max
        let (model, defaults, suite) = try makeModel(counter, extensionRan: true)
        defer { defaults.removePersistentDomain(forName: suite) }

        await model.refreshAll()
        #expect(counter.reloads == 4) // 1 try + 3 retries
        #expect(counter.slept == [1, 4, 15])
        #expect(!model.safariDiagnostics.looksHealthy)
        #expect(model.safariDiagnostics.lines(formatTime: { _ in "t" }).last
            == "Last reload failed after 4 tries: Couldn't communicate with a helper application.")
    }

    @Test
    func iOSUpdateMakesCheckAgainReload() async throws {
        let counter = Counter()
        counter.enabled = true
        let suite = "SafariReloadTests.\(UUID().uuidString)"
        let (before, defaults, _) = try makeModel(counter, extensionRan: true, storageSuite: suite, osVersion: "27.2.0")
        defer { defaults.removePersistentDomain(forName: suite) }
        await before.refreshExtensionState() // off→on: reload on 27.2
        #expect(counter.reloads == 1)
        await before.refreshExtensionState() // healthy: no reload
        #expect(counter.reloads == 1)

        // Same App Group, iPhone now on 27.3: Safari's compiled list may be gone.
        let (after, _, _) = try makeModel(counter, extensionRan: true, storageSuite: suite, osVersion: "27.3.0")
        #expect(after.safariDiagnostics.reloadOutdated)
        #expect(after.safariNeedsList)
        await after.refreshExtensionState()
        #expect(counter.reloads == 2)
        #expect(!after.safariNeedsList)
    }

    @Test
    func backgroundRefreshReloads() async throws {
        let counter = Counter()
        counter.enabled = true
        let (model, defaults, suite) = try makeModel(counter, extensionRan: true)
        defer { defaults.removePersistentDomain(forName: suite) }

        await model.backgroundRefresh()
        #expect(counter.reloads == 1)
        #expect(model.safariDiagnostics.lastReloadAt != nil)
    }
}
#endif
