# PostDee Subscription Packages Plan

> Status: planning source of truth for package positioning. Do not treat this as fully implemented behavior until the matching backend and mobile gates are updated.

> Free plan change (2026-12-07, owner decision; contract in `API.md`): Basic no
> longer gets 3 post units a month. After phone verification it gets one free
> welcome grant of 5 post units and 5 AI caption credits, valid for 30 days, once
> per phone number and per account, never refilled. The Basic figures below
> (3 posts a month, 0 AI captions) are history.

> Package rules change (2026-11-24, owner decisions; details in `API.md`,
> "Package rules (2026-11-24)"): every plan includes 1 account set and more
> sets are bought monthly (2nd 99 THB, 3rd 89 THB, 4th-10th 79 THB each, up to
> 10 in total; Basic and trial-only members cannot buy). Monthly post units are
> Basic 3 / Starter 120 / Pro 250 / Business unlimited; AI captions stay
> 0 / 50 / 120 / 220. Add-on packs (the Top-up section below) are retired from
> sale; already-bought credits stay usable by Starter/Pro and never expire.
> Every plan may post at most 15 posts per connected account per platform in
> any rolling 24 hours, and at most 5 TikTok inbox drafts within those.

> Analytics retirement (2026-11-01): social post statistics are removed from all
> plans, onboarding, post details and publish results. The compatibility field
> `canUseAnalytics` is always `false`; authenticated `GET /analytics/summary`
> returns `410 ANALYTICS_RETIRED`. Historical data cleanup and publishing
> records remain, with no migration. Firebase app telemetry is separate.

> Shop-link limits update (2026-10-26, implementation candidate): one page per
> account remains. Basic/free allows 2 links, Starter 199 THB/month 7, and Pro
> 299 THB/month 20. New draft additions count all stored links, including
> disabled links; each publish/update counts only the enabled payload. Keep
> existing over-limit drafts editable and published pages unchanged until the
> next explicit publish of a permitted subset. Effective active trials retain
> their existing rights; expired paid access falls back to Basic without another
> valid entitlement. API enforcement and additive `subscription.maxProfileLinks`
> precede Mobile; no schema migration, new dependency or provider is needed.
> The [shop-link plan](2026-10-26-shop-link-plan-limits.md) defines fresh checks,
> compatibility and pending verification. This note is not a delivery receipt.

> Caption metering update (2026-10-25, implementation candidate): monthly
> allowances remain Starter 50 / Pro 120 credits; advanced AI captions cost one
> credit per selected channel (1–4), while shared and legacy keyword requests
> cost one. One provider operation still produces a set. New Mobile confirms
> the displayed cost with `expectedCredits`; older multi-channel clients need
> an update. Whole-batch reservation/refunds and coordinated rollout are in the
> [credit-per-channel plan](2026-10-25-caption-credit-per-channel.md). No price,
> add-on quantity, schema or migration change; this note is not deployment proof.

> Historical product update (2026-10-05): a hosted profile link replaced AI
> video editing. The original shared 20-link package policy is superseded by
> the 2026-10-26 2/7/20 candidate above. AI caption quotas and existing prices
> stay the same; editing-minute quotas and top-ups remain retired from the
> active mobile offer. Earlier public deployment/migration records below keep
> their original scope.

> Reliability update (2026-10-09, Staging API): quota limits and package rules
> stay unchanged. Failed caption providers refund only their exact reservation;
> fallback responses identify `isFallback` and `quota.charged`. A failed usage
> recount keeps the last known conservative count with `usageRefreshPending`.
> Mobile prices come from the store and pending purchases are rechecked without
> starting a second purchase. Verification and release order are recorded in
> `2026-10-09-system-audit-fixes.md`; API `85ef2a9` is Live on Staging with both
> additive migrations applied. Native payment/provider acceptance remains open.

> AI entitlement update (2026-10-09, implemented; automated checks pass): after
> a successful subscription GET denies AI access with RevenueCat enabled, Mobile calls
> the existing authenticated server resync once per Generate action, then use
> a fresh GET rather than the resync reply's plan. Paid users, disabled
> RevenueCat and a failed initial GET skip it. Failure keeps the paid gate
> closed with a Thai verification error and manual retry. No purchase, SDK
> Restore, free grant, price, tier, quota or API/schema change is introduced.
> Owner/source guards and existing Starter mode / Pro frames stay unchanged.
> The exact-source Staging APK is built and installed; native Free/denied gating
> and button usability pass. Live HTTP sequencing and active-paid
> reconciliation/generation remain unverified. Results and delivery limits are
> recorded in the audit plan.

