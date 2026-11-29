# Real phones

Lessons from testing on the owner's own Xiaomi/POCO phone (HyperOS). The rules in `SKILL.md` still apply; this adds what differs from the emulator.

## Build

A phone needs an arm64 APK. From `apps/mobile`:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command build-profile-apk --build-number=<n> --target-platform=android-arm64 --split-per-abi
```

The helper passes the extra flags to Flutter. The output is `build/app/outputs/flutter-apk/app-arm64-v8a-profile.apk`; its version code is `<n>` plus 2000 (see "Key facts" in `SKILL.md`).

## One operator at a time

Follow main-first rule 5 in `AGENTS.md`. When several sessions share the phone, each says which build numbers it takes and installs only after the previous session releases the phone. Before installing, read the installed version code and hash again.

## Install

- Install with the guarded updater (`Invoke-PostDeeAndroidApkUpdate` in `tool/android-install-volume.ps1`), as on the emulator.
- Xiaomi blocks `adb install` with `INSTALL_FAILED_USER_RESTRICTED` until the owner turns on "Install via USB" in Developer options, and blocks injected taps until "USB debugging (Security settings)" is on.
- If installs are blocked, stop and ask the owner to switch the setting on. Do not install by another route without their explicit approval: the phone's own installer skips the updater's volume and UID checks. If the owner approves that route, check the package UID, version code, and APK hash afterwards.
- The Xiaomi file manager lists only files the media index knows; a pushed APK may be missing or truncated there. Confirm the pushed file's full size before asking the owner to tap it.

## Connection

USB can flap between offline and unauthorized; Wi-Fi debugging was steadier. The pairing port differs from the connect port; `adb mdns services` lists both.

## Production app beside Staging

A Production app from Google Play (`com.postdee.postdee_mobile`) may sit beside the Staging app (`com.postdee.postdee_mobile.staging`). They are separate apps; never touch the Production one from this workflow. A sideloaded release build signed with the upload key cannot be updated by Play (Play signs with its own key), so replacing it means an uninstall, which needs the owner's approval.

## Driving the phone

- Take a screenshot before every tap. Never tap computed coordinates near the bottom navigation or the Account actions.
- The owner may be using the phone at the same moment; re-check the screen when any time has passed.
- The system photo picker shows the owner's personal media. Pick the test clip by its duration and size, and never put those screenshots in a report or an artifact folder.
- When the screen turns off, the app goes to the background and long tasks can stall. Keep the screen on for a long split or upload test.
- The owner's phone runs large text (about 1.45x) and 3-button navigation. Check new layouts at that text scale and with the taller system navigation bar (`AppTheme.navClearance` in `lib/core/theme/app_theme.dart`).
- On Windows, decode `uiautomator dump` output as UTF-8.

## Clean up

Remove test clips and pushed APKs from the phone afterwards, and suggest the owner switch the debugging toggles off again.
