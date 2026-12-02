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
    func disabledSettingsProduceNoRules() {
        let compiler = BlockRuleCompiler()
        let settings = BlockSettings(
            blockedDomains: ["netflix.com"],
            blockedKeywords: ["anime"],
            isBlockingEnabled: false
        )

        #expect(compiler.compileRules(from: settings).isEmpty)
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

        #expect(rules.count == 3)
        #expect(rules[0].trigger.ifDomain == ["netflix.com", "*netflix.com"])
        #expect(rules[1].trigger.urlFilter == compiler.hostPattern(for: "netflix.com"))
        #expect(rules[2].trigger.urlFilter == "anime")
    }

    @Test
    func keywordEscapingHandlesSpecialCharacters() {
        let compiler = BlockRuleCompiler()
        let pattern = compiler.keywordPattern(for: "c++ guide")
        #expect(pattern == #"c\+\+(?:%20|\+|\s|[-_])+guide"#)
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
        #expect(rules.count == 3)
        #expect(rules[0].trigger.urlFilter == ".*")
        #expect(rules[0].trigger.ifDomain == ["youtube.com", "*youtube.com"])
        #expect(rules[0].trigger.resourceType == ["document"])
        #expect(rules[1].trigger.resourceType == nil)
        #expect(rules[2].trigger.urlFilter == #"movie(?:%20|\+|\s|[-_])+reviews"#)
        #expect(rules[2].trigger.resourceType == ["document"])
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