> Subsequent Staging delivery (2026-10-09): audit source `c8e463d` passed
> exact-source CI `37918977276` and is Live on Render deploy
> `dep-db4ccku0tbcc73dtlasg`. The installed `24266aa` APK has the same runtime.
> Prices, tiers, quotas, API/schema/environment, `main` and Production remain
> unchanged. Live HTTP sequencing and active-paid AI remain unverified; the
> chronological audit receipt records the delivery evidence.

> Caption-style follow-up (2026-10-09, verification in progress): optional
> `writingStyle` adds tone/length/emoji and up to three trimmed examples of
> 500 UTF-16 code units each, without changing tiers, rights, prices or quotas.
> Mobile remembers settings/eligible human edits per account on this device;
> the visible switch defaults on, off excludes examples, and clear memory keeps
> manual settings. Only edited accepted non-fallback AI on caption Next to
> platforms, same owner/source with review cleared, is remembered. Successful
> account deletion clears that owner's profile. Examples accompany explicit AI
> generation as untrusted style data, not clip facts or a cloud/social-history
> profile. Deploy API before Mobile; old servers ignore style. Automated checks
> and the local `089dcb52` APK build pass. Staging API source `7d568458` is Live;
> the new APK remains uninstalled to preserve the open form. Native, real paid
> AI/style-quality and live HTTP verification remain pending. Exact-source CI
> and deployment are recorded in the audit follow-up.

> Scheduling update (2026-10-08): Starter allows up to 14 days ahead, and Pro
> allows up to 30 days ahead. New schedules and reschedules use the current
> plan and current request time. Previously accepted queue entries keep their
> original time after the policy change or a downgrade. No data migration or
> R2 lifecycle/retention change is required by this package rule.

> Scheduling update (2026-12-09, owner): Starter allows up to 10 days ahead,
> Pro 15 days and Business 30 days. The same rules apply: accepted queue
> entries keep their time and only new schedules and reschedules are checked.
> The billing status now sends `maxScheduleAheadDays` and the error body of
> `SCHEDULE_LIMIT_EXCEEDED` carries the same number.

> Security rollout (2026-10-13): add authenticated purchase-readiness protocol 1
> before a new RevenueCat SDK buy, preserving current pending-confirmation and
> retry behavior. Keep owner-fenced legacy GET preparation during this additive
> stage; a read-only GET cutover requires retiring incompatible buying builds.
> No package price/benefit or provider flag changes. Current-main source port,
> API tests/build and Flutter tests/analyze pass; exact APK/device delivery is
> complete for Staging runtime `9244f16` / Emulator APK8017 basic smoke. Real
> purchase/restore and OTP acceptance remain separate gates.
> See `2026-10-13-security-main-delivery.md`.

The scheduling release uses the existing subscription `plan` and `canSchedule`
contract; it does not add a billing field, change prices/quotas, or migrate queued
rows. Deploy the API enforcement before distributing the matching mobile build.
An older mobile build may still offer Starter dates beyond 14 days, but the API
rejects a new request beyond the current entitlement. Existing accepted entries
continue through the original worker flow after a downgrade; Basic users can
view or cancel them but need a paid plan to submit a new schedule or reschedule.

## Package Goals

Keep the packages easy for Thai sellers to understand:

- **Starter 199 THB/month**: practical daily posting and lightweight AI help.
- **Pro 299 THB/month**: growth, advanced AI, and serious shop/team workflows.

Avoid duplicate feature names that confuse users. In particular, **AI audio clip review is paused and should not be sold as a separate Starter or Pro package feature for now**.

## Starter 199 THB/month

Starter should feel useful enough for a small shop's daily posting work.

- 120 post units per month.
- Post unit counting: 1 platform = 1 unit.
  - Example: one video posted to TikTok, YouTube Shorts, Instagram Reels, and Facebook Reels uses 4 units.
  - After that example, Starter would have 116 units left.
