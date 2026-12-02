# KeywordBlocker

iPhone blocker for YouTube (and any site you add). Uses Screen Time (FamilyControls + ManagedSettings) to block sites in **every browser** and shield the YouTube app, plus a Safari Content Blocker as an extra layer.

See `REBUILD_NOTES.md` (architecture, bypasses), `APP_STORE_RELEASE.md`, `ENTITLEMENT_REQUEST.md`.

## What it does

- Blocks websites/domains you add.
- Blocks URLs and search queries containing keywords you add.
- Stores everything locally on the device.
- Uses no login, backend, or cloud sync.
- Blocks in every browser (Screen Time) and shields picked apps.
- Removing a site or turning off needs **1000 taps** on a jumping Disable button. No other way to unlock.
- Keeps using the saved rules after you close the app.

## Project layout

- `KeywordBlockerApp`: SwiftUI iPhone app
- `KeywordBlockerExtension`: Safari Content Blocker extension
- `KeywordBlockerShared`: shared model, storage, and rule compiler
- `KeywordBlockerApp/Assets.xcassets`: app icon and accent color
- `KeywordBlockerCoreTests`: shared logic tests runnable with `swift test`
- `scripts/generate_xcodeproj.rb`: generates `KeywordBlocker.xcodeproj`
- `scripts/generate_app_icon.swift`: regenerates the icon set

## First-time setup

1. Install full Xcode and open it once.
2. In this folder, install the local Ruby dependency:
   `bundle install --path vendor/bundle`
3. Generate the Xcode project:
   `bundle exec ruby scripts/generate_xcodeproj.rb`
4. Open `KeywordBlocker.xcodeproj` in Xcode.
5. In Xcode, set your Apple team for the app and extension targets.
6. Verify the bundle IDs and App Group if you want to customize them:
   - App bundle ID: `com.ranax.weblock.BlockerExtension` (live App Store app "WebLock Focus Blocker")
   - Extension bundle ID: `com.ranax.weblock.BlockerExtension.ContentBlocker`
   - App Group: `group.com.ranax.weblock.shared`
   - If you change the extension bundle ID, also update `AppConfiguration.blockerExtensionIdentifier`.
7. The project targets `iOS 17+` and is intended to run smoothly on iPhone 13 and newer.
8. Build to your iPhone, then enable the blocker in:
   `Settings > Apps > Safari > Extensions`

## Testing

- Shared blocker logic is covered by the test target in the generated Xcode project.
- This machine only has Apple Command Line Tools active, so full `swift test` / `xcodebuild test` verification still depends on installing full Xcode.
- The shared rule compiler and normalization logic were verified locally with a direct `swiftc` compile/run.

The content blocker extension itself still needs full Xcode to sign and run on a real iPhone.

## Compatibility Checklist

- Test install and Safari blocking on an iPhone 13 running iOS 17 and the latest iOS 18 release before shipping.
- Re-check extension enablement, automatic reload, and domain blocking on each major iOS update.
- Keep the architecture Safari-only. Do not add VPNs, network extensions, analytics, or background services if you want the app to stay lightweight and low-risk.
