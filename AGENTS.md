# AGENTS.md

Working guide for Codex and AI assistants helping to develop the PostDee project.

## Shared main-first rule for Codex and Claude Code (mandatory)

This rule applies to both assistants, every task and every worktree.

1. **Start from the latest verified `main`.** Run `git fetch origin main`, record the `origin/main` SHA, and inspect the current branch, worktree, merge base, ahead/behind state and uncommitted changes. A new task must use a branch based on that main. An existing feature branch may continue only after bringing the latest main forward while preserving its intended changes. If freshness cannot be verified, report that before changing or delivering code.
2. **Preserve work already delivered by the other assistant.** Do not build on a stale branch, replace whole files with older versions, or copy an entire old branch over main. Preserve uncommitted work; port only the intended changes onto the current baseline and resolve conflicts by preserving both behaviors.
3. **Combine the intended changes before building.** Separate worktrees and separate APKs do not automatically combine features. Check which required changes are on main and which remain in another branch/PR. Integrate the intended reviewed commits into the delivery branch and run the relevant checks before claiming that the app contains both tasks.
4. **Recheck main before build, installation or deployment.** Fetch again and require `git merge-base --is-ancestor origin/main HEAD` to succeed. If it fails, integrate current main or port the intended patch onto it, then recheck the combined behavior before delivery. Keep the prepared APK immutable and record the main SHA, source commit, relevant uncommitted changes, environment, package and APK SHA-256. A filename, version code or signing certificate alone does not prove which code is installed.
5. **One device, one active operator.** Coordinate ownership before installing, launching or automating a shared emulator/phone. While another task uses that device, wait for the handoff; do not install over it. Owner requests to wait remain in effect until released. Verify the installed APK hash after the update and after UI checks; stop if another build appears. Use the existing guarded updater and preserve login, drafts, UID and storage volume.

The detailed baseline, verification and authorization requirements below still apply.

## Project Goals

PostDee is a mobile app for online sellers, creators, and affiliate marketers in many countries. Thailand is the starting market, but the product is not Thailand-only (see Multi-Country Direction below). The long-term goal is to upload a single video (vertical or landscape), then post or schedule it to TikTok, YouTube Shorts, Instagram Reels, Facebook, Threads, Shopee Video, and Lazada Video from one place. The current PostPeer path targets TikTok, YouTube Shorts, Instagram Reels, and Facebook Page Reels. With `SOCIAL_PUBLISHER=postpeer`, the existing `FACEBOOK_REELS` value must always send PostPeer `platform: 'facebook'` with `platformSpecificData.contentType: 'reel'`, preserving `PUBLISH|PAGE_DRAFT` and optional `isAiGenerated`; there is no fallback to a Page feed video. With the PostProxy publisher (`SOCIAL_PUBLISHER=postproxy`), Facebook Page Reels go as `platforms.facebook = { format: 'reel', page_id }` (plus `first_comment` when the member wrote one, as for Instagram Reels, TikTok Direct Post, YouTube Shorts and Threads, since 2026-12-17; since 2026-12-18 the API checks it through PostProxy's comment list, pins it on TikTok and pushes the member when it did not go up) and publish immediately: PostProxy has no Page draft, so `PAGE_DRAFT` is refused and hidden (`pageDraftEnabled: false`). TikTok in PostProxy mode posts through TikTok's Business API (live test 2026-11-23): Direct Post, offered only while `TIKTOK_DIRECT_POST_ENABLED=true`, is always public unless `POSTPROXY_TIKTOK_PRIVATE_ONLY=true` makes it Only me for PostDee's own unaudited TikTok app saved at PostProxy (`privacy_status: 'PUBLIC_TO_EVERYONE'` with the member's comment/duet/stitch choices sent as explicit `disable_*` values, plus `made_with_ai` and the brand toggles); its options come from the saved connection because PostProxy has no creator info, and PostPeer is never asked. An inbox draft sends only `upload_as_draft: true`, so its caption does not carry over and the app tells the member to write it in TikTok (`directPostPublicOnly`, `inboxDraftCaptionIncluded: false`). Threads (`THREADS`, owner decision 2026-12-01, paid plans) is the fifth destination and goes only through PostProxy (slug `threads`, `platforms.threads = { topic_tag? }`, 500-character captions, videos up to 5 minutes, no cover or draft); every other publisher answers `409 PLATFORM_NOT_AVAILABLE`, PostPeer is never asked, and connection lists show `THREADS` only to apps that send `X-PostDee-Platforms: THREADS`, so installed builds keep four platforms. Customer text never names PostProxy. Every post goes out public (owner decision 2026-12-15): the app and website no longer offer a TikTok inbox draft while Direct Post is open, a YouTube visibility other than public, or a Facebook Page draft, and turn such choices from older drafts, presets or remembered settings public (`PlatformPublishSettings.withPublicPosting`); the free plan's TikTok accounts still choose who can view each post, because TikTok's Content Sharing Guidelines forbid presetting it. The API keeps accepting those values from older installed builds. Facebook Reel delivery, Threads delivery and optional best-effort thumbnails still require real-account end-to-end verification before production claims. Instagram personal accounts and Facebook personal profiles or groups cannot be posted to by any provider, so (owner decision 2026-12-16, every plan including Basic) a member may add one as a reminder channel (name only, `provider = 'REMINDER'`, one Instagram and one Facebook per account set, automatic or reminder): at the post time PostDee only pushes, the Android app hands the clip and caption to the Instagram or Facebook app, the member posts there and answers posted or not within 7 days; no posting provider is ever called, Pro and Business reminder posts use no post unit, and it stays off until the owner turns on `REMINDER_CHANNELS` (see `API.md`, "Reminder channels"). Shopee Video and Lazada Video remain future targets. Do not apply Facebook Page Video duration or width limits to Page Reels.

