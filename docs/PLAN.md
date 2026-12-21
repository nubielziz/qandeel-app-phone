# Flutter app foundation: everything except the UI

## Context

The shop has a website and an API, and no mobile app. The goal is a production-ready Flutter project where every feature a
customer or a merchant has today already works in code: API calls, models, sign-in, state, caching, rules and tests. The next
phase then only designs screens and connects them to finished states and actions.

This plan is based on the code that is live now: backend `backend-supplier-cost` (`e966578a`) and shop
`storefront-payment-gateways` (`7cb55f4`). The analysis (Phase 1 of the brief) is done; its results are in sections 1 and 2. Three
independent reviews checked the plan against the source, and their corrections are included.

**Not touched:** the backend, the shop and the console. No screens, widgets, themes or layouts. English only.

**Defaults this plan uses** (say so if you want others):

| Item | Default |
|---|---|
| Folder | this repository, one commit per finished phase |
| Name and id | "IMEI-HUB" (the shop's name), id `com.imeihub.app` (free to change until the first store upload) |
| Platforms | Android and iOS. iOS code is prepared but cannot be built on this machine (it needs macOS) |
| Toolchain | Flutter 3.50.3 stable for Linux in `~/flutter` (checksum verified). The Windows copy (3.41.9) does not run in WSL and is too old for the current packages |

## 1. What the backend offers a user

114 live user routes. The app uses **107**. The other 7: five old aliases that are being retired (two sign-in, one sign-out, two password), the
redirect of old web addresses, and the unsubscribe link in emails.

| Feature | Routes | What the user can do |
|---|---|---|
| Sign-in | 12 | password, two-step code, forced password change, forgot/reset, sign-up by emailed link, sign-in link, claim guest orders, verify email |
| Account | 18 | profile, password, two-step on/off, data copy, deletion request, Telegram link, API keys (read only) |
| Catalog | 12 | shop settings, categories, services, search and suggestions, home banners and sections, own merchant prices, price CSV |
| Content | 5 | legal and site pages, help articles, help vote |
| Checkout | 5 | guest or signed-in: locked price for 30 minutes, consents, pay by gateway or by balance |
| Orders | 10 | retail list, tracking and PDF receipt; merchant dashboard, order, cancel, verify, CSV |
| Wallet | 15 | balance, statement, top-ups and invoices, receipts, payment methods |
| Files | 3 | uploads and download |
| Notifications and live updates | 12 | inbox, unread count, preferences (merchant), live stream |
| Support | 15 | tickets for guests, retail and merchants: messages, files, read marks, live stream for guests |

Also user features, without a route of their own: the display currency (guests too), recent searches (on the device only), and the merchant
application, which is a WhatsApp chat.

**Rules that shape the app**

- One account type. The rank decides the route family: retail → `/store/v1`, merchant → `/client`. The wrong family is
  `403 RANK_NOT_ALLOWED`. Port of `lib/account/{family,routes,capabilities}.ts` in the shop.
- The session is an HttpOnly cookie plus an `X-CSRF-Token` header on every change. There are no access or refresh tokens. A session ends
  after 7 idle days or 30 days in total.
- Changes without a session, live streams and CSV exports need `Origin` equal to the shop's address. In production the API address is the
  shop's own host; `api.` answers 404 to these routes.
- Six actions need a Cloudflare Turnstile token: sign-in, forgot password, sign-in link, sign-up, starting a checkout, a guest ticket.
- Money is text with 4 decimals, never a floating number.
- `Idempotency-Key` is required on five routes (both checkout payments; retail top-up create, receipt and cancel). The app also always sends it on the two
  where it is optional (merchant order and invoice).
- A gateway order exists only after the gateway confirms, so the app waits by asking the checkout for its status.

## 2. Gaps and problems for a mobile app

None of these is worked around with invented behaviour. They go into `docs/LIMITATIONS.md`. Items marked ★ need your
decision later, because they change the backend or the shop.

| # | Finding | Effect | In this plan |
|---|---|---|---|
| 1 | Turnstile has no native version; it must run in a WebView on the shop's hostname | Sign-in depends on it | Built (section 4). Cloudflare documents loading a page of your own domain, not HTML with a base address, so it must be proven on a real device. If it fails: ★ one small page on the shop |
| 2 ★ | Emailed links open the website (the shop has no `assetlinks.json` or Apple association file) | A sign-in link signs in the browser, not the app. A sign-up finished there asks for the password again. **A verify-email link confirmed in a browser that is not signed in removes the password, turns off two-step sign-in and ends every session, the app's too** (`account-email-verification.service.ts`) | The app accepts a pasted link of every type and sends verification with its own session. The handover tells the UI to warn before "resend". Automatic opening needs two files on the shop; I recommend it before release |
| 3 ★ | No push: no route to register a device | Live updates only while the app is open | Live stream plus polling while open |
| 4 ★ | Account deletion is a request staff handle within 30 days; merchants get `409` | Apple requires deletion to start inside the app; the merchant refusal is a review risk | The request is implemented; merchants see the API's message |
| 5 | The payment return address must be a page of the shop | The user closes the payment page by hand | The app checks the payment as soon as it is active again |
| 6 | The live shop returns no payment methods today (`paymentMethods: []`) | A shop checkout cannot be paid by gateway right now | The app shows what the API returns |
| 7 ★ | No minimum app version route | Old versions cannot be forced to update | Documented |
| 8 | No email change, no list of devices, no retail notification settings except marketing, no date filter for the merchant statement; the retail order list lacks unit price and result | The app cannot offer these | Documented |
| 9 | Cloudflare sits in front of the API | Public reads from a non-browser client answered `200` in my check; stricter bot rules later could block the app | Documented |

## 3. Architecture

Feature-first, three layers per feature. The UI phase adds a fourth folder, `presentation/`, and changes nothing below it.

```
mobile/
  config/{development,production}.json     public values only: API address, shop origin, Turnstile site key, WhatsApp number
  lib/
    main.dart                              starts the app with an empty root; the UI phase replaces that one line
    app/                                   environment, bootstrap, provider wiring
    core/                                  network, session cookies, errors, money, paging, cache, files, live, antibot, links, validation
    features/<feature>/
      domain/        entities, repository interfaces, use cases (pure Dart)
      data/          DTOs, remote and local data sources, repository implementations
      application/   Riverpod controllers and their states
  test/{unit,contract,integration}/        tool/        docs/
```

- **Dependency rule, checked by a test** (`test/unit/architecture_test.dart`): `domain` imports only Dart and `core` value types; nothing under
  `features/` imports Material, Cupertino or widgets; features talk to each other only through `domain` and providers.
- **Use cases** exist where there is a rule or more than one step (sign in, start checkout, pay, place order, top up). A
  plain read goes from the controller to the repository.
- **Two families, one interface:** orders, wallet, notifications, support, profile and security each have a retail and a merchant data source; the
  session's family picks one. Retail and merchant orders stay different entities, because their data differs.

| Need | Package | Why |
|---|---|---|
| State and dependency injection | `flutter_riverpod` 3.5 | One package for both; testable without widgets. Its automatic retry is turned off globally, since our network layer decides retries |
| HTTP | `dio` 5.11 | Interceptors, cancellation, upload progress, streamed responses for live updates |
| Cookies | `cookie_jar` 4 + `dio_cookie_manager` 3.5 | The backend's session is a cookie |
| Secure storage | `flutter_secure_storage` 11 | Keychain / Keystore for the session and guest access tokens |
| Public cache folder | `path_provider` 2.1 | Small JSON files; no database is needed |
| Turnstile | `webview_flutter` 4.14 (with its Android part, to allow the third-party cookies Cloudflare asks for) | Flutter team package; `flutter_inappwebview` has had no stable release since 2024 |
| Payment page and WhatsApp | `url_launcher` 6.3 | Opens the gateway in the system's secure browser tab |
| Models | `freezed` 4, `json_serializable` 6 (build time) | Immutable states, exhaustive unions, safe parsing |
| Lints | `flutter_lints` 6 + strict analyzer modes | |

Left out on purpose: router, file picker, connectivity, push and app-link packages (they belong to the UI phase or to the ★ items).

## 4. How the core works

- **Requests.** One client, with interceptors in this order: cookies → `Origin` → CSRF → Turnstile → Idempotency-Key → error mapping. Timeouts: 10 s
  connect, 30 s response, longer for uploads. Only reads retry on their own (2 tries, back-off, for network errors and 502/503/504).
  A `429` waits for `Retry-After`. A change is never repeated automatically.
- **Errors.** `problem+json` becomes one sealed `Failure` type with the code, field errors, request id, retry time and extras (new price, duplicate order id).
  English sentences per code are ported from `lib/i18n/messages/errors.ts`. An unknown code never crashes.
- **Session.** States: restoring, signed out, needs new password, needs code, signed in (account and family), unreachable. On a session route, a `401`,
  `ACCOUNT_SUSPENDED` or `IP_NOT_ALLOWED` ends it and clears the account's state. **Sign-in and checkout routes are exempt:** there the same codes only refuse
  that one action (wrong password, blocked IMEI). Guest tokens and the sign-up link cookie survive a sign-out. Network errors, `429`, `5xx` and
  `CSRF_FAILED` never sign out.
- **Family changes.** The family, cookies and CSRF token are read again from every sign-in, link and sign-up answer, because finishing a sign-up can turn a
  retail account into a merchant one and replace its session.
- **Storage.** Cookies and guest tokens only in secure storage (this device only, no cloud backup, cleared on a fresh install). Account data stays in memory. Only
  public shop data and two preferences (currency, recent searches without IMEIs, phones or emails) are written to disk.
- **Currency.** One saved controller, with the base currency as fallback. It feeds catalog, search, home sections and checkout, is part of
  the cache key, and is saved to the profile for retail accounts (port of `lib/currency.ts`).
- **Turnstile.** A `HumanCheck` interface. The real one owns a `WebViewController` with the shop's origin and exposes its state (idle, solving, needs
  the user, solved, failed). The UI phase must place that controller's view on the six forms; it takes no space unless Cloudflare asks for a tap.
