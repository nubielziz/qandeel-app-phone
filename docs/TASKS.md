# Tasks

The remaining work, split so that agents never touch the same files. The owner asked for several **Sonnet** agents in parallel: speed matters more than token cost.

## How to run them
1. Order: **A1–A5 together → merge → B1–B8 together → merge → C.** B tasks need the A code.
2. One agent per task (`model: sonnet`), each in its own Git worktree and branch `feat/<task>`: `build_runner` runs collide in a shared folder. Run `flutter pub get` and
   `dart run build_runner build` first in each worktree. A cloud machine has 4 processors: about five agents at once.
3. Every agent gets: its task below, `CLAUDE.md`, `docs/ARCHITECTURE.md`, `docs/CONTRACT-NOTES.md`, the paths of the two reference repositories, and the model
   feature `lib/features/shop` with its tests.
4. An agent changes only the files of its task. When it needs a change in `core/`, `pubspec.yaml` or another feature, it reports that and the lead does it.
5. Agents do not commit, push or start other agents. They answer in at most 200 words: what is done, which routes, test result, open points. The lead reviews the
   diff, runs all checks again, commits and merges.
6. Paths below without a repository are in the shop repository (`lib/...`).

## A: shared code

| Task | Files | Build | Port from |
|---|---|---|---|
| A1 Checks and formats | `core/validation/`, `core/format/` | `OrderField` (type, required, label data) and its checks for `imei` and the ten typed kinds, quantity rules, password and email checks the shop has; money, number, date and relative-time texts with `intl` and without `double`; IMEI masking | `checkout/{field-types,field-check}.ts`, `quantity.ts`, `format/index.ts`, `merchant/{format,money-math}.ts`, `notifications/relative-time.ts` |
| A2 Phones and countries | `core/format/phone/` | dial codes, reading and writing a phone, country list with names | `phone/{dial,dial-data}.ts` |
| A3 Links and error sentences | `core/links/`, `core/error/failure_text.dart` | sealed `AppDestination`; one mapper for notification links, emailed links, banners, home sections and the navigation row, with the same safety checks; an English sentence for every code, field code and line problem, and for the failures that are not from the API | `notifications/link.ts`, `account/legacy-paths.ts`, `site-path.ts`, `support/new-ticket-link.ts`, `i18n/messages/errors.ts`, `i18n/error-text-core.ts` |
| A4 Live connection | `core/live/` | a generic connection on `ApiClient.events`: status, cursor, 45 s watchdog, back-off 5 to 60 s ± 20 %, at least 60 s after a 429, a long wait after three refusals, a quick reconnect after `bye` `max_age` or `reauth`, duplicates dropped by a key, a "read again" signal, and a stop while `appActiveProvider` is false. No leader election: a phone has one app | `realtime/stream-client.ts` (814 lines of tests), backend `docs/contract/realtime-events.md` |
| A5 Anti-bot check | `core/antibot/` + the override in `bootstrap.dart` | the real `HumanCheck` on a `WebViewController`: page with the shop's origin, a JavaScript channel, states idle, solving, needs the person, solved, failed; time-out; third-party cookies on Android; only Cloudflare's addresses may load. The controller is exposed for the UI phase; no widget | `components/turnstile.tsx`, Cloudflare's page on Turnstile in mobile apps |

A5's logic is tested with a fake bridge. That the WebView works on a device stays unproven until someone runs it on one: write that down.

## B: features

| Task | Routes | Build | Port from |
|---|---|---|---|
| B1 `auth` | 12: sign-in, 2fa, password change, forgot, reset, magic-link, sign-up, sign-up/finish, auth/verify, verify-email, verify-email/resend (logout exists) | the whole sign-in flow with its pending steps, every kind of emailed link, claiming guest orders, resend timers, the WhatsApp merchant application | `account/{family,routes,one-account.test}.ts`, `contact/whatsapp.ts`, the auth pages under `app/` and `components/` |
| B2 `account` | 18: profile, password, two-step (both families), telegram link, api-keys, data-export, data-delete | profile form with checks, password, two-step on and off, Telegram link with polling, read-only API keys, privacy requests, capabilities | `account/{capabilities,telegram}.ts` |
| B3 `catalog` | 11: categories, services, services/{slug}, search, suggest, home-banners, home-sections, media, client/services, client/services/{id}, prices/export | filters, sorts, search with suggestions and cancellation, recent searches (never an IMEI, phone or email), home sections, merchant prices laid over the public catalog | `search/*.ts`, `store/{own-prices,home-sections,delivery,shop-settings,shop-label}.ts` |
| B4 `content` | 5: pages, pages/{slug}, help, help/{slug}, vote | legal pages, help centre (off when the shop says so), one vote per article | `app/` pages of help and legal |
| B5 `checkout` | 5: checkout-sessions, {token}, consents, pay, balance-payment | the flow as one sealed state: fields, consents, both ways to pay, the 30-minute lock, a remembered checkout after a restart, status checks after a payment; guest checkout only when `GUEST_CHECKOUT` **and** the API allow it | `checkout/{access,balance-context,field-errors}.ts`, `components/checkout/return-poller.tsx` |
| B6 `orders` | 10: dashboard, client orders (list, export, one, create, cancel, verify), me/orders, orders/{token}, receipt | two entities (retail and merchant differ); placing with price-change and duplicate answers; cancel and verify windows; an open order refreshes every 30 s while the app is active | `merchant/{lists,order-actions,order-flow,order-input,order-refresh}.ts` |
| B7 `wallet`, `files` | 18: wallets, statements, payment methods, invoices, top-ups, receipts; both uploads and the download | balance, statement, top-up flow by hand and by gateway, invoices, receipts, CSV; upload limits before sending, progress and cancel | `wallet/*.ts`, `support/attachments.ts` |
| B8 `notifications`, `support` | 27: both inboxes, preferences, both account streams; 15 ticket routes | inbox, unread count with polling as a fallback, the account stream that feeds `LiveBus`; tickets for merchants, retail and guests, conversation with files and read marks, the guest ticket stream. Two agents can share it if `support` waits for nothing but A4 and `files` | `notifications/{unread-store,center-list,price-change}.ts`, `realtime/{events,notification-toast}.ts`, `support/*.ts` |

Skip what is only about a browser: tabs, broadcast channels, page titles, animations, keyboard handling, redirects of old web addresses.

## C: final check
1. All checks on the merged code. A test that every `/client` and `/store/v1` path used in `lib/` is in the contract, and that all 107 are used.
2. Integration tests in `test/integration/` against the real backend, started from its repository on a machine of your own (Bun, PostgreSQL, two Redis servers, MinIO, Typesense, Mailpit) with its
   demo seed. Never against production. Flows: sign-up by emailed link, two-step sign-in, retail checkout by balance, merchant order with a replay and a price change, top-up with a receipt, a
   ticket conversation, a live notification, the end of a session. The shop's `e2e/{admin,helpers}.ts` show the staff steps.
3. One independent review of the whole diff by an agent that did not write it (security, races, contract, leftovers), then fixes. At most two rounds.
4. `docs/API-COVERAGE.md` (107 rows: route → repository → controller → test), `docs/UI-HANDOFF.md` (each controller, its states and actions, the screen that needs it),
   `docs/LIMITATIONS.md` (section 2 of the plan, and everything that was not proven).
5. Android debug and release builds, when the machine has the Android SDK and the owner accepted its licences.
