# Integrate the five pending Mobile changes — 2026-11-12

Owner authorization: integrate, test, merge/push and deliver the five groups
selected from the pending-work audit. Production remains outside this Mobile
delivery. Start from freshly fetched `origin/main`
`aca9d6dfbe79773f3b03a47c508b5b367d1636e4`.

## Scope and order

1. Integrate PR #82's exact `41831297` commit into the current baseline. Keep
   accurate input seeking, source-based bitrate, moving disposable encoded
   parts into drafts and atomic source-membership changes. Preserve full-length
   source copies, original media, rollback and manifest compatibility.
2. Port the additional split-worktree changes: cap encoded parts at a 1080-pixel
   short side without upscaling, display verified encoding progress and distinguish
   cutting from draft saving. Keep cancellation and owner/session guards.
3. Port the UI work: optional haptics, caption/save-time draft names, one combined
   post-credit balance on Home and a secondary outlined Calendar action.
4. Reconcile older error-handling work with current code: localized Firebase
   email failures, fresh post-credit checks before a new upload and optional
   notification permission after server acceptance. Receipt retries must remain
   possible when the original request already consumed the available credits.
5. Reconcile older post-again work: create a new explicit post intent for failed
   destinations, preserve caption/settings input, require a newly selected local
   clip when necessary and reconfirm platform consent. Uncertain previous results
   need a warning; successful destinations must not be silently posted again.
6. Run targeted and complete checks on the combined source, compare the final
   diff with main, build an immutable guarded Staging APK and verify that exact
   artifact on Pixel_8 while retaining login, drafts, UID and storage volume.
   Merge/push only the reviewed combined result and record exact evidence.

## Preservation and delivery boundaries

- Keep every original dirty worktree intact. Port intended changes instead of
  copying an older complete file. Exclude generated Windows plugin registration,
  ignored configuration, local QA scripts and output from commits.
- Retain PR #83's four-step shared composer, platform-first caption categories,
  individual part captions/explicit blanks/schedules and durable request receipts.
- Retain Standard 1 / Smart 2 AI credits per generation, subscription authority,
  account isolation, TikTok consent and accepted-request recovery.
- Do not restore retired analytics, AI editing or AI Clip Review features.
- No API, database, dependency or environment change is intended. Compare the
  API tree with Live Staging before deciding whether any hosted deploy is needed.
- Test mocks and local fixtures must not publish social posts or spend AI credits.

## Verification record

The original WIP locations below are retained as historical copies, not as a
second delivery source. Their intended capabilities have been ported into this
integration branch; future audits should compare behavior with these commits
instead of treating every old dirty file as a missing feature.

| Source work | Integration commit | Targeted evidence before combined checks |
| --- | --- | --- |
| PR #82 / `41831297` | `229d4fb7` | Original CI passed; included in the split/store tests below |
| `clip-split-speed` uncommitted progress/size work | `4569c82a` | 160 split/progress/store/uploader tests; analyze clean |
| `confusion-top3` older WIP | `ae2999b9` | 229 tests plus FAILED/UNKNOWN acceptance checks; analyze clean |
| `ui-critique-fixes` WIP | `7474219b` | 357 targeted tests; 4 visual variants/12 captures; reduced motion and platform-error guards |
| `usability-fixes` post-again WIP | `52659ee3` | 166 targeted tests, including 21 request/session/consent/prefill regressions |

The post-again port additionally preserves channel-caption overrides and explicit
blanks, YouTube title/privacy and Facebook Reel draft choices. It refreshes the
old post before choosing failed destinations, binds navigation to the current
owner/session and keeps the seeded text/settings through the first local video
selection. It clears prior TikTok and YouTube one-post confirmations.

- Performance source is integrated by local merge `229d4fb7`.
- New split-progress regressions failed before implementation. After the patch,
  the combined segmenter/progress/draft-store/split-uploader suite passed 160 tests
  and Flutter analysis was clean. The native mock success path now has a realistic
  test deadline; timeout/cancellation cases keep their dedicated short deadlines.
