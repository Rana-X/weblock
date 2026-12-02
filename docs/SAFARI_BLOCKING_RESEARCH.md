# Safari blocking research: WebLock (iOS 26–27.3, iPhone 13)

Date: 2026-12-01. Branch reviewed: `fix/device-blocking` @ 2fd4ea9 (read-only). Sources: numbered `[n]` at the bottom.

## TL;DR

- **Our rules do block top-level navigation** to youtube.com, m.youtube.com and youtu.be. Two independent rules each do it.
- **The main remaining risk is Safari's compile state.** No API tells the app if Safari holds a compiled list. "Extension ran" does not mean "Safari compiled it".
- **The second risk is Safari Profiles.** The "On" chip can mean "on in some profile", not the profile in use.
- **Third, bypasses that Safari rules never see:** the YouTube app via universal links, Chrome, in-app browsers.
- **Now:** keep the content blocker, make it self-healing (reload on more triggers, fallback list in the bundle). A Safari Web Extension is optional as a second layer.
- **Later:** Screen Time `.specific` (≤50 domains) plus a YouTube app shield. Keep the content blocker as the Safari layer.

---

## 1. Content blockers on iOS 17–27: compile and cache

| Fact | Evidence |
|---|---|
| Safari compiles the JSON into bytecode ahead of time. It never asks the app during page loads. | Apple doc [1] |
| Recompiles happen on `reloadContentBlocker`. Otherwise Safari uses its cached compiled list. | Apple doc [1], WWDC15 [2], secondary [3] |
| If a compile fails, Safari keeps the previous compiled list, or **no list** on a first compile. The failure is silent to users. | AdGuard Mini issue [4], secondary [3] |
| One invalid rule rejects the **whole** list (e.g. "Domains must be lower case ASCII"). | [4] |
| Toggling the extension off/on was the historic user fix after iOS updates ("enabled but not blocking"). | WebKit bug 158874 [5], AdGuard release notes [6] |
| AdGuard tells users to re-enable the blockers in Settings and reopen the app after some updates. | [6] |
| WebKit recompiles when a stored compiled file is invalid (invalid header after a crash mid-compile). | WebKit commit [7] |
| `reloadContentBlocker` can fail intermittently ("Couldn't communicate with a helper application"), and fails more often when called from an app extension than from the app. | Apple forums [8][9] |
| `getStateOfContentBlocker` has had OS bugs (iOS 15.4 returned stale state). | Apple forums [10][11] |

### "Already attempted to re-compile … once"
- **No public Apple or WebKit doc** names this log line. The behaviour is inferred from our device logs (REBUILD_NOTES) and fits [1][5][7]:
  - Safari's lazy path (lookup fails with `WKErrorDomain` 7, `ContentRuleListStoreLookUpFailed`) tries **one** self-recompile and records that it tried.
  - If that one try fails (empty list, extension error, extension cancelled), Safari stops trying until the app calls `reloadContentBlocker`.
- `WKErrorDomain` codes (WebKit `WKError.h`): **6** = compile failed, **7** = lookup failed, **8** = remove failed, **9** = version mismatch. Code 9 means the stored bytecode came from an older WebKit, so an **iOS update can force a recompile**.
- **iOS 26/27 changes:** Safari 26 added `unless-frame-url`, a `request-method` trigger and `isContentRuleListRedirect` [12]. The Safari 27 and 27.3 notes have no content-blocker compile or reload changes [13][14]. Nothing documented changes the reload model.

## 2. Rule pitfalls

### Does `url-filter ".*"` plus `if-domain` block navigating TO youtube.com? **Yes.**
- `if-domain` matches the **main document URL's** host [15][16]. For a main-frame load, the main document URL **is the URL being loaded**. WebKit's `main-resource` test logs `main document URL <same URL>` for the main request [17].
- WebKit layout test `block-everything-if-domain`: `.*` plus `if-domain: ["127.0.0.1"]` **blocks the page's own main resource** ("Content blocker prevented frame displaying X from loading a resource from X") [17].
- Redirects are re-checked: `main-resource-redirect-blocked` blocks a redirect target [17]. So `youtu.be/…` → `www.youtube.com/watch…` is blocked twice over.
- **Known quirk (WebKit bug 266328, open):** `.*` plus `if-domain: ["*test.com"]` also blocked `example.com/?a=https://test.com/abc` (Safari 17, macOS) [18].
  - Risk for us: possible **over-blocking**, e.g. a Google results URL with `youtube.com` in the query. It is not an under-blocking risk.

