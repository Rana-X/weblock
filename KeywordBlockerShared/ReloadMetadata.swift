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
    /// iOS version (`ReloadPolicy.osVersionString`) at the last successful reload.
    /// An iOS update can invalidate Safari's compiled list (WebKit error 9, version mismatch).
    public var lastSuccessfulReloadOSVersion: String?
    /// App `CFBundleVersion` at the last successful reload.
    public var lastSuccessfulReloadBuild: String?
    /// Tries the last reload took (1 = first try; more = retried after errors).
    public var lastReloadAttempts: Int?
    /// `ReloadPolicy.fingerprint` of the rules JSON Safari got at the last successful
    /// reload. Differs from the current list = the list changed since.
    public var lastSuccessfulReloadListFingerprint: String?

    public init(
        lastSuccessfulReloadAt: Date?,
        lastReloadErrorMessage: String?,
        lastKnownExtensionEnabled: Bool?,
        lastSuccessfulReloadOSVersion: String? = nil,
        lastSuccessfulReloadBuild: String? = nil,
        lastReloadAttempts: Int? = nil,
        lastSuccessfulReloadListFingerprint: String? = nil
    ) {
        self.lastSuccessfulReloadAt = lastSuccessfulReloadAt
        self.lastReloadErrorMessage = lastReloadErrorMessage
        self.lastKnownExtensionEnabled = lastKnownExtensionEnabled
        self.lastSuccessfulReloadOSVersion = lastSuccessfulReloadOSVersion
        self.lastSuccessfulReloadBuild = lastSuccessfulReloadBuild
        self.lastReloadAttempts = lastReloadAttempts
        self.lastSuccessfulReloadListFingerprint = lastSuccessfulReloadListFingerprint
    }
}
