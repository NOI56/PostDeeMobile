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

- Performance source is integrated by local merge `229d4fb7`.
- New split-progress regressions failed before implementation. After the patch,
  the combined segmenter/progress/draft-store/split-uploader suite passed 160 tests
  and Flutter analysis was clean. The native mock success path now has a realistic
  test deadline; timeout/cancellation cases keep their dedicated short deadlines.
- Remaining combined checks, exact delivery SHA, APK hash, native evidence and
  merge status will be recorded in `docs/STAGING.md` after verification.
