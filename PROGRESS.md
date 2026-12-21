# Progress

Last change: 2026-12-22. Flutter 3.50.3, `flutter analyze` clean, 161 tests pass.

| Task of `docs/TASKS.md` | State |
|---|---|
| Base: network, session, errors, money, paging, cache, stores, shop settings, the bus of live events | done |
| A1 Checks and display formats | done |
| A2 Phones and countries | in work |
| A3 Links and error sentences | in work |
| A4 Live connection | in work |
| A5 Anti-bot check | in work |
| B4 Content (needs no A task) | in work |
| B1 Sign-in, B2 Account, B3 Catalog, B5 Checkout, B6 Orders, B7 Wallet and files, B8 Notifications, B8 Support | open |
| C Integration tests, final review, documents | open |

**Next step:** the rest of A1 to A5 and B4, then B1 to B8 together (support after the files part of B7), then C.

Routes used so far: 5 of 107 (`GET /client/auth/me`, `GET` and `PATCH /store/v1/me`, `POST /client/auth/logout`, `GET /store/v1/config`).

Known gap until A5 is merged: `bootstrap()` does not give `humanCheckProvider` a value, so a real app would throw at the first protected
form. Tests use `FakeHumanCheck`.

Not proven yet, because it was not run: an Android build, an iOS build, the app on a device, any call to a real API.

## Waits on the owner

- Android licences (`flutter doctor --android-licenses`) and an emulator or a phone, for the device checks.
- Turnstile on a real device; a real gateway payment; anything on a Mac for iOS.
- Decisions marked ★ in section 2 of `docs/PLAN.md`: app-link files on the shop, push, deletion for merchants, a minimum version.
- Checkout without an account: the API allows it, the website stopped it (shop decision 013). It is built behind `GUEST_CHECKOUT`, default `false`.
