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
    func defaultListProducesTwoRulesPerDomain() throws {
        let settings = BlockSettings(
            blockedDomains: AppConfiguration.defaultBlockedDomains,
            blockedKeywords: [],
            isBlockingEnabled: true
        )
        let rules = try json(settings)
        #expect(rules.count == AppConfiguration.defaultBlockedDomains.count * 2)
        for rule in rules {
            let action = try #require(rule["action"] as? [String: Any])
            #expect(action["type"] as? String == "block")
        }
    }

    @Test
    func jsonUsesWebKitKeys() throws {
        let rules = try json(BlockSettings(blockedDomains: ["youtube.com"], blockedKeywords: [], isBlockingEnabled: true))
        let pageRule = try #require(rules.first?["trigger"] as? [String: Any])
        #expect(pageRule["url-filter"] as? String == ".*")
        #expect(pageRule["if-domain"] as? [String] == ["youtube.com", "*youtube.com"])
        #expect(pageRule["resource-type"] as? [String] == ["document"])
        #expect(pageRule["url-filter-is-case-sensitive"] as? Bool == false)

        let hostRule = try #require(rules.last?["trigger"] as? [String: Any])
        #expect(hostRule["resource-type"] == nil, "host rule must block every resource type")
        #expect(hostRule["if-domain"] == nil)
    }

    @Test
    func hostPatternAvoidsUnsupportedRegex() {
        let pattern = compiler.hostPattern(for: "youtube.com")
        #expect(pattern == #"^[^:]+://([^/:?#]*\.)?youtube\.com[:/?#]"#)
        // WebKit content-blocker regex does not support disjunction or anchors other than ^/$ at the ends.
        #expect(!pattern.contains("|"))
    }

    @Test(arguments: [
        ("https://youtube.com/", true),
        ("https://www.youtube.com/watch?v=1", true),
        ("https://m.youtube.com/", true),
        ("https://rr3---sn-abc.googlevideo.com/videoplayback?x=1", true),
        ("http://youtube.com:8080/", true),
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
    func pausedProducesEmptyList() throws {
        let rules = try json(BlockSettings(blockedDomains: ["youtube.com"], blockedKeywords: ["x"], isBlockingEnabled: false))
        #expect(rules.isEmpty)
    }

    @Test
    func emptyListIsValidJSONArray() throws {
        let data = try compiler.compileJSONData(from: .defaultValue)
        let array = try JSONSerialization.jsonObject(with: data) as? [Any]
        #expect(array?.isEmpty == true)
    }
}
