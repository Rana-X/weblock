import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

struct BlockRuleCompilerTests {
    @Test
    func normalizeDomainExtractsTheHost() {
        #expect(
            BlockInputNormalizer.normalizeDomain(" https://www.Netflix.com/browse ") == "netflix.com"
        )
    }

    @Test
    func disabledSettingsProduceOnlyThePlaceholder() {
        let compiler = BlockRuleCompiler()
        let settings = BlockSettings(
            blockedDomains: ["netflix.com"],
            blockedKeywords: ["anime"],
            isBlockingEnabled: false
        )

        // Safari rejects an empty list ("Empty extension"), so paused = one never-matching rule.
        #expect(compiler.compileRules(from: settings) == [BlockRuleCompiler.placeholderRule])
    }

    @Test
    func compilerDedupesAndSortsDomainsAndKeywords() {
        let compiler = BlockRuleCompiler()
        let settings = BlockSettings(
            blockedDomains: ["Netflix.com", " netflix.com "],
            blockedKeywords: ["Anime", "anime"],
            isBlockingEnabled: true
        )

        let rules = compiler.compileRules(from: settings)

        #expect(rules.count == 2)
        #expect(rules[0].trigger.urlFilter == compiler.hostPattern(for: "netflix.com"))
        #expect(rules[0].trigger.ifDomain == nil)
        #expect(rules[1].trigger.urlFilter == "anime")
    }

    @Test
    func keywordEscapingHandlesSpecialCharacters() {
        let compiler = BlockRuleCompiler()
        let pattern = compiler.keywordPattern(for: "c++ guide")
        #expect(pattern == #"c\+\+[-_+%20]+guide"#)
    }

    @Test
    func mixedRulesCompileForDocumentsOnly() {
        let compiler = BlockRuleCompiler()
        let settings = BlockSettings(
            blockedDomains: ["youtube.com"],
            blockedKeywords: ["movie reviews"],
            isBlockingEnabled: true
        )

        let rules = compiler.compileRules(from: settings)
        #expect(rules.count == 2)
        // Host rule: no resource-type, so it blocks top-level navigation and subresources.
        #expect(rules[0].trigger.urlFilter == compiler.hostPattern(for: "youtube.com"))
        #expect(rules[0].trigger.resourceType == nil)
        #expect(rules[0].trigger.ifDomain == nil)
        #expect(rules[1].trigger.urlFilter == #"movie[-_+%20]+reviews"#)
        #expect(rules[1].trigger.resourceType == ["document"])
    }

    @Test
    func reloadMetadataRoundTripsThroughStorageService() throws {
        let suiteName = "KeywordBlockerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let storage = StorageService(suiteName: suiteName) { _ in defaults }
        let metadata = ReloadMetadata(
            lastSuccessfulReloadAt: Date(timeIntervalSince1970: 1_715_000_000),
            lastReloadErrorMessage: "Reload failed",
            lastKnownExtensionEnabled: true
        )

        try storage.saveReloadMetadata(metadata)

        #expect(storage.loadReloadMetadata() == metadata)
        defaults.removePersistentDomain(forName: suiteName)
    }
}
