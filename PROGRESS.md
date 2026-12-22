# Progress

Last change: 2026-12-22. Flutter 3.50.3, `flutter analyze` clean, 1784 tests pass.

| Task of `docs/TASKS.md` | State |
|---|---|
| Base: network, session, errors, money, paging, cache, stores, shop settings, the bus of live events | done |
| A1 Checks and display formats | done |
| A2 Phones and countries | done |
| A3 Links and error sentences | done |
| A4 Live connection | done |
| A5 Anti-bot check | done |
| B4 Content (needs no A task) | done |
| Shared code of the B tasks: service and wallet entities, the account's live stream, profile changes, guests' access tokens, a private state that forgets its account | done |
| B1 Sign-in, B2 Account, B3 Catalog, B5 Checkout, B6 Orders, B7 Files, wallet and invoices, B8 Notifications and support | done |
| C Integration tests, final review, documents | in progress |
| Screens | another session, on the branch `feat/ui`; a feature's screens can start when its row here says done (`docs/UI-HANDOFF.md` then describes it) |

**Next step:** C.

Routes used so far: 106 of 107. The last one is the public picture route, which the app reaches through `mediaPath` and never calls itself.

Not proven yet, because it was not run: an Android build, an iOS build, the app on a device (the anti-bot check in a real WebView above all), any
call to a real API.

## Waits on the owner

- Android licences (`flutter doctor --android-licenses`) and an emulator or a phone, for the device checks.
- Turnstile on a real device; a real gateway payment; anything on a Mac for iOS.
- Decisions marked ★ in section 2 of `docs/PLAN.md`: app-link files on the shop, push, deletion for merchants, a minimum version.
- Checkout without an account: the API allows it, the website stopped it (shop decision 013). It is built behind `GUEST_CHECKOUT`, default `false`.