- **Links.** One mapper turns emailed links, notification links, and banner and home-section links into typed destinations (port of
  `lib/notifications/link.ts` with its safety checks). The UI phase only maps a destination to a screen.
- **Cache.** Public data: shown from cache, refreshed in the background (30 s fresh, as the API says). Private lists: memory only, refreshed after an action, a live event
  or a return to the app.
- **Lists.** One `PagedController`: load more, refresh, filters, removal of duplicate ids, no parallel loads. Two adapters: `_start/_end` with
  `x-total-count` for lists, `page/perPage` with `total` in the body for search.
- **Money.** A `Money` value in ten-thousandths (whole numbers), with a currency. Rules ported from `lib/merchant/money-math.ts`.
- **Payments.** One key per identical body, kept through failures; a new one after success or `IDEMPOTENCY_KEY_REUSED` (port of `lib/api/idempotency.ts`). An
  unfinished checkout is remembered, so a closed app resumes it. Status check every 3 s for 2 minutes, as in `components/checkout/return-poller.tsx`.
- **Live updates.** Port of `lib/realtime/stream-client.ts`: resume cursor, 45 s watchdog, back-off 5–60 s, polling fallback. It stops in the background.
- **Files.** Limits per purpose: tickets and receipts PDF/JPEG/PNG up to 5 MiB (5 per message), merchant order files up to 25 MiB. Download redirects are followed
  by hand, so the session cookie never reaches the file host.
