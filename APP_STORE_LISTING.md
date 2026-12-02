# App Store listing — WebLock 1.1.0 (Safari-only)

Paste-ready text for App Store Connect. Build: scheme **KeywordBlockerApp** (Release), 1.1.0 / 4.
This version blocks in **Safari only**. Never claim Chrome, other browsers or apps.

## Subtitle (≤ 30)

> Block YouTube in Safari

## Promotional text (≤ 170)

> Block YouTube and its mirrors in Safari. Add any site, free. To undo, tap 1000 times. The urge passes first. No account. No data collected.

## Keywords (≤ 100, no spaces after commas)

> focus,distraction,self control,shorts,site,web,filter,productivity,adhd,study,habit,detox,urge

- Name/subtitle words (WebLock, Focus, Blocker, Block, YouTube, Safari) left out: Apple already indexes them.
- No other brands' trademarks.

## What's New (4 lines)

> New calm design. Big text, one thing per screen.
> YouTube and its mirrors blocked in Safari out of the box.
> To remove a site: tap 1000 times. The urge passes first.
> Chrome and app blocking come soon.

## App Review notes (paste)

> WebLock is a Safari content blocker that helps people stop compulsive YouTube use. This version works in Safari only.
>
> No account, no login, no server. Nothing leaves the device.
>
> Turn it on:
> 1. Launch WebLock. The first screen shows the steps.
> 2. Settings → Apps → Safari → Extensions → WebLock → turn on Allow Extension. (iOS 17: Settings → Safari → Extensions → WebLock.)
> 3. Return to WebLock. The chip shows "Safari: On". Tap Block now.
> 4. Check Safari's own Content Blockers setting is On: Settings → Apps → Safari → Content Blockers (under "Settings for Websites"; iOS 17: Settings → Safari → Content Blockers). If it is Off, Safari ignores every content blocker. Back in WebLock, tap It's on, then Done.
> 5. Open Safari → youtube.com is blocked. 21 YouTube domains are on the list by default. If a page still loads, check the per-site switch in Safari: page menu → Website Settings → Use Content Blockers.
>
> Adding a site or word is free. Removing one, or turning blocking off, needs an unlock. This friction is the core feature. There is one way to unlock: tap **Tap 1000 times**, then tap the moving button 1000 times, at least 250 ms apart. Stopping for 10 seconds or leaving the app resets the count. At 1000 you get a 2-minute window for one change.
>
> Faster undo for review: turn off Allow Extension in Settings.

## App Privacy

- **Answer: "Data Not Collected"** ("No, we do not collect data from this app").
- Checked in code at 477bb61 (app, shared, extension):

| Check | Result |
|---|---|
| Network APIs (`URLSession`, `URLRequest`, `NWConnection`, web views) | **None** |
| Analytics / crash / ads SDKs, IDFA, ATT | **None**. No third-party dependencies. |
| Accounts, login, CloudKit, iCloud | **None** |
| Storage | Site list, words, settings in **App Group UserDefaults** on device (tap count is in memory only) |
| Extension | Builds rule JSON in its temp folder; hands it to Safari |
| Safari-only binary | Does not link FamilyControls / ManagedSettings |

## Risk to check

- **No `PrivacyInfo.xcprivacy`** in app or extension. Both use `UserDefaults` (a required-reason API). Apple may email ITMS-91053 or block review. Fix: add a manifest with `NSPrivacyAccessedAPICategoryUserDefaults` reason `1C8F.1` (App Group) to both targets, `NSPrivacyTracking` false, no collected data types. Needs a new build.

## Screenshots (6.9", 1320×2868, light, Safari-only)

| # | Plain | Framed headline |
|---|---|---|
| 1 | Home: "Protected in Safari" | YouTube, **blocked** in Safari. |
| 2 | Tap-to-unlock at 412/1000 | Unlock takes **1000** taps. |
| 3 | Safari setup steps | Set up in **one** switch. |
| 4 | Site list (24 sites) | Add any site. **Free.** |
| 5 | "You're set in Safari." | **Calm** by design. |

- Plain: `/Users/ranax/ninja/brand/appstore/iphone-6.9/`
- Framed: `/Users/ranax/ninja/brand/appstore/iphone-6.9-framed/`
- Opaque PNG (no alpha). Re-render framed: `swift /Users/ranax/ninja/brand/appstore/make_framed.swift <plainDir> <outDir>`.
- Recapture (iPhone 17 Pro Max sim, Debug Safari-only: `SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG`):

| Shot | Launch args |
|---|---|
| 1 | `-demoHome` |
| 2 | `-demoTap` |
| 3 | `-demoOnboarding -demoSafariOn` |
| 4 | `-demoHome -demoExtraSites -demoScrollY 0.93` |
| 5 | `-demoOnboarding -demoSafariOn -demoTip` |

- Status bar: `xcrun simctl status_bar <udid> override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3`.
