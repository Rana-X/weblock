import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

@Suite("Safari blocker status")
struct SafariBlockerStatusTests {
    @Test func mapsContentBlockerState() {
        #expect(SafariBlockerStatus(isEnabled: true) == .on)
        #expect(SafariBlockerStatus(isEnabled: false) == .off)
        #expect(SafariBlockerStatus(isEnabled: nil) == .unknown)
    }

    /// Root cause on a real iPhone (iOS 27.3): Safari's own Content Blockers setting was Off.
    @Test func contentBlockersPathPerIOSVersion() {
        #expect(SafariBlockerStatus.contentBlockersPath(iOSMajorVersion: 27) == "Settings → Apps → Safari → Content Blockers")
        #expect(SafariBlockerStatus.contentBlockersPath(iOSMajorVersion: 18) == "Settings → Apps → Safari → Content Blockers")
        #expect(SafariBlockerStatus.contentBlockersPath(iOSMajorVersion: 17) == "Settings → Safari → Content Blockers")
        #expect(SafariBlockerStatus.perSiteGuidance.contains("Website Settings → Use Content Blockers"))
    }

    @Test func notBlockingChecklistHasThreeCalmItems() {
        let items = SafariBlockerStatus.notBlockingChecklist(iOSMajorVersion: 27)
        #expect(items.count == 3)
        #expect(items[0].detail == "Settings → Apps → Safari → Content Blockers")
        #expect(items[1].detail.contains("Website Settings → Use Content Blockers"))
        #expect(items[2].detail.contains("YouTube app"))
        #expect(Set(items.map(\.id)).count == 3)
        for item in items {
            #expect(!item.title.contains("!"))
            #expect(!item.detail.contains("!"))
        }
    }

    @Test func labels() {
        #expect(SafariBlockerStatus.on.label == "On")
        #expect(SafariBlockerStatus.off.label == "Off")
        #expect(SafariBlockerStatus.unknown.label == "Not sure")
    }

    @Test func homeCopyWhenOn() {
        let copy = SafariBlockerStatus.on.homeCopy(isBlockingEnabled: true)
        #expect(copy.title == "Protected in Safari")
        #expect(copy.isProtected)
    }

    @Test func homeCopyAsksToTurnOnWhenOffOrUnknown() {
        for status in [SafariBlockerStatus.off, .unknown] {
            let copy = status.homeCopy(isBlockingEnabled: true)
            #expect(copy.title == "Turn on in Safari")
            #expect(!copy.isProtected)
        }
    }

    @Test func homeCopyPausedWinsOverSafariState() {
        for status in [SafariBlockerStatus.on, .off, .unknown] {
            let copy = status.homeCopy(isBlockingEnabled: false)
            #expect(copy.title == "Paused")
            #expect(!copy.isProtected)
        }
    }

    @Test func neverClaimsOtherBrowsers() {
        for status in [SafariBlockerStatus.on, .off, .unknown] {
            for enabled in [true, false] {
                let copy = status.homeCopy(isBlockingEnabled: enabled)
                let text = (copy.title + " " + copy.detail).lowercased()
                #expect(!text.contains("everywhere"))
                #expect(!text.contains("all browsers"))
                #expect(!text.contains("every browser"))
            }
        }
    }

    @Test func settingsPathByIOSVersion() {
        #expect(SafariBlockerStatus.settingsPath(iOSMajorVersion: 26) == "Settings → Apps → Safari → Extensions → WebLock → Allow Extension")
        #expect(SafariBlockerStatus.settingsPath(iOSMajorVersion: 18) == "Settings → Apps → Safari → Extensions → WebLock → Allow Extension")
        #expect(SafariBlockerStatus.settingsPath(iOSMajorVersion: 17) == "Settings → Safari → Extensions → WebLock → Allow Extension")
    }
}