- **Privacy.** Logs never hold bodies, cookies, tokens, emails or IMEIs, and are off in production.

## 5. Implementation phases

Each phase ends with `dart format`, `flutter analyze` with zero issues, all tests green, and its rows ticked in `docs/API-COVERAGE.md`.

1. **Setup.** Install Flutter, create the project, configs, lints, `CLAUDE.md`, the architecture test, the Android internet permission for release
   builds, and `tool/sync_contract.dart`, which copies schemas, response examples and error codes from the backend's
   `docs/contract/openapi.json` into test fixtures.
2. **Core.** Everything in section 4, plus order-field checks (IMEI, serial, EID and the others), quantity rules and formatting, ported from
   `lib/checkout/{field-types,field-check}.ts`, `lib/quantity.ts` and `lib/format/index.ts` with their test cases.
3. **Sign-in and account.** All 30 routes; session restore; every step of sign-in and sign-up; claiming guest orders; security, profile, privacy,
   Telegram; the WhatsApp merchant application.
4. **Catalog and content.** All 17 routes; currency, filters, sorting, search with suggestions, recent searches and cancellation; merchant prices over the
   public catalog (port of shop decision 003).
5. **Checkout and orders.** All 15 routes; guest and signed-in checkout, consents, both ways to pay, resume; merchant ordering with
   price-change and duplicate handling, cancel and verify windows.
6. **Wallet and files.** All 18 routes; manual and automatic top-ups, invoices, receipts, statement, CSV.
7. **Notifications, live updates and support.** All 27 routes; unread count, preferences, tickets for all three kinds of user, guest ticket stream.
8. **Final check and handover.** Full test run, one independent review, fixes, and the documents: `ARCHITECTURE.md`, `API-COVERAGE.md` (107 rows: route → repository →
   controller → test), `UI-HANDOFF.md` (each controller, its states and actions, and which screen needs it), `LIMITATIONS.md`.

Helpers: several Sonnet agents in parallel, one per task of `docs/TASKS.md` (the owner asked for speed over token cost).

## 6. Verification

- **Unit:** rules, money, field checks, paging, idempotency, error mapping, session changes (including retail → merchant), live reconnects, every
  controller. The shop's own test cases are reused.
- **Contract:** every DTO parses the official example of its route (all 78 JSON success responses have one), its fields are compared with the schema (an example
  shows only one case), and every path and method the app calls exists in `openapi.json`.
- **Integration, real API:** an isolated demo copy on `:3100` running the live backend commit, made from `.rank-prices-1207/demo-backend.sh` with its own database,
  Redis numbers and bucket. Your API on `:3000` and production are not touched. Staff steps (credit a wallet, complete an order) reuse
  `e2e/admin.ts` from the shop. Flows: sign-up with the emailed link, two-step sign-in, guest checkout, balance payment, merchant order with
  replay and price change, top-up with receipt, ticket conversation, live notification, and session end.
- **No UI needed:** all of these run on a plain `ProviderContainer`, which proves the features work without screens.
- **Build:** a debug and a release Android build, and one emulator run for secure storage and the Turnstile bridge with Cloudflare's test key. Two steps are
  yours: accept Google's Android licences, and add your user to the `kvm` group (`sudo`), or connect a phone instead.
- **Will stay unproven until you allow or provide it:** real Turnstile in production, a real gateway payment, and any iOS build.
