# Progress

Last change: 2026-12-22. Flutter 3.50.3, `flutter analyze` clean, 60 tests pass.

| Phase of `docs/PLAN.md` | State |
|---|---|
| 1 Setup | done |
| 2 Core | network, session cookies, errors, money, paging, cache, stores, idempotency, action state, refresh scheduler, environment: done. **Missing: tasks A1 to A5 of `docs/TASKS.md`** |
| 3 Sign-in and account | only the stored session: restore, sign-out, session end |
| 4 Catalog and content | only the shop settings and the currency |
| 5 Checkout and orders | open |
| 6 Wallet and files | open |
| 7 Notifications, live updates, support | only the bus other features listen to |
| 8 Final check and handover | open |

**Next step:** tasks A1 to A5 together, then B1 to B8 together, then C.

Routes used so far: 5 of 107 (`GET /client/auth/me`, `GET` and `PATCH /store/v1/me`, `POST /client/auth/logout`, `GET /store/v1/config`).

Known gap until A5 is merged: `bootstrap()` does not give `humanCheckProvider` a value, so a real app would throw at the first protected
form. Tests use `FakeHumanCheck`.

Not proven yet, because it was not run: an Android build, an iOS build, the app on a device, any call to a real API.

## Waits on the owner

- Android licences (`flutter doctor --android-licenses`) and an emulator or a phone, for the device checks.
- Turnstile on a real device; a real gateway payment; anything on a Mac for iOS.
- Decisions marked ★ in section 2 of `docs/PLAN.md`: app-link files on the shop, push, deletion for merchants, a minimum version.
- Checkout without an account: the API allows it, the website stopped it (shop decision 013). It is built behind `GUEST_CHECKOUT`, default `false`.
