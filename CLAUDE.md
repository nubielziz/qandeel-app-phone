# IMEI-HUB phone app (Flutter)

Read `PROGRESS.md` first, then the parts of `docs/` your task needs.

Two sessions build the app at the same time:
- **Logic** (everything below the screens), on `main`.
- **Screens**, on the branch `feat/ui`: `lib/ui`, `lib/app` (not `bootstrap.dart`), `lib/features/*/presentation`, `assets`, `test/ui`, the one line in `lib/main.dart`, and what the screens need in `pubspec.yaml`, `android`
  and `ios`. Start with `docs/UI-HANDOFF.md`. What is missing or wrong below the screens goes into `docs/UI-REQUESTS.md` on that branch while the logic session runs; it is not changed there.

## Limits from the owner
- The logic session builds no screens, widgets, themes, layouts or visual components, and leaves the empty root in `lib/main.dart`.
- Never change the backend or the shop: their repositories are read-only references.
- Never invent an endpoint, a rule or a fake implementation. No placeholders, no unfinished features, no TODO.
- Business logic knows nothing of the presentation layer. No overengineering, no new package without need.
- English is the only language of the app, the code, the comments, the docs and the commits. Talk to the owner in short Jordanian Arabic.

## Sources of truth
- Wire format: `test/contract/fixtures/<METHOD>_<path>.json` (schema, example, parameters, errors of each of the 107 routes). They come from the
  backend's OpenAPI file through `tool/sync_contract.dart`. Never edit them by hand.
- Behaviour: the shop's `lib/**` with its `*.test.ts` (repository `server-gsm-qandeel-frontend-user`, commit `7cb55f4`). Port rules and test
  cases together. Contract texts: `docs/contract/{ALIGNMENT,realtime-events,error-codes}.md` in `server-gsm-qandeel-backend`, commit `e966578a`.
- `docs/CONTRACT-NOTES.md` for what neither says in one place.

## Layers (`test/unit/architecture_test.dart` checks them)
`features/<name>/{domain,data,application}`. The model to copy is `lib/features/shop` with its tests.
- **domain**: freezed entities, enums, repository interfaces, rules and use cases. Pure Dart. Use cases only where there is a rule or more than one step.
- **data**: DTOs and repositories. A DTO is `@JsonSerializable(createToJson: false)`, has the wire's names, keeps money, times and enums as `String`, and
  has `toDomain()`. A key that is always sent is `required`, also when it can be null. `toDomain()` runs inside `decode`: only there does a wrong time or
  amount become a failure.
- **application**: Riverpod providers and controllers, no code generation.
- A feature uses another feature only through its domain or its providers. `core` knows no feature. Dio stays in `core/network`.
- **presentation**, `lib/ui` and `lib/app` are the screens: they take everything from `domain`, `application` and `core`, never from `data`, and nothing below knows them.