## Multi-Country Direction

The owner wants PostDee to be usable in many countries, not only Thailand (decided 2026-11-05). Thailand is the starting market. The interface supports Thai, English, Vietnamese, Filipino/Tagalog, Japanese, Latin-American Spanish and Brazilian Portuguese (`th`, `en`, `vi`, `tl`, `ja`, `es`, `pt`, with `fil` as an alias for `tl`). Spanish and Portuguese were translated on 2026-12-03 and offered in Staging builds only, so the owner could look first; since 2026-12-09, when the owner opened thirteen Latin-American countries, every build and every website host offers them (the first store build with them will be 2021). Their machine translations have not had a native-speaker review yet. Startup uses the saved choice, then a supported phone language, then English. The controller retains a Thai fallback before startup resolves the preference.

Rules for every change:

- Do not add Thailand-only assumptions: hard-coded THB amounts, `+66`-only phone handling, Bangkok time, Thai-only copy, or Thai-only legal wording. Where a Thai-specific default remains necessary, keep it replaceable and document it.
- Every new user-visible string needs Thai, English, Vietnamese, Filipino/Tagalog, Japanese, Spanish and Portuguese (every selectable language in `apps/mobile/lib/core/localization/postdee_ui_languages.dart`). Keep text in localization helpers and the explicit app-owned copy catalogs; do not translate user-written content. To add an interface language, follow `docs/ADDING_A_UI_LANGUAGE.md`. Japanese (`ja`) is selectable in every build, Production included, since 2026-12-03 (owner; Staging only from 2026-12-01). `apps/mobile/test/japanese_ui_copy_test.dart` requires `japaneseUiTranslations` in `apps/mobile/lib/core/localization/postdee_copy_ja.dart` to have exactly the English keys of the master list `postDeeUiTranslations` (`postdee_text.dart`), so a new app-owned English message needs its Japanese text too. `apps/mobile/test/spanish_portuguese_ui_copy_test.dart` does the same for `spanishUiTranslations` and `portugueseUiTranslations` (each catalog is `postdee_copy_es.dart` or `postdee_copy_pt.dart` plus its `_create` and `_account` parts), so it needs Spanish and Portuguese text as well. The website front page (`apps/mobile/web/site/copy.js`) has the same seven languages on every site (Spanish and Portuguese were on the Staging site only until 2026-12-09).
- Show prices from App Store / Google Play product metadata. THB amounts in docs are Thailand reference prices, not the price in every country. Outside Thailand the store price is set from a higher THB base and converted by the store (owner): plans are the Thai price + 50 baht (since 2026-11-29), extra account sets the Thai price + 20 baht (since 2026-12-03); a newly opened country gets the same markups. The amounts per country are in `docs/PRODUCTION.md`.
- Store and send times in UTC (ISO-8601). Show and edit schedules in the user's local time zone.
- Accept international phone numbers (E.164) from the open launch countries (Thailand, the other ASEAN member states except Brunei and Timor-Leste, Australia, New Zealand, the United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, Micronesia, Papua New Guinea, Belize, and since 2026-12-09 Mexico, Colombia, Chile, the Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua and Brazil: 36 countries, listed in `apps/mobile/lib/features/auth/phone_verification_countries.dart`), plus each country's local format through the screen's country picker. Firebase's SMS region policy must allow the same list (`FIREBASE_SETUP.md`); open or close a country in both places together. Owner rule (2026-12-04): a country where Google Play cannot sell plans gets no verification SMS. The reverse does not hold (owner decision 2026-12-10): Google Play also sells plans in 14 island countries with a high fake-SMS fraud risk (Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada). They get no verification SMS and so no free welcome credits, and the phone screen tells sellers there that plans still work (`phoneSaleOnlyCountryPrefixes`). Sale countries may be wider than SMS countries, but the phone list and the Firebase SMS policy always stay the same list.
- Keep the AI caption output language separate from the app UI language and the clip's spoken language.
- Do not assume every social platform, API permission, or payment option exists in every country. Shopee Video and Lazada Video remain future targets.
- Opening a new country still needs its launch checklist for privacy, tax, consumer protection, store subscriptions, and platform policy.

Current state and remaining gaps are tracked in `ROADMAP.md` under "Global Readiness Plan".

## Retired Features (do not revive)

