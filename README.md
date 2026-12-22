# qandeel-app-phone

The IMEI-HUB phone app (Flutter, Android and iOS) for customers and merchants.

`main` holds everything **except screens**: API access, sign-in, state, caching, rules and tests. The screens are built on the branch `feat/ui`.

| Read | For |
|---|---|
| `PROGRESS.md` | what is done and what is next |
| `CLAUDE.md` | the rules of the code |
| `docs/ARCHITECTURE.md` | how the app is built |
| `docs/UI-HANDOFF.md` | what each screen takes from the code |
| `docs/TASKS.md` | the remaining work, split into parallel tasks |
| `docs/CONTRACT-NOTES.md` | what the API does that its schemas do not say |
| `docs/PLAN.md` | the plan the owner approved |

## Work on it

Flutter 3.50.3 stable (Dart 3.14.3). `tool/cloud_setup.sh` installs it on Linux.

```bash
flutter pub get
dart run build_runner build      # generated files are not in Git
dart format . && flutter analyze && flutter test
flutter run --dart-define-from-file=config/development.json
```

`config/*.json` holds public values only. Never put a secret there: everything inside an app can be read.
