import Foundation

public enum BlockInputNormalizer {
    public static func normalizeDomain(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        let lowercased = trimmed.lowercased()
        let host = extractHost(from: lowercased)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))

        guard !host.isEmpty else {
            return nil
        }

        let normalized: String
        if host.hasPrefix("www.") {
            normalized = String(host.dropFirst(4))
        } else {
            normalized = host
        }

        guard normalized.contains("."),
              normalized.range(of: #"^[a-z0-9.-]+$"#, options: .regularExpression) != nil else {
            return nil
        }

        return normalized
    }

    public static func normalizeKeyword(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let collapsed = trimmed
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")

        return collapsed.isEmpty ? nil : collapsed
    }

    private static func extractHost(from value: String) -> String {
        let candidate = value.contains("://") ? value : "https://\(value)"

        if let components = URLComponents(string: candidate),
           let host = components.host {
            return host
        }

        let separators = CharacterSet(charactersIn: "/?:#")
        return value.components(separatedBy: separators).first ?? value
    }
}
