# Play release

How Android release builds are made and sent to Google Play, from `docs/PRODUCTION.md` (2026-11-24 to 2026-11-29), with the 2026-11-30 defaults marked as in `SKILL.md`. Build facts already in `postdee-release-check` gate 5 are not repeated here.

## Before building

- Version code (default, 2026-11-30): Play Console is the truth. With Claude in Chrome connected, read the highest version code from its bundle list (read only); otherwise the newest bundle section of `docs/PRODUCTION.md`. A built number is never reused, even if never uploaded, so the next is one above the highest uploaded or built. `apps/mobile/pubspec.yaml` does not track it: pass `--build-number=<n>`; an AAB's version code is that number (no ABI offset, unlike `--split-per-abi` APKs).
- Source: the candidate commit on `origin/main`, built after the API it needs is Live (API before Mobile), as on 2026-11-29. When the build commit is not the `main` commit itself, record both commits and the tree hash, as on 2026-11-25.

## Where to build

- A dedicated checkout outside the repository tree, detached at the candidate commit (default, 2026-11-30; 2026-11-24 to 2026-11-29 used a separate build folder at the exact commit, named in the record).
- The helper reads Flutter from `.tools\flutter\bin\flutter.bat` at its own repository root and `production.local.json` from its own `apps/mobile`, never the root checkout (unlike the Staging helper). Default (2026-11-30): a directory junction named `.tools` at the build checkout's root, pointing to the root checkout's `.tools`. Remove it as a link, never with a recursive delete, which would delete the SDK itself.
- Signing uses the ignored `apps/mobile/android/key.properties` and upload keystore (`docs/ANDROID_SIGNING_KEYS.md`); the originals stay in the main checkout. The owner's approval to build a release covers copying the signing files and `production.local.json` into the build checkout (default, 2026-11-30; first approved explicitly on 2026-11-24, POCO section). Delete the copies right after the build and say so in the record, as every build record does.

## Build

- Only `apps/mobile/tool/postdee-production.ps1 -Command build-appbundle --build-number=<n>`. It refuses: a missing `apps/mobile/production.local.json`, a missing workspace Flutter SDK, mobile-forbidden keys (for example `GEMINI_API_KEY`, `APP_CHECK_DEBUG_TOKEN`), any API other than `https://postdee-api.onrender.com`, Firebase off, local mock auth on, `ENABLE_REVENUECAT_BILLING` not `true`, a missing or empty `GOOGLE_SERVER_CLIENT_ID` (or one not ending in `.apps.googleusercontent.com`), `POSTDEE_STAGING_BUILD=true` in the file or the command, a missing `REVENUECAT_ANDROID_API_KEY`, `test_` or `replace_with_` RevenueCat keys, a `TIKTOK_APP_ID` that is not digits (empty or missing keeps TikTok ad measurement off), a `TIKTOK_APP_ID` without a `TIKTOK_APP_SECRET` of 16 to 128 letters, digits, `_` or `-` (the App Secret Events Manager shows once), `--no-obfuscate`, and for `build-apk`/`build-appbundle` a missing or non-integer `--build-number` or one below 2022 (it only reads presence and shape, never prints values). Every bundle built after 2026-12-10 has the `com.google.android.gms.permission.AD_ID` permission (TikTok ad measurement), so before the first such bundle is sent for review, Play Console's Advertising ID answer must say the app uses it and Data safety must match `docs/PLAY_STORE_LISTING.md` (owner approved the change 2026-12-10; both were saved in Play Console the same day and wait in Publishing overview, unsent, so the send that carries the first such bundle also sends them); Play refuses a release whose manifest has AD_ID while the declaration says it does not. Every RevenueCat key present is checked, so a leftover placeholder iOS key stops an Android build too. After a successful build it also refuses merged R8 rules (`build/app/outputs/mapping/release/configuration.txt`) that contain `-dontoptimize`: up to build 2019 RevenueCat's Amazon module turned R8 optimization off for the whole app that way (Play Console "การเพิ่มประสิทธิภาพโค้ด DEX" ต่ำ, 0%). `android/app/build.gradle.kts` now ignores that module's rules (`ignoreFrom`) and `proguard-rules.pro` repeats its other rules; `test/release_config_hardening_test.dart` guards both.
- Check the shrinker's `resources.txt`: `bool:com_crashlytics_RequireBuildId` and `string:default_web_client_id` must be "reachable from keep xml file" (google_sign_in falls back to that string by name when the client id define is empty). Without `android/app/src/main/res/raw/keep.xml` the release app closed at start with `The Crashlytics build ID is missing` ("แอปรุ่น Production บน POCO และแอปปิดตัวตอนเปิด"); `test/release_config_hardening_test.dart` guards it.
- Archive the AAB, `mapping.txt` and the symbol folder together outside Git for every release; record the AAB's SHA-256, its source commit and the signing certificate it carries. Do not upload symbols to the crash-reporting services until that is its own task (default, 2026-11-30; `AGENTS.md`, "Guidelines for Adding Features": credentials and a security plan first).
- On 2026-11-29 a bundle was built and archived this way; its upload was pending because Claude in Chrome was not connected.

