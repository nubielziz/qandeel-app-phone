# Contract notes

Checked in the source of the backend (`e966578a`) and the shop (`7cb55f4`). The schemas are in `test/contract/fixtures`.

## General
- `Origin` must be the shop's address on writes without a session, live streams and CSV exports. The client always sends it.
- Lists: `_start`, `_end`, `_sort`, `_order`, `q`; the total is in `x-total-count`. An undeclared parameter is `422`. `GET /store/v1/search` is different: `page`, `perPage`
  (at most 48) and `total` in the body.
- The OpenAPI file declares no query for `GET /client/orders/export`; the route takes the one of `GET /client/orders` and ignores `_start` and `_end`. More than 100,000 orders is `422`.
- `currency` is a query of home-sections, search, search/suggest, services and services/{slug}. It belongs in the cache key.
- Six routes need `X-Turnstile-Token`: sign-in, password/forgot, magic-link, sign-up, checkout-sessions, guest tickets. A token works once.
- `Idempotency-Key` is required on checkout `/pay` and `/balance-payment` and on the retail top-up create, cancel and receipt. It is optional, and always sent by the app, on
  `POST /client/orders` and `POST /client/invoices`. Paying by gateway and by balance need two separate `IdempotencyKeys`.
- 401, `ACCOUNT_SUSPENDED` and `IP_NOT_ALLOWED` end the session, except on sign-in and checkout routes. `RANK_NOT_ALLOWED`, `CSRF_FAILED`, 429 and 5xx never do.

## Sign-in
- One password form for every account: `POST /client/auth/sign-in`. The answer opens a session, asks for a code, or asks for a new password. The pending session lives ten minutes.
- Finishing a sign-up can turn a retail account into a merchant one and replace its session: always read the account again with `SessionController.opened()`.
- An emailed link applies the sign-up form only in the app or browser that asked for it (cookie `gsm_store_link`). Elsewhere the account finishes with `sign-up/finish`.
- A verify-email link that is confirmed without the account's own session resets the account's password, two-step sign-in and sessions. The app confirms with its own session, and
  `UI-HANDOFF.md` must tell the UI to warn before "send again".
- A wrong password and an unknown address get the same answer. Do not add a hint.

## Money and payment
- Amounts are text with four decimals, in US dollars unless a field beside them names another currency. A checkout session locks its price for 30 minutes.
- The live shop returns no payment methods today, so a gateway checkout cannot be paid there right now. Show what the API returns.
- A gateway order exists only after the gateway confirms: ask the checkout session every 3 s for 2 minutes, and again when the app is active.
- The return address of a payment must be a page of the shop. The person closes the payment page by hand.

## Files
- Tickets and receipts: PDF, JPEG, PNG, at most 5 MiB, five per message. Merchant order files (`/client/files`): at most 25 MiB.
- Downloads answer `302` to the file host.

## Live stream
- Three open streams per session, 20 opens a minute. A stream ends after 15 minutes (`bye` `max_age`). `hb` every 15 s.
- Resume with `cursor` or `Last-Event-ID`. Replayed items have `live: false`: no toast. Every event can repeat: handle it by id.
- The guest ticket stream has no session; the token in the path is the credential.

## Never called on purpose
`POST /client/auth/login`, `POST /store/v1/auth/{login,logout,password/forgot,password/set}` (old names), `GET /store/v1/legacy-slugs/{kind}/{slug}`,
`POST /store/v1/marketing/unsubscribe/{token}`.
