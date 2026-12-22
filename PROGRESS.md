# Progress

Last change: 2026-12-22. Flutter 3.50.3, `flutter analyze` clean, 1971 tests pass; 68 more run only with a local backend (`docs/ARCHITECTURE.md`, "Integration tests").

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
| C Contract coverage, tests against a local backend, documents | done |
| C Final review of the whole app by independent reviewers, and a second review of its fixes | done; one reviewer (the waits of the checkout) is still reading |
| What the screens asked for (`docs/UI-REQUESTS.md` on `feat/ui`) | done, see `docs/UI-HANDOFF.md` |
| Android build on GitHub's machines (`.github/workflows/android.yml`) | set up, first run going |
| Screens | another session, on the branch `feat/ui`; a feature's screens can start when its row here says done (`docs/UI-HANDOFF.md` then describes it) |

**Next step:** the screens on `main`, a run of the whole app against the local backend, and an APK for the owner.

All 107 routes are used (`docs/API-COVERAGE.md`); 104 of them were answered by the real backend, running on the same machine with its demo data, in tests that can be repeated, and the other three by hand.

What was never run and what the app cannot do is in `docs/LIMITATIONS.md`. Above all: no build for Android or iOS, nothing on a device, no payment with a real provider, and never a call to the production API.

## Waits on the owner

- A phone for the device checks. For a build on a machine of one's own: the Android licences (`flutter doctor --android-licenses`).
- Turnstile on a real device; a real gateway payment; anything on a Mac for iOS.
- Decisions marked ★ in section 2 of `docs/PLAN.md`: app-link files on the shop, push, deletion for merchants, a minimum version.
- Checkout without an account: the API allows it, the website stopped it (shop decision 013). It is built behind `GUEST_CHECKOUT`, default `false`.
