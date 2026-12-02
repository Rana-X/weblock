import Foundation

/// Plain-text lines for the Home "Safari check" card. Pure so it can be tested.
/// Answers on device: did Safari run the extension, how many rules did it get,
/// from which build, and did the last reload fail?
public struct SafariDiagnostics: Equatable, Sendable {
    public var extensionRun: ExtensionRunRecord?
    public var lastReloadAt: Date?
    public var lastReloadError: String?
    public var currentBuild: String?
    /// Tries the last reload took (retries after errors). `nil`/1 = first try.
    public var lastReloadAttempts: Int?
    /// iOS or the app changed since the last successful reload (`ReloadPolicy.versionChanged`).
    public var reloadOutdated: Bool

    public init(
        extensionRun: ExtensionRunRecord?,
        lastReloadAt: Date?,
        lastReloadError: String?,
        currentBuild: String?,
        lastReloadAttempts: Int? = nil,
        reloadOutdated: Bool = false
    ) {
        self.extensionRun = extensionRun
        self.lastReloadAt = lastReloadAt
        self.lastReloadError = lastReloadError
        self.currentBuild = currentBuild
        self.lastReloadAttempts = lastReloadAttempts
        self.reloadOutdated = reloadOutdated
    }

    /// Safari ran an extension from an older build than the installed app.
    public var isStale: Bool {
        guard let run = extensionRun?.buildNumber, let current = currentBuild else { return false }
        return run != current
    }

    /// Safari has the real list loaded (not a placeholder, not stale).
    public var looksHealthy: Bool {
        guard let run = extensionRun, lastReloadError == nil, !isStale, !reloadOutdated else { return false }
        return run.source == .saved || run.source == .defaults
    }

    public func lines(formatTime: (Date) -> String) -> [String] {
        var out: [String] = []
        if let run = extensionRun {
            let rules = run.ruleCount == 1 ? "1 rule" : "\(run.ruleCount) rules"
            let build = run.buildNumber.map { " · build \($0)" } ?? ""
            out.append("Safari loaded \(rules) at \(formatTime(run.ranAt))\(build).")
            switch run.source {
            case .saved, .defaults: break
            case .placeholder: out.append("Blocking is paused, so the list is empty.")
            case .bundled: out.append("It used the built-in default list. Tap Reload to load yours.")
            case .lastResort: out.append("The list could not be built.")
            }
            if isStale, let current = currentBuild {
                out.append("That was an older build. This is build \(current).")
            }
        } else {
            out.append("Safari has not asked WebLock for its list yet.")
        }
        let tries = (lastReloadAttempts ?? 1) > 1 ? " after \(lastReloadAttempts ?? 1) tries" : ""
        if let error = lastReloadError {
            out.append("Last reload failed\(tries): \(error)")
        } else if let at = lastReloadAt {
            out.append("Last reload OK at \(formatTime(at))\(tries).")
        }
        if reloadOutdated && lastReloadError == nil {
            out.append("iOS or WebLock changed since then. Reload needed.")
        }
        return out
    }
}
