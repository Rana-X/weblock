import Foundation

/// Which build this is. Set by the `SCREEN_TIME` Swift compilation condition
/// (see `scripts/generate_xcodeproj.rb`):
///  - `Release`            → Safari-only (no FamilyControls, ships now)
///  - `Release-ScreenTime` → Screen Time (needs Family Controls Distribution approval)
///  - `Debug`              → Screen Time
enum AppVariant {
    #if SCREEN_TIME
    static let hasScreenTime = true
    #else
    static let hasScreenTime = false
    #endif

    /// Exact Settings path to the Safari switch for this iPhone's iOS.
    static var safariSettingsPath: String {
        SafariBlockerStatus.settingsPath(
            iOSMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        )
    }
}
