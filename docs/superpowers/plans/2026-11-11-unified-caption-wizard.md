# Unified captions and split-clip wizard

## Shared-layout follow-up — 2026-11-12

Owner clarification: retain Clip → Caption → Channels → Review inside one
create-post page for normal and split clips, using the normal layout as the
reference. Remove the multi-channel counter list below the shared caption in
both cases; keep caption-length validation and field errors. Keep channel
categories and individual part editors, plus independent schedules in Review.

Verified baseline: `main` / `origin/main` `d9c955cb`, branch
`codex/unify-split-wizard-layout` in the existing feature worktree. The original
checkout and generated Windows registration changes stay untouched.
Before delivery, fetched and integrated main `e4f9c393` into delivery head
`cb5a9714`; its Mobile/API trees remain identical to runtime source `3185c0c5`.

Implementation order:
1. Add regressions for four-step navigation, unchanged draft identities/text,
   matching caption layout and retained length errors.
2. Allow prepared sets to return to Clip within the same uploader. Preserve
   prepared media and destinations; navigation must not recreate the set.
3. Share the caption-category selector and its fixed platform order; remove
   shared-caption counters and keep overflow guards.
4. Use the normal schedule controls, review summary and action-bar layout for
   prepared members, keeping per-part times and durable submission safeguards.
5. Verify targeted tests, analyze, the full Mobile suite, themed/small-phone
   layout captures and the exact Staging Android build. Record delivery evidence.

No API contract, database, dependency or environment change is planned.

Implementation is source `3185c0c5` / PR #83. Analyze is clean; full Mobile
passed 5,729 (13 skipped), expanded navigation/submission/owner checks passed
82, and visual checks passed 7 with 36 captures. CI 43068186060 passed Mobile
and API (4,196 API tests, 82 skipped). Guarded x86_64 Staging APK 12140 is installed
with hash `5d526195e44dbab69afcb96a6a828612d3bc7b13eb08af3c5cbdf8edd4236014`.
Another worktree's APK initially interrupted delivery; after the owner's wait
request and subsequent instruction to continue, the guarded update installed the
intended artifact on Pixel_8. UID 10197 and internal storage are unchanged. All
eight offloaded videos were restored with matching hashes, modes and mtimes, and
all 84 app JSON/journal hashes matched before opening the app. A normal emulator
reboot resolved the emulator-wide ANR; the original sign-in and 12 drafts remain.
Native checks confirmed Caption → Clip → Caption in the same uploader, retained
caption text, removal of the main counter list, fixed platform order and Facebook's
three parts inside its category. Channels also opens in the same uploader;
Review correctly remains gated there with a disconnected-channel error because
this account has zero connected channels. Native Review scheduling was not entered;
widget/storage tests cover it. The temporary separate-caption toggle was restored
to its original off state. No paid AI generation or real posting was performed.
This follow-up needs no API deploy
or migration. PR #83 records the source and review; see `docs/STAGING.md` for the
delivery evidence and merge status.

Date: 2026-11-11. Initial API delivery is PR #80 / Staging `4fd447c8`.
Normal-video categories are integrated by PR #81 / main `fbd6c11e`. At that
checkpoint, APK 12139 was installed on Pixel_8 and its normal-video category
switching was verified natively; APK 12140 above supersedes it.

## Normal-video category follow-up

Verified baseline main `887b7777`; final source `bae90f99` has the same Mobile/API
tree as merge main `fbd6c11e`. Both normal and split clips now select a channel
before showing its editor(s). Only the editing category changes: every caption,
explicit blank, AI target and publishing destination remains intact.

Ten new category regressions cover switching, small Thai/English themes and
revealing invalid/empty channels without marking a nonempty shared draft as
missing. Final targeted tests passed 44/44. Exact-head CI 43050415578 passed
5,721 Mobile tests (13 skipped) and 4,196 API tests (82 skipped), zero failures;
analyze/typecheck/build/Prisma passed. No API, schema, config or dependency change.

