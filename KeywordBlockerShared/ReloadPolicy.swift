import Foundation

/// When and how the app asks Safari to reload the content blocker. Pure, so it is tested
/// under `swift test`.
public enum ReloadPolicy {
    /// Waits before each retry of a failed `reloadContentBlocker`: 1 try + up to 3 retries.
    /// Reload fails now and then with "Couldn't communicate with a helper application".
    public static let retryDelays: [TimeInterval] = [1, 4, 15]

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
