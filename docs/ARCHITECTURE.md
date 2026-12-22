# Architecture

```
lib/
  main.dart                 starts bootstrap() with an empty root; the UI phase replaces that box
  app/bootstrap.dart        settings, stores, session, app activity
  core/                     no feature is known here
    network/                ApiClient, DioApiClient, cookies, problem+json, SSE parser
    session/                AccountFamily, AccountScope, SessionSignals
    live/                   LiveConnection: one server-sent stream with back-off, cursor, duplicate check and "read again"
    links/                  AppLinks: links of notifications, staff and emails as typed destinations
    error/                  Failure, and failure_text.dart: one sentence per code
    format/ validation/     what is shown (numbers, money, dates, phones, countries) and what is checked before sending
    json/ money/ paging/ cache/ storage/ state/ time/ files/ idempotency/ launch/ antibot/ lifecycle/
  features/<name>/{domain,data,application}
  ui/ and features/<name>/presentation/   the screens (docs/UI-HANDOFF.md)
```

## A request
`controller → repository → ApiClient → Dio`. `DioApiClient` adds the cookies, `Origin` (the shop's address), and on writes the CSRF token,
the anti-bot token and the idempotency key. Reads are tried up to three times after network errors and 502/503/504 without `Retry-After`; writes never.
Refusals become an `ApiFailure`; an answer of another shape becomes an `InvalidResponseFailure`. Redirects are followed by hand with a second client that has no
cookies and no `Origin`, so the session never reaches the file host.

Use `dynamic` as Dio's type argument. With any other type Dio replaces the `plain` response type by its own choice and the body of a refusal is lost.

## The session
There is no token: the session is an HttpOnly cookie, kept in the secure store by `SessionCookies`. A readable CSRF cookie beside it names the family
(`csrf_token_client`, `csrf_token_store`), which tells where to read the account at the start. After that the rank of the account is the truth.

`SessionController` is the only writer of `SessionState`: `restoring`, `signed out` (with the reason when the API ended it), `pending` (new password or code),
`signed in`, `unreachable`. The network layer reports the end of a session through `SessionSignals`, and only when the answer belongs to the session that is still
in use: a late 401 must not end a newer sign-in.

Every private controller calls `ref.watchAccountScope()` (or `ref.watchFamily(family)`, which refuses the other family without a request). When the account or its family changes, all of them start again and nothing of the last account stays.
A sign-out keeps the cookie `__Host-gsm_store_link` (it proves that this app asked for an emailed link) and the access tokens of guests (`AccessTokens`), which are only kept while
nobody is signed in.

## State
- Reads: `CachedNotifier` (public, copy on disk, refreshed in the background after 30 s and at a return to the app), `RefreshableNotifier` (one value) or `PagedNotifier` (lists). A
  provider hands out an `AsyncValue` in all three.
- A list has two ways to read again: `refresh()` for a person who asks for it starts at the first page; `reread()` for everything else reads all loaded rows, so nobody loses their place.
- `RefreshableNotifier` and `PagedNotifier` keep their `AsyncValue` themselves and start empty in every `build`. An `AsyncNotifier` carries its last value into the next state, so the
  wallet of an account would still be there after a sign-out; only public data may use one.
- Actions: `ActionNotifier`; a second call while one runs does nothing.
- Flows with several steps (sign-in, checkout, top-up): a sealed state of their own.
- Riverpod's automatic retry is off: the network layer decides.

A failed refresh keeps what is on screen and returns the `Failure`. A write whose answer is lost (`Failure.isOutcomeUnknown`) may have been carried out, so what it changes is read again (not the settings of an account); the
same press again repeats it with the same `Idempotency-Key`.

## Live updates
`accountStreamProvider` holds the one stream of the signed-in account. The notifications feature reads its own events from it and feeds `LiveBus`; support reads the ticket events. Every
other feature listens to the bus with `refreshOnLive`. `LiveResync` means that events may have been missed: read again. It comes after a gap in the stream and at every return to the app, so
what listens to it is right again also while the stream cannot be opened.

## Integration tests
`test/integration` runs the app without its screens against the real backend, started on the same machine with its demo data. `flutter test` skips these files as long as `SHOP_E2E` is not set,
and they refuse to run against any other machine: they make accounts, orders and tickets, so use a database you can throw away.

What they expect:
- The backend at commit `e966578a`, started from its own repository: the API on port 3100 and the worker, with PostgreSQL, two Redis servers, MinIO, Mailpit (ports 1025 and 8025) and its demo seed.
- Its settings for development, and besides: the shop's address and the allowed origins are the `SHOP_ORIGIN` of `config/development.json`; `TRUST_PROXY=loopback`, because the limits count per
  network address and every test phone brings its own; `SEARCH_ENABLED=false` when Typesense is not there; any name in `TELEGRAM_USER_BOT_USERNAME`.
- `SHOP_E2E`: a folder with an unchanged copy of the shop's `e2e/admin.ts`. It does what only the team can do, like a credit or a review, so this public repository says nothing about how. It needs
  `bun`, and writes its sign-in beside itself.
- For `catalog_test`: ImageMagick's `convert`. The test draws a picture into `$SHOP_E2E/../public/images`.
- For `demo_accounts_test`: `DEMO_ACCOUNTS="email:password,…"` with accounts of the demo data. It reads everything they have.

```bash
SHOP_E2E=/path/to/e2e flutter test --concurrency 1 test/integration/checkout_test.dart
```

Three or four files can run at the same time; the longest takes a little over a minute. `docs/API-COVERAGE.md` says which file covers a route.

## What the UI phase adds
`lib/ui` (theme, shared widgets), a folder `presentation/` per feature, the app widget and a router in `lib/app`, and the view of the anti-bot check on the six protected forms. Nothing below
changes. `docs/UI-HANDOFF.md` says what each screen takes.