The owner removed these from the product. Code, tests, the history files under `docs/history/`, and dated sections that remain in `ROADMAP.md`, `ARCHITECTURE.md`, `README.md`, and `API.md` may still describe them; treat them as retired, not as current features, launch TODOs, or review targets. Do not re-add an entry point, package benefit, or marketing copy for them unless the user explicitly asks to bring one back.

| Feature | Status | What still exists and why |
| --- | --- | --- |
| AI video editing / auto editing (editor, subtitle burn-in, music and sound effects, beat sync, editing minutes and top-ups) | Navigation entry removed 2026-10-05 (Store link took its place); API retired 2026-10-24; code deleted 2026-11-29 (owner decision, no rollback switch) | Every `/ai-edits/*` request always answers `410 AI_EDITING_RETIRED` (`apps/api/src/modules/aiEdits/aiEditRetirement.ts`) for older app versions. `apps/mobile/lib/features/ai_editing`, the subtitle fonts and `assets/sfx` are gone. The pieces AI captions and the cover editor still use were moved: `apps/mobile/lib/features/uploader/caption_media/` (`CaptionAudioExtractor`, `CaptionVisualProxyExtractor`), `apps/mobile/lib/features/uploader/cover_video_timeline.dart` (`ReviewVideoTimeline`), `apps/mobile/lib/core/media/video_duration_probe.dart`, and `apps/api/src/modules/transcription/`. The `ai-edit-audio` upload purpose and the `AiEditUsage` table (with its store, for account deletion and admin history) stay. Bringing editing back means restoring it from git history. |
| Groq transcription/planning provider | Retired | Runtime configuration rejects Groq. Transcription uses ElevenLabs; captions use Gemini. |
| AI Clip Review | Removed | UI, `/clip-reviews` route, config, and provider code are gone; only false compatibility flags remain for older clients. |
| Social post analytics / statistics | Retired 2026-11-01; restored 2026-12-01 as "post stats" for paid plans only | The old analytics stays retired: authenticated `GET /analytics/summary` returns `410 ANALYTICS_RETIRED` and the legacy `canUseAnalytics` subscription field stays `false` for every plan, because older builds expect those shapes. Post stats are the current feature (owner decision 2026-12-01): Starter, Pro and Business (purchase or admin trial) see views, likes, comments and shares of posts published through PostProxy on Home, a stats screen and post detail, behind `POST_STATS_SYNC` (off by default, PostProxy only) through `GET /post-stats/*`, `stats` in `GET /posts/:id` and `subscription.postStats` (see `API.md`, "Post Stats"); Basic sees a teaser. Do not revive `/analytics/summary` or `canUseAnalytics` for it. Historical analytics stores and `PlatformPublish` metric columns remain for account deletion and publishing compatibility; do not delete publishing status records. Firebase app telemetry and error monitoring are separate and retain their existing settings. |
| Home monthly views/likes cards | Removed | Their analytics request was removed with them; social post analytics is now fully retired. |
| Credit add-on packs (post/caption top-ups, "แพ็กเกจเสริม" / "แพ็กเติม") | Sales retired 2026-11-24 (owner: Business then had unlimited posts, so packs were not needed; Business went back to a 700-post monthly limit on 2026-12-09, and packs stay retired) | `GET /billing/addons` reports sales off (`enabled: false`, `eligible: false`, every product off) and still shows leftover `addonPostUnits` / `addonAiCaptions`; `POST /billing/addons/confirm` and the RevenueCat webhook still credit a purchase that was already charged; leftover credits stay usable by Starter, Pro and Business (Business since 2026-12-09) and never expire; the add-on tables stay for purchase history and account deletion. The app has no add-on switch on the paywall and no "ซื้อแพ็กเติม" entry; out-of-quota prompts offer only upgrading. |
| Cover text and styling (text on the cover, font, weight, size, text/background colours, position) | Removed 2026-11-14 | The cover is one chosen video frame ("เลือกหน้าปก"), because most destinations cannot take a custom cover image (Instagram can, Facebook best effort, TikTok takes only a frame time, YouTube nothing). `CoverDesign` keeps its legacy text and style fields only so drafts saved by earlier builds still load; nothing draws them. |
| Caption templates (saved reusable caption text) | Removed from customers 2026-11-15 | Nobody could create one after the Account shortcut was removed on 2026-10-08, so Create post no longer shows the "เทมเพลตแคปชั่น" panel and no plan lists templates as a benefit. `GET/POST/DELETE /templates`, the `Template` table and account-deletion cleanup stay so older installed builds keep working and stored rows are still deleted with the account. `apps/mobile/lib/features/templates/templates_screen.dart` and the API client methods remain as unreachable compatibility code; the privacy policy still lists templates because stored rows exist until account deletion. |
| Automatic watermark (PostDee logo burned into the posted video) | Retired 2026-12-02 (owner): no plan includes it, nothing applies it | The renderer was deleted on 2026-12-02 after the render-speed work on the send pipeline landed: `watermark_video_processor.dart`, `_applyAutoWatermark`, `shouldApplyPostDeeWatermark`, the "applying watermark" publish stage and its copy are gone, and a trimmed send always cuts the seller's clip. `PublishDraft.watermarkEnabled` is still read and written (new drafts write `false`; a draft saved by an earlier build with the flag on keeps it when saved and sent, so its upload receipt still matches) so drafts saved by earlier builds load, and it stays in `publishMediaContentFingerprint` so their upload receipts still match; nothing applies it. The composer no longer reads the old growth-tool `auto_watermark` setting; `growth_tool_settings_store.dart` itself stays. The native Media3 logo overlay (`MediaRenderOverlay`, `MediaRenderer.kt`) is unused by the app but kept. The privacy policy still lists watermark settings among stored draft data because old drafts hold that flag. |
| Scissors on each split part in "คลิปที่แบ่งไว้" (the clip step of a split set) | Removed 2026-12-11, the day they landed (owner: a part is already adjusted while the clip is split, through "ปรับ" on the split screen) | Nothing; PR #634 was reverted. Only Staging test build 12324 had them. "ปรับ" on the split screen and the preview's scissors stay. |

