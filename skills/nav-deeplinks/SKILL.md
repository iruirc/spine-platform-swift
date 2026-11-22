---
name: nav-deeplinks
description: "Use when wiring deep links / universal links into an iOS or macOS app — choosing custom URL scheme vs Universal Links vs App Links, Associated Domains entitlement and apple-app-site-association, the architecture-agnostic URL → typed Route parser, every entry point (onOpenURL / application(_:open:) / NSUserActivity / push payload / UNNotificationResponse / Quick Actions / widgets / Spotlight), deferred deep links, cold-start buffering behind auth/onboarding gates, and testing. This skill owns the URL→Route mechanics; it hands the Route to the navigation layer (see arch-coordinator / arch-swiftui-navigation for how a Route reaches a screen)."
---

# Deep Links & Universal Links

Turn an inbound URL / activity / notification into a **typed `Route`**, then hand
that `Route` to the navigation layer. This skill is about the *entry side*: link
types, entitlements, the parser, every OS entry point, cold-start timing, and
tests. It is **not** a navigation tutorial — how a `Route` reaches a screen is
owned by `arch-coordinator` (Coordinator) or `arch-swiftui-navigation` (SwiftUI
Router) or `arch-tca` (state mutation).

`references/detailed-guide.md` lies beside this file; its `## Contents` names the sections — read only the ones the table points to.

> **Related skills:**
> - `arch-coordinator` — how a parsed `Route`/`DeepLink` drives UIKit Coordinator navigation
> - `arch-swiftui-navigation` — how a parsed `Route` mutates `NavigationPath` / tab selection
> - `arch-tca` — deep link as a state-mutating action (`StackState`/`@Presents`)
> - `spine-toolkit:feature-requirements` — design-time: is a deep-link entry needed, reset-vs-preserve policy
> - `spine-toolkit:ops-risks` — Review: a changed registered route is its `contract` risk, proved by a test that the previous links still work
> - `di-composition-root` — where `DeepLinkRouter` is wired and given the "graph ready" signal

## When To Load The Reference

| Need | Reference section |
|---|---|
| Pick scheme vs Universal vs App Links | `Link Type Decision` |
| Configure AASA + entitlement | `Universal Links Setup` |
| Write the URL → Route parser | `The DeepLink Parser` |
| Handle every OS entry point | `Entry Points` |
| Buffer links during cold start / auth gate | `Cold Start & Pending Route` |
| Deferred deep links (post-install attribution) | `Deferred Deep Links` |
| Test parsing and routing | `Testing` |

## Core Shape

```
OS entry point                          (many sources, one funnel)
  scene(_:willConnectTo:options:)       (UIKit cold start)
  onOpenURL / scene(_:openURLContexts:)
  onContinueUserActivity / scene(_:continue:)
  userNotificationCenter(_:didReceive:)
  UIApplicationShortcutItem / widget / Spotlight
        |
        v
DeepLinkRouter.handle(URL | NSUserActivity | shortcut)   <- this skill
        |
        v
DeepLinkParser.parse(...) -> Route?                       <- this skill (pure)
        |
        v
  app graph ready?  --no--> PendingRoute (buffer)         <- this skill
        |
       yes
        v
NavigationLayer.route(Route)        <- arch-coordinator / arch-swiftui-navigation
```

## Rules

- **One funnel.** Every entry point converts its payload to a `URL` (or directly
  to intent) and calls a single `DeepLinkRouter`. No parsing scattered across
  `AppDelegate`, `SceneDelegate`, and views.
- **Parser is pure and Sendable.** `DeepLinkParser.parse` takes a `URL`, returns
  `Route?`, touches no UI, no singletons, no navigation. This is the only unit
  that needs heavy unit tests.
- **`Route` is a typed enum**, exhaustive, owned by the navigation layer's
  contract — not stringly-typed `[String: Any]`. Unknown URL → `nil` → no
  navigation: a running app stays where it is, a cold start lands on the root by
  itself, and nothing crashes.
- **The router does not navigate.** It produces a `Route` and forwards it to the
  navigation abstraction. Crossing that line duplicates `arch-coordinator` /
  `arch-swiftui-navigation`.
- **Cold start is the hard case.** A link can arrive before the object graph,
  auth state, or onboarding is ready. Buffer one `PendingRoute`; replay it when
  the graph signals ready and the gate (auth/onboarding) is satisfied or
  re-evaluated.
- **Validate, don't trust.** A URL is untrusted input. Validate host/path,
  bounds-check IDs, never `try!`-decode, never perform a destructive or
  authenticated action purely from a link without an in-app confirmation step.
- **macOS:** SwiftUI wires links as on iOS. An AppKit app gets custom-scheme
  URLs in `application(_:open:)`, as `[URL]`, and a Universal Link in
  `application(_:continue:restorationHandler:)`; no Apple-event handler is
  needed. App Links is Android-only.

## Link Type Decision

| | Custom scheme `myapp://` | Universal Links (iOS) / App Links (Android) |
|---|---|---|
| Setup | `CFBundleURLTypes` only | AASA file on HTTPS domain + Associated Domains entitlement |
| Opens web fallback if app missing | No (link dead) | Yes (same `https://` URL works in browser) |
| Hijackable by other apps | Yes (any app can claim scheme) | No (domain-bound) |
| Use for | internal app-to-app, dev/QA, OAuth callback | all user-facing / shared / marketing links |

