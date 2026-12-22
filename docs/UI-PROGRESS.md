# Progress of the screens

Branch `feat/ui`. The logic has its own file, `PROGRESS.md`. The design is the source of every size, colour and text; Android only.

| Phase | State |
|---|---|
| 1 Foundation: themes, Inter, icons, shared parts, motion kit, navigation, launch screen, launcher icon, predictive back | done, waits for the owner |
| 2 Gallery of every part and motion | done, waits for the owner |
| 3 Screens: sign-in and sign-up; home, services and search; service, review and checkout; orders, live order and result; wallet, add funds and invoices; notifications and support; account and security | not started: begins when the gallery is approved, one feature at a time, only features that are on `main` |

**Next step:** the owner looks at the gallery. Then sign-in and sign-up. That feature is on `main`, and so are home, services and search, orders,
and the wallet.

## Where things are

| Folder | Holds |
|---|---|
| `lib/app/ui/theme` | `AppColors` (both themes), `AppType`, the theme choice kept in the `JsonStore` |
| `lib/app/ui/motion` | `motion.dart` has every duration, curve and spring; the other files are the motions made of them |
| `lib/app/ui/orbit` | the ring of the logo: shape, spinner, the ring of an order, the hand-over of the Pay button |
| `lib/app/ui/parts` | buttons, fields, cards, rows, bars, sheets, messages, the scan frame |
| `lib/app/ui/icons` | Lucide, written by `tool/lucide_icons.dart`: add a name there and run it again |
| `lib/app/ui/navigation`, `lib/app/ui/launch` | the areas of the app by the state of the session, the tabs, the launch mark |
| `lib/app/ui/gallery` | the gallery, an entry point of its own that the app never imports |
| `test/ui` | behaviour, accessibility and screenshots (`goldens`) |

```bash
flutter run -t lib/app/ui/gallery/main.dart
```

The gallery changes the theme, the text size and the speed, and turns animations off. Every demo has its replay button. It refuses to start in a
release build.

Screenshots are compared in `flutter test`. After a wanted change, draw them again and look at each one:

```bash
flutter test --update-goldens test/ui/screenshots_test.dart
```

## Decisions

- Widgets come from `package:material_ui`, because `package:flutter/material.dart` is deprecated since Flutter 3.50. `path_parsing` reads the paths of
  the Lucide icons. No other package was added.
- The shared parts are in `lib/app/ui`, as the owner asked, and not in `lib/ui`, as `docs/UI-HANDOFF.md` proposes. `test/unit/architecture_test.dart`
  allows both and was not changed; `test/ui/layers_test.dart` checks the inside of the screens.
- `MainActivity.kt` removes the system's launch screen without its fade, so that the mark of the app stands in the same place without a jump.
- With a text from 1.3 on, service cards stand under each other and the end text of a row goes under its title: nothing is cut off then.
- The haptics of success and refusal are Android's own, which exist from Android 11 on. On older phones those two moments give no touch.
- On Welcome, "Create an account" and "Sign in" appear when their pages exist. The scan button is inactive until the camera page exists. A tab is only
  its title until its feature is built. Nothing is faked.

## Waits on the owner

- The approval of the gallery.
- Texts that the design leaves open: `[YOUR API ADDRESS]` on API keys, `[ACCOUNT NAME]` and `[YOUR INSTAPAY ADDRESS]` on the invoice.

## Proven and not proven

The Android build works with these resources, for the app and for the gallery (profile, arm64). Not run yet: the app on a phone, the frame times
in profile mode, TalkBack on a real device.
