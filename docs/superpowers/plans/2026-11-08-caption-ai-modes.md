# AI caption Standard / Smart modes, visual evidence, backup model and time limits

Date: 2026-11-08. Branch `claude/caption-ai-modes`, worktree
`.worktrees/caption-ai-modes`, baseline `origin/main` 61093089 (verified with
`git ls-remote`; local `main` was 18 commits behind and not used).

## Decisions (owner)

| | Standard / มาตรฐาน | Smart / ฉลาดพิเศษ |
|---|---|---|
| Model | `GEMINI_CAPTION_MODEL` (2.5 Flash-Lite) | `GEMINI_CAPTION_SMART_MODEL` (3.5 Flash-Lite) |
| Price | 1 credit per channel | 2 credits per channel |
| Large-clip media | audio M4A + 10 frames | 480p 1-fps preview video with audio + 10 frames |
| Time limit from the tap | 30 s | 60 s |

- Both tiers share `GEMINI_CAPTION_FALLBACK_MODEL` (3.1 Flash-Lite) as a hedged
  backup. Smart keeps its 2-credit price when the backup answers (owner,
  2026-11-08, changed from the first draft's Standard-price refund); the backup
  reads the same Smart media and the app tells the seller which AI wrote it.
- Every paid plan, Starter included, sends frames (`AUDIO_WITH_FRAMES`).
- Smart never silently drops its video: a slow preview is waited for inside the
  60 s limit; a preview that cannot be made sends nothing, charges nothing and
  offers Standard.
- Smart is available on every paid plan, hidden until the server advertises it.
  `AI_CAPTION_SMART_ENABLED` is `true` on Staging and `false` on Production.
- The app remembers the last mode per account; first use is Standard.

## What changed

**API (`apps/api`)**
- `captionService.ts`: optional `captionTier`, `AI_CAPTION_TIER_INVALID`, up to
  10 frame keys (was silently 3).
- `captionUsageStore.ts`: reservation cap 4 → 8.
- `subscriptionEntitlements.ts`: Starter → `AUDIO_WITH_FRAMES`.
- `captionRoutes.ts`: tier price, Smart switch (`409 AI_CAPTION_TIER_UNAVAILABLE`),
  per-tier deadlines (25 s / 50 s), combined inline budget (frames dropped from
  the end, oversized frames dropped), the tier's price whoever answers,
  `captionTier` and `answeredBy` in the response, `captionTiers` in
  `/captions/quota`. Smart is hidden when no Smart model is configured.
- `realClipCaptionProvider.ts`: one runner per model; hedged backup started by a
  per-stage hedge delay, by a retryable failure, or by a deadline-aware reserve
  (Standard 10 s, Smart 15 s before the end of the budget); per-stage timeouts;
  one retry without a backup; tiered provider factory; slim audit
  (`{"noChange": true}` or `{"corrections": {...}}`, older full rewrites still
  accepted); `hooks` and `searchTitle` are no longer requested (`hooks: []`,
  `searchTitle` = caption).
- `env.ts`, `render.yaml`, `render.staging.yaml`, `app.ts` wiring and monitoring
  (`captions.provider.backup.hedge|error`, model names only).
- Support bot: Standard 1 / Smart 2 credits per channel, frames on every paid plan.

**Mobile (`apps/mobile`)**
- `postdee_api_client.dart`: `captionTier`, `clientTimeout` (closes the request
  at the limit so the server refunds), `captionTiers`, `answeredBy`,
  `requestedCredits` / `chargedCredits`.
- `caption_tier_store.dart` (new): last mode per account; cleared on account
  deletion.
- `clip_frame_extractor.dart`: 10 frames (first near 1 s, rest evenly spaced,
  at most one per second), short side 480 px; skipped off-device.
- `ai_edit_visual_proxy_extractor.dart`: `captionPreview()` = 480p, 1 fps,
  16 kHz 64 kbps mono audio (the retired editor keeps its 360p settings).
- `uploader_screen.dart`: mode picker, doubled price, local preparation when
  the AI section opens, uploads after the tap (frames 3 at a time), 30 s / 60 s
  limits from the tap, Smart preview failure with a "use Standard" action, the
  backup notice, whole-clip limit 13.5 MB (room for frames).
- Copy: Starter now "เสียง + ภาพ" on the paywall and the two legacy AI screens;
  Thai/English for every new string.

## Deviations from the Codex prompt (and why)

- **Prepared media is local only.** The prompt allowed uploading early, but a
  completed upload that is never used has no server-side expiry today
  (`DELETE /uploads/:id` only aborts open sessions), so early uploads would be
  left in storage. Extraction (audio, frames, preview video) starts when the AI
  section opens; uploads start after the tap. Server-side expiry for unused
  caption media is a possible follow-up.
- **Deadline-aware hedge added** after the live probe showed a stalled audit
  stage starting the backup too late.
- **Frames upload 3 at a time** instead of one by one, to save several seconds
  inside the 30 s limit; owner/clip changes still stop all further uploads.
- **Gemini 3 temperature:** kept 0 / 0.4 / 0. The 3.5 runs below passed with
  these values.

## Verification

- API: `npm.cmd run typecheck`, `npm.cmd run build` and `prisma validate` pass.
  Full `npm.cmd run test` on an idle machine: 4151 passed, 1 failed
  (`prismaOwnerOperationCoordinator.test.ts`, an account-module timing test this
  change does not touch; it passes 3 of 3 runs alone). An earlier run while
  Flutter was busy had 7 timeouts in Sentry and profile-catalog tests; those
  files pass alone (66/66). New: `captionTiers.test.ts` (27),
  `realClipCaptionHedging.test.ts` (24), `realClipCaptionSlimAudit.test.ts` (10).
  Opt-in PostgreSQL caption tests were not run (no disposable cluster).
- Mobile: `flutter analyze` clean. Full `flutter test`: 5649 passed, 2 failed on
  intended copy changes (credit counts up to 8; the timeout message now says no
  credits are used); both tests were updated and pass. New
  `uploader_caption_tiers_test.dart` (9) and `caption_tier_api_client_test.dart` (8).

### Live probe (real Gemini through the provider; free-tier key; no app, no credits)

Media built with the app's exact FFmpeg settings (480p frames, 1-fps preview).

| Run | Clip | Result | Server time |
|---|---|---|---|
| Standard | Thai facts, 4 channels | 2.5 primary, facts kept | 8.8 s |
| Standard | Thai negative + soft-sell | 2.5 audit stalled, backup started at 14.6 s, budget ran out → uncharged template (fixed afterwards by the reserve hedge) | 22.0 s |
| Standard | English review | 2.5 primary, leak kept, no emoji | 8.8 s |
| Standard | Silent clip, Thai on-screen text, 5 frames | 2.5 hit the free-tier 429; 3.1 backup answered, read the text | 11.4 s |
| Smart | Thai facts, 4 channels | 3.5 evidence took 21.6 s; hedge at 16 s; 3.1 answered (still the Smart price) | 23.9 s |
| Smart | Thai negative + soft-sell | 3.5, negatives kept; audit answered "no change" (6 tokens) | 4.8 s |
| Smart | Silent preview + 5 frames | 3.5 read 30 ml / 299 baht / before bed | 6.4 s |
| Smart | 3-min preview + 10 frames, image unrelated to the speech | uncharged "insufficient evidence" (test clip mismatch) | 7.8 s |
| Smart | 3-min preview (plain background) + 10 frames | 3.5, both products' facts and the negative kept | 9.1 s |
| Backup alone | Thai negative / English | 3.1, correct | 6.5 s / 5.9 s |
| Backup alone | 3-min audio + 10 frames | audit stalled, no backup in this run → timeout | 22.0 s |

- Tokens: 2.5 bills a 480p frame at 258 tokens; 3.1/3.5 at 1,100 (10 frames =
  11,000). 3.x bills video with audio at about 91 tokens/s (16,380 for 3 min).
- Smart 3-minute cost from these tokens: about 0.41 THB per generation.
- Hedging triggered in 2 of 8 normal runs on the free tier (target 10 % or
  fewer). Re-measure on Staging with a billing-enabled key before tuning
  `GEMINI_CAPTION_HEDGE_DELAY_MS` / `GEMINI_CAPTION_SMART_HEDGE_DELAY_MS`.

## Follow-up fix: clear speech got no caption (2026-11-09)

The owner tested a real clip on Staging: a Thai woman talking to the camera
about Chatuchak market and boat trips. The app showed "AI ยังจับเนื้อหาคลิปได้ไม่พอ"
(uncharged). The same clip, run through the provider with the app's media,
found three causes:

1. **2.5 under-rated speech:** it answered `enoughEvidence: false` for clear
   Thai speech, with and without frames, because the clip shows no product.
2. **3.1 wrapped its JSON:** the backup sometimes answers `[{...}]`, which was
   read as invalid JSON.
3. **Labels failed the caption:** 3.5 wrote a good Thai caption, but English
   hashtags and keywords such as `#boatbus` failed the Thai script check, and
   that rejected the whole caption.

Fixes in `realClipCaptionProvider.ts`:

- The evidence prompt counts clear speech about any topic (place, experience,
  review, how-to), not only products.
- A transcript of 60 or more letters in an identified language overrides
  `enoughEvidence: false`.
- A one-item array is unwrapped for evidence, draft and audit answers.
- Hashtags and SEO keywords in the wrong script are dropped instead of failing
  the caption. Caption text keeps the strict check.

Tests come first: `realClipCaptionResilience.test.ts`. Seven older label test
cases now expect the label to be dropped, not the caption rejected.

Live re-run of the same clip with 10 frames (free tier):

| Model | Before | After | Caption |
|---|---|---|---|
| 2.5 (Standard) | insufficient evidence | `enoughEvidence: true` | Long, close to the transcript. 2.5 misheard จตุจักร and wrote "วิกกันมาเก็ต" for "weekend market". |
| 3.5 (Smart) | grounding failed (labels) | caption, audit "no change" | ใครเคยไปเดินจตุจักรแล้วรู้สึกว่าวันเดียวไม่พอจนต้องกลับมาซ้ำบ้างไหมคะ? |
| 3.1 (backup) | invalid JSON (array) | array unwrapped | ใครไปจตุจักรแล้วรู้สึกว่าวันเดียวเดินไม่ทั่วบ้างคะ ของเยอะจนต้องกลับมาซ้ำตลอดเลย |

Remaining risks:

- 2.5 Thai transcription is weaker than 3.x on this clip, so a Standard caption
  can carry the misheard words. This is model quality, not this fix.
- The override trusts a long transcript even when the model said "not enough".
  A long song lyric transcribed as speech could now get a caption. The prompt
  still tells the model to leave music-only clips with an empty transcript.
- 3.1 took 23 s to write and 17 s to audit on the free tier in this run.

## Follow-up: caption trace log and length limit (2026-11-09 / 10)

- **Trace log (PR #71, on Staging):** the owner got the time-limit message and
  Staging had no record of where the time went. Each request now logs one
  `AI caption trace` line (format in `API.md`). The owner's next two attempts
  logged Smart 3.5 at 7.7 s and Standard 2.5 at 10.8 s, both `ok`.
- **Length:** the Standard result was as long as the clip's speech (about
  480 characters). Raw stage answers showed the cause: 2.5 wrote a 140–190
  character draft, then its audit rewrote it toward the transcript's exact
  words, including misheard ones, while 3.5's audit answered "no change".
- **Fix:** a 150 / 300 visible-character limit in the writing and audit
  prompts (Thai has no sentence mark, so a sentence count did not limit
  length). The audit now keeps a correct paraphrase and only fixes what is
  wrong. A code guard keeps the draft text when the audit lengthens a caption
  past 120 % of the limit, and drops over-long options.

Live re-run with the same server config (free-tier key, 2 channels):

| Run | Before | After |
|---|---|---|
| Standard 2.5, Chatuchak clip ×2 | 200–480 characters, near-transcript | 84 and 99 characters, own words |
| Standard 2.5, Thai negative + "make it sell" | — | 59 characters, "ไม่แนะนำให้ซื้อ" kept |
| Smart 3.5, Chatuchak clip | 60–75 | 62, three options 55–62 |
| Smart 3.5, Thai negative + "make it sell" | — | 58, zipper and strap faults kept |
| Smart 3.5, English bottle | — | 115, leaky lid kept |
| Smart 3.5, Thai notebook, `medium` | — | 127, facts kept |

Not verified:

- In both Standard Chatuchak runs, `captionOptions` held only the main caption
  (the negative-review run had three). Lengths rule out the guard, but the
  local 2.5 daily quota ran out (429) before the raw stage answers could show
  whether the writer or the audit returned one option.
- One Standard run hit 2.5's free-tier 429 mid-request; the 3.1 backup could
  not finish all three stages inside the 22 s budget (uncharged timeout). If
  the Staging key is free tier, this repeats after a few captions a day.

## Not verified

- Standard 2.5 on a 3-minute clip (2.5 free quota ran out).
- Phone-side time for 10 frames and the 480p preview of 60 s and 3-minute 1080p
  clips on a real mid-range Android (the emulator is not representative).
  Whether ffmpeg-kit's build accepts `force_divisible_by` (the desktop FFmpeg
  used for the probe does).
- Tap-to-result times in the Staging app, and the share of real captions inside
  30 s / 60 s.
- Thai on-screen text legibility on real seller clips at 480p.

## Rollout order (not executed)

1. Merge after review, then deploy the API to Staging (backward compatible:
   no tier = Standard; Smart hidden until enabled). Confirm Staging uses a
   billing-enabled Gemini key.
2. Sync the Staging env from `render.staging.yaml` (Smart on).
3. Staging smoke test, then build and install the Staging APK.
4. Production stays unchanged; Smart stays off there until the owner approves.

No migration is required.
