import Foundation

public struct BlockSettings: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    /// Used when nothing is saved yet (app never opened / onboarding not finished) or the
    /// saved blob can't be decoded. Blocks the default list so the Safari content blocker
    /// works the moment it is switched on, before the app has written anything.
    public static let defaultValue = BlockSettings(
        blockedDomains: AppConfiguration.defaultBlockedDomains,
        blockedKeywords: [],
        isBlockingEnabled: true,
        schemaVersion: currentSchemaVersion
    )

    public var blockedDomains: [String]
    public var blockedKeywords: [String]
    public var isBlockingEnabled: Bool
    public var schemaVersion: Int

    public init(
        blockedDomains: [String],
        blockedKeywords: [String],
        isBlockingEnabled: Bool,
        schemaVersion: Int = BlockSettings.currentSchemaVersion
    ) {
        self.blockedDomains = blockedDomains
        self.blockedKeywords = blockedKeywords
        self.isBlockingEnabled = isBlockingEnabled
        self.schemaVersion = schemaVersion
    }

    public func normalized() -> BlockSettings {
        BlockSettings(
            blockedDomains: Self.normalizeDomains(blockedDomains),
            blockedKeywords: Self.normalizeKeywords(blockedKeywords),
            isBlockingEnabled: isBlockingEnabled,
            schemaVersion: max(schemaVersion, Self.currentSchemaVersion)
        )
    }

    private static func normalizeDomains(_ input: [String]) -> [String] {
        Array(Set(input.compactMap(BlockInputNormalizer.normalizeDomain))).sorted()
    }

    private static func normalizeKeywords(_ input: [String]) -> [String] {
        Array(Set(input.compactMap(BlockInputNormalizer.normalizeKeyword))).sorted()
    }
}