- Schedule posts up to 14 days ahead.
- Calendar view for scheduled posts.
- Caption templates.
- AI caption from real clip, audio-only: 50 caption credits per month.
  - The user uploads/selects a video first.
  - AI listens to the clip audio and uses the real spoken content.
  - AI should infer language and market from the selected clip automatically.
  - Optional guidance is the override path for a seller who wants a specific
    language, market, or style.
  - Output must include SEO wording, hashtag suggestions, caption options, and hook ideas.
  - Each selected AI channel costs one credit; shared-caption generation costs
    one. Pressing generate/change again consumes the same selected cost.
  - Do not sell a separate prompt-only caption generator as the main package feature.
- Auto watermark.
- EP clip splitting UI and future simple EP workflow.
- One hosted profile page with up to 7 links (Basic/free has 2; Pro has 20).
  These are the 2026-10-26 candidate limits; stored-link additions and enabled
  publication payloads follow the preservation rules above.
- Social post analytics is retired for every plan.
- No hashtag radar.
- No AI comment center.
- No viral alert.
- No AI video review.
- No team and editor access.
- No separate AI audio clip review feature.

## Pro 299 THB/month

Pro should be the plan for serious sellers, creators, and shops that want to grow.

- 250 post units per month.
- Post unit counting remains 1 platform = 1 unit for reporting consistency.
- Schedule posts up to 30 days ahead.
- Calendar view for scheduled posts.
- Caption templates.
- AI caption from real clip, audio + visual frames: 120 caption credits per month.
  - AI listens to the clip audio.
  - AI can also inspect selected video frames/images from the clip.
  - AI should infer language and market from the selected clip automatically.
  - Optional guidance is the override path for a seller who wants a specific
    language, market, or style.
  - Output must include SEO wording, hashtag suggestions, caption options, and hook ideas.
  - Each selected AI channel costs one credit; shared-caption generation costs
    one. Pressing generate/change again consumes the same selected cost.
  - Do not sell a separate prompt-only caption generator as the main package feature.
- Auto watermark.
- EP clip splitting.
- Hashtag radar.
- AI comment center: sentiment summary and reply drafts.
- Viral alert notification.
- Future video insight can be considered later only if it does not reintroduce
  the removed standalone AI Clip Review product.
- One hosted profile page with up to 20 custom links. Click or campaign
  insights remain future work and are not sold as an active benefit.
- Team and editor access.
  - The shop owner can invite an admin/editor to help prepare uploads, captions, and scheduled posts.
  - Editors must not see the owner's TikTok, YouTube, Instagram, or Facebook passwords/tokens.
  - Recommended first version: simple owner/editor roles, invite by email, revoke access, and basic activity log.
  - If future agency workflows need many brands, approval chains, or client billing, create a separate Agency plan later.
- No separate AI audio clip review feature.

## Top-up

- AI editing-minute top-ups are no longer offered in the current mobile product.
- Post/caption add-on packs are retired from sale since 2026-11-24 (see
  Retired Features in `AGENTS.md`); the rest of this section is history and
  still describes how leftover credits are spent.
- Post/caption add-on (2026-10-21): a repeatable, one-time 49 THB purchase adds
  100 post units and 50 real-clip AI caption credits for effective Starter
  and Pro members. It does not change the subscription or unlock another tier.
- Purchased credits never expire. Included UTC calendar-month quota is consumed
  first, then the purchased balance. One video sent to two destinations costs
  two post units. A Basic downgrade preserves purchased credits until paid
  membership resumes; no purchase or bank spending is available to Basic.
- Starter keeps audio-only captions; Pro keeps audio with frames. Monthly
  included limits remain separate from purchased balances. Refunds revoke the
  grant without deleting usage/posts or forgiving purchased credits already
  spent. Release/rollback returns the original allocation across month resets.
- Store products, RevenueCat routing, a database migration and backend rollout
  must be ready before enabling purchases. The initial server gate is off;
  native store acceptance remains a separate release check. See
  `2026-10-21-nonexpiring-post-caption-credits.md` for delivery status. Disabling
  new sales preserves use of existing credits for effective paid members.
- Android and iPhone share this non-expiring policy, superseding the original
  unshipped monthly-expiry prototype. Both native purchase/refund paths require
  store configuration and acceptance checks before sale. Existing subscription
  purchases remain supported by their existing path.