## Upload and review

Who does what (default, 2026-11-30):

- Since 2026-12-22 the assistant uploads the bundle itself with `scripts/play-upload.mjs` (next section), which also writes the release notes and saves the release as a draft. Fallback when the script cannot run: the owner drags the bundle into Play Console; the browser upload tools take at most 10 MB and a bundle is about 175 MB.
- With a browser signed in to Play Console (the built-in browser pane since 2026-12-18, or Claude in Chrome) and the owner's yes for that release, the assistant opens the draft (or creates the release and selects the uploaded bundle), checks the notes, presses Next, sets the rollout and saves; before sending for review it shows the owner the track and notes in chat and asks one yes/no question, and sends only after the yes.
- Without Chrome (as on 2026-11-29): give the owner a short numbered list in Thai with the exact button names and the release notes to paste, and record that the upload is pending.
- A release never edits the store listing, app content declarations, testers, prices, countries or products.

From the record:

- Releases went to the closed testing track ("การทดสอบแบบปิด - Alpha"), each replacing the previous one in that track, with Thai release notes, sent for review from the publishing overview ("ส่ง … รายการเข้ารับการตรวจ"). Play then shows "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ".
- Google says review usually finishes within 7 days; one approval came within minutes.
- Trap: "ยกเลิกการเปลี่ยนแปลง" while saving the draft discards it; the bundle was added back with "เพิ่มจากคลัง" and the release notes re-entered (2026-11-25).

## Upload with the script

Set up on 2026-12-22 with the owner's approval ("ตั้งระบบเลย"), so a release can be prepared while the owner is away from the computer.

