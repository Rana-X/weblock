import Foundation

/// Written by the Safari content blocker extension every time Safari asks it for rules.
/// The app shows it on Home so a TestFlight build can tell us, on the device, whether
/// Safari actually ran the extension and what it got back.
public struct ExtensionRunRecord: Codable, Equatable, Sendable {
    /// Where the rules came from.
    public enum Source: String, Codable, Sendable {
        /// The list the app saved.
        case saved
        /// Nothing saved (or unreadable): the built-in default list.
        case defaults
        /// Blocking is paused / list is empty: one rule that never matches.
        case placeholder
        /// Building the list failed (encoding, temp file, attachment): the static
        /// `blockerList.json` shipped inside the extension (the 21 defaults).
        case bundled
        /// Everything failed, even the bundled file: hand-written last-resort rule.
        case lastResort
    }

    public var ranAt: Date
    public var ruleCount: Int
    public var byteCount: Int
    public var source: Source
    /// `CFBundleVersion` of the extension that ran (tells us if Safari is on a stale build).
    public var buildNumber: String?

    public init(ranAt: Date, ruleCount: Int, byteCount: Int, source: Source, buildNumber: String?) {
        self.ranAt = ranAt
        self.ruleCount = ruleCount
        self.byteCount = byteCount
        self.source = source
        self.buildNumber = buildNumber
    }
}