### Recommended whole-site pattern (WebKit team)
- `"url-filter": "^[^:]+://+([^:/]+\\.)?example\\.com[:/]"`, with `url-filter-is-case-sensitive: true` when possible [19].
- Hosts are canonicalized to lowercase and punycode before matching [16]. Case sensitivity only affects compile speed.
- New resource types: `top-document` and `child-document`. Also `fetch`, `websocket`, `ping`, `other` [15].

### Limits and syntax
| Item | Rule |
|---|---|
| Regex subset | `.`, `[a-b]`, `( )`, `+`, `*`, `?`. `^`/`$` only at the ends. **No `|`, `{n}`, `\d`, lookarounds.** Non-ASCII is a parse error [15][16]. |
| `if-domain` values | Lowercase ASCII or punycode. A leading `*` = domain **and** subdomains. Can't be combined with `unless-domain` [15]. |
| Rule cap | 150,000 per list. Large lists (45k+) fail to reload more often on iOS 18 [20]. We ship 42 rules, so no issue. |
| Empty list | Rejected ("Empty extension"). We already guard this. |
| `block` and cache | "If Safari caches the resource, it ignores the cache": cached pages are still blocked [15]. |

## 3. Other iOS gotchas

| Gotcha | What's true | Risk for WebLock |
|---|---|---|
| **Safari Profiles (iOS 17+)** | Extensions are enabled **per profile**, and each profile gets its own extension instance [21]. Apple says the state API reports "on in **any** profile" (answer for Safari App Extensions on macOS) [22]. That `getStateOfContentBlocker` behaves the same is an inference. | **High** for profile users: app says "On", the active profile has WebLock off. |
| Private Browsing | Content blockers are **automatically allowed** in Private Browsing. Web extensions that read pages are **off by default** there [21]. | Low (content blocker). High for a web-extension-only design. |
| SFSafariViewController | System content blockers **apply** [23]. | Covered. |
| WKWebView in-app browsers (Google app, Instagram, Reddit) | System content blockers **don't apply**, with "no plans" to change that [23]. | Bypass. |
| Chrome / Firefox / Edge on iOS | Use WKWebView, so no Safari content blockers [23]. | Bypass (Screen Time fixes it later). |
| Home Screen web apps | Web extensions don't run in standalone web apps [24]. Content-blocker coverage there is unclear. iOS 26 lets any site become a web app [12]. | Test: a YouTube Home Screen app may bypass. |
| Universal links | Tapping a youtube.com link opens the **YouTube app** if it's installed. There's no system switch to stop it [25]. | **High** if the YouTube app is installed. Safari never loads the page. |
| Service workers | WebKit blocks SW fetches since 2019 (test `service-worker-block-everything-if-localhost`) [17][26]. Gaps were fixed in 2023–24 [26]. Navigations are checked before the SW sees them. | Low. |
| Already-open tab, back/forward cache | New rules apply to **new loads**. A bfcache'd YouTube page can reappear, but its fetches to youtube.com and googlevideo.com are blocked by our all-types host rule. | Low (looks broken, doesn't play). |
| SPA navigation | In-page nav uses `fetch` to `www.youtube.com/youtubei/…`. Our host rule has no `resource-type`, so it blocks those too. | Low. |
| iCloud Private Relay, VPN | Triggers are evaluated in WebKit **before** the load starts [16], so the network path is irrelevant. | None. |
| Preload / Top Hit | Preloads are ordinary loads and get blocked. | None. |

## 4. Safari Web Extensions as the alternative

