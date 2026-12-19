import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

struct DomainNormalizationTests {
    @Test(arguments: [
        ("YouTube.com", "youtube.com"),
        ("https://www.youtube.com/watch?v=abc", "youtube.com"),
        ("http://m.youtube.com:443/feed", "m.youtube.com"),
        ("  youtu.be/xyz  ", "youtu.be"),
        ("music.youtube.com.", "music.youtube.com"),
        ("WWW.ytimg.com", "ytimg.com"),
    ])
    func normalizesToBareHost(input: String, expected: String) {
        #expect(BlockInputNormalizer.normalizeDomain(input) == expected)
    }

    @Test(arguments: ["", "   ", "youtube", "not a domain", "http://", "you tube.com", "emoji😀.com"])
    func rejectsInvalidInput(input: String) {
        #expect(BlockInputNormalizer.normalizeDomain(input) == nil)
    }

    @Test
    func defaultListIsValidAndNormalized() {
        let defaults = AppConfiguration.defaultBlockedDomains
        #expect(defaults.count == 39)
        #expect(Set(defaults).count == defaults.count)
        for domain in defaults {
            #expect(BlockInputNormalizer.normalizeDomain(domain) == domain)
        }
        #expect(defaults.contains("youtube.com"))
        #expect(defaults.contains("googlevideo.com"))
        for mirror in ["yewtu.be", "invidious.io", "piped.video", "inv.nadeko.net",
                       "invidious.nerdvpn.de", "youtube.googleapis.com", "yt3.ggpht.com", "youtubekids.com",
                       "tv.youtube.com"] {
            #expect(defaults.contains(mirror))
        }
        for anime in ["crunchyroll.com", "hianime.to", "aniwatch.to", "9anime.to", "aniwave.to", "gogoanime3.co",
                      "anitaku.to", "animepahe.ru", "kissanime.com.ru", "zoro.to", "animekai.to", "animesuge.to",
                      "anix.to", "myanime.live", "animeflv.net", "miruro.tv", "hidive.com", "kaido.to"] {
            #expect(defaults.contains(anime))
        }
        // 5 slots left for the user's own sites; 6 more reserved for www. copies.
        #expect(DomainListEditor.slotsLeft(defaults) == 5)
        #expect(defaults.count + DomainListEditor.slotsLeft(defaults) + AppConfiguration.reservedWwwSlots == 50)
        #expect(DomainListEditor.filterDomains(for: defaults).count == 50)
        for priority in AppConfiguration.wwwVariantPriority {
            #expect(defaults.contains(priority))
        }
    }

    @Test
    func wwwCopiesGoToTheMainSitesFirst() {
        let defaults = AppConfiguration.defaultBlockedDomains.sorted()
        let result = DomainListEditor.filterDomains(for: defaults)
        let variants = Array(result.dropFirst(defaults.count))
        #expect(Array(variants.prefix(9)) == [
            "www.youtube.com", "www.crunchyroll.com", "www.hianime.to", "www.miruro.tv", "www.animekai.to",
            "www.kaido.to", "www.aniwatch.to", "www.9anime.to", "www.hidive.com",
        ])
    }

    @Test
    func reservedWwwCopiesSurviveAFullList() {
        // Defaults + 5 own sites = 44 (list full) → exactly the 6 reserved www. copies.
        var list = AppConfiguration.defaultBlockedDomains
        for site in ["a.com", "b.com", "c.com", "d.com", "e.com"] {
            guard case .added(_, let next) = DomainListEditor.add(site, to: list) else {
                Issue.record("expected \(site) to fit"); return
            }
            list = next
        }
        #expect(DomainListEditor.add("f.com", to: list) == .limitReached(max: 44))
        let result = DomainListEditor.filterDomains(for: list)
        #expect(result.count == 50)
        #expect(Array(result.suffix(6)) == ["www.youtube.com", "www.crunchyroll.com", "www.hianime.to",
                                            "www.miruro.tv", "www.animekai.to", "www.kaido.to"])
    }
}

struct DomainCapTests {
    private func domains(_ count: Int) -> [String] {
        (0..<count).map { "site\($0).com" }.sorted()
    }

    @Test
    func capIsFifty() {
        #expect(AppConfiguration.maxBlockedDomains == 50)
    }

    @Test
    func addingIsFreeAndSorted() {
        let result = DomainListEditor.add("https://www.Twitch.tv/", to: ["youtube.com"])
        #expect(result == .added("twitch.tv", ["twitch.tv", "youtube.com"]))
    }

    @Test
    func addingDuplicateIsRejected() {
        #expect(DomainListEditor.add("YOUTUBE.com", to: ["youtube.com"]) == .duplicate("youtube.com"))
    }

    @Test
    func addingInvalidIsRejected() {
        #expect(DomainListEditor.add("hello", to: []) == .invalid)
    }

    @Test
    func the44thDomainIsAllowedAndThe45thIsNot() {
        #expect(AppConfiguration.maxListDomains == 44)
        let fortyThree = domains(43)
        guard case .added(_, let full) = DomainListEditor.add("last.com", to: fortyThree) else {
            Issue.record("Expected 44th domain to be added")
            return
        }
        #expect(full.count == 44)
        #expect(DomainListEditor.add("one-more.com", to: full) == .limitReached(max: 44))
    }

    @Test
    func duplicateAtCapReportsDuplicateNotLimit() {
        let fifty = domains(50)
        #expect(DomainListEditor.add("site0.com", to: fifty) == .duplicate("site0.com"))
    }

    @Test
    func removingNeedsUnlock() {
        #expect(DomainListEditor.remove("youtube.com", from: ["youtube.com"], isUnlocked: false) == .locked)
        #expect(DomainListEditor.remove("youtube.com", from: ["youtube.com", "x.com"], isUnlocked: true) == .removed(["x.com"]))
        #expect(DomainListEditor.remove("nope.com", from: ["youtube.com"], isUnlocked: true) == .notFound)
    }

    @Test
    func mergingDefaultsRespectsCapAndDedupes() {
        let merged = DomainListEditor.mergingDefaults(into: ["YouTube.com", "x.com"])
        #expect(merged.count == AppConfiguration.defaultBlockedDomains.count + 1)
        #expect(merged == merged.sorted())
        #expect(Set(merged).count == merged.count)

        let nearlyFull = domains(42)
        #expect(DomainListEditor.mergingDefaults(into: nearlyFull).count == 44)
    }

    @Test
    func filterAddsWwwVariantsForBareDomains() {
        let result = DomainListEditor.filterDomains(for: ["m.youtube.com", "youtube.com", "youtu.be"])
        #expect(result == ["m.youtube.com", "youtube.com", "youtu.be", "www.youtube.com", "www.youtu.be"])
    }

    @Test
    func filterVariantsNeverPushPastCapOrDropUserSites() {
        let full = domains(44) // a full list of bare siteN.com domains
        let result = DomainListEditor.filterDomains(for: full)
        #expect(result.count == 50)
        #expect(Array(result.prefix(44)) == full)
        #expect(DomainListEditor.filterDomains(for: domains(80)).count == 50)
    }

    @Test
    func clampedNeverExceedsCap() {
        #expect(DomainListEditor.clamped(domains(80)).count == 50)
        #expect(DomainListEditor.clamped(domains(3)).count == 3)
    }
}
