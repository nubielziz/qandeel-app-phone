# Release

How a build of the Android app gets to people. The key and its password belong to the owner: they are never in this repository and never on GitHub.

1. **Version.** Raise `version` in `pubspec.yaml`. The number behind the `+` has to grow with every build that people get: Android does not put an older build over a newer one.
2. **Build.** Every push to `main` starts `.github/workflows/android.yml`: a release build for ARM phones of 32 and 64 bit with `config/production.json`. It is signed with a throwaway key and waits as `app-release.apk` in a draft release called "Build of main", which only people with write access to this repository see. Take it from the page of the releases, or:

   ```bash
   gh release download build-main --pattern app-release.apk
   ```

3. **Sign** with the owner's key (`apksigner` comes with the Android build tools). It asks for the password:

   ```bash
   apksigner sign --ks imei-hub-release.p12 --ks-key-alias imei-hub --out IMEI-HUB.apk app-release.apk
   ```

4. **Check** that the SHA-256 of the certificate is the one that came with the key:

   ```bash
   apksigner verify --print-certs IMEI-HUB.apk
   ```

All builds have to be signed with the same key. Android refuses an update that is signed with another one: whoever has the app would have to remove it first, and with it the sign-in.

## Before a build goes out
- `.github/workflows/checks.yml` is green: format, analyzer, every test.
- `.github/workflows/device.yml` is green: the same code, built with `config/development.json`, walks the way of a merchant on two emulators, from the first start to a finished order. It talks to a small server that answers with the examples of the contract. Its pictures, the log of the phone and the report wait in the draft release "Trial of …".
- The release build talks to the **live shop**. An order or a payment made in it is real. For trying things use a build with `config/development.json` and a backend on your own machine (`adb reverse tcp:3100 tcp:3100` lets a phone on the cable reach it).

## Not set up yet
- **Google Play** wants an app bundle (`flutter build appbundle`), the owner's Play Console, and the signing key registered there.
- **iPhone**: needs a Mac, an Apple developer account and `flutter build ipa`. Nobody has built it so far.