| Topic | Finding |
|---|---|
| How DNR works in Safari | DNR rules are converted into content-blocker rule lists and **share the 150k cap** [20]. Same compiler. |
| Permissions | MDN says DNR **block** rules need no host permission. Redirects and header changes do [27]. Safari still puts host access in **Ask** by default per site, unless the user picks "Always Allow on Every Website" [28][29]. |
| Redirect to an extension page | Was broken. **Fixed in Safari 26** ("prevents redirects to extension resources", plus priority fixes) [12]. Safari 27.3 fixed static-vs-session redirect priority [14]. A WebKit change in late 2026 applies only one redirect per load [30]. |
| Reliability | iOS 18 reports: static rulesets stop applying after hours in the background [31]. `updateDynamicRules` worked on 17.4 but not on 18 [20]. Rule apply was slower on 18 [20]. |
| Private Browsing | A web extension with content access is **off by default** in Private [21]. That is a bypass the content blocker doesn't have. |
| Why our old 1.0.1 worked | Likely a content script on `<all_urls>` (converter template), with the user tapping "Allow on all websites". JS runs on every page load, so there's **no compile-once failure mode**. It still depends on the per-site permission and is off in Private. |
| App Store | Both are standard extension points. 1Blocker and AdGuard ship content blockers plus a web extension in one app. No special entitlement. |

**Verdict:** a web extension is a decent **second layer**, not a replacement. Its DNR uses the same compile pipeline, and its content scripts need permissions users can deny.

## 5. Screen Time web filter (`WebContentSettings.FilterPolicy.specific`)

| Topic | Finding |
|---|---|
| Limit | SDK says "up to 50 web domains". Field reports: 33 worked, **101 blocked nothing, with no error** [32]. Apple suggests `NEURLFilter` for big lists [32]. |
| Subdomains | **Undocumented.** Apple's MDM WebContentFilter says a subdomain entry doesn't block the parent [33]. That's a different API. Keep `www.`/`m.` variants and test on device. |
| Browsers | Freedom: covers Chrome, Firefox, DuckDuckGo and others, which show their own "restricted" page [34]. |
| **Safari bug** | iOS 26 report: `.specific` **didn't block in Safari** (did in Chrome/Firefox). `.all(except:)` did. An already-open domain stayed unblocked until Safari was **fully quit** [35]. No Apple reply. |
| iOS 26.6 regression | `.specific` also blocked unrelated adult sites (FB22890915) [36]. |
| Private Browsing | REBUILD_NOTES says any filter disables Private Browsing. **Freedom says iOS 26/27 keep Private Browsing available** during blocking [34]. Re-check on device. |
| Approval timeline | No SLA. Reports range from under a week to over 6 weeks, and many 2026 requests sat 2–3 weeks. Extension targets can lag the app [37]. Apple suggests a DTS ticket with Team ID and bundle IDs when stalled [37]. |

## 6. What shipping blocker apps do

| App | Safari mechanism | Other | Pitfalls they document |
|---|---|---|---|
| Freedom | Content blocker (Safari block page) | Screen Time (apps plus ≤50 sites), local VPN "Advanced Blocking" for more sites and other browsers [34][38] | Over 50 sites shows "Blocking may not be reliable". Only one VPN at a time. Turn off iOS 27 Connectivity Assist [38]. |
| AdGuard | Several content blockers plus a web extension | DNS / local VPN (Pro) | Re-enable blockers after updates. iOS 17 rule-limit hotfixes [6]. |
| 1Blocker | Content blockers plus a web extension | Firewall (local VPN) | Same compile model. |
| BlockSite | Needs Screen Time permission [39] | — | Mechanism for websites not documented [39]. |
| Opal / one sec / Clearspace | Screen Time (FamilyControls) | Shortcuts automations (one sec) | Depend on the entitlement. Same 50-domain cap. |
| TubeShield (YouTube, open source) | Content blocker, ~93k rules | — | Compiler crash in `NFAToDFA` when one condition was added to every rule. Blocking ad hosts stalled YouTube for ~30 s [40]. |

- **NEURLFilter (iOS 26+)** is Apple's new system URL filter. It needs the `url-filter-provider` NE entitlement and a **PIR server**, and is buggy on 26.5 and 27 beta [41]. Not a quick win.
- **Local VPN / DNS:** these cover all browsers and apps. Costs: one VPN slot, user can turn it off in Settings, and App Review 5.4 requires VPN apps to come from an **organization** account. Not a fit now.

---

## 7. Diagnosis of our code (`fix/device-blocking` @ 2fd4ea9)

