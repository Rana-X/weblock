import Foundation

public enum AppConfiguration {
    public static let appGroupIdentifier = "group.com.ranax.weblock.shared"
    public static let storageKey = "BlockSettings"
    public static let reloadMetadataKey = "ReloadMetadata"
    public static let lockStateKey = "LockState"
    public static let appSelectionKey = "AppSelection"
    public static let onboardingCompleteKey = "OnboardingComplete"
    public static let blockerExtensionIdentifier = "com.ranax.weblock.BlockerExtension.ContentBlocker"

    /// Screen Time (`WebContentSettings.blockedByFilter`) accepts at most 50 web domains.
    /// See the doc comment on `WebContentSettings.FilterPolicy` in the ManagedSettings SDK.
    public static let maxBlockedDomains = 50

    /// How long a "let me unlock" request must wait.
    public static let cooldownDuration: TimeInterval = 24 * 60 * 60
    /// After the wait ends, the request can be used for this long, then it expires.
    public static let cooldownClaimWindow: TimeInterval = 60 * 60
    /// How long an unlock lasts once a finished 24h wait is claimed.
    public static let unlockSessionDuration: TimeInterval = 10 * 60

    /// Domains blocked out of the box.
    public static let defaultBlockedDomains: [String] = [
        "youtube.com",
        "m.youtube.com",
        "music.youtube.com",
        "youtu.be",
        "youtube-nocookie.com",
        "youtubei.googleapis.com",
        "googlevideo.com",
        "ytimg.com",
        // Other YouTube hosts
        "youtube.googleapis.com",
        "yt3.ggpht.com",
        "youtubekids.com",
        "youtube-ui.l.google.com",
        "tv.youtube.com",
        "studio.youtube.com",
        "gaming.youtube.com",
        // Mirrors / front-ends
        "yewtu.be",
        "invidious.io",
        "piped.video",
        "piped.kavin.rocks",
        "inv.nadeko.net",
        "invidious.nerdvpn.de",
    ]
}
