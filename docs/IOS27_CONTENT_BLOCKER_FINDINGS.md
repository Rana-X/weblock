# iOS 27 content blocker: loads OK, blocks nothing (device only)

Researched 2026-12-01. Device: iPhone 13, iOS 27.3. Symptoms: ContentBlockerLoader returns 42 rules, the reload succeeds, nothing is blocked, and the simulator blocks.

## Bottom line

- **No public iOS 26/27 change** breaks or deprecates the legacy content-blocker API.
- **No cap, permission split or forced move to DNR** is documented.
- So the most likely cause is a **per-site or global "content blockers off" state on the device**.
- Next most likely: a **stale reload on Safari's side** or a **test-method gap**.
- A rule bug that only shows on the device is unlikely, because the rule compiler is the same WebKit code on device and simulator.

## Ranked candidates

| # | Candidate | Why plausible | Quick test on the device |
|---|-----------|---------------|---------------------|
| 1 | **Content blockers turned off for the site, or for "Other Websites"** | Separate from "Allow Extension". A past "Turn Off Content Blockers" or "Reload Without Content Blockers" sticks per site. The global default for other websites can be Off. The simulator has neither state. | On the page: **aA > Website Settings > Use Content Blockers** must be ON. Also check **aA > Manage Extensions**: our blocker must be ON for this site. Then open **Settings > Apps > Safari > Content Blockers** (under "Settings for Websites"): **Other Websites = On**, and remove per-site entries. |
| 2 | **Safari applies stale or empty rules even though the reload succeeded** | Known Safari bug FB17959360: the reload returns success, but Safari keeps the old rules or skips `beginRequest`. It is worse when reloads are called back-to-back or from a sibling appex. iOS 18 had an open forum report of DNR rules silently stopping. | Force-quit Safari, toggle **Allow Extension** OFF then ON, relaunch Safari, then load a page we have not opened before. If it blocks now, the cause is stale state. Fix: call the reload from the main app only, once, and debounce it by 3 s or more. |
| 3 | **The test does not hit a subresource load the rules cover** | Cached, back/forward-cache and already-open tabs do not re-check. Typing a domain only matches `resource-type: document` rules. AMP or Google-cache URLs miss host-anchored `url-filter` patterns. `load-type` and `if-top-url` scope the rules further. | Use a fresh Private tab. Load a test page that pulls an `<img>` from a listed domain. Also type a listed domain directly; the page should read "blocked by content blocker". Settings > Apps > Safari > **Clear History and Website Data**. |
| 4 | **The link opens in an in-app browser, not Safari** | WKWebView in-app browsers (X, Instagram and others) never run Safari content blockers. wBlock #799 shows the iOS 27 confusion. SFSafariViewController does honour them. | Long-press the link and choose **Open in Safari**, or type the URL into Safari itself. |
| 5 | **A different install is the one that is enabled** | A debug build and an older TestFlight/App Store build, or a bundle-ID mismatch: the reload targets one identifier, Settings enabled another. | Settings > Apps > Safari > Extensions: confirm a single entry and that it matches the reload `withIdentifier`. Delete the app, reinstall it, and enable it again. |
| 6 | **Screen Time or an MDM restriction** | Older threads say Screen Time changes the content-blocker UI. No doc says it disables third-party blockers. | Settings > Screen Time > Content & Privacy Restrictions **OFF** and VPN & Device Management with **no profiles**, then retest. |
| 7 | **Lockdown Mode** | Apple docs list only JIT, Wasm and web-font limits, with no mention of blockers. Low likelihood. | Settings > Privacy & Security > Lockdown Mode **OFF**, then retest. |
| 8 | **Private Relay, Hide IP, AFP, VPN/DNS, Request Desktop Website** | None of these turns off content blockers. A DNS or VPN filter can only add blocking, not remove it. Very low likelihood. | Only check if 1–5 fail. |
| 9 | **Rule syntax differs between device and simulator** | No evidence. `^[^:]+://` and `([^/:?#]*\.)?` are in the supported subset: `.`, `[]`, `[^]`, `?`, `+`, `*`, groups and `^`/`$`. `{n}` and `\|` are unsupported, and either one fails the whole compile. A compile failure would fail the reload, and ours succeeded. Separately, **uppercase domains** in `if-domain` or `unless-domain` reject the whole list on iOS 27 ("Domains must be lower case ASCII", wBlock #898). | Check that no `{` and no `\|` appear in `url-filter`, and that all domains are lowercase. Low likelihood, because the reload succeeded. |

## What the sources do NOT show

- **Safari 26 / 27 / 27.2 / 27.3 release notes** have no content-blocker deprecation, cap or new permission. Safari 26 *added* `request-method` and `unless-frame-url`.
- **WWDC26 session 216** pushes `declarativeNetRequest` in Safari Web Extensions. It does not deprecate the content blockers we use.
- **No Apple Developer Forums thread** reports "iOS 27 content blocker loads but never blocks."
- **WebKit bug 303800**: disabling content blockers also disables DNR. This confirms that the blocker on/off state is shared per site.

## Recommended order on the device

1. Check the aA menu: **Use Content Blockers** and **Manage Extensions** for the site.
2. Check Settings > Apps > Safari > **Content Blockers**: Other Websites = On.
3. Force-quit Safari, toggle the extension off and on, then load a fresh Private-tab test page.
4. Reinstall to rule out an identifier or install mismatch.
5. Rule out Screen Time, MDM and Lockdown Mode last.

## Sources

- Apple Developer Forums, reload intermittently stale (FB17959360): https://developer.apple.com/forums/thread/784140
- Apple Developer Forums, iOS 18 DNR rules silently stop: https://developer.apple.com/forums/thread/768465
- Apple Developer Forums, reload fails with large rule sets: https://developer.apple.com/forums/thread/774008
- Apple Developer Forums, Screen Time `blockedByFilter` Safari quirk (iOS 26): https://developer.apple.com/forums/thread/805209
- Apple Developer Forums, rule changes need a page reload: https://developer.apple.com/forums/thread/762395
- WebKit bug 303800, disabling blockers also disables DNR: https://bugs.webkit.org/show_bug.cgi?id=303800
- WebKit bug 298199, DNR rules not applied on cold launch (fixed): https://bugs.webkit.org/show_bug.cgi?id=298199
- wBlock #898, iOS 27 reload failure from an uppercase domain: https://github.com/0xCUB3/wBlock/issues/898
- wBlock #799, iOS 27 in-app browsers not covered: https://github.com/0xCUB3/wBlock/issues/799
- Safari 27 release notes: https://developer.apple.com/documentation/safari-release-notes/safari-27-release-notes
- Safari 27.2 release notes: https://developer.apple.com/documentation/safari-release-notes/safari-27_2-release-notes
- Safari 27.3 beta release notes: https://developer.apple.com/documentation/safari-release-notes/safari-27_3-release-notes
- Safari 26 release notes: https://developer.apple.com/documentation/safari-release-notes/safari-26-release-notes
- WWDC26 session 216, Create web extensions for Safari: https://developer.apple.com/videos/play/wwdc2026/216
- iPhone User Guide, Get extensions (iOS 26): https://support.apple.com/guide/iphone/iphab0432bf6/ios
- Per-site content blocker toggle (Gadget Hacks): https://ios.gadgethacks.com/how-to/ios-13-makes-easier-disable-content-blockers-for-specific-websites-safari-0203815/
- Apple Community, per-site blocker control (iOS 26 era): https://discussions.apple.com/thread/256095003
- Lockdown Mode: https://support.apple.com/en-us/105120
- Regex subset (WebKit bug 207539): https://bugs.webkit.org/show_bug.cgi?id=207539