### Rule check (question #2)
| Case | Rule 1: `.*` + `if-domain [d, *d]`, `document` | Rule 2: `^[^:]+://([^/:?#]*\.)?d[:/?#]`, all types | Result |
|---|---|---|---|
| `https://youtube.com/` | blocks (top doc) | blocks | **Blocked** |
| `https://www.youtube.com/watch?v=…` | blocks | blocks | **Blocked** |
| `https://m.youtube.com/` | blocks (`*youtube.com` and own entry) | blocks | **Blocked** |
| `https://youtu.be/abc` → 301 → youtube.com | blocks (`youtu.be` entry) | blocks | **Blocked**. The redirect target is blocked too [17]. |
| In-page SPA fetch to `/youtubei/v1/…` | — (document only) | blocks (no resource-type) | **Blocked** |
| Video segments `*.googlevideo.com` | — | blocks | **Blocked** |
| `https://youtube.com./` (trailing-dot FQDN) | unclear | **no match** (`com.` then `/`) | **Possible gap.** Test on device. |
| `google.com/search?q=youtube.com` | maybe blocked (bug 266328) [18] | no | **Possible over-block** |

- Rule 2 alone is the WebKit-recommended pattern [19]. Rule 1 is **redundant** for blocking and carries the 266328 over-block risk.

### Ways it can still fail on a real iPhone, ranked by likelihood

1. **Safari has no compiled list, or a stale one, and the app isn't opened.**
   - The app reloads on launch and on every foreground (`refreshAll` → `performReload`), which is good. Nothing reloads **without** the app.
   - After an **iOS update** (WebKit version mismatch, code 9) or a lost compiled file, Safari tries its one lazy recompile. If that try fails, blocking is dead until the user opens WebLock.
   - Home only proves "extension ran" (`ExtensionRunRecord`), not "Safari compiled". `safariNeedsList` is false after a run, even when the compile failed.
2. **Extension fails at the one moment Safari asks.** `beginRequest` writes `blockerList.json` to `temporaryDirectory`, and on any error it calls `cancelRequest`.
   - Before first unlock after a reboot, data protection can block that write. Then `cancelRequest` burns Safari's single self-recompile.
   - The App Group read already falls back to defaults. The **file write** has no fallback.
3. **Safari Profiles.** WebLock is off in the profile in use, but `getStateOfContentBlocker` likely reports on-in-any-profile [22]. The app shows "Protected".
4. **YouTube app installed.** Universal links send youtube.com taps out of Safari [25]. The user reads that as "not blocked".
5. **Other browsers and in-app WKWebViews** (Chrome, Google app, Instagram) [23]. Expected until Screen Time ships, but users still report it as "not working".
6. **Already-open YouTube tab or bfcache** right after enabling. The page shell shows and playback fails. Cosmetic.
7. **Home Screen YouTube web app** (iOS 26 "any site as web app") [12][24]. Coverage unverified.
8. **Trailing-dot host** `youtube.com.` slips past rule 2. Low likelihood (YouTube may redirect it anyway). Test it.
9. **`reloadContentBlocker` transient failure** ("couldn't communicate with a helper") [8]. Shown on Home, but there's no automatic retry with backoff.
10. **Over-blocking from rule 1** (266328) on pages whose URL mentions youtube.com [18]. A UX issue, not a block failure.

### Concrete changes the research supports (not applied)
| # | Change | Why |
|---|---|---|
| A | **Extension fallback:** ship a static `blockerList.json` (21 defaults) **in the appex bundle**. If the temp write or `NSItemProvider` fails, attach the bundled file instead of calling `cancelRequest`. | A failed request burns Safari's single self-recompile. A bundle file is always readable, even before first unlock. |
| B | **Reload without the user:** a `BGAppRefreshTask` that calls `reloadContentBlocker` (best effort). Also reload when `ProcessInfo.operatingSystemVersion` differs from the version at the last successful reload. | No API exposes "compiled". Reload success is the only proof [1]. iOS updates invalidate bytecode (code 9). |
| C | **Retry with backoff** (e.g. 3× at 1 s, 3 s, 10 s) on reload error, and keep reloads serialized. | Transient helper errors [8][9]. |
| D | **Drop rule 1**, or narrow it to `resource-type: ["top-document"]`. Keep rule 2 as primary. | Redundant, plus 266328 over-block. Halves the rule count. |
| E | Host regex: allow a trailing dot, `…youtube\.com\.?[:/?#]`, and add a compile test. | Closes the FQDN gap. `?` is supported [15]. |
| F | **UX copy:** "Turn on WebLock in **every Safari profile**", plus "Delete the YouTube app (links open it)". | Profiles [21][22], universal links [25]. |
| G | Optional: `url-filter-is-case-sensitive: true` with lowercase patterns. | Faster compile [19]. Negligible at 42 rules. |