Guarded Staging APK 12139 has SHA-256
`1411e07e5cfa0d483a5ca569476c37a2e8107969dfd06b5484926132c5eed7ac`.
It is preserved with its receipt in `output/normal-caption-categories-12139`.
After initially asking to wait, the owner instructed installation on Pixel_8
and approved temporarily offloading test and draft videos to make space. The
guarded updater changed 12138 to 12139 while preserving UID 10197 and internal
storage. All eight private video copies and four public QA files were restored
with matching SHA-256; all 44 draft manifests were unchanged. Native checks
confirmed Staging startup, retained sign-in, 12 saved drafts, 412 AI credits and
switching TikTok to YouTube Shorts with one editor visible. The installed APK
hash matches the artifact. No paid AI generation or real posting was performed.
See `docs/STAGING.md` for the complete delivery record.

## Owner decisions

- Screenshot follow-up: the normal-video path must use the same channel-first
  categories as prepared sets, rather than stacking all four channel editors.
  The follow-up starts from verified main `887b7777`; choosing an editing
  category must not change publishing destinations or AI generation targets.
  Regression coverage includes one visible editor, all channel text and explicit
  blanks across mode switches, Thai/English small-phone themes, and automatically
  revealing the invalid channel from Caption or Channels. The focused category,
  existing AI/draft/submission and visual checks passed 101 unique tests; analyze
  reported no issues. Full-suite and native delivery evidence is recorded separately.

- Normal and split clips use Clip → Caption → Channels → Review in the same
  uploader. No part-caption tabs and no detour to the old grouped review page.
- Generate is above the main caption, with a settings gear on its right.
  Language, writing style, guidance and Standard/Smart live in the settings
  sheet. There is one separate-channel switch below the main caption. When
  enabled, hide an empty main caption but preserve a nonempty one.
- Generate in separate-channel mode opens a target chooser. Cancellation does
  not send a generation request or spend credits. Apply results only to chosen
  channels, preserving other text and the existing result preview/undo.
- Owner follow-up: restore the existing channel categories from the earlier
  split composer (`1b455f47` / baseline `c8cf54b4`). After enabling separate
  captions, choose a channel, then see that channel's individual part editors.
  An unsplit channel shows the ordinary single editor. There are no global
  main/full-clip/part tabs. This supersedes the initial same-caption-only UI.
  Shared captions remain defaults; manual per-part overrides and explicit
  blanks are retained. Keep individual schedules inside Review.
- Standard costs 1 credit per generation; Smart costs 2. Choosing 1–4 channels
  does not multiply the price. Post-submission credits are a separate meter.

## Baseline and preserved capabilities

`origin/main` c8cf54b45d5cbfb35c37e2325f1878eb21276ef9 matched `git ls-remote`
before work. `D:/PostDeeMobile` was 110 commits behind, with generated Windows
changes and untracked scratch data; it was left untouched. Work is on
`codex/unified-caption-wizard` in a clean checkout created from that main.

Keep original video backups, part ranges and covers; owner/session checks;
durable upload receipts and idempotent recovery; platform account identities,
settings and TikTok consent; schedule limits and local-time display/UTC storage;
AI language and Standard/Smart entitlement checks; monthly/add-on balances,
atomic reservations and refunds; Thai/English and light/dark accessibility.
Facebook continues to use Page Reels, never feed-video fallback. Retired
features remain retired.

## Implementation order

1. Add regressions before changing UI, pricing and group persistence.
2. Share the caption controls, extract the settings and target sheets, and
   preserve quota/error/loading/reuse states outside the removed AI card.
3. Reuse the channel selector and embed per-part scheduling/review in the wizard.
   Track selected targets separately from immutable prepared destinations;
   preserve files and receipts when a channel is deselected.
4. Coordinate API and Mobile per-generation pricing with explicit capability
   metadata and legacy-request compatibility.
