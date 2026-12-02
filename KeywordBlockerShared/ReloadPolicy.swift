import Foundation

/// When and how the app asks Safari to reload the content blocker. Pure, so it is tested
/// under `swift test`.
public enum ReloadPolicy {
    /// Waits before each retry of a failed `reloadContentBlocker`: 1 try + up to 3 retries.
    /// Reload fails now and then with "Couldn't communicate with a helper application".
    /// Every wait is at least `minimumGap`: quick repeat reloads can leave Safari with
    /// stale rules (FB17959360). Retries happen only after a reload really failed.
    public static let retryDelays: [TimeInterval] = [3, 6, 15]

    /// Least time between the end of one reload and the start of the next (FB17959360:
    /// Safari can keep stale rules when reloads overlap or repeat quickly).
    public static let minimumGap: TimeInterval = 3

    /// Background refresh (`BGAppRefreshTask`) identifier. Must be listed in the app's
    /// Info.plist `BGTaskSchedulerPermittedIdentifiers`.
    public static let backgroundTaskIdentifier = "com.ranax.weblock.BlockerExtension.reload"

    /// Ask iOS for a background reload no sooner than this after scheduling.
    public static let backgroundInterval: TimeInterval = 4 * 60 * 60

    /// "27.3.0"-style version for comparison.
    public static func osVersionString(_ v: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String {
        "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    /// iOS or the app changed since Safari last compiled our list (or it never did).
    /// iOS updates can drop Safari's compiled list (WebKit error 9), and Safari's own
    /// one-time recompile may already be spent, so only a reload from us fixes it.
    public static func versionChanged(since metadata: ReloadMetadata, osVersion: String, build: String?) -> Bool {
        guard metadata.lastSuccessfulReloadAt != nil else { return true }
        return metadata.lastSuccessfulReloadOSVersion != osVersion
            || metadata.lastSuccessfulReloadBuild != build
    }

    public struct Outcome: Equatable, Sendable {
        public let attempts: Int
        /// `nil` = the last try succeeded.
        public let errorMessage: String?
        public var succeeded: Bool { errorMessage == nil }

        public init(attempts: Int, errorMessage: String?) {
            self.attempts = attempts
            self.errorMessage = errorMessage
        }
    }

    /// Why a launch / foreground / "Check again" should ask Safari to reload.
    /// `nil` from `reloadReason` = Safari already has this list from this build: leave it alone.
    public enum Reason: String, Equatable, Sendable {
        /// Never reloaded, or iOS / the app changed since the last successful reload.
        case versionChanged
        /// Safari never ran the extension, or last ran an older build's extension.
        case extensionNotRunThisBuild
        /// The saved list differs from the one Safari got at the last successful reload.
        case listChanged
    }

    public static func reloadReason(
        diagnostics: SafariDiagnostics,
        lastListFingerprint: String?,
        currentListFingerprint: String
    ) -> Reason? {
        if diagnostics.reloadOutdated { return .versionChanged }
        if diagnostics.extensionRun == nil || diagnostics.isStale { return .extensionNotRunThisBuild }
        if lastListFingerprint != currentListFingerprint { return .listChanged }
        return nil
    }

    /// Short, stable fingerprint (FNV-1a 64, hex) of the rules JSON.
    public static func fingerprint(_ data: Data) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return String(format: "%016llx", hash)
    }

    /// Runs `operation`; on error waits `delays[i]` and tries again. Stops early if the
    /// task is cancelled (e.g. the background task ran out of time).
    public static func runWithRetry(
        delays: [TimeInterval] = retryDelays,
        sleep: (TimeInterval) async -> Void = { seconds in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        },
        operation: () async throws -> Void
    ) async -> Outcome {
        var attempts = 0
        var lastError: Error?
        for delay in [nil] + delays.map(Optional.some) {
            if let delay {
                if Task.isCancelled { break }
                await sleep(delay)
                if Task.isCancelled { break }
            }
            attempts += 1
            do {
                try await operation()
                return Outcome(attempts: attempts, errorMessage: nil)
            } catch {
                lastError = error
            }
        }
        return Outcome(
            attempts: attempts,
            errorMessage: lastError.map { $0.localizedDescription } ?? "Reload was cancelled."
        )
    }
}
