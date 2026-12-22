# Progress of the screens

Branch `feat/ui`. The logic has its own file, `PROGRESS.md`. The design is the source of every size, colour and text; Android only.

| Phase | State |
|---|---|
| 1 Foundation: themes, Inter, icons, shared parts, motion kit, navigation, launch screen, launcher icon, predictive back | done, approved on 2026-12-22 |
| 2 Gallery of every part and motion | done, approved on 2026-12-22 |
| 3 Screens: all 45 of the design, on the real controllers, with their loading, empty, error, offline and refused states | built and merged on this branch; see "Proven and not proven" |

**Next step:** the logic session merges this branch for the owner's build. Then the owner looks at the screens on a real phone.

## Where things are

| Folder | Holds |
|---|---|
| `lib/app/ui/app.dart` | the root: themes, the lock, the notices, the area of the app the session asks for |
| `lib/app/ui/navigation` | the tabs and `AppRouter`: the one place that knows every page and what a link, a sign-in or a sign-out does to the open ones |
| `lib/app/ui/theme` | `AppColors` (both themes), `AppType`, the theme choice kept in the `JsonStore` |
| `lib/app/ui/motion` | `motion.dart` has every duration, curve and spring; the other files are the motions made of them |
| `lib/app/ui/orbit` | the ring of the logo: shape, spinner, the ring of an order, the hand-over of the Pay button |
| `lib/app/ui/parts` | buttons, fields, cards, rows, bars, sheets, messages: they know no feature |
| `lib/app/ui/common` | parts that show something of a feature: amounts, logos, a service, order fields, files, the anti-bot card |
| `lib/app/ui/common/form_*.dart` | the one way of every form: `FormFrame` (head, boxes, refusal and button, also over the keyboard and on a low screen) and `FormBoxes` (which box is wrong, its sentence, its focus) |
| `lib/app/ui/parts/heading.dart` | the one way to mark a title, so that a screen reader can go from one to the next |
| `lib/app/ui/common/transfer_steps.dart` | the payment of an invoice and of a top-up: `PaymentFrame`, the steps of a transfer, the receipt |
| `lib/app/ui/parts/pay_guard.dart` | `PayGuard`: a Pay button takes a tap only after it stood still with its amount for half a second |
| `lib/app/ui/navigation/leaving.dart` | how a page closes once and only while it is the open one |
| `lib/app/ui/device` | what the phone does: fingerprint, lock, files, share, mail app |
| `lib/app/ui/icons` | Lucide, written by `tool/lucide_icons.dart`: add a name there and run it again |
| `lib/features/*/presentation` | the pages. One feature never uses the pages of another: it asks `Go` (`navigation/go.dart`) |
| `lib/app/ui/gallery` | the gallery, an entry point of its own that the app never imports |
| `test/ui` | behaviour, accessibility and screenshots (`goldens`); `journeys_test.dart` goes whole ways through the app |

```bash
flutter run -t lib/app/ui/gallery/main.dart
```

Screenshots are compared in `flutter test`. After a wanted change, draw them again and look at each one:

```bash
flutter test --update-goldens test/ui/screenshots_test.dart
```

## Decisions

- **No camera for the IMEI.** The owner dropped the scan on 2026-12-22: no scan page, button, icon or package. An IMEI is typed or pasted. The camera is
  used only for a photo of a payment receipt or for a ticket.
- **Packages for the screens**: `material_ui` (the Material widgets since Flutter 3.50), `path_parsing` (the paths of the Lucide icons), `local_auth`
  (fingerprint or screen lock), `image_picker` (a photo of a receipt or for a ticket), `file_selector` (a PDF or another file).
- The shared parts are in `lib/app/ui`, as the owner asked, and not in `lib/ui`, as `docs/UI-HANDOFF.md` proposes. `test/unit/architecture_test.dart`
  allows both and was not changed; `test/ui/layers_test.dart` checks the inside of the screens.
- **Files of a ticket** open as files and are never drawn in the conversation, because the contract says so and the shop does the same.
- **A temporary password** (`mustChangePassword`) puts the password form in place of every page of the account; the account page and support stay free.
- **Emailed links** are pasted into the app, because the shop has no `assetlinks.json` (`docs/LIMITATIONS.md`).
- `MainActivity.kt` removes the system's launch screen without its fade, so that the mark of the app stands in the same place without a jump.
- With a text from 1.3 on, service cards stand under each other and the end text of a row goes under its title: nothing is cut off then.
- The haptics of success and refusal are Android's own, which exist from Android 11 on. On older phones those two moments give no touch.

## Where the app differs from the design

What the design shows and the server does not say is left out or worded differently. `docs/UI-REQUESTS.md` has the list; the visible ones:
- a merchant's running order has no "Delivered within 2 days";
- "Base URL" is missing on API keys, and the app version and "Sign out everywhere" on Account;
- "1 new reply" is "New reply".

Pages without a board, in the style of the others: new ticket and ticket as a guest, the pages of emailed links, finishing a sign-up, a new password at
sign-in, price list, top-ups, a tracked order, the sheet of a chosen range of days, the locked app.

## Proven and not proven

On 2026-12-22, with everything of `main` up to `3d14a71` in it:
- `dart format` and `flutter analyze` are clean, and all 4445 tests pass, about 2470 of them for the screens.
- Every screen has pictures in light and dark at 412x915, at 360x640, and with text at 1.3 and 2.0. The 49 boards of the design were laid beside them.
- Tests check the names for a screen reader, touch areas of 48 dp and the contrast in both themes.
- A profile build for Android (arm64) goes through.

Not tried, because the screens were built on a machine without a phone or an emulator:
- a real phone: dropped frames in the ring, the lists and the page transitions, haptics, predictive back, TalkBack;
- fingerprint, camera, choosing a file, the share sheet, and the way out to a payment page and back;
- the anti-bot check with a real key, above all on a screen 320 dp wide, where its web view is drawn smaller;
- Android's release build.

## Waits on the owner

- `[YOUR API ADDRESS]` on API keys. (`[ACCOUNT NAME]` and `[YOUR INSTAPAY ADDRESS]` of the invoice come from the server, in the instructions of the payment
  method.)
- "Confirm every payment" is offered to merchants only, as in the design, although a customer can pay from a balance too.