**Default: Universal Links for anything a user can receive or share.** Keep a
custom scheme only for internal/OAuth/testing. Ship both; the parser maps both
URL shapes to the same `Route`.

## Entry Points — all funnel to one router

- **Cold start, UIKit scene:** the link arrives only in
  `scene(_:willConnectTo:options:)`, as `connectionOptions.urlContexts`,
  `.userActivities` or `.shortcutItem`; the warm-start callbacks below do not
  fire for it. `connectionOptions.notificationResponse` is a tap that
  `userNotificationCenter(_:didReceive:)` receives too: route it there only.
- Custom scheme: `onOpenURL` (SwiftUI) / `scene(_:openURLContexts:)`.
- Universal Link: `onOpenURL` in SwiftUI, which delivers it as a `URL`;
  `scene(_:continue:)` in UIKit — extract `userActivity.webpageURL`.
- Notification tap: `userNotificationCenter(_:didReceive:)`, cold start
  included, with the delegate set before
  `application(_:didFinishLaunchingWithOptions:)` returns. Parse a
  `deeplink`/`url` key → same parser. Silent/background push may prefetch or
  update local state, but should not drive UI navigation without a user action.
- Quick Action: `UIApplicationShortcutItem.type` → `Route`, from
  `connectionOptions.shortcutItem` or
  `windowScene(_:performActionFor:completionHandler:)`.
- Widget: `Link`/`widgetURL` → custom scheme → same funnel.
- Spotlight: `NSUserActivity` of type `CSSearchableItemActionType`, whose
  `userInfo[CSSearchableItemActivityIdentifier]` is the indexed item's
  `uniqueIdentifier` → `Route`. Handoff: your activity type → `Route`. SwiftUI
  receives both in `onContinueUserActivity`.

All of these reduce to: build/extract a `URL` (or a direct intent enum) and call
`DeepLinkRouter.handle`. See `references/detailed-guide.md` → `Entry Points`.

## Cold Start & Pending Route

The single most common deep-link bug: link works when app is warm, drops or
crashes from cold start because navigation graph / auth isn't ready.

- Router holds `private var pending: Route?`.
- On `handle`: parse → if app not ready **or** route requires auth and user
  logged out **or** onboarding incomplete → store `pending`, return.
- When graph signals ready and gate resolves (login finishes, onboarding
  completes) → replay `pending` once, then clear it.
- Logout clears `pending`: a link buffered in one session must not open in the
  next.
- Decide per route: **reset vs preserve** existing nav stack on arrival
  (mid-flow deep link). This is a product decision — capture it in
  `spine-toolkit:feature-requirements`.

## Testing

- Parser: pure unit tests. Table of `URL` → expected `Route?`, including
  malformed, unknown host, missing/oversized params, both scheme and
  `https://` shapes, locale/trailing-slash variants.
- Router: cold-start test — `handle` before "ready" then signal ready →
  asserts the route replays exactly once.
- Auth gate: deep link while logged out → buffered → replays after login.
- Logout: a buffered link is dropped, not replayed after the next login.
- Manual: `xcrun simctl openurl booted "myapp://item/42"` and
  `xcrun simctl openurl booted "https://example.com/item/42"`; repeat after
  `xcrun simctl terminate booted com.example.app` for the cold start.
- Universal Links: validate AASA with
  `https://app-site-association.cdn-apple.com/a/v1/example.com` and the
  device "Diagnostics" (long-press the link in Notes).

## Common Mistakes

- Parsing URLs inside views or `AppDelegate` instead of one funnel.
- Stringly-typed payload (`[String: Any]`) passed around instead of a `Route`
  enum.
- Router that navigates directly — duplicates the navigation layer.
- No cold-start buffer → link from a killed app silently lands on root.
- Reading links only in `scene(_:openURLContexts:)` / `scene(_:continue:)` —
  a cold-start link waits in `connectionOptions` and is lost.
- Waiting for a Universal Link in
  `onContinueUserActivity(NSUserActivityTypeBrowsingWeb)` — SwiftUI delivers
  it to `onOpenURL`.
- Routing a notification tap from both `connectionOptions.notificationResponse`
  and `userNotificationCenter(_:didReceive:)` — it navigates twice.
- Ignoring the auth/onboarding gate → deep link drops the user into a screen
  behind the login wall, or crashes.
- Keeping `pending` across logout — the next session opens the previous
  session's link.
- Treating an unknown/old link as fatal, or navigating to the root on it,
  instead of ignoring it.
- `try!` / force-unwrapping IDs from an untrusted URL.
- Performing an authenticated/destructive action straight from a link with no
  in-app confirmation.
- Custom scheme only, no Universal Links → links are dead when app not
  installed and are hijackable.
- AASA served with wrong `Content-Type`, behind a redirect, or with `appIDs`
  not matching `TeamID.BundleID`.
- One giant `if url.path == ...` ladder instead of a tested parser.
- No tests for malformed input — the exact thing attackers and old clients
  send.
