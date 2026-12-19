import Foundation

public enum AppConfiguration {
    public static let appGroupIdentifier = "group.com.ranax.weblock.shared"
    public static let storageKey = "BlockSettings"
    public static let reloadMetadataKey = "ReloadMetadata"
    /// Written by the Safari extension each time it runs (`ExtensionRunRecord`).
    public static let extensionRunKey = "ExtensionRun"
    /// Builds 1–3 saved a 24h-wait unlock here. No longer read; removed on launch.
    public static let legacyLockStateKey = "LockState"
    public static let appSelectionKey = "AppSelection"
    public static let onboardingCompleteKey = "OnboardingComplete"
    public static let blockerExtensionIdentifier = "com.ranax.weblock.BlockerExtension.ContentBlocker"

    /// Screen Time (`WebContentSettings.blockedByFilter`) accepts at most 50 web domains.
    /// See the doc comment on `WebContentSettings.FilterPolicy` in the ManagedSettings SDK.
    public static let maxBlockedDomains = 50

    /// Screen Time slots kept for `www.` copies of the main sites
    /// (the first `reservedWwwSlots` of `wwwVariantPriority`).
    public static let reservedWwwSlots = 6

    /// The user's list (defaults + own sites) can hold this many: 50 − 6 reserved = 44.
    public static let maxListDomains = maxBlockedDomains - reservedWwwSlots

    /// Domains blocked out of the box: 17 YouTube hosts + mirrors, 22 anime sites = 39.
    /// + 5 slots for the user's own sites = 44, + 6 reserved `www.` copies = 50.
    /// (1.2.0 dropped: youtube-ui.l.google.com, studio/gaming.youtube.com, piped.kavin.rocks,
    /// animeheaven.me, funimation.com — the last now redirects to crunchyroll.com.)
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
        "tv.youtube.com",
        // Mirrors / front-ends
        "yewtu.be",
        "invidious.io",
        "piped.video",
        "inv.nadeko.net",
        "invidious.nerdvpn.de",
        // Anime streaming (checked 2026-12). Pirate sites die and come back under new
        // names; dead names stay because clones reuse them and they get typed from habit.
        "crunchyroll.com",
        "hianime.to",
        "miruro.tv",
        "animekai.to",
        "kaido.to",
        "aniwatch.to",
        "aniwatchtv.to",
        "zoro.to",
        "9anime.to",
        "9animetv.to",
        "aniwave.to",
        "gogoanime3.co",
        "anitaku.to",
        "animepahe.ru",
        "animepahe.pw",
        "allmanga.to",
        "animesuge.to",
        "anix.to",
        "kissanime.com.ru",
        "myanime.live",
        "animeflv.net",
        "hidive.com",
    ]

    /// Which bare domains get a `www.` copy in the Screen Time filter, in order
    /// (`DomainListEditor.filterDomains`). The first `reservedWwwSlots` always fit; the rest
    /// fill spare slots. The SDK doesn't promise subdomain coverage.
    public static let wwwVariantPriority: [String] = [
        "youtube.com",
        "crunchyroll.com",
        "hianime.to",
        "miruro.tv",
        "animekai.to",
        "kaido.to",
        "aniwatch.to",
        "9anime.to",
        "hidive.com",
    ]
}
