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
