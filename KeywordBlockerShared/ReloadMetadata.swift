import Foundation

public struct ReloadMetadata: Codable, Equatable, Sendable {
    public static let empty = ReloadMetadata(
        lastSuccessfulReloadAt: nil,
        lastReloadErrorMessage: nil,
        lastKnownExtensionEnabled: nil
    )

    public var lastSuccessfulReloadAt: Date?
    public var lastReloadErrorMessage: String?
    public var lastKnownExtensionEnabled: Bool?

    public init(
        lastSuccessfulReloadAt: Date?,
        lastReloadErrorMessage: String?,
        lastKnownExtensionEnabled: Bool?
    ) {
        self.lastSuccessfulReloadAt = lastSuccessfulReloadAt
        self.lastReloadErrorMessage = lastReloadErrorMessage
        self.lastKnownExtensionEnabled = lastKnownExtensionEnabled
    }
}
