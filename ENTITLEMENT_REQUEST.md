# Family Controls (Distribution) entitlement request

**Form:** https://developer.apple.com/contact/request/family-controls-distribution

- Sign in as the Account Holder of team **PN9G8W86X6**.
- Submit once per bundle ID below.
- Without approval: dev builds work, **App Store upload is rejected**.

## Bundle IDs that need it

| Bundle ID | Target | Needs Family Controls? |
|---|---|---|
| `com.ranax.KeywordBlockerApp` | App | **Yes** |
| `com.ranax.KeywordBlockerApp.BlockerExtension` | Safari content blocker | No (no Screen Time API used) |

- No ShieldConfiguration / DeviceActivity extensions were added. Nothing else to request.
- **If you switch to the live app's bundle ID** (`com.ranax.weblock.BlockerExtension`, see REBUILD_NOTES.md), request it for **that** ID instead.

## Paste-ready answers

**App name:** Keyword Blocker

**Bundle ID:** com.ranax.KeywordBlockerApp

**What does your app do? (paste)**

> Keyword Blocker is a self-control app for people who want to stop compulsive use of specific websites and apps (for example YouTube). The user authorizes the app for themselves with `AuthorizationCenter.requestAuthorization(for: .individual)`. The user then chooses websites to block and picks apps with `FamilyActivityPicker`. We apply these choices on-device with ManagedSettings: `webContent.blockedByFilter` (the user's domains, max 50), `shield.applications` / `shield.webDomains` (the user's picked tokens), `application.denyAppRemoval` and `dateAndTime.requireAutomaticDateAndTime` while blocking is on so the user cannot impulsively undo their own commitment. To remove a site or turn blocking off, the user needs a passcode set by a friend, or must wait 24 hours. All data stays on the device. There is no account, no server, no analytics, and no data leaves the phone. We never read Screen Time activity data.

**How does the app use the Family Controls entitlement? (paste)**

> Individual (self) authorization only. Used to: (1) block user-chosen web domains in all browsers via ManagedSettings web content filter, (2) shield user-picked apps via FamilyActivityPicker tokens, (3) prevent app deletion and clock changes while the user's self-imposed block is active. No parental/child features. No DeviceActivity monitoring. No data collection.

**Why is this needed vs. a Safari content blocker? (paste)**

> A Safari content blocker only works in Safari. Our users with ADHD/compulsive-use problems simply switch to Chrome or the YouTube app. Screen Time APIs are the only supported way to block a site in every browser and shield the app itself.

**Target audience:** Adults managing their own device use (individual authorization).
