# App Store release — exact steps

Ships as an **update** to the live app **WebLock Focus Blocker** (id6762103160).

| | ID |
|---|---|
| App | `com.ranax.weblock.BlockerExtension` |
| Safari content blocker | `com.ranax.weblock.BlockerExtension.ContentBlocker` |
| Tests | `com.ranax.weblock.BlockerExtension.Tests` |
| App Group | `group.com.ranax.weblock.shared` |
| Version / build | **1.2.0 / 9** (Screen Time). 1.1.0 / 8 was Safari-only. |

## 1.2.0 (now): ship the Screen Time build
- Family Controls (Distribution) **approved** for `com.ranax.weblock.BlockerExtension`.
- Archive scheme **KeywordBlockerApp-ScreenTime** (config **Release-ScreenTime**).
- Check: `codesign -d --entitlements - <app>` → `com.apple.developer.family-controls` = true (verified on the 1.2.0 b9 archive).
- Paste "Screen Time build" What's New + review notes from **APP_STORE_LISTING.md** (1.2.0 section). The older Screen Time notes below are stale (1000 taps).
- **Testing on your own iPhone:** while WebLock is locked, `denyAppInstallation` may stop Xcode / TestFlight from installing a new build. Unlock with the vault code → **Allow app installs · 2 min** → install within the 2 minutes. (Deleting WebLock = unlock → **Turn off WebLock**.)

## Which build? (history, read for context)

| Now (no Family Controls approval yet) | After Apple approves Family Controls (Distribution) |
|---|---|
| Scheme **KeywordBlockerApp** → Archive (config **Release**) | Scheme **KeywordBlockerApp-ScreenTime** → Archive (config **Release-ScreenTime**) |
| Safari-only. No Family Controls entitlement. | Full Screen Time: every browser + app shields. |
| 1.1.0 build 5 | Bump build (e.g. 1.2.0 / 5) in `scripts/generate_xcodeproj.rb`, regenerate |
| Use "Safari-only" What's New + review notes below | Use the Screen Time What's New + review notes below |

- Safari-only: skip §0 (entitlement) — not needed.
- Check before upload: `codesign -d --entitlements :- <KeywordBlockerApp.app>` → **no** `family-controls`.

## Check team first (must do)
- App Store Connect → **Users and Access** / app → confirm the live app is under team **PN9G8W86X6** (Rana K).
- **If it's under another team:** the update must be built under **that** team. Change `DEVELOPMENT_TEAM` in `scripts/generate_xcodeproj.rb`, regenerate, and request Family Controls from that team's Account Holder.
- Also check the live app's existing App Group (developer.apple.com → Identifiers). If 1.0.1 used a different group, old saved settings won't carry over (the app re-seeds the YouTube list, so it's fine — just know it).

## 0. Get approval first (Screen Time build only)
- Submit ENTITLEMENT_REQUEST.md. Wait for Apple's email (days to weeks).
- Without it, upload fails with a Family Controls entitlement error.

## 1. Xcode account + team
1. Xcode → Settings → **Accounts** → **+** → Apple ID → sign in.
2. Open `KeywordBlocker.xcodeproj`.
3. Target **KeywordBlockerApp** → Signing & Capabilities:
   - Team = **Rana K (PN9G8W86X6)** (already set).
   - **Automatically manage signing** = on.
   - Check capabilities show: **App Groups** (`group.com.ranax.weblock.shared`), **Family Controls**.
4. Same for **KeywordBlockerExtension** (App Groups only).
5. If Xcode says the App Group / extension App ID is missing → click **Try Again / Register** (Xcode creates `group.com.ranax.weblock.shared` and `.ContentBlocker`).

## 2. Test on your iPhone first
- Plug in iPhone → pick it as run destination → **Run**.
- Onboarding: Allow Screen Time → pick YouTube → **Block now** → tip screen → Done.
- Check: youtube.com blocked in **Safari and Chrome**; YouTube app shows a shield.

## 3. Archive + upload
1. Run destination: **Any iOS Device (arm64)**.
2. Product → **Archive**.
3. Organizer → **Distribute App** → **App Store Connect** → **Upload**.
4. Version **1.1.0**, build **4** (already set; bump build if re-uploading).

## 4. App Store Connect
1. My Apps → **WebLock Focus Blocker** → **+ Version** → `1.1.0`.
2. Pick the uploaded build.
3. Paste "What's New" + review notes below.
4. **Submit for Review**.

## App Privacy answers
- **Data collection: "No, we do not collect data from this app."**
- Reason: blocked sites and app tokens stay on device. No server, no analytics, no tracking.
- Screen Time data: the app **does not read** activity data. It only *sets* restrictions.

## Safari-only 1.1.0 — Review notes (paste)

> WebLock helps people stop compulsive YouTube use in Safari. It is a Safari content blocker; there is no account, no server, and no data leaves the device.
>
> How to test:
> 1. Launch. Follow the screen: Settings → Apps → Safari → Extensions → WebLock → turn on Allow Extension. Return to the app (status shows "Safari: On"), tap **Block now**, then **Done**.
> 2. Open Safari → youtube.com is blocked.
> 3. Removing a site needs an unlock: tap **Tap 1000 times** and tap the moving button 1000 times (at least 250 ms apart). That is the only way to unlock. This friction is the core feature.
> 4. Faster undo for review: turn off Allow Extension in Settings.

## Safari-only 1.1.0 — What's New (paste)

> **A calmer WebLock.**
> • New design. Big text, one thing per screen.
> • YouTube and its mirrors blocked in Safari out of the box.
> • To remove a site: tap 1000 times. The urge passes first.
> • Chrome and app blocking come soon.

## Screen Time build — Review notes (STALE: pre-1.2.0, 1000 taps. Use APP_STORE_LISTING.md)

> This app helps people stop compulsive YouTube use. It uses the Family Controls entitlement with **individual** authorization (the user authorizes themselves, no parent/child setup).
>
> How to test:
> 1. Launch → tap **Allow** → approve Screen Time access (needs device passcode).
> 2. Tap **Pick apps** → choose any app → Done.
> 3. Tap **Block now** → **Done**. Open Safari or Chrome → youtube.com is blocked.
> 4. To undo: in the app tap **Disable (1000 taps)** and tap the moving red **Disable** button 1000 times (at least 250 ms apart; about 4–5 minutes). This friction is the core feature. Then tap **Go** → **Turn blocking off**. All restrictions clear.
> 5. Faster undo for review: Settings → Screen Time → turn off this app's Screen Time access.
>
> While blocking is on we set `denyAppRemoval` so the user can't impulsively delete the app; the onboarding explains this and turning blocking off removes it. All data is stored on-device only. No account, no network calls.

## Screen Time build — What's New (STALE: use APP_STORE_LISTING.md 1.2.0)

> **YouTube, blocked. For real.**
> • Blocks sites in **every browser** — Safari, Chrome, all of them.
> • Blocks the **YouTube app** too.
> • To turn it off: tap **Disable 1000 times**. The urge passes first.
> • YouTube blocked out of the box.