5. Run focused/full Mobile and API suites, analysis/build/schema checks, an
   isolated PostgreSQL reservation/refund test, and visual/device checks.
6. Compare the final diff against the verified baseline and record actual
   validation evidence. Deployment is separately authorized, API before Mobile.

## Pricing contract and rollout

`GET /captions/quota` adds `captionPricingModel: per_generation` and each tier's
`creditsPerGeneration` (1 or 2). Legacy `creditsPerChannel` fields remain so
installed clients can read the response. New generation requests include
`pricingModel: per_generation` and the exact `expectedCredits` of 1 or 2.

For old requests without `pricingModel`, the API accepts an exact old quote
(number of channels × tier price) or the new quote, but charges only the new
1/2-credit price. Incorrect or unknown pricing confirmation fails before debit
with the existing `AI_CAPTION_COST_CONFIRMATION_REQUIRED` code. Responses report
the actual requested/charged credits. Old apps can display a higher quote until
updated, but are never debited that higher amount by the new API.

New Mobile requires advertised per-generation support before generating for
multiple channels. A legacy response must not accidentally enable this by a
quota copy after single-channel generation. Publish API before Mobile. No
database schema migration, package allowance, provider model or feature flag
change is required for this price change.

Local split journals keep immutable prepared destinations and store an optional
selection separately. Old journals default to every prepared destination.
Restricted or empty selections use journal version 2; selecting all destinations
writes version 1. The new reader validates both formats and rejects malformed
selection metadata. An old parser rejects v2, but its recovery may restore an
older v1 backup or present unrecognized group members as ordinary drafts. Do not
downgrade Mobile while selected-target v2 journals exist. Files and original
captions are preserved. After any upload receipt or accepted member, selection
is locked and the existing recovery path remains authoritative. This is a local
journal version change, not a Prisma migration.

## Final category follow-up and delivery

- Restored the existing channel picker and per-channel part editors from the
  earlier split composer, with one ordinary editor for an unsplit channel.
  Shared defaults, individual overrides, explicit blanks and the reset-to-shared
  action are retained. No extra caption switch or global part tabs were added.
- The category full Mobile suite passed 5,711 tests with 13 skipped. Final
  category/visual/reset regressions passed 26/26 and analyze reported no issues.
  CI passed on PR head `347227cc` (run 43035479411) and exact merge main
  `4fd447c8` (run 43037988763). The unsigned iOS build also passed.
- Staging deploy `dep-dbq7rsl9fdbs73dkqhe0` is Live from `4fd447c8`, at
  2026-11-11 14:40:13 UTC / 21:40:13 Asia/Bangkok. Health and ready returned 200;
  database/queue were ok; ready had no-store caching. Unauthenticated posts,
  caption quota and caption generation returned 401. Startup found 31 existing
  migrations with none pending and no application errors. No env was changed.
- APK 12137, source `347227cc`, has the same Mobile/API tree as the merge main.
  Installed and built SHA-256 both equal
  `a9dac8a7bb497f5b42d9eb478b093d094d4bb7532ee4467b892e1536f22b97b2`.
  The guarded updater retained Pixel_8 UID 10197, internal storage, sign-in and
  nine existing drafts. Native checks confirmed Facebook's two part editors,
  YouTube's single unsplit editor and live pricing capability after deployment.
  AI balance remained 112 monthly + 300 add-on credits; no paid AI generation
  or real publishing was performed. The account still displayed zero connected
  destinations, so native review submission remains untested on this account.
- Screenshots are under `output/caption-categories-final` plus
  `output/pixel8-categories-native.png`, `pixel8-categories-unsplit.png`, and
  `pixel8-pricing-ready.png`. `output/caption-categories-build-receipt.json`
  records source hashes and the device/APK evidence. Exact delivery links and
  the journal downgrade restriction are also recorded in `docs/STAGING.md`.

## Initial verification before the category follow-up

