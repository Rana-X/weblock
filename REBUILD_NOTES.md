# Rebuild notes — Screen Time blocker

## WARNING: bundle ID mismatch (read first)
- Lookup `bundleId=com.ranax.KeywordBlockerApp` → **0 results** (US, GB, IN, CA).
- Live app found by developer search: **WebLock Focus Blocker** v**1.0.1**, bundle **`com.ranax.weblock.BlockerExtension`**, id 6762103160, min iOS 15.
- This repo keeps `com.ranax.KeywordBlockerApp` (as instructed). Uploading it = **a new app, not an update**.
- To make it an update: see APP_STORE_RELEASE.md §2. Version 1.1.0 is already above 1.0.1.

## Architecture

| Layer | What | Where |
|---|---|---|
| Screen Time web filter | `webContent.blockedByFilter = .auto(domains)`, all browsers, max 50 | `ScreenTimeService.apply` |
| App shield | `shield.applications` / `webDomains` / categories from `FamilyActivityPicker` | same |
| Anti-delete | `application.denyAppRemoval = true` while on | same |
| Anti-clock-cheat | `dateAndTime.requireAutomaticDateAndTime = true` while on | same |
| Safari extra layer | content blocker, 2 rules/domain (`if-domain` page rule + host regex for all resource types) | `BlockRuleCompiler` |
| Lock | friend passcode (PBKDF2-SHA256, 200k iters, 16B salt, Keychain `AfterFirstUnlockThisDeviceOnly`) or 24h wait → 10-min unlock | `LockState`, `PasscodeVault` |
| Storage | settings, lock state, picker selection (JSON) in App Group defaults | `StorageService` |

- **Free:** add site, add word, add app, turn ON.
- **Needs unlock:** remove site/word/app, turn OFF, change friend code.
- 24h wait: request → wait 24h → 1h window to use → 10-min unlock. Cancel anytime.
- Clock set backwards → wait restarts. Wrong friend code ×3 → 30s backoff, doubling (max 1h).
- Re-applies all ManagedSettings on every launch + foreground (`scenePhase == .active`).
- Nothing is enforced until onboarding finishes.
- One named store: `com.ranax.KeywordBlocker.main`. Turn off = `clearAllSettings()`.

## API facts checked in SDK (iOS 27.2)
- `FilterPolicy.auto(domains, except:)`: blocks adult content **+** your domains. Up to 50.
- **Note:** SDK doc says `.specific(domains)` = "The policy blocks the specified domains", i.e. it is a **block list too**, not allow-only. We use `.auto` as instructed. Side effect: Apple's adult filter also turns on. Switch to `.specific` in `ScreenTimeService.apply` if that causes false blocks.
- Any filter policy ≠ `.none` disables Safari Private Browsing (good: one less bypass).
- `AuthorizationStatus.approvedWithDataAccess` (iOS 26.4+) treated as approved.

## Simulator
- Auth prompt appears, but needs device passcode; denial path shows a message. No crash.
- Picker is disabled until authorized.

## Remaining bypasses

| Bypass | Status | Fix |
|---|---|---|
| Settings → Screen Time → revoke app's access | **Open** | Friend sets Screen Time passcode (Lock Screen Time Settings). Shown in onboarding + home. |
| Turn off Screen Time entirely | Open | Same friend passcode. |
| VPN / proxy / DNS tricks | Partial | Screen Time filter is on-device; VPN doesn't usually beat it, but alt front-ends (Invidious, Piped, NewPipe mirrors) are different domains. Add them to the list. |
| Other domains (invidious, yewtu.be, piped.video, y2mate…) | Open | Add each (50 cap). |
| Desktop-site toggle / YouTube in other apps' web views (Google app, Reddit, Discord embeds) | Partial | Web filter covers WebKit views system-wide; `googlevideo.com` + `ytimg.com` kill streams/thumbnails. In-app players using native code can slip. Shield those apps. |
| YouTube via Google app search results | Partial | Shield Google app or add google.com. |
| Another device / computer | Open | Out of scope. |
| Factory reset | Open | Out of scope. |
| Reinstall app | Blocked | `denyAppRemoval`. |
| Change clock to skip 24h wait | Blocked | `requireAutomaticDateAndTime` + backward-clock reset. |
| Edit App Group / Keychain | Blocked | Not reachable without jailbreak. |
| Non-WebKit browsers (EU alt engines) | Unknown | Screen Time filter should still apply; verify on device. |

## Tests
- 41 tests / 6 suites (Swift Testing): normalization, 50-cap, passcode hash (incl. RFC 7914 PBKDF2 vector), cooldown, content-blocker JSON + regex.
- Run: `swift test` (macOS) or `xcodebuild test -scheme KeywordBlockerApp -destination 'platform=iOS Simulator,name=iPhone 17'`.

## Regenerate project
- `bundle install --path vendor/bundle && bundle exec ruby scripts/generate_xcodeproj.rb`
- Team, version (1.1.0), build (2), capabilities are set in that script.

## Device build (2026-12-01)
- `xcodebuild -destination 'generic/platform=iOS'` (signed, no `-allowProvisioningUpdates`): **BUILD FAILED** — signing only.
- Exact errors:
  - `Provisioning profile "iOS Team Provisioning Profile: *" doesn't include the App Groups capability.` (app + extension)
  - `Provisioning profile "iOS Team Provisioning Profile: *" doesn't include the Family Controls (Development) capability.` (app)
  - `Provisioning profile "iOS Team Provisioning Profile: *" doesn't support the group.com.ranax.KeywordBlocker.shared App Group.` (app + extension)
- Cause: App IDs / App Group not registered on the team; only the wildcard profile exists locally.
- Fix: sign into Xcode (APP_STORE_RELEASE.md §1) and let Xcode register them.
- Same build with `CODE_SIGNING_ALLOWED=NO`: **compiles OK** for arm64 (compile check only, not shippable).
