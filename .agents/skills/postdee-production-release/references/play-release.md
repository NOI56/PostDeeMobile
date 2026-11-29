# Play release

How the Android release builds were made and sent to Google Play, from `docs/PRODUCTION.md` (sections from 2026-11-24 to 2026-11-25). Build facts already in `postdee-release-check` gate 5 are not repeated here.

## Before building

- Version code: Play needs one higher than the last uploaded bundle. Read it from the newest AAB section of `docs/PRODUCTION.md`, and confirm with the owner that nothing was uploaded since. `apps/mobile/pubspec.yaml` does not track it, so pass `--build-number=<n>`; an AAB's version code is that number (no ABI offset, unlike `--split-per-abi` APKs).
- Source: the candidate commit on `origin/main`, built after the API it needs is Live (API before Mobile). On 2026-11-25 a bundle was built from a commit whose tree matched `main`; the record names both commits and the tree hash, so do the same when the build commit is not the `main` commit itself.

## Build

- Only `apps/mobile/tool/postdee-production.ps1 -Command build-appbundle --build-number=<n>`. It refuses: a missing `apps/mobile/production.local.json`, a missing workspace Flutter SDK, mobile-forbidden keys (for example `GEMINI_API_KEY`, `APP_CHECK_DEBUG_TOKEN`), any API other than `https://postdee-api.onrender.com`, Firebase off, local mock auth on, a missing `REVENUECAT_ANDROID_API_KEY`, `test_` or `replace_with_` RevenueCat keys, and `--no-obfuscate`. Every RevenueCat key present is checked, so a leftover placeholder iOS key stops an Android build too.
- Unlike the Staging helper, it does not look in the root checkout. It reads `production.local.json` from its own `apps/mobile` and Flutter from `.tools\flutter\bin\flutter.bat` at its own repository root.
- Signing uses the ignored `apps/mobile/android/key.properties` and upload keystore (`docs/ANDROID_SIGNING_KEYS.md`). The originals stay in the main checkout. With the owner's approval (2026-11-24, POCO section) the signing files and `production.local.json` were copied into a temporary build folder, and every later build record says the copied key files were deleted after the build. Copy them only with the owner's approval for that build. How that folder got the Flutter SDK is not recorded.
- Check the shrinker's `resources.txt`: `bool:com_crashlytics_RequireBuildId` must be "reachable from keep xml file". Without `android/app/src/main/res/raw/keep.xml` the release app closed at start with `The Crashlytics build ID is missing` ("แอปรุ่น Production บน POCO และแอปปิดตัวตอนเปิด"); `test/release_config_hardening_test.dart` guards it.
- Keep a copy of the AAB, `mapping.txt` and the symbol folder together outside Git, and record the AAB's SHA-256, its source commit and the signing certificate it carries.

## Upload and review

What the record shows:

- The owner drags the AAB into Play Console themselves; the Chrome upload tool takes at most 10 MB.
- Releases went to the closed testing track ("การทดสอบแบบปิด - Alpha"), a new release replacing the previous one in that track, with Thai release notes, and were sent for review from the publishing overview ("ส่ง … รายการเข้ารับการตรวจ"). Play then shows "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ".
- Google says review usually finishes within 7 days; the record shows one approval within minutes.
- Trap: "ยกเลิกการเปลี่ยนแปลง" while saving the draft discards it; the bundle was added back with "เพิ่มจากคลัง" and the release notes re-entered (2026-11-25).
- Not recorded: who clicked each other step in Play Console, the exact form fields per release, and any staged rollout, halt or rollback.

## Tracks

Read the newest sections of `docs/PRODUCTION.md` for the current state. The Production track is locked until Google grants production access, which needs the closed test's opted-in testers for 14 days in a row (`docs/PLAY_STORE_LISTING.md` section 9; plan `docs/superpowers/plans/2026-11-24-production-for-play-closed-test.md`, Phase D steps 6 and 7). The plan applies for production access on day 14, after a `postdee-release-check` report; applying is the owner's decision. When the track opens, its country list must be the countries where plans are sold, never the closed-test track's list. No Production-track release has been recorded.

## After review

- Google sign-in in the Play-installed build depends on every Play app-signing certificate being registered in the Production Firebase Android app. On 2026-11-25 it failed with `[16] Account reauth failed` until the previous and post-quantum keys were added; no rebuild was needed ("แก้ปุ่มเข้าสู่ระบบด้วย Google ในแอปจาก Play"; check per `FIREBASE_SETUP.md` 5b). Adding a fingerprint is a Firebase Production change that needs the owner's approval, then `google-services.json` and `test/production_config_files_test.dart` change in a pull request.
- A sideloaded release build is signed with the upload key; Play signs with its own key, so the sideloaded app must be uninstalled before installing from Play, and that uninstall needs the owner's approval.
- Check the Play-installed build on the owner's real phone with the owner's approval: it opens without a crash and signs in. Follow `postdee-android-build` `references/real-phone.md`; the Staging app on the same phone must stay untouched.
- Billing, base plans, prices and countries are not part of a release (release-check gate 6).