The manual clip editor (`apps/mobile/lib/features/uploader/clip_editor_screen.dart`, added 2026-11-29) is a current feature, not the retired AI editor: it has no AI, subtitles, music or credits.

The files under `docs/history/` and dated sections in the other docs are a history log. When they conflict with this table, this table wins. When a feature is retired or restored, update this table in the same change.

## How to work with this project

Before modifying code or creating files every time, follow these steps:

1. Summarize your understanding of the task from the user's prompt briefly in Thai.
2. Check related files or structures first. Do not guess from file names alone.
3. Briefly explain the plan: what will be done, where to modify, and why.
4. If there's not enough information, ask only strictly necessary questions.
5. If safe assumptions can be made, state those assumptions and proceed.
6. Modify only the directly related parts. Avoid unnecessary changes.
7. Maintain the project's original style, naming, and structure.
8. Do not delete or overwrite other parts without checking first.
9. After modifications, verify using appropriate methods such as test, build, lint, validate, or re-reading the flow.
10. If verification commands cannot be run, state clearly what has not been confirmed yet.
11. When changing product plans, package rules, API contracts, or architecture direction, also check and sync the related docs: `ROADMAP.md`, `README.md`, `API.md`, `ARCHITECTURE.md`, and any relevant files in `docs/superpowers/plans`. A new environment variable also needs `apps/api/.env.example` and `docs/RENDER_ENVIRONMENT_KEYS.md`; an admin console change needs `docs/ADMIN_CONSOLE.md`; a plan, price, or data-handling change needs `docs/TERMS_OF_SERVICE.md`, `docs/PRIVACY_POLICY.md`, and `docs/PLAY_STORE_LISTING.md`. `README.md`, `ROADMAP.md`, `ARCHITECTURE.md`, and `API.md` describe the current state only: update their reference sections in place, and add a new dated delivery record at the top of the matching history file (`docs/history/README-history.md`, `ROADMAP-history.md`, `ARCHITECTURE-history.md`, or `API-history.md`), not at the top of the main file. A route, field, or error code must be documented in the reference part of `API.md` itself; a history record alone is not the contract.

## Mandatory Baseline and No-Regression Policy

These rules apply automatically to every bug fix, feature, refactor, and release task. The user does not need to repeat them.

Before changing code:

1. Identify the canonical integration branch, normally `main`, and verify the current branch, worktree, merge base, and ahead/behind state. If remote freshness cannot be verified, say so explicitly.
2. Do not implement on a stale branch when it would omit systems already present on `main`. Create a clean branch/worktree from the latest verified `main` and port only the intended changes. Never merge or copy an entire stale branch over newer code.
3. Preserve all uncommitted work. If the current worktree is dirty, do not reset, overwrite, or silently include unrelated changes.
4. Inspect the affected user flows, tests, feature flags, environment configuration, API contracts, database dependencies, and related documentation. Record which existing capabilities must remain working.

While changing code:

5. Add or update regression tests first, then make the smallest related patch. Do not replace a complete file with a version from an older branch.
6. Do not grow the giant files (`uploader_screen.dart`, `postdee_api_client.dart` and the others listed in `apps/mobile/test/file_size_budget_test.dart`). Put new code in its own file or a part file beside it, and split an area out when you are changing it anyway; never split a whole file in one go. Lower a ceiling in that test when you shrink a listed file.
7. Resolve merge conflicts by understanding and preserving the behavior from both sides. Never choose one side wholesale merely to make the conflict disappear.
8. For schema, API, configuration, entitlement, or external-service changes, keep backward compatibility and document the required migration/deployment order.

Before declaring the task complete:

9. Run targeted tests and the relevant full test, build, lint, type-check, and schema validation suites. A targeted test alone is not sufficient for a cross-cutting change.
10. Compare the final diff with the verified baseline. Check for unexpected deleted files, large unrelated rewrites, missing imports/routes/assets, changed feature flags, and lost capability wiring.
11. Build and smoke-test the exact branch and environment intended for delivery. Verify the app package, API base URL, Firebase project, feature flags, account/entitlement state, and database migration state so an environment mismatch is not mistaken for a missing feature.
12. Treat any unexplained regression, unexpected deletion, or unverified critical flow as incomplete work. Stop and report it instead of handing off or deploying.
13. Summarize the baseline used, capabilities preserved, tests run, environment tested, migrations required, residual risks, and whether anything was not verified. Merging, pushing, and Staging deploys follow the Standing Delivery Authorization below; any other outward action still needs the user's authorization.

