import Foundation

public struct BlockRuleCompiler {
    public init() {}

    public func compileRules(from settings: BlockSettings) -> [ContentBlockerRule] {
        let normalized = settings.normalized()
        guard normalized.isBlockingEnabled else {
            return []
        }

        let domainRules = normalized.blockedDomains.map { domain in
            ContentBlockerRule(
                trigger: .init(
                    urlFilter: ".*",
                    ifDomain: [domain, "*\(domain)"]
                )
            )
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
