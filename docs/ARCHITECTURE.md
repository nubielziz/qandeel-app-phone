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

Every private controller calls `ref.watchAccountScope()`. When the account or its family changes, all of them start again and nothing of the last account stays.
A sign-out keeps the cookie `__Host-gsm_store_link` (it proves that this app asked for an emailed link) and the access tokens of guests.

## State
- Reads: `AsyncNotifier`, `CachedNotifier` (public, copy on disk, refreshed in the background after 30 s) or `PagedNotifier` (lists).
- Actions: `ActionNotifier`; a second call while one runs does nothing.
- Flows with several steps (sign-in, checkout, top-up): a sealed state of their own.
- Riverpod's automatic retry is off: the network layer decides.

A failed refresh keeps what is on screen and returns the `Failure`.

## Live updates
One stream per signed-in account feeds `LiveBus`. Features listen with `refreshOnLive`; no feature opens the account stream itself. `LiveResync` means that events may
have been missed: read again.

## What the UI phase adds
A folder `presentation/` per feature, the app widget in `main.dart`, a router that reads `sessionControllerProvider`, and the view of the anti-bot check on the six
protected forms. Nothing below changes.