## Standing Delivery Authorization

The owner granted this on 2026-11-12 for Codex and Claude Code. It replaces the earlier rule that every merge, push, and deploy waits for a fresh go-ahead. It removes the question, not the checks: everything in the main-first rule and the no-regression policy above still has to pass first.

Once a task's checks have passed, an assistant may do these without asking:

- Push its task branch and open or update its pull request.
- Claude Code reviews its own code before merging (owner decision 2026-12-11). For a pull request whose diff is not documentation only (as defined by the path filters in `.github/workflows/ci.yml`), Claude Code runs its built-in `/code-review` at the `medium` level on the task branch (its diff from `origin/main`) once the change is finished and before the push whose `ci.yml` run it intends to merge on, so fixes do not cost a second CI run. It fixes every Important finding (a regression test first when it is a code bug) or explains in the pull request why the finding is wrong; it fixes nits only when trivial; it reports pre-existing findings in its summary instead of widening the pull request. It reviews again if code changes after the review for any reason other than fixes for its findings or a merge of `main`, and records the level, the number of findings by severity and what was done with each Important one in the pull request. A higher level (`max`, `ultra`) or the paid managed Code Review service needs the owner first. The review adds to CI and to the checks above; it replaces none of them. Codex has no such command and is not bound by this step.
- Merge that pull request into `main` after every CI check on its latest commit is green. Read the check states yourself; `gh pr merge --auto` does not wait in this repository. The "Flutter Mobile" check appears only after "Backend API" ends, so wait until the `ci.yml` run itself is `completed` with conclusion `success` (`gh run list --workflow ci.yml --branch <branch> --limit 1`), not merely until the checks listed so far are green. Keep `[skip render]` in the merge subject.
- Since 2026-11-13 the repository is private and Actions minutes are limited. A pull request whose whole diff is documentation, as defined by the path filters in `.github/workflows/ci.yml`, gets no CI run by design. It may be merged once `git diff --name-only origin/main...HEAD` is confirmed to list only such files; that is not a "skipped" check. A pull request that touches anything else still needs every check green. The iOS build (`build_ios.yml`) is started by hand and is not one of these checks.
- CI no longer runs on pushes to `main`, so the green run of the pull request on its latest commit is the evidence for the merged code. That holds only when `main` has nothing the pull request lacks apart from documentation: after `git fetch origin main`, `git diff --name-only HEAD...origin/main` must list nothing, or only documentation files as defined by those path filters. Otherwise bring `main` into the branch and let CI run again before merging. Owner decision 2026-11-27, for a pull request that already had a fully green `ci.yml` run on an earlier head when `main` then gained code: the assistant may instead merge `main` into the branch, run `flutter analyze` and the affected tests locally on the combined code (the API suite too when `apps/api/` is involved), merge without waiting for a new pull request run, and then start one `ci.yml` run on the combined `main` (`gh workflow run ci.yml --ref main`) as the safety net, fixing at once if it fails. The merge of `main` must be free of conflicts or its conflicts understood, and a pull request whose CI has never been green still waits for green. Never push code straight to `main`; if it ever happens, start `ci.yml` by hand on `main` (`gh workflow run ci.yml --ref main`) and wait for green before anything is built or deployed from it.
- When GitHub Actions cannot start at all (owner decision 2026-11-30): the account's Actions minutes or billing are blocked, so `ci.yml` runs end `startup_failure` with no jobs, or their jobs carry an annotation saying they were not started because of payments or the spending limit. The assistant may then merge its own pull request on local evidence instead of a green run, without asking. This holds only when the pull request cannot be the cause: it changes nothing under `.github/`, and runs for other branches (or a `workflow_dispatch` on `main`) end the same way. Before merging, in a worktree whose tracked files are exactly the pull request's head commit (apart from the generated Windows plugin files that `flutter pub get` rewrites), with that head containing the `main` SHA being tested, run every step the pull request's `ci.yml` run would have run: for any change outside documentation, the Backend API steps (`npm ci`, `npm run prisma:generate`, `npm run typecheck`, the script checks and script tests listed in `ci.yml`, `npm run lint`, `npm run test`, `npm run build`, `npm run prisma:validate` with the `DATABASE_URL` from `ci.yml`, and `npm audit --omit=dev --omit=optional --audit-level=high`); and, unless the pull request changes only `apps/api/` and documentation, the Flutter Mobile steps (`flutter pub get`, the Staging CI guard tests in `scripts/test_prepare_staging_ci_defines.py`, `flutter analyze` and the full `flutter test`) with the workspace Flutter SDK. Every step must pass. A failing step is a failure to fix, and a step that could not run (no network, no Python) leaves the evidence incomplete, so the owner decides. Post the commands, their results, the head commit and the tested `main` SHA as a pull request comment, keep the race guard and `[skip render]`, and once Actions can start again, run `ci.yml` on `main` once (`gh workflow run ci.yml --ref main`) and fix at once if it fails. A run that started and failed, a pending run, and checks missing for any other reason still need the owner.
- Deploy the resulting `origin/main` commit to the Render Staging service by following `postdee-staging-deploy`.
- Upload the website built from that `origin/main` commit to the Staging site (Cloudflare Pages, `staging.postdee.link`) by following `postdee-web-deploy` (owner decision 2026-11-30). This covers the upload only. Changing Firebase authorized domains, the R2 CORS rule, DNS, or Cloudflare zone settings, signing Wrangler in with wider scopes, and any upload to the Production website (`app.postdee.link`, since 2026-12-01) still need the owner first.

