import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

struct ContentBlockerJSONTests {
    let compiler = BlockRuleCompiler()

    private func json(_ settings: BlockSettings) throws -> [[String: Any]] {
        let data = try compiler.compileJSONData(from: settings)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    }

    @Test
    func defaultListProducesOneRulePerDomain() throws {
        let settings = BlockSettings(
            blockedDomains: AppConfiguration.defaultBlockedDomains,
            blockedKeywords: [],
            isBlockingEnabled: true
        )
        let rules = try json(settings)
        #expect(rules.count == AppConfiguration.defaultBlockedDomains.count)
        for rule in rules {
            let action = try #require(rule["action"] as? [String: Any])
            #expect(action["type"] as? String == "block")
        }
    }

    @Test
    func jsonUsesWebKitKeys() throws {
        let rules = try json(BlockSettings(blockedDomains: ["youtube.com"], blockedKeywords: [], isBlockingEnabled: true))
        #expect(rules.count == 1, "one host rule per domain; the .* + if-domain rule is gone")
        let hostRule = try #require(rules.first?["trigger"] as? [String: Any])
        #expect(hostRule["url-filter"] as? String == compiler.hostPattern(for: "youtube.com"))
        #expect(hostRule["resource-type"] == nil, "host rule must block every resource type, top-level pages included")
        #expect(hostRule["if-domain"] == nil)
        #expect(hostRule["url-filter-is-case-sensitive"] as? Bool == false)
    }

    @Test
    func hostPatternAvoidsUnsupportedRegex() {
        let pattern = compiler.hostPattern(for: "youtube.com")
        #expect(pattern == #"^[^:]+://([^/:?#]*\.)?youtube\.com\.?[:/?#]"#)
        // WebKit content-blocker regex does not support disjunction or anchors other than ^/$ at the ends.
        #expect(!pattern.contains("|"))
    }

    @Test(arguments: [
        ("https://youtube.com/", true),
        ("https://www.youtube.com/watch?v=1", true),
        ("https://m.youtube.com/", true),
        ("https://rr3---sn-abc.googlevideo.com/videoplayback?x=1", true),
        ("http://youtube.com:8080/", true),
        ("https://youtube.com./", true),
        ("https://www.youtube.com.:443/watch", true),
        ("https://youtube.com?x=1", true),
        ("https://youtube.com.../", false),
        ("https://www.google.com/search?q=youtube.com", false),
        ("https://youtube.co/", false),
        ("https://notyoutube.com/", false),
        ("https://youtube.com.evil.example/", false),
        ("https://example.com/?u=https://youtube.com/", false),
    ])
    func hostPatternMatchesDomainAndSubdomainsOnly(url: String, shouldMatch: Bool) throws {
        let domain = url.contains("googlevideo") ? "googlevideo.com" : "youtube.com"
        let regex = try NSRegularExpression(pattern: compiler.hostPattern(for: domain), options: [.caseInsensitive])
        let range = NSRange(url.startIndex..., in: url)
        #expect((regex.firstMatch(in: url, range: range) != nil) == shouldMatch)
    }

    @Test
    func pausedProducesOnlyThePlaceholder() throws {
        let rules = try json(BlockSettings(blockedDomains: ["youtube.com"], blockedKeywords: ["x"], isBlockingEnabled: false))
        #expect(rules.count == 1)
        let trigger = try #require(rules.first?["trigger"] as? [String: Any])
        #expect(trigger["url-filter"] as? String == BlockRuleCompiler.placeholderRule.trigger.urlFilter)
    }

    @Test
    func listIsNeverEmpty() throws {
        let empty = BlockSettings(blockedDomains: [], blockedKeywords: [], isBlockingEnabled: true)
        #expect(try json(empty).count == 1)
    }

    @Test
    func defaultSettingsBlockTheDefaultList() throws {
        // Nothing saved yet (extension switched on before the app finished setup).
        let rules = try json(.defaultValue)
        #expect(rules.count == AppConfiguration.defaultBlockedDomains.count)
    }

    @Test(arguments: [
        ("https://www.google.com/search?q=movie+trailer", true),
        ("https://www.google.com/search?q=movie%20trailer", true),
        ("https://example.com/movie-trailer", true),
        ("https://example.com/movie_trailer", true),
        ("https://example.com/movietrailer", false),
        ("https://example.com/movie/trailer", false),
    ])
    func multiWordKeywordMatchesCommonSeparators(url: String, shouldMatch: Bool) throws {
        let regex = try NSRegularExpression(pattern: compiler.keywordPattern(for: "movie trailer"), options: [.caseInsensitive])
        #expect((regex.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)) != nil) == shouldMatch)
    }

    @Test
    func nonASCIIKeywordIsPercentEncoded() {
        #expect(compiler.keywordPattern(for: "café") == "caf%C3%A9")
    }

    @Test(arguments: ["a|b", "(?:a)", "\\s", "a{2}", "é", ""])
    func unsupportedPatternsAreRejected(pattern: String) {
        #expect(!BlockRuleCompiler.isSupportedByWebKit(pattern))
    }
}
