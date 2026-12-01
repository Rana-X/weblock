# App Store release — exact steps

**Before anything: read the bundle ID warning in REBUILD_NOTES.md.**
`com.ranax.KeywordBlockerApp` is **not live**. The live app is **WebLock Focus Blocker** (`com.ranax.weblock.BlockerExtension`, v1.0.1).

## 0. Get approval first
- Submit ENTITLEMENT_REQUEST.md. Wait for Apple's email (days to weeks).
- Without it, upload fails with a Family Controls entitlement error.

## 1. Xcode account + team
1. Xcode → Settings → **Accounts** → **+** → Apple ID → sign in.
2. Open `KeywordBlocker.xcodeproj`.
3. Target **KeywordBlockerApp** → Signing & Capabilities:
   - Team = **Rana K (PN9G8W86X6)** (already set).
   - **Automatically manage signing** = on.
   - Check capabilities show: **App Groups** (`group.com.ranax.KeywordBlocker.shared`), **Family Controls**.
4. Same for **KeywordBlockerExtension** (App Groups only).
5. If Xcode says the App Group / App ID is missing → click **Try Again / Register** (Xcode creates them).

## 2. (Optional) ship as update to the live app
- Only if you want to replace **WebLock Focus Blocker**:
  1. In `scripts/generate_xcodeproj.rb` set `APP_BUNDLE_ID = "com.ranax.weblock.BlockerExtension"`.
  2. In `KeywordBlockerShared/AppConfiguration.swift` set `blockerExtensionIdentifier` to `<new app ID>.BlockerExtension` and keychain service to match.
  3. App Group: use the one the live app already uses (check developer.apple.com → Identifiers), update both `.entitlements` files + `appGroupIdentifier`.
  4. `bundle exec ruby scripts/generate_xcodeproj.rb`.
  5. Request Family Controls for that bundle ID.

## 3. Test on your iPhone first
- Plug in iPhone → pick it as run destination → **Run**.
- Onboarding: Allow Screen Time → pick YouTube → friend code.
- Check: youtube.com blocked in **Safari and Chrome**; YouTube app shows a shield.

## 4. Archive + upload
1. Run destination: **Any iOS Device (arm64)**.
2. Product → **Archive**.
3. Organizer → **Distribute App** → **App Store Connect** → **Upload**.
4. Version **1.1.0**, build **2** (already set; bump build if re-uploading).

## 5. App Store Connect
1. My Apps → app → **+ Version** → `1.1.0`.
2. Pick the uploaded build.
3. Paste "What's New" + review notes below.
4. **Submit for Review**.

## App Privacy answers
- **Data collection: "No, we do not collect data from this app."**
- Reason: blocked sites, app tokens, friend-code hash all stay on device. No server, no analytics, no tracking.
- Screen Time data: the app **does not read** activity data. It only *sets* restrictions.

## Review notes (paste)

> This app helps people stop compulsive YouTube use. It uses the Family Controls entitlement with **individual** authorization (the user authorizes themselves, no parent/child setup).
>
> How to test:
> 1. Launch → tap **Allow** → approve Screen Time access (needs device passcode).
> 2. Tap **Pick apps** → choose any app → Done.
> 3. Friend code screen: type **1234** twice → Save code. (Or tap Skip.)
> 4. Tap **Start blocking**. Open Safari or Chrome → youtube.com is blocked.
> 5. To undo: in the app tap **Unlock** → enter **1234** → **Turn blocking off**. All restrictions clear.
>
> While blocking is on we set `denyAppRemoval` so the user can't impulsively delete the app; the onboarding explains this and turning blocking off removes it. All data is stored on-device only. No account, no network calls.

## What's New (paste)

> **YouTube, blocked. For real.**
> • Blocks sites in **every browser** — Safari, Chrome, all of them.
> • Blocks the **YouTube app** too.
> • A **friend code** or a **24-hour wait** to turn it off. No more impulse unblocks.
> • YouTube blocked out of the box.