Afterwards, report what was pushed, merged, or deployed, with the pull request number, commit SHA, and deploy ID.

Still ask the owner first for:

- Anything that touches Production: deploying or resuming it, changing its environment variables, or dropping `[skip render]` from a `main` commit.
- Store uploads and releases (Google Play, App Store).
- Environment-variable changes on any service, and real-account publishing tests (`postdee-publish-e2e`).
- Merging while a check is failing, pending, or skipped (a "Flutter Mobile" check skipped because the pull request changes only `apps/api/` and documentation is by design and is not such a case, and neither is the Actions block above, which local evidence covers), and merging or closing a pull request that belongs to the other assistant or the owner.
- Force pushes, history rewrites, and deleting branches, worktrees, or data.
- Shared-device actions under main-first rule 5 and the "never do" list in `postdee-android-build`.

An instruction from the owner in the current task, such as "wait" or "do not merge yet", overrides this authorization until they release it.

## Language and Explanations

- Explain simply for the user to understand, as the user might not have a coding background.
- Use Thai as the primary language.
- Do not explain theories unnecessarily long. Focus on actual actions and impacts.
- If there are risks to data, security, or existing systems, inform the user before proceeding.
- The owner does not read code (restated 2026-11-30). Do not ask the owner to choose between technical mechanisms such as a tool, a flag, or a deploy method. Choose the safe default yourself, say in plain Thai what you chose and why, and ask only about what the owner can judge: what customers or testers will see, cost, risk, and timing. An approval question should be answerable with yes or no, and should say what will happen, what could go wrong, and how it would be undone.

## Main Structure

```text
apps/
  mobile/  Flutter mobile app
  api/     Express + TypeScript + Prisma backend
```

## File Modification Rules

- Use `apply_patch` for manual file modifications or creation.
- Use `rg` or `rg --files` first when searching for files or text.
- Do not use destructive commands like `git reset --hard`, `git checkout --`, or recursive delete unless explicitly instructed by the user.
- Many linked worktrees share this repository, so confirm which worktree and branch you are in (`git rev-parse --show-toplevel`, `git branch --show-current`) before editing, and remember that ignored or generated files do not appear in `git diff`.
- If you find files that already have changes, assume they might be the user's work and do not revert them yourself.

## Project Skills

Reusable workflows live in `.agents/skills/<name>/SKILL.md`, which Codex reads. `.claude/skills/<name>/SKILL.md` is a pointer for Claude Code with the same `name` and `description`. Skills add workflow detail only; this file remains the rulebook and wins on any conflict.

| Skill | Use for |
| --- | --- |
| `postdee-dev` | Code map and choosing the right workflow skill |
| `postdee-android-build` | Building and installing Staging builds without losing device data |
| `postdee-api-schema-change` | API contract and Prisma changes, including opt-in database tests |
| `postdee-ui-design` | Screens, theme tokens, design preferences, supported interface-language copy |
| `postdee-pr-delivery` | Pull request, CI wait, merge into `main`, and the check of `main` afterwards |
| `postdee-staging-deploy` | Render Staging deploys and environment variables |
| `postdee-web-deploy` | Building and uploading the Staging website, or with the owner's approval the Production website (Cloudflare Pages) |
| `postdee-publish-e2e` | Controlled real-account publishing tests |
| `postdee-release-check` | Go/no-go report before Production or a store release |
| `postdee-production-release` | Owner-approved Production API deploy and Google Play release |

When a helper script, service, or workflow that a skill describes changes, update the skill in the same change. Keep each pointer's `description` identical to its canonical skill.

## Backend

Location: `apps/api`

Current Stack:

- Node.js
- Express
- TypeScript
- Prisma
- PostgreSQL schema
- Redis + BullMQ queue adapters
- Mock, Cloudflare R2, and legacy S3 video storage adapters
- Off/mock/OpenAI/Gemini support-chat helper (Dot in code; members and the admin console see น้องดี, or Dee outside Thai, since 2026-12-09), off by default and switched on by an owner in the admin console (`SUPPORT_BOT_PROVIDER=gemini`, added 2026-12-09, reuses the caption key with `gemini-3.5-flash-lite` and a `gemini-3.1-flash-lite` backup)
- Mock and Gemini caption adapters (Standard and Smart tiers with a hedged Gemini backup model), ElevenLabs transcription, and legacy OpenAI adapters; Groq is intentionally rejected by current runtime configuration
- Mock/Firebase auth plus Firebase Admin push adapter
- Memory/Prisma stores, PostPeer publisher, PostProxy connections and publishing (`src/modules/postProxy`, `SOCIAL_PUBLISHER=postproxy`, switched on for Staging through a Render Dashboard value on 2026-11-24 while `render.staging.yaml` still pins `disabled`, and on Production since 2026-12-01 with `render.yaml` pinning `postproxy`; free members post through PostPeer with `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`, and both services share one PostProxy account without BYOK keys), and RevenueCat billing adapters
- Sentry error monitoring (`src/monitoring`), opt-in: off unless `SENTRY_DSN` and `SENTRY_ENVIRONMENT` are set; an optional read-only `SENTRY_SIGNALS_TOKEN` lets Dot and the admin console read recent Sentry issues

