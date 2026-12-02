import Foundation

public struct BlockRuleCompiler {
    public init() {}

    /// Safari rejects the WHOLE list ("Empty extension") when it has no rules, so a
    /// paused or empty list returns this one instead. It never matches a real page.
    public static let placeholderRule = ContentBlockerRule(
        trigger: .init(urlFilter: "^weblock-placeholder:never-matches$")
    )

    public func compileRules(from settings: BlockSettings) -> [ContentBlockerRule] {
        let normalized = settings.normalized()
        guard normalized.isBlockingEnabled else {
            return [Self.placeholderRule]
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

        let keywordRules = normalized.blockedKeywords.compactMap { keyword -> ContentBlockerRule? in
            let pattern = keywordPattern(for: keyword)
            guard !pattern.isEmpty else { return nil }
            return ContentBlockerRule(trigger: .init(urlFilter: pattern))
        }

        // One bad rule makes Safari drop every rule, so never ship one WebKit can't compile.
        let rules = (domainRules + keywordRules).filter { Self.isSupportedByWebKit($0.trigger.urlFilter) }
        return rules.isEmpty ? [Self.placeholderRule] : rules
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

    /// Between words of a keyword: `%20`, `+`, `-` or `_`, one or more.
    /// WebKit has no `|` and no `(?:`, so it is one character class (`%`, `2`, `0` cover `%20`).
    public static let keywordSeparatorPattern = "[-_+%20]+"

    public func keywordPattern(for keyword: String) -> String {
        let normalized = BlockInputNormalizer.normalizeKeyword(keyword) ?? ""
        let tokens = normalized
            .split(separator: " ")
            .map { Self.urlEncodedRegexLiteral(String($0)) }
            .filter { !$0.isEmpty }

        return tokens.joined(separator: Self.keywordSeparatorPattern)
    }

    /// URLs carry non-ASCII text percent-encoded (UTF-8), and WebKit only accepts ASCII
    /// filters. So ASCII stays as-is (regex-escaped) and anything else becomes `%XX`.
    static func urlEncodedRegexLiteral(_ token: String) -> String {
        var out = ""
        for scalar in token.unicodeScalars {
            if scalar.isASCII {
                let char = Character(scalar)
                if char.isLetter || char.isNumber {
                    out.append(char)
                } else if scalar.value >= 0x20 && scalar.value < 0x7F {
                    out += "\\" + String(char)
                }
            } else {
                for byte in String(scalar).utf8 {
                    out += String(format: "%%%02X", byte)
                }
            }
        }
        return out
    }

    /// Conservative check against WebKit's content-blocker regex subset
    /// (`ContentExtensions/URLFilterParser`): ASCII only, no disjunction, no `(?` groups,
    /// no `{}` counts, no `\d \s \w`-style classes, no back-references.
    public static func isSupportedByWebKit(_ pattern: String) -> Bool {
        guard !pattern.isEmpty, pattern.allSatisfy({ $0.isASCII }) else { return false }
        if pattern.contains("|") || pattern.contains("(?") || pattern.contains("{") || pattern.contains("}") {
            return false
        }
        var chars = pattern.makeIterator()
        while let char = chars.next() {
            guard char == "\\" else { continue }
            guard let escaped = chars.next() else { return false }
            if escaped.isLetter || escaped.isNumber { return false }
        }
        return true
    }
}