## Paused / Removed From Package Marketing

### AI audio clip review

Do not include "AI audio clip review" in Starter or Pro package lists for now.

Reason:

- It overlaps with AI caption from real clip and the ElevenLabs/Gemini auto
  editing flow.
- Users are more likely to understand "AI caption from your clip" than a separate "audio review" feature.
- Future direction: merge useful audio-review ideas into AI caption from a real clip transcript.

The active Clip Review UI, `/clip-reviews` backend route, backend config, and
internal mock/provider code have now been removed from the app path. Useful
ideas such as hooks, SEO wording, and hashtag suggestions should be rebuilt
inside real-clip captioning instead of kept as a separate review feature.

## Current implementation status

### Plan-specific scheduling verification (2026-10-08)

- Baseline: fresh `origin/main` and HEAD `2e5801a18358df716dec5f86f4b805b6f00aa02e`
  on `codex/integrate-pending-main-work`. Initial local verification includes
  preserved uncommitted app-first OAuth work. The scheduling release excludes
  that separate patch; its clean-source checks and deployment are recorded below.
- Backend files: `subscriptionEntitlements.ts`, `postRoutes.ts`, and
  `postRoutes.test.ts`. Mobile files: shared `post_schedule_policy.dart`,
  Uploader, Calendar, Paywall, Profile FAQ, and Legal Document screens, plus
  policy/uploader/calendar/paywall/legal/app widget tests. The app layout test
  uses the existing shell subscription injection for a known Pro fixture.
- Targeted backend tests: 76 pass; full API suite: 1,621 pass. API build,
  Prisma schema validation, and seed/config TypeScript checks pass. Deferred
  plan changes and lookup failures are checked before accepting a new schedule
  inside the owner mutation boundary; existing matching requests still replay.
- Compiled API local HTTP smoke passes Starter +14 days and Pro +30 days,
  rejects each boundary +1 ms, preserves an accepted +20-day queue after a
  downgrade, replays the same request on Basic, keeps the old time after a
  rejected move, and checks Basic cancellation plus foreign-owner isolation.
  All adapters used by this smoke are local mocks; no social platform is called.
- Mobile targeted tests: 104 pass; final full Flutter suite: 1,628 pass;
  analysis reports no issues. Coverage includes refreshed plan limits,
  unknown/Basic plan blocking, preserved old queue/draft dates, interrupted
  subscription lookup on disposal/account switch, and elapsed-time messages.
- The validated Staging helper builds the combined working tree successfully;
  this initial APK includes the separate app-first patch and is not the scoped
  scheduling release artifact.
  APK metadata: `com.postdee.postdee_mobile.staging`, `0.1.0-staging`, min SDK 24,
  target SDK 36. Signature verification and the Firebase Android OAuth debug
  certificate match pass. API base is the Staging URL; Firebase Auth is enabled
  and local mock auth is disabled. APK size is 303,517,278 bytes with SHA256
  `19DEA44B4779063B785277FE5FD98FF59A96E4D9DD5AC9D38DEB38003F6F1648`.
- No database migration, credentials, R2 retention policy, plan prices, or
  provider flags change. At this initial local check, the new APK is not
  installed over the user's app and the API is not deployed. The scoped release
  is recorded below. Real scheduled provider publishing and physical
  Android/iPhone verification remain release gates.
- Local logs: `artifacts/schedule-policy-full-flutter-test-final.log` and
  `artifacts/schedule-policy-staging-build.log`. Logs/artifacts remain untracked.
- A lost original POST response followed by a lower entitlement can still
  prevent the mobile draft from submitting its old time again. Keep the draft
  and check Calendar before creating a replacement; an already accepted server
  queue entry remains intact and server matching-request replay is preserved.

- Active purchase screens must list only benefits that work end to end in the
  current app. EP splitting, hashtag radar, viral alerts, and team/editor
  access remain roadmap items and must not appear as included benefits until
  their mobile, backend, and provider flows have been verified.

