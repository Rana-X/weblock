import Foundation

public struct BlockRuleCompiler {
    public init() {}

    public func compileRules(from settings: BlockSettings) -> [ContentBlockerRule] {
        let normalized = settings.normalized()
        guard normalized.isBlockingEnabled else {
            return []
        }

        // Two rules per domain:
        //  1. Any page whose top-level site is the domain (or a subdomain) is blocked.
        //  2. Any request of any type to the domain or a subdomain is blocked
        //     (catches embeds, iframes, video streams, thumbnails on other sites).
        let domainRules = normalized.blockedDomains.flatMap { domain in
            [
                ContentBlockerRule(
                    trigger: .init(
                        urlFilter: ".*",
                        ifDomain: [domain, "*\(domain)"]
                    )
                ),
                ContentBlockerRule(
                    trigger: .init(
                        urlFilter: hostPattern(for: domain),
                        resourceType: nil
                    )
                ),
            ]
        }

        let keywordRules = normalized.blockedKeywords.map { keyword in
            ContentBlockerRule(
                trigger: .init(
                    urlFilter: keywordPattern(for: keyword)
                )
            )
        }

        return domainRules + keywordRules
    }

    public func compileJSONData(from settings: BlockSettings) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(compileRules(from: settings))
    }

    /// Matches `scheme://domain` and `scheme://anything.domain`, followed by `/`, `:`, `?` or `#`.
    /// WebKit content-blocker regex has no `|`, so the end-of-host check is one character class.
    /// WebKit always gives a path (`https://youtube.com/`), so a trailing `/` is present.
    public func hostPattern(for domain: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: domain)
        return "^[^:]+://([^/:?#]*\\.)?\(escaped)[:/?#]"
    }

    public func keywordPattern(for keyword: String) -> String {
        let normalized = BlockInputNormalizer.normalizeKeyword(keyword) ?? ""
        let tokens = normalized
            .split(separator: " ")
            .map { NSRegularExpression.escapedPattern(for: String($0)) }

        guard let first = tokens.first else {
            return ""
        }

        guard tokens.count > 1 else {
            return first
        }

        let separatorPattern = #"(?:%20|\+|\s|[-_])+"#
        return tokens.joined(separator: separatorPattern)
    }
}
