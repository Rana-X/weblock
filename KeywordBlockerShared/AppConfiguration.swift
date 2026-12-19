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

    /// Domains blocked out of the box: 21 YouTube hosts + mirrors, 24 anime sites = 45.
    /// Leaves 5 of the 50 Screen Time slots for the user's own sites.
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
        "animeheaven.me",
        "hidive.com",
        "funimation.com",
    ]

    /// Which bare domains get a `www.` copy first when spare Screen Time slots are few
    /// (`DomainListEditor.filterDomains`). The SDK doesn't promise subdomain coverage.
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