## 8. Recommended architecture

### (a) Now, without Family Controls
- **Primary: content blocker**, hardened with A–F above. It's the only Safari mechanism that is on in Private Browsing and needs no per-site permission [21].
- **Optional second layer: a Safari Web Extension** in the same app.
  - DNR static block rules for the same domains: no host permission is needed to block [27].
  - Plus an optional `document_start` content script on YouTube hosts that replaces the page with a block screen.
  - It gives an independent path if the content-blocker list is missing. Accept that it's off in Private and that its DNR shares the compiler [20][21][31].
- Skip NEURLFilter (PIR server, entitlement, bugs) [41] and local VPN (org account, user can turn it off).
- Say "Safari only" in the UI (already done).

### (b) After Family Controls (Distribution) approval
- **Screen Time `.specific(≤50 domains)`** covers all browsers and WKWebViews [34]. Keep the list ≤ ~33–50 [32].
- **Shield the YouTube app** (`shield.applications`). This kills the universal-link bypass.
- **Keep the content blocker** as the Safari layer. `.specific` has a reported Safari miss and the "already-open until Safari quits" behaviour [35]. The content blocker also gives a proper block page (Freedom does the same) [34].
- Verify on device: subdomain coverage of `youtube.com` alone, Private Browsing on iOS 26/27 [34], and the 26.6 adult-filter side effect [36].
- Budget 1–6+ weeks for approval. File a DTS ticket if it's stuck past ~2 weeks [37].

---

