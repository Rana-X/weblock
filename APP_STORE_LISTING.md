# App Store listing — WebLock 1.2.0 (Screen Time, "unbreakable")

Paste-ready text. Build: scheme **KeywordBlockerApp-ScreenTime** (Release-ScreenTime), **1.2.0 / 9**.
Family Controls (Distribution) is approved for `com.ranax.weblock.BlockerExtension`.

## Subtitle (≤ 30)

> Block YouTube and anime

## Promotional text (≤ 170, 132 used)

> Block YouTube and anime in every browser. Shield the YouTube app. Undo needs your 4-digit vault code. No account. No data collected.

## What's New 1.2.0 (paste)

> **Unbreakable mode.**
> • Blocks YouTube and anime sites in every browser.
> • Shields the YouTube app.
> • While on, apps can't be deleted. Installs need your code.
> • To change anything: your 4-digit vault code. Then one change in 2 minutes.
> • To delete WebLock: unlock, then Turn off WebLock.
> • 5 wrong codes: wait 1 hour. Then longer.
> • The 1000-tap unlock is gone.

## App Review notes 1.2.0 (paste)

> WebLock helps people stop compulsive YouTube and anime use. It uses the Family Controls entitlement with **individual** authorization (`AuthorizationCenter.requestAuthorization(for: .individual)`): the user restricts **their own** iPhone. No parent/child setup, no Family Sharing. Purpose: self-control.
>
> What it sets (ManagedSettings, one named store): a web filter `.specific(≤50 domains)` (YouTube + anime sites, every browser); shields on apps the user picks with FamilyActivityPicker; `denyAppRemoval` while on and `denyAppInstallation` while locked (a 2-minute code-opened window allows installs, e.g. updates). It never reads Screen Time activity data. No account, no server, no analytics. Nothing leaves the device.
>
> How to test:
> 1. Launch → tap **Allow** → approve Screen Time (needs the device passcode).
> 2. Tap **Pick apps** → choose any app → Done → **Next**.
> 3. Pair a code: **type any 4 digits you choose** (e.g. 2580), then again. There is no demo code: you set your own. The app keeps only a salted hash in the Keychain (this device only).
> 4. WebLock locks right away. Tip screen → **Done** (asks to allow alerts, used only for "WebLock re-locked"). Safari or Chrome: youtube.com and crunchyroll.com are blocked. Installing or deleting apps is blocked (onboarding says so).
> 5. Unlock: Home → **Unlock with vault code** → your 4 digits → a 2-minute window for **one** change: **Turn off WebLock** (clears every restriction and revokes Screen Time access, so the app can be deleted), remove a site, or **Allow app installs · 2 min**. Then it locks again.
> 6. 5 wrong codes → 1 hour wait (then 2 h, 4 h …). This is brute-force protection, not a paywall.
> 7. Remove everything at any time, even without the code: **Settings → Screen Time → Apps with Screen Time Access → WebLock → off**. All restrictions clear at once. (It asks for a Screen Time passcode only if one is set; a review device has none.)
>
> "Vault code": the user keeps their code in a time-delay vault on their own Mac, so they can't reach it on impulse. The app doesn't talk to the Mac. Any 4 digits work.

## App Privacy (unchanged)

- **"Data Not Collected."** New in 1.2.0: a salted PBKDF2 hash of the 4-digit code and the wrong-try count, in the Keychain, this device only. Never sent anywhere.
- Encryption: hashing for a password check only → exempt. `ITSAppUsesNonExemptEncryption = NO` kept.
- Privacy manifest: added `NSPrivacyAccessedAPICategorySystemBootTime` reason `35F9.1` (monotonic clock for the lockout and 2-min window timers).

## App Store screenshots 1.2.0 (upload these)

| # | File | Headline (framed) | Launch args |
|---|---|---|---|
| 1 | `01-home.png` | YouTube and anime, **blocked.** | `-demoHome -demoApps` |
| 2 | `02-unlock.png` | Undo needs your **vault** code. | `-demoUnlock` |
| 3 | `03-sites.png` | **Every** browser. Every mirror. | `-demoHome -demoApps -demoExtraSites -demoScrollY 0.62` |
| 4 | `04-onboarding-pair.png` | Your code lives on your **Mac.** | `-demoOnboarding -demoPair` |
| 5 | `05-onboarding-lock.png` | **No** deleting. No reinstalling. | `-demoOnboarding -demoTip` |

- 6.9" 1320×2868: `/Users/ranax/ninja/brand/appstore/iphone-6.9-120/` (plain), `…/iphone-6.9-120-framed/`.
- 6.3" 1206×2622: `/Users/ranax/ninja/brand/appstore/iphone-6.3-120/` (plain), `…/iphone-6.3-120-framed/`.
- Opaque, light. Captured with `-demoSnapshot` (no status bar). App rows in 1 and 3 are demo text (`-demoApps`), not real tokens.

## Screenshots 1.2.0 (raw, Debug demo flags)

| File (`/Users/ranax/ninja/brand/screens/`) | Launch args |
|---|---|
| `ios-120-onboarding-screentime.png` | `-demoOnboarding` |
| `ios-120-onboarding-pair.png` | `-demoOnboarding -demoPair` |
| `ios-120-onboarding-passcode.png` | `-demoOnboarding -demoTip` |
| `ios-120-home.png` | `-demoHome -demoApps` |
| `ios-120-home-unlocked.png` | `-demoHome -demoUnlocked -demoScrollY 0.12` |
| `ios-120-installs.png` | `-demoHome -demoInstalls -demoScrollY 0.15` |
| `ios-120-unlock.png` | `-demoUnlock` |
| `ios-120-lockout.png` | `-demoUnlock -demoLockout` |

- Captured with `-demoSnapshot <name>` (writes `tmp/<name>.png` in the app's data container). No status bar. App Store sizes (1320×2868) still need a 6.9" capture + framing.

---

# (History) App Store listing — WebLock 1.1.0 (Safari-only)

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
