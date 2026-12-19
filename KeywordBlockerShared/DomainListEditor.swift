import Foundation

/// Pure rules for changing the blocked-domain list.
/// Adding is always free (up to the cap). Removing needs an unlock.
public enum DomainListEditor {
    public enum AddResult: Equatable, Sendable {
        case added(String, [String])
        case invalid
        case duplicate(String)
        case limitReached(max: Int)
    }

    public enum RemoveResult: Equatable, Sendable {
        case removed([String])
        case locked
        case notFound
    }

    public static func add(
        _ rawValue: String,
        to domains: [String],
        maxCount: Int = AppConfiguration.maxListDomains
    ) -> AddResult {
        guard let normalized = BlockInputNormalizer.normalizeDomain(rawValue) else {
            return .invalid
        }

        if domains.contains(normalized) {
            return .duplicate(normalized)
        }

        guard domains.count < maxCount else {
            return .limitReached(max: maxCount)
        }

        return .added(normalized, (domains + [normalized]).sorted())
    }

    public static func remove(
        _ domain: String,
        from domains: [String],
        isUnlocked: Bool
    ) -> RemoveResult {
        guard isUnlocked else {
            return .locked
        }

        guard domains.contains(domain) else {
            return .notFound
        }

        return .removed(domains.filter { $0 != domain })
    }

    /// Merges the default list into an existing list, respecting the cap.
    public static func mergingDefaults(
        into domains: [String],
        defaults: [String] = AppConfiguration.defaultBlockedDomains,
        maxCount: Int = AppConfiguration.maxListDomains
    ) -> [String] {
        var result = Array(Set(domains.compactMap(BlockInputNormalizer.normalizeDomain)))
        for domain in defaults.compactMap(BlockInputNormalizer.normalizeDomain)
        where !result.contains(domain) && result.count < maxCount {
            result.append(domain)
        }
        return result.sorted()
    }

    /// Domains to hand to the Screen Time web filter.
    ///
    /// The SDK (iOS 27.2) only says `.specific` "blocks the specified domains"; it does not
    /// promise subdomains. So we also send a `www.` variant for every bare domain
    /// (`youtube.com` → `www.youtube.com`). The user's own domains always win;
    /// The list is capped at 44 (`maxListDomains`); 6 slots stay reserved for `www.` copies
    /// of the main sites, and any other spare slot gets more copies
    /// (`AppConfiguration.wwwVariantPriority` first). Never more than 50 in total.
    public static func filterDomains(
        for domains: [String],
        maxCount: Int = AppConfiguration.maxBlockedDomains,
        reserved: Int = AppConfiguration.reservedWwwSlots
    ) -> [String] {
        // The list gets at most `maxCount - reserved`; the rest is for www. copies.
        var result = clamped(domains, maxCount: max(0, maxCount - reserved))
        var seen = Set(result)
        // Main sites first (youtube.com, crunchyroll.com, …), then the rest in list order.
        let priority = AppConfiguration.wwwVariantPriority.filter(seen.contains)
        let ordered = priority + result.filter { !priority.contains($0) }
        for domain in ordered where result.count < maxCount {
            guard domain.split(separator: ".").count == 2 else { continue }
            let variant = "www." + domain
            if seen.insert(variant).inserted {
                result.append(variant)
            }
        }
        return result
    }

    /// Free slots left in the user's list.
    public static func slotsLeft(
        _ domains: [String],
        maxCount: Int = AppConfiguration.maxListDomains
    ) -> Int {
        max(0, maxCount - domains.count)
    }

    /// Clamps a list to the cap (keeps the first `maxCount` after sorting).
    public static func clamped(
        _ domains: [String],
        maxCount: Int = AppConfiguration.maxBlockedDomains
    ) -> [String] {
        Array(domains.prefix(maxCount))
    }
}