- Combined review added `96aa4d08`: recovered FAILED/UNKNOWN results must not
  emit a success haptic. Accepted statuses retain their feedback; the targeted
  publish/haptics suite passed 41 cases after regressions confirmed RED.
- `4b698932` fixes shell navigation when the new post-again intent finishes;
  cancellation still returns to the original failed detail. The combined
  targeted suite passed 472 at `96aa4d08`; the final shell suite passed 102 at
  `4b698932`, with clean analysis and a guarded APK build.
- CI initially followed the moving stable SDK and reported 609 deprecations.
  `ab57b54c` pins both Mobile and iOS to workspace Flutter 3.44.1 / Dart 3.12.1,
  without suppressing diagnostics or changing app runtime code. YAML validation,
  skill-pointer descriptions and the existing Staging CI guards (21/21) pass.
- Exact-source [CI 43092377399](https://github.com/NOI56/PostDeeMobile/actions/runs/43092377399)
  at `ab57b54c1272d9ffcd9ad65ccc785b050ff9d3d1` passes Mobile **5,829 / skipped
  13 / failures 0** and API **4,196 / skipped 82 / failures 0**, including API
  typecheck/build/Prisma/audit. Runtime code matches APK source
  `4b698932d7986c91c57e091315c4d8c6cd698178`; only CI, skills and README changed.
- Guarded Staging **12141** is installed on Pixel_8 with APK SHA-256
  `e57d41d50cb72f3030411ee04a56addbc62bc5a402719ef41a9ebe20a5d6f6e8`,
  UID 10197 and internal storage unchanged. All eight temporarily offloaded
  media copies were restored with matching hashes/modes/mtimes; all 84 app
  JSON/journal hashes matched **before opening the updated app**.
- Native checks retain the original login, 12 drafts and AI balance 412. Home
  shows 800 spendable post credits and caption/save-time draft naming. An actual
  failed post opens a new empty Clip step; choosing the local 4K QA clip retains
  the previous caption, and Cancel/Discard returns to the original detail.
- Native Calendar checks pass, including the outlined create action. The local
  91-second synthetic-bar fixture is 2160×3840 at 2 fps; Facebook ranges 0–6 and
  88–91 seconds split successfully with captured progress 0% → 30% → completion.
  `ffprobe` verifies both outputs as H.264 1080×1920 at 30 fps, lasting 6.0 and
  3.0 seconds with 180 and 90 frames. Source hash `dea5142f…` is unchanged.
  Clip ↔ Caption stays in the shared wizard, and Facebook's category shows
  part 1/2 and part 2/2. The cap is on the short side, not a fixed 1920-pixel
  long side; smaller sources are never upscaled.
- Only the QA group, source draft and generated parts were removed through the
  UI. The original 12 drafts, login, 800 post credits and 412 AI credits remain.
  Post-QA metadata comparison matches 83/84 files: only the normally refreshed
  Crashlytics settings JSON differs. Every original draft/journal is unchanged,
  no original file is missing and no QA JSON remains. The installed APK hash
  after QA still matches `e57d41d5…` above.
- Environment limitation: with about 600 MB free, Android reclaimed picker
  temporary files during the first long planner check, confirmed by `installd`
  logs. The owned QA fixture was restored and hash-verified, then saved through
  the existing UI before the successful split run. No source patch was made
  for this existing low-space cache behavior. System UI's earlier ANR was
  resolved by cold-booting the existing AVD without wiping its userdata.
- This account has zero connected channels, so native Review/real publishing
  and the post-acceptance notification permission prompt are not verified;
  widget/storage tests cover quota, submission and receipt recovery. No social
  post was created and no AI credits were spent during native QA.
- [PR #84](https://github.com/NOI56/PostDeeMobile/pull/84) merged and pushed to
  main at `41dbea29ee2b59fa24ce4effd6408d8937198122`; GitHub also marks PR #82
  merged through its original ancestry. The main tree matches delivery head
  `a534f9ff`; runtime matches full-CI source `ab57b54c` and installed APK source
  `4b698932`. Later delivery-record commits change documentation only and retain
  `[skip ci] [skip render]`. See `docs/STAGING.md` for exact device evidence.
  No API deployment or migration is required.