## Sources
1. Apple: Creating a content blocker — https://developer.apple.com/documentation/safariservices/creating-a-content-blocker (md: https://developer.apple.com/tutorials/data/documentation/safariservices/creating-a-content-blocker.md)
2. WWDC15 511, Safari Extensibility: Content Blocking — https://developer.apple.com/videos/play/wwdc2015/511/
3. Soarias, SwiftUI content blocker (iOS 17+, 2026; secondary) — https://soarias.com/swiftui/how-to-implement-content-blocker/
4. AdGuard Mini for Mac issue #1163 (one bad rule → no rules) — https://github.com/AdguardTeam/AdguardMiniForMac/issues/1163
5. WebKit bug 158874, content blocking not working after iOS update — https://bugs.webkit.org/show_bug.cgi?id=158874
6. AdGuard for iOS releases / v4.5.1 iOS 17 rule limit — https://github.com/adguardteam/adguardforios/releases , https://adguard.com/en/blog/adguard-v4-5-1-for-ios.html
7. WebKit: crash in getContentRuleListSourceFromMappedFile / header checks — https://www.mail-archive.com/webkit-changes@lists.webkit.org/msg225337.html
8. Apple forums: Content Blockers reload, "Couldn't communicate with a helper application" — https://developer.apple.com/forums/thread/691016
9. Apple forums: reloadContentBlocker from app extension intermittently fails (FB17959360) — https://developer.apple.com/forums/thread/784140
10. Apple forums: getStateOfContentBlocker stale on iOS 15.4 — https://developer.apple.com/forums/thread/702746
11. Apple forums: reloadContentBlocker not reloading Safari — https://developer.apple.com/forums/thread/702756
12. Safari 26.0 release notes — https://developer.apple.com/documentation/safari-release-notes/safari-26-release-notes
13. Safari 27 release notes — https://developer.apple.com/documentation/safari-release-notes/safari-27-release-notes
14. Safari 27.3 beta release notes — https://developer.apple.com/documentation/safari-release-notes/safari-27_3-release-notes
15. Apple trigger and action reference (in [1])
16. WebKit blog: Introduction to WebKit Content Blockers — https://webkit.org/blog/3476/content-blockers-first-look/
17. WebKit LayoutTests, contentextensions (`block-everything-if-domain`, `main-resource`, `main-resource-redirect-blocked`, `service-worker-block-everything-if-localhost`) — https://github.com/WebKit/WebKit/tree/main/LayoutTests/http/tests/contentextensions
18. WebKit bug 266328, `.*` + `if-domain` false match on query string — https://bugs.webkit.org/show_bug.cgi?id=266328
19. WebKit blog: Targeting Domains with Content Blockers — https://webkit.org/blog/4062/targeting-domains-with-content-blockers/
20. Apple forums: large rule lists fail to reload (iOS 18) — https://developer.apple.com/forums/thread/774008 ; DNR threads — https://developer.apple.com/forums/thread/764002 , https://developer.apple.com/forums/thread/767080
21. WWDC23 10119, What's new in Safari extensions (Profiles, Private Browsing) — https://developer.apple.com/videos/play/wwdc2023/10119/
22. Apple forums: extension state per Safari profile (Apple: "any profile") — https://developer.apple.com/forums/thread/736197
23. WebKit bug 190961, content blockers not exposed to WKWebView (only Safari/SFSafariViewController) — https://bugs.webkit.org/show_bug.cgi?id=190961
24. Apple forums: Safari extensions in standalone Home Screen web apps — https://developer.apple.com/forums/thread/715634
25. Google: YouTube Universal Links — https://support.google.com/youtube/answer/7174035 ; TidBITS thread — https://talk.tidbits.com/t/preventing-the-youtube-app-from-opening-from-safari/28597
26. WebKit r251814 (content rule lists block service-worker loads) — https://trac.webkit.org/r251814 ; bug 263366 — https://bugs.webkit.org/show_bug.cgi?id=263366 ; 2023 SW content-filter fix — https://lists.webkit.org/pipermail/webkit-changes/2023-April/285632.html
27. MDN: declarativeNetRequest (block without host permissions) — https://developer.mozilla.org/docs/Mozilla/Add-ons/WebExtensions/API/declarativeNetRequest
28. Apple: Managing Safari web extension permissions — https://developer.apple.com/documentation/safariservices/managing-safari-web-extension-permissions
29. Apple forums: host permissions need per-site consent — https://developer.apple.com/forums/thread/659061 , https://developer.apple.com/forums/thread/720885
30. Safari DNR redirect repro (WebKit 320739@main, bug 313963) — https://github.com/johnnywell/safari-dnr-redirect-repro
31. Apple forums: iOS 18 static rulesets stop working — https://developer.apple.com/forums/thread/768465
32. Apple forums: large domain lists with Screen Time API (33 ok, 101 none; DTS → NEURLFilter) — https://developer.apple.com/forums/thread/804684 ; limit thread — https://developer.apple.com/forums/thread/730444
33. Apple MDM WebContentFilter — https://developer.apple.com/documentation/devicemanagement/webcontentfilter
34. Freedom: How Freedom blocks apps and websites on iOS — https://support.freedom.to/en/articles/14596751-how-freedom-blocks-apps-and-websites-on-ios
35. Apple forums: `.specific` doesn't work in Safari (Foqos dev) — https://developer.apple.com/forums/thread/805209
36. Apple forums: iOS 26.6 regression, `.specific` blocks adult content — https://developer.apple.com/forums/thread/828215
37. Apple forums: Family Controls Distribution timelines — https://developer.apple.com/forums/thread/809190 , https://developer.apple.com/forums/thread/812332 , https://developer.apple.com/forums/thread/826427 , https://developer.apple.com/forums/thread/826340
38. Freedom for iOS troubleshooting — https://support.freedom.to/en/articles/4529937-freedom-for-ios-troubleshooting
39. BlockSite support: blocking on iOS — https://blocksite.zendesk.com/hc/en-us/articles/32607214721437
40. TubeShield PR #1 (YouTube content blocker stall and compiler crash) — https://github.com/DesignStraub/tubeshield/pull/1
41. NEURLFilter: docs and forum threads — https://developer.apple.com/documentation/networkextension/neurlfiltermanager , https://developer.apple.com/forums/thread/815702 , https://developer.apple.com/forums/thread/840630 , https://developer.apple.com/forums/thread/833190
