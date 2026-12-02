import Foundation
import Testing
import WebKit

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

/// Compiles the exact JSON the Safari extension returns with WebKit's own compiler.
/// Safari drops the WHOLE list if it is empty or any rule is invalid, so every shape of
/// saved settings must compile here before it can ship.
@MainActor
struct WebKitRuleCompileTests {
    private func compile(_ data: Data) async -> Error? {
        let json = String(decoding: data, as: UTF8.self)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("WebKitRuleCompileTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        guard let store = WKContentRuleListStore(url: folder) else {
            return NSError(domain: "WebKitRuleCompileTests", code: 1)
        }
        return await withCheckedContinuation { continuation in
            store.compileContentRuleList(forIdentifier: "weblock-test", encodedContentRuleList: json) { list, error in
                continuation.resume(returning: list == nil ? (error ?? NSError(domain: "WebKitRuleCompileTests", code: 2)) : nil)
            }
        }
    }

    nonisolated private static let userSites = ["example.com", "wikipedia.org", "bsky.app", "my-site.co.uk", "news.ycombinator.com"]
    nonisolated private static let keywords = ["shorts", "movie trailer", "c++ guide", "café crème", "日本", "a.b*c?[x]"]

    nonisolated static let cases: [(String, BlockSettings)] = [
        ("defaults", BlockSettings(blockedDomains: AppConfiguration.defaultBlockedDomains, blockedKeywords: [], isBlockingEnabled: true)),
        ("defaults + user sites + keywords", BlockSettings(
            blockedDomains: AppConfiguration.defaultBlockedDomains + userSites,
            blockedKeywords: keywords,
            isBlockingEnabled: true
        )),
        ("full 50 sites", BlockSettings(
            blockedDomains: DomainListEditor.clamped(AppConfiguration.defaultBlockedDomains + (0..<40).map { "site\($0).example.org" }),
            blockedKeywords: keywords,
            isBlockingEnabled: true
        )),
        ("nothing saved (defaultValue)", .defaultValue),
        ("paused", BlockSettings(blockedDomains: AppConfiguration.defaultBlockedDomains, blockedKeywords: keywords, isBlockingEnabled: false)),
        ("empty but on", BlockSettings(blockedDomains: [], blockedKeywords: [], isBlockingEnabled: true)),
    ]

    @Test(arguments: cases.map(\.0))
    func compiledRulesAreAcceptedByWebKit(name: String) async throws {
        let settings = try #require(Self.cases.first { $0.0 == name }?.1)
        let data = try BlockRuleCompiler().compileJSONData(from: settings)
        let error = await compile(data)
        #expect(error == nil, "WebKit rejected \(name): \(String(describing: error))")
    }

    @Test
    func extensionPathWithNothingSavedBlocksDefaults() async throws {
        // Same call the extension makes, against an App Group that has never been written.
        let suiteName = "WebKitRuleCompileTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let storage = StorageService(suiteName: suiteName) { _ in defaults }

        let data = ContentBlockerRules.jsonData(storage: storage)
        let rules = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(rules.count == AppConfiguration.defaultBlockedDomains.count)
        let error = await compile(data)
        #expect(error == nil)
    }

    @Test
    func extensionPathWithCorruptSettingsBlocksDefaults() async throws {
        let suiteName = "WebKitRuleCompileTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Data("not json".utf8), forKey: AppConfiguration.storageKey)
        let storage = StorageService(suiteName: suiteName) { _ in defaults }

        let data = ContentBlockerRules.jsonData(storage: storage)
        let rules = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(rules.count == AppConfiguration.defaultBlockedDomains.count)
        let error = await compile(data)
        #expect(error == nil)
    }

    @Test
    func trailingDotHostPatternCompiles() async throws {
        // The host rule allows an optional trailing dot (`youtube.com.`). `?` after an
        // escaped `.` must be in WebKit's regex subset, or the whole list is dropped.
        let data = try BlockRuleCompiler().compileJSONData(from: .defaultValue)
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains(#"youtube\\.com\\.?[:/?#]"#))
        #expect(!json.contains("if-domain"), "the .* + if-domain rule is gone (WebKit bug 266328)")
        let error = await compile(data)
        #expect(error == nil)
    }

    @Test
    func bundledFallbackListCompiles() async throws {
        // What the extension hands Safari when anything fails. Must always compile.
        let data = try Data(contentsOf: BundledFallbackListTests.sourceFileURL)
        let error = await compile(data)
        #expect(error == nil)
    }

    @Test
    func oldKeywordRegexWasRejected() async {
        // Regression guard: the pre-fix keyword pattern used `(?:a|b)` and broke every rule.
        let bad = #"[{"action":{"type":"block"},"trigger":{"url-filter":"movie(?:%20|\\+|\\s|[-_])+trailer"}}]"#
        let error = await compile(Data(bad.utf8))
        #expect(error != nil)
    }

    @Test
    func emptyListIsRejectedByWebKit() async {
        // Regression guard: why the compiler never returns [].
        let error = await compile(Data("[]".utf8))
        #expect(error != nil)
    }
}