- The core package rules in this plan are implemented and covered by backend
  tests: Starter has 120 post units and 50 clip-caption generations, Pro has
  250 post units, 120 clip-caption generations, and 200 AI-editing minutes.
  Post usage counts selected platforms and Starter scheduling is enabled.
  Remaining production work:
  - AI caption from real clip now has a mock-safe endpoint and memory/Prisma
    quota ledger options, plus transcription-backed language/market context.
    Production still needs real R2/ElevenLabs/Gemini clip testing and the Prisma migration
    applied and verified against a real PostgreSQL database.
  - Team and editor access needs Pro entitlement checks, invite records, role permissions, revoke access, and an activity log.
  - Social account credentials/tokens must stay owner-scoped and never be exposed to invited editors.
  - Prompt-only AI caption entry points should be removed, hidden, or changed into optional extra guidance after a clip is selected.
  - AI audio review entitlement/marketing should stay removed or hidden.
- Mobile currently needs updates before this plan becomes real behavior:
  - Package copy should match this plan.
  - `PostDeeApiClient` can call the real-clip caption endpoint. Upload AI
    caption UI requires a selected clip first, keeps language/market automatic,
    and shows audio-only for Starter and audio+visual-frame mode for Pro.
  - Profile or settings should show Team and Editor Access as a Pro 299 feature.
  - Starter/paywall screens should make it clear that team access unlocks in Pro.
  - Any separate AI audio review UI should stay removed unless it is renamed into a future clip-based caption workflow.
  - Profile and paywall screens should show clear Starter vs Pro differences.

### Scoped scheduling delivery (2026-10-08)

- User authorized push/deploy. Source `8aa84443734d893d44fe404f1fe5ed58dce27492`
  is pushed to `origin/main` from baseline `2e5801a`. The release contains only
  scheduling policy, related screens/tests, and policy documentation. Separate
  uncommitted app-first OAuth files and their documentation remain preserved
  in the integration worktree; generated Windows files and artifacts are not
  committed. No files, routes, existing queue entries or dependencies are removed.
- Exact-source [CI](https://github.com/NOI56/PostDeeMobile/actions/runs/37791964615)
  succeeds: API 1,621 tests across 107 files, 22 template-generator tests,
  build/schema/production audit, plus Flutter analysis and 1,610 tests. The
  scheduling API blobs match the previously verified compiled local HTTP smoke.
  [Unsigned iOS build](https://github.com/NOI56/PostDeeMobile/actions/runs/37791964612)
  and artifact upload succeed at the same source. No signed iPhone build or
  physical-device acceptance is claimed.
- Clean-source local Flutter tests (1,610), analysis and validated Staging APK
  build pass in the `main` worktree. APK is `com.postdee.postdee_mobile.staging`,
  version `0.1.0-staging`, min SDK 24/target SDK 36, 289,699,911 bytes, SHA256
  `DF91BBB33DC6B0B93A76FED3702CD71B6BF1B8DE8EAB14087CAA19B5968D3EA8`.
  Signature verification passes with the existing Firebase-matching debug
  certificate. API base is `https://postdee-api-staging.onrender.com`; Firebase
  Auth is enabled, local mock auth is disabled and the existing validated
  RevenueCat Test Store overlay is used. The APK is not installed over the
  emulator in this release. Local evidence is in
  `apps/mobile/artifacts/schedule-main-{flutter-test,flutter-analyze,staging-build}.log`.
- Render [deploy dep-db3qgqmi0phs73b71tl0](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-db3qgqmi0phs73b71tl0)
  is Live at the exact source above, instance `8cg7w`; build/start succeeds,
  fourteen existing migrations are present and none are pending. The read-only
  live Shell imports the compiled entitlement module and confirms
  `BASIC: 0, STARTER: 14, PRO: 30`, source SHA and API tree
  `5d2ed3724765bc3183a104b99ac930945fb3cfd5`.
- After deployment, `/health` and `/ready` return `200`; database/queue checks
  are `ok` and readiness is `no-store`. Anonymous `/posts` and
  `/publishing/readiness` return `401`. Publishing remains disabled and the
  memory queue remains on the existing single instance. No customer post,
  purchase, quota, credentials, R2 lifecycle, environment or Production write
  is performed. Actual scheduled social-provider acceptance remains unverified
  while Staging publishing is disabled.
- Deployment screenshot and redacted receipt stay local under
  `artifacts/schedule-release`. Any later documentation-only delivery commit
  does not change the deployed API tree and does not require another deployment.
