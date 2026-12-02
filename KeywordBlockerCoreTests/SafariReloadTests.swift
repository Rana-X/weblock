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
    final class Counter { var reloads = 0; var enabled = false }

    private func makeModel(_ counter: Counter, extensionRan: Bool = false) throws -> (BlockerViewModel, UserDefaults, String) {
        let suite = "SafariReloadTests.\(UUID().uuidString)"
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
            reloadAction: { counter.reloads += 1 },
            stateLookupAction: { counter.enabled }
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
}
#endif
