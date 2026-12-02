import Foundation

/// What the Safari content blocker looks like to the user.
/// Built from `SFContentBlockerManager.getStateOfContentBlocker` (`nil` = lookup failed).
/// Pure, so it can be tested without Safari.
public enum SafariBlockerStatus: Equatable, Sendable {
    case on
    case off
    case unknown

    public init(isEnabled: Bool?) {
        switch isEnabled {
        case .some(true): self = .on
        case .some(false): self = .off
        case .none: self = .unknown
        }
    }

    /// Short state word for chips and rows.
    public var label: String {
        switch self {
        case .on: return "On"
        case .off: return "Off"
        case .unknown: return "Not sure"
        }
    }

    public var isOn: Bool { self == .on }

    /// Exact path to the switch (Apple iPhone User Guide, iOS 27: Apps > Safari > Extensions > Allow Extension).
    /// iOS 18+ moved Safari under Settings → Apps; iOS 17 has it at the top level.
    public static func settingsPath(iOSMajorVersion: Int) -> String {
        iOSMajorVersion >= 18
            ? "Settings → Apps → Safari → Extensions → WebLock → Allow Extension"
            : "Settings → Safari → Extensions → WebLock → Allow Extension"
    }

    /// Safari's own Content Blockers setting. Separate from Allow Extension: when it is
    /// off, Safari ignores every content blocker even though WebLock shows "On" and the
    /// list loaded fine (seen on a real iPhone, iOS 27.3). It sits under
    /// "Settings for Websites" in Safari's settings.
    public static func contentBlockersPath(iOSMajorVersion: Int) -> String {
        iOSMajorVersion >= 18
            ? "Settings → Apps → Safari → Content Blockers"
            : "Settings → Safari → Content Blockers"
    }

    /// Per-site switch in Safari itself. "Turn Off Content Blockers" for a site sticks.
    public static let perSiteGuidance =
        "One site still loads? In Safari: page menu → Website Settings → Use Content Blockers."

    /// One row of the Home "Not blocking?" checklist.
    public struct ChecklistItem: Equatable, Sendable, Identifiable {
        public let title: String
        public let detail: String
        public var id: String { title }
    }

    /// Home "Not blocking?" sheet: everything looks loaded, yet a page still opens.
    public static func notBlockingChecklist(iOSMajorVersion: Int) -> [ChecklistItem] {
        [
            ChecklistItem(
                title: "Safari's Content Blockers is On",
                detail: contentBlockersPath(iOSMajorVersion: iOSMajorVersion)
            ),
            ChecklistItem(
                title: "This site's Content Blockers is On",
                detail: "In Safari: page menu → Website Settings → Use Content Blockers"
            ),
            ChecklistItem(
                title: "Use Safari, not other apps",
                detail: "Delete the YouTube app. Links inside other apps skip Safari."
            ),
        ]
    }

    /// Safari Profiles (iOS 17+): extensions are on/off per profile, and iOS reports
    /// "on" when any profile has WebLock on, so the profile in use may still be off.
    public static let profilesGuidance =
        "Using Safari Profiles? Turn WebLock on in each profile: Settings → Apps → Safari → Profiles."

    /// YouTube links (universal links) open the YouTube app, which Safari rules never see.
    public static let youTubeAppGuidance =
        "Tip: delete the YouTube app. It opens YouTube links outside Safari."

    /// Calm extra lines under the Home status (Safari-only build).
    public static let guidanceLines = [profilesGuidance, youTubeAppGuidance]

    /// Home status card copy for the Safari-only build.
    /// Never claims "all browsers" or "everywhere": only Safari is covered.
    public struct HomeCopy: Equatable, Sendable {
        public let title: String
        public let detail: String
        public let isProtected: Bool
    }

    public func homeCopy(isBlockingEnabled: Bool) -> HomeCopy {
        guard isBlockingEnabled else {
            return HomeCopy(title: "Paused", detail: "Nothing is blocked right now.", isProtected: false)
        }
        switch self {
        case .on:
            return HomeCopy(title: "Protected in Safari", detail: "YouTube is blocked in Safari.", isProtected: true)
        case .off, .unknown:
            return HomeCopy(title: "Turn on in Safari", detail: "One switch in Settings. Then it works.", isProtected: false)
        }
    }
}