Main verification commands:

```powershell
cd apps/api
npm.cmd run lint
npm.cmd run test
npm.cmd run build
$env:DATABASE_URL='postgresql://postdee:postdee_password@localhost:5432/postdee?schema=public'; npm.cmd run prisma:validate
```

A change to the public Store link pages (`src/modules/linkInBio/` styles or renderer, `shared/profile-templates.json`, profile fonts, decorations or platform logos, or the page's security headers) also runs `npm.cmd run check:store-link-pages`, which opens every design in Chromium, Firefox and WebKit with axe-core. It is local only, not part of CI; see `docs/STORE_LINK_BROWSER_CHECKS.md`.

To verify Prisma helper files:

```powershell
cd apps/api
npx.cmd tsc --noEmit --target ES2022 --module NodeNext --moduleResolution NodeNext --esModuleInterop --skipLibCheck prisma\seed.ts prisma.config.ts
```

## Mobile

Location: `apps/mobile`

Current Stack:

- Flutter mobile app with light/dark themes (light is the default)
- The same code builds as a website (wide screens use a left sidebar instead of
  the bottom navigation; posts are created on a separate browser page, while
  trimming, splitting and buying plans stay in the mobile app)
- Bottom navigation: Home, Calendar, Create post, Store link, and Account
- Full-screen create-post flow with AI captions (Automatic or a chosen output
  language), saved channel sets on the channels step
  (up to 3 per account, stored on the account), local clip splitting within the same wizard,
  per-clip schedules (compact part rows and a whole-set time helper),
  optional per-channel schedules for a single clip (one
  post per channel sharing one upload), publishing, caption edits on scheduled posts,
  notifications, billing, and post delivery results
- Store link: one public profile page per account; Simple themes are free,
  3D/Cartoon/Premium themes need an active Starter/Pro/Business plan
  (purchased or admin trial)
- Support chat with app-owned stickers, pictures (JPEG/PNG/WebP up to 1 MB,
  kept 30 days) and typing dots both ways (the Dot AI helper stays off until
  an owner enables it) and
  service status notices. Writing in the chat is for paid plans (owner
  decision 2026-12-09); the free plan reads its chat and gets the team's
  email address (`postdee.support@gmail.com`) instead of the message box
- App interface in Thai, English, Vietnamese, Filipino/Tagalog, Japanese, Spanish and Portuguese with a saved language preference
- One-time age confirmation after sign-in and before onboarding: a self-declaration (age of majority where the member lives, at least 18; no date of birth), kept per account on the device and recorded through `/account/age-confirmation`
- App telemetry and error reporting (`lib/core/monitoring`): Firebase Analytics and Crashlytics run only when Firebase is on (`ENABLE_FIREBASE_AUTH=true` and Firebase initialized); Sentry is opt-in through a `SENTRY_DSN` build define and then takes over Dart error reporting while Crashlytics keeps native crashes. This is app telemetry, not the retired social post analytics
- TikTok ad measurement (2026-12-10, owner): TikTok's App Events SDK (`lib/core/monitoring/postdee_ad_measurement.dart`, `TikTokAdMeasurement.kt`) tells TikTok Ads Manager which of PostDee's TikTok ads led to an install, a sign-up or a purchase. It runs only in Android store builds whose `production.local.json` sets `TIKTOK_APP_ID` and its `TIKTOK_APP_SECRET` (the App Secret Events Manager shows once; the SDK signs event uploads with it, and the build refuses an ID without it; an empty ID keeps it off; Staging, iOS and the website never run it), and starts only after a signed-in member passes the 18+ confirmation. The manifest keeps the `AD_ID` permission for it, so Play's Advertising ID and Data safety answers say so (`docs/PLAY_STORE_LISTING.md`). The app still shows no ads
- Own clip picker on Android (2026-12-13, owner): "เลือกวิดีโอ" and the
  editor's add clip open a TikTok-like grid of the videos stored on the
  phone with an album menu (`features/uploader/clip_gallery/`,
  `ClipGallery.kt`), so cloud-only clips never download first; "เลือกจาก
  ที่อื่น" and a refused permission fall back to the phone's own picker. It
  needs `READ_MEDIA_VIDEO`, which Staging builds always declare and a store
  build only with the Gradle property `postdeeClipGallery=true` (pass
  `--android-project-arg=postdeeClipGallery=true`; an `ORG_GRADLE_PROJECT_`
  variable is missed by a Gradle daemon already running), after Google
  Play approves the declaration (`docs/PLAY_STORE_LISTING.md` §6.2); other
  builds keep the phone's picker
- Manual clip editor (2026-11-29): add clips, trim the head or tail, split,
  crop and delete pieces, with undo; no AI, text, music or stickers. On
  phones it replaces the "เลือกช่วงคลิป" trimmer of trim to fit (owner
  decision 2026-11-30): picking a clip does not open it and the clip step has
  no "ตัดต่อคลิป" button. A plain part goes only to the channels being
  trimmed; a split, delete, crop or added clip makes one new file on the
  phone that replaces the clip on every channel, after the seller agrees; see
  `clip_editor_screen.dart` and `uploader_clip_editor.dart`. The composer's
  full-screen preview ("watch clip" and the review's "พรีวิว") has scissors in
  its top-right corner (owner request 2026-12-02) that open the editor with
  no channel limit for a clip of any length; any edit there, a plain trim
  included, makes a new clip for every channel (`uploader_video_preview.dart`).
  "ปรับ" on a part of a split clip opens the same editor on that part (owner
  request 2026-12-04): edges stay between the parts beside it, crop is
  greyed out, no clip can be added, and Next needs one piece
  (`clip_split_part_editor.dart`, `clip_editor_part.dart`)
- Sending in the background (2026-12-11, owner): on Android a member may leave the app while a post is
  prepared and uploaded; the send page starts a `dataSync` foreground service with a progress
  notification (`BackgroundSendService.kt`, `postdee_background_send.dart`). Changing its service type
  or permissions needs the Play Console foreground service declaration updated too
  (`docs/PLAY_STORE_LISTING.md`, 6.1)
- Reminder channels (2026-12-16, owner; `REMINDER_CHANNELS`, on in Production since 2026-12-21): the account type sheet adds an Instagram personal account or a Facebook profile or group by name (since 2026-12-18 each is its own platform, `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`, so an account set holds one of each kind beside its automatic Instagram and Facebook Page), Create post sends them as their own post in the send group, and a `post_reminder` push, notification or Home card opens `features/reminders/reminder_finish_screen.dart`, which downloads the clip, copies the caption and hands the clip to Instagram or Facebook (`ReminderShare.kt`; gallery and share-sheet fallbacks) before the member answers posted or not (since 2026-12-17 a reminder post may also carry an optional first comment, which the finish screen copies on request, and a private note to self it shows; neither is ever posted by PostDee); the website and iPhone only show the caption
- AI video editing is retired; see Retired Features above

Note: Use the workspace Flutter SDK at `.tools/flutter/bin/flutter.bat` in the root checkout (Flutter 3.44.1 / Dart 3.12.1, the version CI pins). It is gitignored, so a linked worktree does not contain it; find the root with `git rev-parse --path-format=absolute --git-common-dir`. A global `flutter` on `PATH` may be a different version. Do not claim `flutter analyze` or `flutter test` passed if they haven't been actually run.

Commands (replace `<root>` with the root checkout path):

```powershell
cd apps/mobile
<root>\.tools\flutter\bin\flutter.bat pub get
<root>\.tools\flutter\bin\flutter.bat analyze
<root>\.tools\flutter\bin\flutter.bat test
```

## Guidelines for Adding Features

- Start with tests first for new behaviors or bug fixes.
- Implement the smallest possible code that makes the tests pass.
- Do not add or switch on a real integration (RevenueCat or App Store / Google Play billing, Gemini, ElevenLabs, OpenAI, Cloudflare R2 or S3, Firebase, Sentry, PostPeer, or social platforms) without credentials and a security plan.
- For mock adapters, state clearly that it is a scaffold, not production.
- For user-related routes, always be careful with user scope.
- Customer-facing text must not name the outside providers, models, or internal products PostDee runs on (owner decision 2026-11-13). This covers app UI and notifications, the in-app legal summaries, the legal drafts `docs/PRIVACY_POLICY.md` and `docs/TERMS_OF_SERVICE.md` with their English translations (`.en.md`), store listing copy, and public pages. Describe the category instead, for example "an external AI provider", and keep saying what data is processed and why. Google, Apple, the App Store, Google Play, and the social platforms a member connects stay named. The provider behind each category is listed in the internal register in `docs/PLAY_STORE_LISTING.md`; internal docs, code, and logs keep the real names.
- The full legal drafts exist in Thai (`docs/PRIVACY_POLICY.md`, `docs/TERMS_OF_SERVICE.md`) and as English translations (`docs/PRIVACY_POLICY.en.md`, `docs/TERMS_OF_SERVICE.en.md`, added 2026-11-14). The Thai text prevails and the two must say the same thing: change both languages in the same change, section for section, keep the `TODO` and `PLACEHOLDER` markers in step, and keep the in-app legal summaries in agreement with them.

## Summary Upon Completion

Every time a task is finished, summarize in Thai:

- The cause of the problem or reason for the action
- What was modified
- Which files were changed
- What has been verified
- Are there any remaining risks or next steps to take
