# Vietnamese and Filipino device QA — 14 November 2026

## Scope and baseline

The owner requested the next verification step: install the latest Staging app
and exercise Vietnamese and Filipino on the device while preserving login and
existing drafts. The owner authorized exclusive use of **Pixel 8**
(`emulator-5554`, Android API 34) before installation; one operator owns the UI.

- Initial checkout was clean and matched freshly fetched `origin/main`
  **`e11bcf6f8a816190d2fb4614bc8725817f88761f`**. Its tree is identical to
  `53648ad9cbee9246f85915eae4f3633947a6538b`, which passed the complete
  [CI 43471443750](https://github.com/NOI56/PostDeeMobile/actions/runs/43471443750).
- The fixes found during this QA are on `codex/vi-tl-device-qa`, source
  **`f78b3f706e98760cd5cd19e2ff08f944f42a13da`**, in
  [PR #127](https://github.com/NOI56/PostDeeMobile/pull/127).
- **Delivered:** PR #127 merged as
  **`c0de6c973d20ff55a7f1c05c2e7c14698cde4b91`** after the entire CI workflow
  completed successfully on the exact source commit. The merge tree is
  identical to the tested source. Patched native checks and final device
  restoration/hash/data verification also passed.

## Installations and data preservation

Both updates used the guarded updater for package
`com.postdee.postdee_mobile.staging`. **UID 10197 and internal storage remained
unchanged**; the app was not uninstalled and its data was not cleared or moved.

| Version | Source | APK SHA-256 | Observed result |
| --- | --- | --- | --- |
| 12153 | Previously installed build | `bdb92bc6b3178421b6e3d634b1197ce6aeead5ca55cc79e160afd33e563d3ba6` | Baseline before this task |
| 12156 | `e11bcf6f8a816190d2fb4614bc8725817f88761f` | `47296f366098886e780a37c3d44edef372d5539f196743185da71b871fde6060` | Installed; all 84 JSON files and 44 draft manifests had identical hashes immediately after the update |
| 12157 | `f78b3f706e98760cd5cd19e2ff08f944f42a13da` | `9b7f8db335a0d96dc011b66d0759f2e9fc03a59fd36025e40eb4f54af4a2412c` | Installed after the fixes; all 85 JSON files and 45 manifests were unchanged through this update |

APK **12157** is a guarded **profile x86_64** Staging build, **132,895,809
bytes**, built in **70.8 seconds**. Its signer certificate SHA-256 is
`014e1d98cb4c6161015f33be988d9a9bc43575c3adcf9226f9f8ee6948380cdb`.
Installation completed at **2026-11-13 18:06:08 UTC**
(**14 November 2026, 01:06:08 ICT**). Compiled Firebase resources identify the
Staging project `project-798caf7e-85b8-45e3-af7`.

During QA, one new local draft was created deliberately. All **44 original
owner draft manifests retained their hashes**. The JSON count increased from
84 to 85; apart from the new QA record, the only changed original JSON was a
refreshed Crashlytics settings cache, not an owner draft.

Final verification at **2026-11-13 18:15:51.9585714 UTC** confirmed installed
version **12157** still had SHA-256
`9b7f8db335a0d96dc011b66d0759f2e9fc03a59fd36025e40eb4f54af4a2412c`,
UID **10197** and **internal storage**. There were **85 JSON files and 45
manifests**; all **44 original owner manifests** were unchanged. The one local
QA draft remains on the device. The only changed original JSON remained the
Crashlytics settings cache.

## Observed native checks

- **Vietnamese on 12156:** the saved language survived force-stop/relaunch.
  Checked light Home, Account, credit details, Calendar, Store link and its
  customize/Pill controls, Help, Privacy, and the create-post video, caption,
  channels and review/schedule steps.
- **Controlled draft:** used a synthetic five-second green **360 × 640** clip
  with caption `QA VI-TL 2026-11-14 | Keep this caption unchanged.` Chose
  **English** for AI caption output, TikTok draft delivery, and the device's
  **tomorrow 18:30** schedule option. This remained a local draft and was
  **not submitted**.
- Changed the UI to **Filipino and dark theme**, force-stopped/relaunched, and
  reopened that QA draft. The caption text and the separate **English** output
  language were preserved. Post credits stayed **800** and AI credits **412**.
- **Patched 12157:** duration heading and per-channel credit cost render and
  wrap correctly in **Vietnamese/light** and **Filipino/dark**, at default
  scale and Android `font_scale=2.0`. Filipino Calendar, Store link view and
  Help/scheduling FAQ also passed native checks.
- Vietnamese Terms and Filipino Privacy/Terms rendered and scrolled normally.
  These are native display spot checks, not human legal or language acceptance.
- Restored **Thai/light** and `font_scale=1.0`. A cold restart at **18:15 UTC**
  confirmed the saved settings and signed-in Home. Home still showed **800**
  post credits; the earlier AI credit detail check showed **412**. The device
  log check found **zero error-pattern matches** in the captured interval
  starting at **17:53 UTC**.
- No AI generation, upload, real publishing or purchase was performed.

## Findings and fixes

Two visible Vietnamese defects were confirmed: `Video length by kênh` and
`· 1 unit per kênh`. Six additional complete phrases in the split/group flow
were confirmed missing by tracing active callsites. Without an exact catalog
entry, generic templates accepted part of each English sentence as variable
data and produced mixed-language output.

- Added **eight exact Vietnamese/Filipino entries** in
  `apps/mobile/lib/core/localization/postdee_copy_uploader.dart`: duration
  heading, per-channel cost, split guidance/action, original-caption guidance,
  apply-to-every-part action, shared-caption action and post confirmation.
- Regression tests failed before the fix: four Vietnamese/Filipino
  heading/cost cases, plus fourteen checks for the other six phrases and the
  actual split-prompt widget. Thai/English and raw-message controls passed.
- After the fix, **55 focused tests** and **65 related flow tests** passed.
  `flutter analyze --no-pub` reported **no issues** in **13.7 seconds**.
  The changes do not alter publishing, credit calculation, language selection,
  generic template matching or customer-written content.
- New/updated tests: `video_duration_guide_test.dart`,
  `post_quota_strip_test.dart` and `uploader_runtime_copy_gaps_test.dart`.
  [Final CI 43478928152](https://github.com/NOI56/PostDeeMobile/actions/runs/43478928152)
  completed successfully: **Mobile 6,375 passed / 17 skipped**, **API 4,304
  passed / 88 skipped**. Both jobs passed; CI analysis reported no issues.
- A separate model reviewer checked all eight new Vietnamese/Filipino entries
  against the English/Thai copy and active callsite behavior and found no
  actionable language or meaning defects. This is editorial model review,
  not acceptance by human native speakers.

## Evidence and remaining work

Screenshots, before/after hashes and build receipts are under
`D:/PostDeeMobile/.tools/task-artifacts/vi-tl-device-qa/`, in the source folders
`e11bcf6f8a816190d2fb4614bc8725817f88761f/` and
`f78b3f706e98760cd5cd19e2ff08f944f42a13da/`. The latter contains
`build-receipt.json`, `vi-light-video-heading-fixed.png`,
`vi-light-uploader-font-2x.png`, `final-thai-light-home.png` and
`final-json-sha256.txt`. Focused test logs are in the worktree's `artifacts/`.

The code PR is merged and the device checks are complete. The final main
freshness check before merging still resolved to `e11bcf6f`; there were no
additional main changes absent from the PR. No API deployment, environment
change or database migration was needed for this mobile copy-only fix.

This work does not establish acceptance by human native speakers, native iOS
behavior, OS push delivery, live AI output, real-account publishing or billing.
It is not a Production or store release.