Primary changes are in Mobile's `uploader_screen.dart`, new
`uploader_caption_controls.dart`, `uploader_clip_group_composer.dart`,
`clip_group_review_screen.dart`, group draft/list/store/edit/submission helpers,
`caption_localizations.dart` and `postdee_api_client.dart`; API changes are in
`captionRoutes.ts`, `captionService.ts` and support-bot pricing copy. Related
tests, README/API/ARCHITECTURE/ROADMAP and prior feature-plan follow-ups were
updated. `output/unified-caption-build-receipt.json` records the changed-source
file hashes and the APK/device verification receipt.

- Final Mobile full suite: `flutter test --no-pub --concurrency 4` — 5,707
  passed, 13 skipped, zero failures. The final focused rerun passed 57 tests,
  including modal cancellation, owner changes, delayed preferences/quota,
  credit requoting, draft-list selection and caption-preserving preview.
- `flutter analyze --no-pub` — no issues. Thai/light and English/dark visual
  checks include narrow layouts and 2x text; screenshots are under
  `output/caption-ui-preview` and `output/unified-split-wizard`.
- Final API full suite on Node 22.23.3 — 4,196 passed, 82 skipped, zero failures.
  Targeted final API rerun: 55 passed. Type-check and build passed.
- Prisma generate/validate and helper TypeScript checks passed. The isolated
  PostgreSQL 18 caption reservation/refund suite passed 7/7 with the existing
  31 migrations. The isolated database was stopped; hosted data was not changed.
- Final baseline check still matched remote main `c8cf54b4`. `git diff --check`
  passed; no deleted tracked files, unrelated generated Windows changes,
  changed feature flags, package allowances or retired-feature entry points.

## Initial Android delivery and verification limits (APK 12136)

Built the feature checkout with `tool/postdee-staging.ps1 -Command build-apk
--no-pub --build-number=12136`, using the validated Staging example and existing
RevenueCat Test Store overlay. The build uses Firebase project
`project-798caf7e-85b8-45e3-af7`, Firebase Auth enabled, local mock auth disabled,
and `https://postdee-api-staging.onrender.com`. No secret files were copied.

Installed on the owner's chosen Pixel_8 (`emulator-5554`) with the guarded
`Invoke-PostDeeAndroidApkUpdate`. Package
`com.postdee.postdee_mobile.staging` changed from version 12135 to 12136; UID
10197 and the existing internal storage volume were unchanged. No uninstall,
data clearing, account switch or storage move occurred. The installed base APK
matches the built APK SHA-256:

`1d212106a2906bd516417f9965f3c58d2291e1e9df25b7b4b775e40999e6bc5f`

Native smoke checks confirmed signed-in startup with the STAGING strip and
seven existing drafts, the normal caption toolbar, settings gear, Standard/
Smart prices, separate-caption mode, platform chooser and cancellation. The
existing split draft opened on the same caption page without part tabs. AI
balance remained 112 monthly plus 300 add-on credits. The disposable video
selection was exited without saving; no existing caption was edited.
Screenshots are `output/pixel8-caption.png`, `pixel8-settings.png`,
`pixel8-targets.png`, `pixel8-channels.png`, and `pixel8-split-caption.png`.

The device showed zero connected destinations both before and after this
update. Therefore native progression through split scheduling/review could
not be completed on this account. Its scheduling, cover/preview, selection,
save/exit and receipt-recovery flows are covered by widget/storage tests and
visual fixtures; real-account submission was not performed.

At that initial APK 12136 checkpoint, the hosted Staging API lacked
per-generation pricing capability. The app displayed that limitation and
prevented multi-channel generation against the older contract. Source was
still an uncommitted local change and merge/push/deployment had not yet been
authorized. The owner subsequently authorized delivery and clarified the
category UI; the final source, APK 12137 and Live deployment are recorded in
the final-delivery section above. Live paid AI generation and real social
publishing were not performed in either checkpoint. See the journal downgrade
restriction above.