## Building blocks (use them, do not write a second one)
| Need | Use |
|---|---|
| Call the API | `ApiClient` (`apiClientProvider`); it throws only a `Failure` |
| Path segment, list query | `segment()`, `listQuery()` |
| Enum of the wire | `enum X implements WireEnum` with an `unknown('')` value, read with `wireValue` |
| Amount, rate or percent | `Money`, `DecimalValue`; never `double` |
| A list that loads by page | `PagedNotifier` (`source()`, `idOf()`; `refresh()` when the person pulls, `reread()` after live events and actions, `editItems` for a change that is known) |
| One value that is read again (wallet, order, dashboard) | `RefreshableNotifier` (`source()`; `show()` for an action's answer) |
| Public data with a copy on disk, renewed at every return to the app | `CachedResource` + `CachedNotifier`; never for account data |
| One action (save, send, cancel) | `ActionNotifier` + `ActionState`; for whoever is signed in `AccountActionNotifier`, which starts with `ref.requireFamily(family)` |
| A private controller | `ref.watchAccountScope()` first in `source()`, or `ref.watchFamily(family)` for what only one family has; a flow of several steps watches `accountScopeOrNullProvider` in `build` |
| Refresh after live events | `ref.refreshOnLive({'order'}, …)`; tickets and notifications read `accountStreamProvider` |
| A live stream of its own | `LiveConnection` with `ref.runLive(connection)` |
| Change the profile, take over its currency | `sessionController.updateProfile(ProfileChanges(…))`, `currencyController.follow(code)` |
| Service entities, the wallet | `catalogRepositoryProvider`, `walletProvider` |
| Countries on offer, phone, IMEI, order fields, quantity, email, password | `offeredCountriesProvider`, `core/format/phone`, `core/validation` (each check gives a `FieldIssue?`) |
| Texts of amounts, numbers, dates; a text cut to a length | `core/format` (`cutText` breaks no emoji) |
| A sentence for a failure, a field or an issue | `failureText`, `fieldText`, `issueText`; a new code needs its sentence there |
| Links | `appLinksProvider` → `AppDestination`; a picture only through `mediaPath` |
| Tokens of a guest's orders and tickets | `guestOrdersProvider`, `guestTicketsProvider` (only while signed out, `signedOutProvider`); the lists on screen follow every change by themselves |
| Pay or order once | `IdempotencyKeys.guard` |
| A write that failed: was it carried out? | `failure.isOutcomeUnknown` = nobody knows, read again what it changes; `ApiFailure.isVerdict` = the API decided |
| Anti-bot token | `humanCheckProvider`, a new token for every attempt |
| Time | `clockProvider`, never `DateTime.now()` in logic |

- Calls of a visitor (sign-in, emailed links) and of the checkout pass `endsSession: false`: their 401 only refuses that action. Steps that already need a session (two-step
  code, forced password, finishing a sign-up, sending the verification email again) keep the default.
- Never keep account data in an `AsyncNotifier`, `FutureProvider` or `StreamProvider`: Riverpod carries the last value into the next state, so it would outlive a sign-out.
- A notifier object lives on when `build` runs again, and after a change of the account `build` runs only at the next frame. Read `state` first, then capture `final ref = this.ref;`. After every
  `await` that is followed by a request, a new state or a word to another controller, ask `isOver(ref)` (`BuildLife`), never only `ref.mounted`. Set every field again in `build`.
- A write is never repeated by itself. A failure keeps what is on screen.
- Two families, one interface: the account's `AccountFamily` picks the retail (`/store/v1`) or merchant (`/client`) data source.
- Never log or store a body, cookie, token, email or IMEI. Account data stays in memory; secrets go to `SecureStore` only, which throws a `StorageFailure` while the device keeps it closed.

## Tests
- `TestApp` + `FakeApi` (`test/support`) run the real network code. `FakeApi` refuses undeclared routes, query keys, body keys and missing headers:
  when it fails, fix the app, never the check.
- Every DTO has a `checkContract(...)` test that goes through `toDomain()`. Name a key in `ignored` only with a comment that says why.
- A new route needs its row in `docs/API-COVERAGE.md`: `coverage_test.dart` compares the code, the contract and that list.
- `test/integration` runs against a backend on this machine (`docs/ARCHITECTURE.md`); without one it is skipped. Never point it at another machine.
- Test behaviour that can break: rules, state changes, races, failures, sign-out in the middle. Time with `fake_async`.

## Checks and Git
- Done = `dart run build_runner build`, `dart format .`, `flutter analyze` with zero issues, `flutter test` all green. Never weaken a lint or a test.
- Look up a library's current documentation (Context7) before using an API of it that is not in this code yet.
- One branch per task (`feat/<task>`), merged by the lead. Conventional commits. Stage explicit paths. No force-push, no `--no-verify`.
- Update `PROGRESS.md` with every merge, and `docs/UI-HANDOFF.md` when a feature is merged. Report what was not run as not run.
- Comments: what a public symbol is for and why, in one or two lines. No comment that repeats the code.