- Account: service account `play-release-upload@postdee-3c163.iam.gserviceaccount.com` in Google Cloud project `postdee-3c163`, with no Cloud roles. In Play Console (Users and permissions) it has permissions for the PostDee app only: view app information, release to production, release to testing tracks (Play adds policy declarations and deep links with them). Nothing account-wide, no financial data, not the other app in the developer account. It is separate from `revenuecat-play`, which checks purchases.
- Key: `%USERPROFILE%\.postdee\play-release-upload.json`, outside every checkout and readable only by the Windows user (`POSTDEE_PLAY_UPLOAD_KEY` or `--key` points elsewhere). Never commit, print, paste or copy it into a worktree. To revoke: delete the key in Google Cloud (IAM and admin > Service accounts > Play Release Upload > Keys) or remove the user in Play Console > Users and permissions.
- `node scripts/play-upload.mjs --check` is read only: it opens an edit, lists the track's releases and discards the edit. Run it first.
- `node scripts/play-upload.mjs --aab output/play-store/postdee-<n>.aab --version-code <n> --notes output/play-store/release-<n>-notes.md` hashes the bundle, uploads it, checks that Play read the expected version code and the same SHA-256, adds a release with status `draft` beside the releases already in the track, validates, and commits with `changesNotSentForReview=true` (if Play refuses that parameter because the app's changes go to review automatically, it commits without it; a draft is not reviewed either way). It stops before uploading when the track already holds a draft, a staged rollout, a halted release or that version code, and any failure discards the edit, so Play keeps nothing. Notes use the Play paste format (`<th>`, `<en-US>`, `<ja-JP>`, each at most 500 characters).
- The script is a store upload, so it runs only after the owner's yes for that build; the yes may come in advance ("สร้างรุ่น 2035 แล้วอัปโหลดได้เลย"). It never starts a rollout or sends anything for review. Sending stays a Play Console step after its own yes: open the draft on the track, Next, rollout and countries, Save, then send from Publishing overview.
- Proven on 2026-12-22: `--check` read the Production track (2034 completed), and the already-used bundle 2034 (175 MB) was uploaded inside an edit that was then deleted; Play answered with version code 2034 and the local SHA-256, and the track was unchanged afterwards. Build 2035 was the first real draft: Play refused `changesNotSentForReview` for PostDee (managed publishing off), the script committed the draft without it, and Publishing overview showed nothing waiting for review.
- Play names a draft from the bundle's version name (`1.0.0`). Pass `--release-name "<n> (1.0.0)"` to match the names Play Console gives releases it creates.

## App Bundle Explorer

After every upload, read only (default, 2026-11-30; plan `docs/superpowers/plans/2026-11-24-production-for-play-closed-test.md`, Phase D step 4): version code and name; the permissions list against the previous release (any new permission stops the release until it is explained to the owner; from build 2021 `com.google.android.gms.permission.AD_ID` must be present for TikTok ad measurement, and `ACCESS_ADSERVICES_AD_ID` / `ACCESS_ADSERVICES_ATTRIBUTION` absent); target SDK, compared with that plan step or `docs/PLAY_STORE_LISTING.md`, not a remembered number; 64-bit libraries; the Permissions declaration form if Play shows it.

## Tracks

Current state: the newest sections of `docs/PRODUCTION.md`. The Production track is locked until Google grants production access, which needs the closed test's opted-in testers for 14 days in a row (`docs/PLAY_STORE_LISTING.md` section 9; plan Phase D steps 6 and 7). Applying on day 14, after a `postdee-release-check` report, is the owner's decision.

No Production-track release has been recorded. Once access is granted (default, 2026-11-30; not yet exercised):

- Promote the release the closed testers already ran rather than uploading a new build; confirm the control's name on screen.
- The first publication goes to everyone in the sale countries: staged rollout is for updates only (Play Console Help, checked 2026-11-30).
- Updates: staged rollout from 20% for at least 24 hours, then 100% when crash reports and support chat show no new problem. A fix for a crash already hurting users may go to 100% at once.
- A bad rollout is halted ("Halt rollout"): nobody new receives it, users who have it keep it. Play has no rollback; the fix is a new build with a higher version code.
- Promote, start, raise the percentage and halt are separate approvals (`SKILL.md`, "Asking the owner").
- The track's country list is the countries where plans are sold, never the closed-test track's list.

## After review

- Google sign-in in the Play-installed build depends on every Play app-signing certificate being registered in the Production Firebase Android app. On 2026-11-25 it failed with `[16] Account reauth failed` until the previous and post-quantum keys were added; no rebuild was needed ("แก้ปุ่มเข้าสู่ระบบด้วย Google ในแอปจาก Play"; check per `FIREBASE_SETUP.md` 5b). Adding a fingerprint is a Firebase Production change (owner's approval), then a pull request for `google-services.json` and `test/production_config_files_test.dart`.
- A sideloaded release build is signed with the upload key and Play signs with its own, so the sideloaded app must be uninstalled before installing from Play; that uninstall needs the owner's approval.
- Phone check whenever a new version reaches testers (default, 2026-11-30): with the owner's OK for their phone, update from Play and check that the installed version code is the new one, the app opens without a crash, the session survived or Google sign-in works, Home loads, and the screen the release is about opens. No real post, no purchase. The Staging app on the same phone stays untouched (`postdee-android-build`, `references/real-phone.md`). Record the result.
- Billing, base plans, prices and countries are not part of a release (release-check gate 6).
