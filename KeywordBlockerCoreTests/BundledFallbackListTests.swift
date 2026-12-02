import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

/// `KeywordBlockerExtension/blockerList.json` is what the extension hands Safari when
/// anything fails. It must be exactly what the compiler makes from the 21 defaults.
///
/// After changing the defaults or the rule format, regenerate it with:
///   WEBLOCK_WRITE_FALLBACK=1 swift test --filter BundledFallbackListTests
struct BundledFallbackListTests {
    static let sourceFileURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("KeywordBlockerExtension/blockerList.json")

    @Test
    func bundledListMatchesCompilerOutput() throws {
        let expected = try ContentBlockerRules.defaultListJSON()
        if ProcessInfo.processInfo.environment["WEBLOCK_WRITE_FALLBACK"] == "1" {
            try expected.write(to: Self.sourceFileURL, options: .atomic)
        }
        let bundled = try Data(contentsOf: Self.sourceFileURL)
        #expect(
            bundled == expected,
            "blockerList.json is out of date. Run: WEBLOCK_WRITE_FALLBACK=1 swift test --filter BundledFallbackListTests"
        )
        #expect(ContentBlockerRules.ruleCount(in: bundled) == AppConfiguration.defaultBlockedDomains.count)
    }

    #if canImport(KeywordBlockerApp) && !canImport(KeywordBlockerCore)
    /// App-hosted: the file is really inside the built extension bundle.
    @Test
    func bundledListShipsInsideTheExtension() throws {
        let appex = try #require(Bundle.main.builtInPlugInsURL)
            .appendingPathComponent("KeywordBlockerExtension.appex")
        let shipped = try Data(contentsOf: appex.appendingPathComponent("blockerList.json"))
        #expect(shipped == (try ContentBlockerRules.defaultListJSON()))
    }
    #endif
}
