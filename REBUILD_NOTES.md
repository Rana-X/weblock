# Rebuild notes — Screen Time blocker

## 1.2.0 "unbreakable" (build 9, 2026-12-19) — ships the Screen Time variant
- Family Controls (Distribution) **approved**. Archive scheme `KeywordBlockerApp-ScreenTime` (Release-ScreenTime). Safari-only `Release` still compiles (1000 taps kept there).

| Piece | What | Where |
|---|---|---|
| Web filter | `.specific(≤50)` all browsers. Defaults **39** = 17 YouTube + 22 anime. List cap **44** (5 user slots). **6 slots reserved** for `www.` copies: youtube, crunchyroll, hianime, miruro, animekai, kaido; spare slots get more (aniwatch, 9anime, hidive …). Dropped: youtube-ui.l.google.com, studio/gaming.youtube.com, piped.kavin.rocks, animeheaven.me, funimation.com (redirects to crunchyroll, still blocked). | `AppConfiguration`, `DomainListEditor.filterDomains` |
| Safari layer | Content blocker, same list. `blockerList.json` regenerated (39 rules). | extension |
| App shield | `FamilyActivityPicker` tokens + `shield.webDomains` | `ScreenTimeService.apply` |
| No delete / no install | `application.denyAppRemoval = true` **whenever blocking is on** (no unlock lifts it). `denyAppInstallation = true` except in a code-opened installs window. **Verified in iPhoneOS27.3.sdk** `ManagedSettings.swiftinterface` → `ApplicationSettings` (`Bool?` each). | same |
| Turn off WebLock | Vault code → `clearAllSettings()` + `AuthorizationCenter.shared.revokeAuthorization(completionHandler:)` (verified in 27.3 SDK `FamilyControls.swiftinterface`, iOS 15+). Only then can WebLock be deleted. Turning on again re-asks for Screen Time. | `turnOffWebLock`, `ScreenTimeService.revokeAuthorization` |
| Re-apply | Full store rewritten on launch (VM init), foreground, BG refresh, every unlock-window close, Lock now. | `BlockerViewModel.applyScreenTime` |
| Unlock | **Vault code** (4 digits from Focus Locker's Time Vault slot "iPhone Screen Time code"). Keychain holds only salt + PBKDF2-SHA256 (200k iters), `AfterFirstUnlockThisDeviceOnly`. | `VaultCode`, `SecureStore`, `VaultLock` |
| Window | Right code → **2 min, one change**: remove site/word/app, turn WebLock off, or **Allow app installs** (fresh 2-min installs window, one at a time, big countdown on Home). Monotonic clock. In memory. | `UnlockWindow` |
| Installs re-lock | Denied again on: window end while in front (`tick`), every launch / foreground / BG refresh, and `scenePhase == .background` after the window ran out. Local alert at window end: "WebLock re-locked. Open to confirm." (permission asked on the last onboarding screen). Lock now cancels it. | `allowInstalls`, `appDidEnterBackground`, `RelockNotifier` |
| Brute force | 5 wrong → **1 h**, then 2 h, 4 h … (cap 2^9 h). Count saved to Keychain **before** the result shows. Right code resets. | `LockoutPolicy`, `VaultLock` |
| Clock tamper | Time served = `CLOCK_MONOTONIC_RAW` delta (same boot). After reboot: min(time since boot, wall time since `max(anchor, wallFloor)`). Wall floor only moves forward. Never over-credits. Checkpoint on launch/fg/bg/attempt. | `TrustedClock` |
| Onboarding | Screen Time → pick YouTube → **pair code** (type twice) → **locks right away** → tip: set the same 4 digits as the Screen Time passcode; no installs/deletes while locked. No skip. | `OnboardingView` |
| Setup gate | Home needs `isOnboardingComplete && vault paired`. 1.1 Safari users updating → onboarding once. Pairing refused after setup. | `BlockerViewModel.isSetUp` |
| Tap path | **Removed** in Screen Time build (`TapUnlockView`, `tapDisable` behind `#if !SCREEN_TIME`). | |
| Privacy manifest | + `SystemBootTime` / `35F9.1`. `ITSAppUsesNonExemptEncryption = NO` kept (hash only). | `PrivacyInfo.xcprivacy` |

### Safety valve (Mac lost / vault gone) — not in-app
1. **Settings → Screen Time → Apps with Screen Time Access → WebLock → off.** Clears every WebLock restriction (filter, shields, no-delete, no-install).
2. It asks for the **Screen Time passcode** (= the vault code). Forgot it → "Forgot Passcode?" → reset with the **Apple ID** password.
3. Then delete WebLock (Keychain hash may survive deletion; a fresh install just pairs a new code during onboarding).

### Known gaps (check on device)
- **Installs gap (remaining):** if the user leaves WebLock during the 2-min installs window, installs stay allowed until WebLock next runs (alert tap, launch, foreground, ~4 h BG refresh). iOS gives no timer while suspended. **Deleting is never allowed** while blocking is on, so WebLock can't be removed in that gap. No DeviceActivityMonitor extension: it would need its own Family Controls approval.
- **YouTube app shield after reinstall:** the shield uses `FamilyActivitySelection.applicationTokens` (`ApplicationToken` = opaque `Token<Application>`). Apple doesn't document whether a token still matches after the app is deleted and reinstalled. Deleting YouTube is blocked while on; reinstalling needs the installs window. **Unsure, verify on device:** reinstall YouTube in an installs window, then check the shield. If it's gone, pick YouTube again (adding is free). The web filter doesn't depend on tokens.
- After a **reboot**, lockout time before the restart may not count (by design: never over-credit).
- `.specific` subdomain coverage still unverified. 6 `www.` copies always fit (reserved); up to 11 with defaults only.
- `denyAppInstallation`: effect on App Store **auto-updates** and Xcode/TestFlight installs unverified. Unlock → Allow app installs to update by hand.
- Legacy lists > 44 (Safari-only 1.1 allowed 50): extra sites stay in the Safari layer; the Screen Time filter takes the first 44.
- Anime pirate domains rotate monthly. Dead names kept (clones, habit). Research summary: hianime died 2026-03, animekai 2026-05; miruro/kaido/allmanga now live.

### Verify (this build)
- `swift test`: **137 tests / 17 suites** green.
- App-hosted (Debug, fresh iOS 27.0 iPhone 17 Pro Max sim): **164 tests / 19 suites** green. New: `VaultLockTests` (hash, lockout/backoff, clock tamper, unlock/installs window, Keychain persistence) + `VaultViewModelTests` (turn off revokes, installs relock in front + on background, alert scheduled/cancelled).
  - `xcodebuild test` can't drive simulators here: "CoreSimulator is out of date (1174.21 < 1215.3)". Ran instead: `build-for-testing` (generic sim) → install with `/Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/Resources/bin/simctl` (the Xcode `simctl` wrapper hangs on `-runFirstLaunch`) → launch with `SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=…/libXCTestBundleInject.dylib`, `XCTestBundlePath`, `XCInjectBundle(Into)`.
- Builds: `Release` + `Release-ScreenTime` generic iOS, `-allowProvisioningUpdates` OK. Archive `WL-1.2.0-b9.xcarchive`: `family-controls = true`, 1.2.0 / 9. Not uploaded.
- Screenshots: `brand/screens/ios-120-*.png` via `-demoSnapshot <name>` (DEBUG, opaque; `simctl io screenshot` hangs here). Flags: `-demoPair`, `-demoTip`, `-demoUnlock`, `-demoLockout`, `-demoUnlocked`, `-demoInstalls`, `-demoApps` (sample app rows). Demo vault is in memory, code 1234.
- App Store: `brand/appstore/iphone-6.9-120/` (1320×2868) + `iphone-6.3-120/` (1206×2622), plain + `-framed` (`FRAMED_SET=120 swift make_framed.swift …`; 6.3 framed = resized + flattened). No status bar.

## Two variants, one codebase (added 2026-12-01)

| Config | Swift condition | Entitlements | Ships |
|---|---|---|---|
| **Release** (default, scheme `KeywordBlockerApp`) | none | `KeywordBlockerApp-Safari.entitlements` (App Group only) | **Now** — Safari-only |
| **Release-ScreenTime** (scheme `KeywordBlockerApp-ScreenTime`) | `SCREEN_TIME` | `KeywordBlockerApp.entitlements` (+ Family Controls) | After Apple approves Family Controls (Distribution) |
| Debug | `DEBUG SCREEN_TIME` | Family Controls | Dev / Simulator |

- All FamilyControls / ManagedSettings code is behind `#if SCREEN_TIME` (`ScreenTimeService`, picker, shields, `denyAppRemoval`, Screen Time onboarding, Apps section). Safari-only binary does not link either framework.
- Switch lives in `scripts/generate_xcodeproj.rb` (`VARIANT_SETTINGS`); `AppVariant.hasScreenTime` in Swift.
- **Safari-only behavior:** content blocker from the same list (21 defaults + user sites, same 50 cap), 1000-tap unlock unchanged.
  - Onboarding: "Turn on WebLock in Safari" → **Block now** → "Check Safari's Content Blockers" (build 8) → tip. Live chip "Safari: On/Off" (`SFContentBlockerManager.getStateOfContentBlocker`), re-checked on every foreground + "Check again".
  - Path (Apple iPhone User Guide, iOS 27): **Settings → Apps → Safari → Extensions → WebLock → Allow Extension**. iOS 17: Settings → Safari → Extensions → …
  - Home: "Protected in Safari" / "Turn on in Safari". Chip "21 sites · Safari". Line: "Chrome and app blocking come soon." Never says "all browsers" / "everywhere".
  - Status mapping is pure + tested: `KeywordBlockerShared/SafariBlockerStatus.swift`.
- **Ship Safari-only now:** Product → Archive with scheme **KeywordBlockerApp** (Release). See APP_STORE_RELEASE.md.
- **Switch after approval:** archive scheme **KeywordBlockerApp-ScreenTime**, bump `BUILD_NUMBER` (and version, e.g. 1.2.0) in the generator, regenerate.
- Safari-only Debug (screenshots/tests): add `SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG` to `xcodebuild`.
- Screenshots: `brand/screens/ios-safari-onboarding.png`, `ios-safari-home.png`.

## Safari blocking fix (build 5)
- **Bug (build 4):** Safari switched on before "Block now" → extension returned `[]` → Safari: `Rule list compilation failed: Empty extension.` Nothing blocked; app still showed "Safari: On".
- Also: any multi-word keyword used `(?:%20|\+|\s|[-_])+` → WebKit "Disjunctions are not supported" → whole list rejected.
- **Fix:** nothing saved/corrupt → 21 defaults (`BlockSettings.defaultValue`). Paused/empty → 1 never-matching placeholder rule. Keyword separator `[-_+%20]+`; non-ASCII → `%XX`; unsupported regex dropped.
- Extension path shared: `ContentBlockerRules.jsonData()`. Reload errors logged (`com.ranax.weblock`) and shown on Home.
- Guard: `WebKitRuleCompileTests` compiles every settings shape with `WKContentRuleListStore` (swift test + iOS sim).

## Device fix (build 6)
- **Bug (build 5, iPhone 13, iOS 27.3):** switch ON, youtube.com still loads. Not Release config, not signing, not iOS version.
- **Root cause:** Safari compiles a content blocker on its own **once, ever**. Log: `Already attempted to re-compile Content Blocker ... once, no need to re-compile`.
  - Build 4 spent that one try on `[]` → failed → Safari kept **no list** + the "tried once" flag (`Library/WebKit/ContentExtensions/RecompiledBlockers.plist` in Safari's container).
  - After that, **updating the app, toggling Allow Extension, relaunching Safari: none recompile.** Lookup fails (`WKErrorDomain Code=7`), pages load.
  - Only the app's `SFContentBlockerManager.reloadContentBlocker` compiles it.
  - Simulators passed because each was fresh: first-ever lookup → one-time recompile → success.
- **Reproduced (Release, iOS 27 sim):** build 4 → failed compile → build 5 update → yewtu.be loads. Toggle off/on → still loads. Open app (reload) → blocked.
- **Fix:**
  - "Check again" / switch seen turning on → reload (used to only read the switch).
  - Switch on but Safari never ran this build's extension → reload.
  - Reloads serialized (launch fired two at once).
- **Self-diagnosis on Home (Safari on):** "Safari loaded N rules at <time> · build X", stale-build warning, last reload OK/failed + "Reload in Safari" button.
  - Extension writes `ExtensionRunRecord` (App Group key `ExtensionRun`) on every run.
- **User step after installing build 6:** open WebLock once (with the Safari switch on). Home must say "Safari loaded 42 rules … build 6".
- Ruled out: Release vs Debug (Release sim blocks), principal class (present in appex), distribution entitlements (App Group in exported IPA appex + profile, `codesign --verify` OK), extension crash (none; no force-unwraps), iOS version (device is 27.3).
- Tests: `SafariDiagnosticsTests` (swift test + sim), `SafariReloadTests` (app-hosted, sim only).

## Blocker hardening (build 7)
- Research: `docs/SAFARI_BLOCKING_RESEARCH.md` (items A–F).
- **A. Never cancel.** Extension ships static `blockerList.json` (21 defaults). Temp write / attachment / encoding fails → bundled file. `BundledFallbackListTests` keeps it equal to compiler output (regen: `WEBLOCK_WRITE_FALLBACK=1 swift test --filter BundledFallbackListTests`).
- **B. Reload without the user.** `BGAppRefreshTask` `com.ranax.weblock.BlockerExtension.reload` (Info.plist `BGTaskSchedulerPermittedIdentifiers` + `UIBackgroundModes: fetch`, required per `BGTask.h`). Scheduled on launch + background, ~4h. Unavailable on Simulator (logged).
  - Reload also when iOS version or build differs from the last successful reload (`ReloadPolicy.versionChanged`).
- **C. Retry.** 1 try + 3 retries at 1s/4s/15s. Home: "Last reload OK … after N tries" / "failed after N tries".
- **D. One rule per domain.** `.*` + `if-domain` rule dropped (WebKit bug 266328 over-block). Host regex (no resource-type) blocks top-level pages + subresources. 21 rules now, not 42.
- **E. Trailing dot.** `…youtube\.com\.?[:/?#]`. Compiles in WebKit (`WebKitRuleCompileTests`).
- **F. Copy.** Home + setup tip: Safari Profiles line, "delete the YouTube app" tip.
- Verified (Release, fresh iOS 27 sim): build 4 → failed compile (WK code 6) → update to 7 → invidious.io loads → open WebLock (1 reload) → invidious.io, yewtu.be, invidious.io. blocked; example.com and example.com/?q=yewtu.be load. Screenshot: `brand/screens/ios-sim-b7-blocktest.png`.

## Setup guidance + calmer reloads (build 8)
- **Root cause on the real iPhone (iOS 27.3):** Safari's own **Content Blockers** setting was **Off**. Safari ignored our compiled list. WebLock showed "On", list loaded, reload OK.
  - Separate from Allow Extension. Global: **Settings → Apps → Safari → Content Blockers** (under "Settings for Websites"; iOS 17: Settings → Safari → Content Blockers).
  - Per site: Safari **page menu → Website Settings → Use Content Blockers**.
  - **Verified iOS 27.0** (runtime `MobileSafariSettings.bundle`, `Safari.strings`): group "Settings for Websites" → "Content Blockers" → toggle "All Websites" (reads "Other Websites" once a site has its own setting, listed under "Configured Websites"). Onboarding step 4 names both.
  - Research: `docs/IOS27_CONTENT_BLOCKER_FINDINGS.md` (ranked candidates; #1 was it), `docs/SAFARI_BLOCKING_RESEARCH.md`.
- **Onboarding (Safari-only):** new step after Block now: "Check Safari's Content Blockers". 4 numbered steps + per-site line. Button "It's on" → tip. Copy: `SafariBlockerStatus.contentBlockersPath` / `perSiteGuidance` (tested).
- **Home "Not blocking?"** (Safari-only): quiet link, shown only when Protected + diagnostics healthy. Sheet, 3 items (`SafariBlockerStatus.notBlockingChecklist`):
  1. Safari's Content Blockers is On
  2. This site's Content Blockers is On (Website Settings)
  3. Use Safari, not other apps / delete the YouTube app
- **Calmer reloads** (Apple FB17959360: overlapping or quick repeat reloads can leave stale rules):
  - `ReloadCoalescer` (Shared, `@MainActor`): one reload in flight. Requests during it share **one** follow-up. Follow-up runs only if still needed (or forced).
  - **≥ 3 s** between reloads (`ReloadPolicy.minimumGap`). Retry waits now **3 / 6 / 15 s** (were 1 / 4 / 15). Retries only after a real failure.
  - Launch / foreground / pull-to-refresh / "Check again" reload **only when** `ReloadPolicy.reloadReason` says so:
    - never reloaded, or iOS / build changed (`versionChanged`)
    - extension never ran, or ran an older build (`extensionNotRunThisBuild`)
    - list changed: FNV-1a fingerprint of the extension's JSON ≠ `ReloadMetadata.lastSuccessfulReloadListFingerprint` (`listChanged`)
  - Also reloads when the Safari switch is seen turning on (build 6 fix). Switch known Off → no reload.
  - `refreshAll` is single-flight (launch fires `.task` + `scenePhase` together → one refresh).
  - List edits: 400 ms debounce, then reload only if the list differs.
  - "Reload in Safari" button → `reloadInSafari()`: always reloads (forced), still queued + spaced. Background refresh (~4 h) also forced, also queued.
- Tests: `ReloadCoalescerTests` (gap, one follow-up, skip, forced), `ReloadPolicyTests` (reason, fingerprint, 3 s floor), `SafariReloadTests` (no reload when unchanged, list edit = 1 reload, switch off = 0, button spaced), `SafariBlockerStatusTests` (paths, checklist).
- Screenshot: `brand/screens/ios-setup-contentblockers.png` (`-demoOnboarding -demoSafariOn -demoContentBlockers`, Debug Safari-only).

## Bundle IDs (update to live app)
- Live app: **WebLock Focus Blocker** v1.0.1, id6762103160, bundle **`com.ranax.weblock.BlockerExtension`** (found via iTunes search; `com.ranax.KeywordBlockerApp` returned 0 results).
- This build uses the live ID, so it ships as an **update**. Version 1.1.0 > 1.0.1, build 5.

| Target | Bundle ID |
|---|---|
| App | `com.ranax.weblock.BlockerExtension` |
| Safari content blocker | `com.ranax.weblock.BlockerExtension.ContentBlocker` |
| Tests | `com.ranax.weblock.BlockerExtension.Tests` |
| App Group | `group.com.ranax.weblock.shared` |
| ManagedSettings store | `com.ranax.weblock.main` |

- **Unverified:** the live 1.0.1's team and App Group. Confirm team PN9G8W86X6 in App Store Connect (see APP_STORE_RELEASE.md).
- 1.1.0 min iOS is 17 (live was 15). iOS 15/16 users won't get the update.

## Architecture

| Layer | What | Where |
|---|---|---|
| Screen Time web filter | `webContent.blockedByFilter = .specific(domains)`, all browsers, max 50 | `ScreenTimeService.apply` |
| App shield | `shield.applications` / `webDomains` / categories from `FamilyActivityPicker` | same |
| Anti-delete | `application.denyAppRemoval = true` while on | same |
| Safari extra layer | content blocker, 2 rules/domain (`if-domain` page rule + host regex for all resource types) | `BlockRuleCompiler` |
| Lock | tap **Disable** 1000× → 2-min / one-change window. Only unlock path. | `TapUnlock`, `TapUnlockView` |
| Storage | settings, lock state, picker selection (JSON) in App Group defaults | `StorageService` |

- **Free:** add site, add word, add app, turn ON.
- **Needs unlock:** remove site/word/app, turn OFF.
- **1000 taps** (no friend needed):
  - Big red **Disable** button jumps to a random spot after every tap.
  - Tap counts only if ≥ **250 ms** since last counted tap.
  - No tap for > **10 s** or app goes to background → count back to **0**.
  - At 1000 → **2-min window**, closes after **one change** or time-out. ManagedSettings re-applied on close.
  - In memory only. Relaunch = 0. Logic is pure (`TapUnlock`, injected clock + RNG).
- **24h wait removed (build 4).** Taps are the only unlock. `LockState` type + tests deleted.
  - Old saved value (App Group key `LockState`) is never decoded; `StorageService.removeLegacyLockState()` deletes it on launch. Tested (valid + corrupt blobs).
  - `dateAndTime.requireAutomaticDateAndTime` dropped: tap window is in memory, 2 min, so a clock change gains nothing. `apply` sets it to `nil` to clear old dev-build values.
- Clock set backwards → open tap window closes.
- Friend passcode removed (never shipped). Dev installs may keep an orphan Keychain item `…friend-passcode`; harmless, unused.
- Re-applies all ManagedSettings (filter, YouTube shield, `denyAppRemoval`) on launch, foreground (`scenePhase == .active`), tap-window close/use, Lock now.
- **Default list: 21 domains** (YouTube hosts + mirrors: yewtu.be, invidious.io, piped.video, piped.kavin.rocks, inv.nadeko.net, invidious.nerdvpn.de, …). UI shows slots left (29).
- Onboarding: Screen Time → pick apps → **Block now** (blocking ON immediately) → tip screen. No skippable start step.
- Nothing is enforced until onboarding finishes.
- One named store: `com.ranax.weblock.main`. Turn off = `clearAllSettings()`.

## API facts checked in SDK (iOS 27.2)
- Signature: `case specific(_: Set<WebDomain>)`. SDK doc: "The policy blocks the specified domains. Your app can block up to 50 web domains at once." **We use this.**
- **Subdomains: not stated** in SDK docs (swiftinterface + swiftdoc checked). So `DomainListEditor.filterDomains` adds a `www.` variant for each bare domain, only in spare slots (user sites win). `m.youtube.com` is in the default list. Verify on device whether e.g. `music.youtube.com` is blocked by `youtube.com` alone.
- `.auto(domains, except:)` also blocks your domains but forces Apple's adult filter on. Not used.
- Any filter policy ≠ `.none` disables Safari Private Browsing (good: one less bypass).
- `AuthorizationStatus.approvedWithDataAccess` (iOS 26.4+) treated as approved.

## Simulator
- Auth prompt appears, but needs device passcode; denial path shows a message. No crash.
- Picker is disabled until authorized.

## Remaining bypasses

| Bypass | Status | Fix |
|---|---|---|
| Settings → Screen Time → revoke app's access | **Closed if passcode set** (1.2.0) | Screen Time passcode = vault code (onboarding tip). Apple ID reset is the documented safety valve. |
| Turn off Screen Time entirely | Open | Same Screen Time passcode (set by a friend). |
| VPN / proxy / DNS tricks | Partial | Screen Time filter is on-device; VPN doesn't usually beat it, but alt front-ends (Invidious, Piped, NewPipe mirrors) are different domains. Add them to the list. |
| Other domains (invidious, yewtu.be, piped.video, y2mate…) | Partial | Main mirrors in default list. New instances appear often; add each (50 cap). |
| Desktop-site toggle / YouTube in other apps' web views (Google app, Reddit, Discord embeds) | Partial | Web filter covers WebKit views system-wide; `googlevideo.com` + `ytimg.com` kill streams/thumbnails. In-app players using native code can slip. Shield those apps. |
| YouTube via Google app search results | Partial | Shield Google app or add google.com. |
| Another device / computer | Open | Out of scope. |
| Factory reset | Open | Out of scope. |
| Reinstall app / install another browser | Blocked (1.2.0) | `denyAppRemoval` + `denyAppInstallation`. |
| Change clock to stretch the tap window | Blocked | Backward clock closes the window; forward only shortens it. |
| Edit App Group storage | Blocked | Not reachable without jailbreak. |
| Just tap 1000 times | Gone in Screen Time build (1.2.0) | Vault code only. Safari-only build keeps taps. |
| Guess the 4-digit code | Blocked (1.2.0) | 5 tries → 1 h, doubling. Monotonic clock; clock changes / reboots gain nothing. |
| Non-WebKit browsers (EU alt engines) | Unknown | Screen Time filter should still apply; verify on device. |

## Tests
- Build 8: **100 tests / 12 suites** in `swift test`; **114 tests / 13 suites** in `xcodebuild test` (Debug, fresh iOS 27.0 sim; adds app-hosted `SafariReloadTests`). Older count below.
- 50 tests / 7 suites (Swift Testing). Green in `swift test` and `xcodebuild test` (Debug). Covers: Safari blocker status mapping, normalization, 50-cap, tap unlock (count, 250 ms floor, 10 s reset, background reset, window at 1000, 2-min expiry, one action, button bounds), www. filter variants, legacy lock-state cleanup, content-blocker JSON + regex.
- Run: `swift test` (macOS) or `xcodebuild test -scheme KeywordBlockerApp -destination 'platform=iOS Simulator,name=iPhone 17'`.

## Regenerate project
- `bundle install --path vendor/bundle && bundle exec ruby scripts/generate_xcodeproj.rb`
- Team, version (1.2.0), build (9), capabilities are set in that script.
- Gems here: `GEM_HOME=<gems> GEM_PATH=<gems> ruby scripts/generate_xcodeproj.rb`, then `git checkout -- KeywordBlocker.xcodeproj/project.xcworkspace`.

## Device build (2026-12-01)
- `xcodebuild -destination 'generic/platform=iOS'` (signed, no `-allowProvisioningUpdates`): **BUILD FAILED** — signing only.
- Exact errors:
  - `Provisioning profile "iOS Team Provisioning Profile: *" doesn't include the App Groups capability.` (app + extension)
  - `Provisioning profile "iOS Team Provisioning Profile: *" doesn't include the Family Controls (Development) capability.` (app)
  - `Provisioning profile "iOS Team Provisioning Profile: *" doesn't support the group.com.ranax.KeywordBlocker.shared App Group.` (app + extension) — run was before the ID switch; expect the same errors with the new IDs until Xcode registers them.
- Cause: App IDs / App Group not registered on the team; only the wildcard profile exists locally.
- Fix: sign into Xcode (APP_STORE_RELEASE.md §1) and let Xcode register them.
- Same build with `CODE_SIGNING_ALLOWED=NO`: **compiles OK** for arm64 (compile check only, not shippable).

## Design (2026-12-01 redesign)
- Source of truth: `brand/DESIGN.md`. Design system: `KeywordBlockerApp/App/Theme.swift` (light/dark tokens, type roles, button styles, card, `LockGlyph` drawn from `brand/make_icons.swift`).
- App icon: single 1024 universal (`brand/icon-ios-1024.png`, alpha flattened). `scripts/generate_app_icon.swift` is the old icon; don't run it.
- Home: status hero → unlock (1000 taps) → sites → apps → words. Status + tips + about moved to a Settings sheet (gear).
- Locked "Remove" opens the tap screen. Remove still guarded in the view model.
- DEBUG-only launch args (compiled out of Release): `-demoHome`, `-demoTap` (412 taps), `-demoOnboarding`, `-demoScrollBottom`, `-demoTip`, `-demoContentBlockers` (Safari-only onboarding step). Demo uses its own defaults suite and never touches Screen Time.
- Screenshots: `brand/screens/ios-*.png`.
