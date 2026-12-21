# ROADMAP.md

This file is the current product plan. Dated delivery records are kept,
newest first, in [docs/history/ROADMAP-history.md](docs/history/ROADMAP-history.md);
add new ones there, not here. The "Retired Features" table in
[AGENTS.md](AGENTS.md) wins over anything in either file.

## Phase 1: Core App

Goal: make the first usable PostDee MVP work end to end.

Core items:

- Website from the same Flutter code (owner request 2026-11-28; same accounts,
  data and rules as the app). Phase 1, view-only sign-in, channels, posts,
  calendar, results and plan, is built (2026-11-29). Phase 2, create and
  schedule posts from a computer (browser upload of the original clip, AI
  caption for MP4 clips up to 13.5 MB, connect in a new tab), is built the
  same day; the Staging R2 bucket allows website uploads. Owner feedback the
  same day ("the website looks too much like the phone") led to web-native
  pages for wide windows: same system and rules, real web layout.
  Phase 3: video tools (clip split, trim, cover frame) on the server or in
  the browser, a web payment provider, and web notifications. The Production
  website is at `postdee.app` (since 2026-12-02; `app.postdee.link` serves the
  same site) and Staging at `staging.postdee.link`
  (Cloudflare Pages; Production since 2026-12-01 with the owner's approval).
- Mobile UI refresh for a creator workflow that starts with Thai sellers and
  works for other countries, using PostDee light/dark palettes and the
  approved green creator UI.
- Global-ready product foundations: localization, timezone, currency, phone
  formats, store products per market, and country launch checklists.
- Gemini caption generation through the backend.
- API Hosting on Render (Node.js/Express) and Database on Render PostgreSQL.
- Cloudflare R2 temporary video storage.
- The current Blueprint uses one API instance with `PUBLISH_QUEUE=memory`;
  Redis/BullMQ and a separate worker remain an optional scaling path.
- Firebase Auth (Google Sign-In, Phone Auth) and Firebase Cloud Messaging (FCM) for Push Notifications.
- RevenueCat for cross-platform subscription management (Apple App Store / Google Play).
- Post/caption consumable add-on (retired from sale 2026-11-24; see Retired
  Features in `AGENTS.md`; already-bought credits stay usable and never
  expire). History: target 49 THB once for 100 post units and 50
  caption credits, Starter/Pro only, with non-expiring purchased balances
  and included monthly quota consumed first. This is separate from retired editing-minute top-ups. The
  server gate starts disabled; migration, store/RevenueCat configuration and
  native purchase/refund acceptance are required before selling it. Delivery
  checks are tracked in `docs/superpowers/plans/2026-10-21-nonexpiring-post-caption-credits.md`.
  Android and iPhone share the same policy. A Basic downgrade retains the
  balance until membership is active again. Native purchase/refund acceptance
  on both stores remains pending; no live store availability is implied.
- Sentry for opt-in error reporting; the current candidate excludes performance
  monitoring and automatic native crash collection pending separate privacy and
  device acceptance work.
- Universal uploader for one video in any orientation. Each destination gets
  the highest quality it accepts, and Facebook Reels and YouTube Shorts get a
  black-bar 9:16 copy of landscape clips (2026-11-22, local candidate;
  real-device and real-account checks pending).
- Scheduling runs inside the API in the current Blueprint. Verify Redis/BullMQ
  and a separate worker before scaling beyond one API instance.
- Unified social posting via PostPeer API (postpeer.dev) for TikTok, YouTube
  Shorts, Instagram Reels, and Facebook Page Reels. `FACEBOOK_REELS` always sends
  `platform: 'facebook'` with `platformSpecificData.contentType: 'reel'`, with no
  Page feed fallback. Real-account E2E remains pending. Direct platform API
  integrations are deferred until post-launch.
- Reminder channels (owner decisions 2026-12-16, built 2026-12-16,
  `REMINDER_CHANNELS` on in Production since 2026-12-21): Instagram personal accounts and
  Facebook personal profiles or groups, which no provider can post to, are
  added by name only; since 2026-12-18 each kind is its own platform, so an
  account set holds one of each kind beside the automatic Instagram and
  Facebook Page (owner request 2026-12-17,
  `docs/superpowers/plans/2026-12-17-ig-fb-kinds-per-account-set.md`). A
  reminder post may carry an optional first comment and a private note to
  self (round 1 of `docs/superpowers/plans/2026-12-17-first-comment-and-note.md`;
  round 2, 2026-12-17: the same first comment is posted automatically under
  Instagram professional and Facebook Page posts on paid plans; round 3,
  2026-12-17: also under TikTok, YouTube Shorts and Threads posts; since
  2026-12-18 PostDee checks it went up, pins it on TikTok, shows the result on
  post detail and pushes the member when it did not go up). At the post time PostDee sends a push; the Android app
  downloads the clip, copies the caption and hands the clip to the Instagram
  or Facebook app (gallery or share-menu fallback), and the member posts there
  and answers "posted" or "didn't post" within 7 days. Every plan, Basic
  included (automatic Instagram and Facebook stay paid-only); one Instagram
  and one Facebook per account set, automatic or reminder. The website and
  iPhone show the caption and ask to finish on an Android phone. Not verified
  yet: the hand-off to the real Instagram and Facebook apps on phones
  (Instagram's own Feed/Reels chooser, the Facebook composer and groups,
  Facebook Lite), a real reminder push (Staging pins `PUSH_SENDER=mock`), and
  iPhone (no hand-off built). Shopee Video, Lemon8, Lazada Video and LINE
  VOOM may follow as further reminder targets later.
- Social post analytics is retired; retained persistence is for publishing
  compatibility and historical account cleanup.

Current status:

- Mobile UI refresh has a first-pass shared dark theme, glass cards, Thai
  bottom navigation labels, auth bar copy, and Home dashboard direction.
  Upload, Calendar, AI Editing, Analytics, Profile, and package/paywall surfaces
  have the historical approved design structure (AI Editing and all social
  post analytics were later retired; see Retired Features); final
  device-specific visual polish
  remains.
- Gemini backend smoke test passed.
- Legacy signed upload and managed R2 multipart both passed disposable-account
  production API smoke tests. The managed test covered session creation,
  just-in-time part upload, completion/status, Firebase deletion readiness,
  account cleanup, deleted-account retry semantics, and zero leftover smoke
  sessions/objects in PostgreSQL and R2. Full mobile-to-worker real-video and
  slow-network tests still remain.
- Backend RevenueCat webhook and authenticated subscriber resync paths are
  hardened in the Batch 1 source change with explicit subscription environment/
  store validation, production Test Store rejection and TRANSFER reconciliation
  through existing owner/cursor guards. RevenueCat promotional grants do not
  unlock paid access; trial access uses the existing audited
  admin-console trial flow. Promotional-only resync cancellation has explicit
  regression coverage. This work does not establish live production billing
  acceptance or deploy changes; owner configuration and staged validation remain
  required. See
  `docs/superpowers/plans/2026-10-23-billing-security-batch1.md`.
- Backend RevenueCat webhook and authenticated subscriber resync paths are
  prepared; mobile `purchases_flutter` purchase/restore is wired behind
  `ENABLE_REVENUECAT_BILLING=true`. Test Store purchase E2E passes on the
  Android Emulator, and true Restore/resync E2E passes after the Staging deploy
  and Render server-key configuration. The RevenueCat Play Store app/products,
  entitlements, default offering, production Android public SDK key, and signed
  AAB are prepared. Since 2026-12-01 the Play subscriptions exist, RevenueCat
  holds the Play service-account key (all three credential checks pass since
  2026-12-03), and the Production RevenueCat webhook is live. On 2026-12-03 the
  `monthly` base plans of Starter, Pro, Business and extra account sets 1–9
  were activated in 14 countries (yearly stays inactive), and Google Play
  Real-time Developer Notifications were connected to RevenueCat (Pub/Sub topic
  `projects/postdee-3c163/topics/Play-Store-Notifications`; the API's own
  `POST /billing/google-play/notifications` is not subscribed). A first real
  Google Play purchase (Starter monthly, 199 THB) granted the plan and its
  refund with entitlement removal ended it at once on 2026-12-03; renewal,
  self-cancel, restore, extra sets, Pro and Business are not yet tested with
  real money (`docs/PRODUCTION.md`).
- Render PostgreSQL and the API service have been created and the live health
  endpoint responds successfully. Secret/provider state remains a dated
  operational check and must be rechecked in the Render dashboard before launch.
- The isolated Staging Blueprint/database were originally created on Free;
  the recorded 2026-08-14 expiry belongs to that historical setup. The
  2026-10-20 read-only check found the Starter API healthy and the Basic 256 MB/
  1 GB PostgreSQL 18 database available; its latest live deploy is dated
  2026-10-18. The local Blueprint is being reconciled without a sync/deploy.
  Earlier records report a dedicated Firebase Staging project, isolated Android
  Debug app id, Google provider, restricted Android API key, and Firebase-token-to-API
  login smoke test now pass on the Android Emulator. RevenueCat Test Store
  products, entitlements, current offering, and authenticated sandbox webhook
  transport are configured. Test Store purchase and true Restore/resync E2E pass
  with a Firebase UID after the current backend and Render key were configured.
  RevenueCat Play configuration and a signed AAB are ready, while Play Console
  setup and a real Google Play purchase remain blocked by the required physical
  Android account verification. R2 upload from Android now passes, while
  production-bucket isolation and cleanup still need confirmation. Lifecycle,
  Gemini/ElevenLabs, Phone Auth, and the remaining controlled social publishing
  paths still need current-candidate smoke tests after their environment-specific
  credentials are reconfirmed in the Dashboard. One Staging YouTube Shorts
  Private immediate publish now passes. Render Staging and its Blueprint track
  `main`.
- Legacy AI Clip Review UI, `/clip-reviews` route, config, and internal
  mock/provider code have been removed from the active app path. Subscription
  compatibility flags remain false for older clients.
- Global readiness is part of the plan. The owner's direction since 2026-11-05
  is to serve many countries, starting with Thailand; new screens and backend
  flows must avoid Thailand-only assumptions (see "Global Readiness Plan" and
  `AGENTS.md`).
- Firebase Auth, Render deployments, Upstash, RevenueCat webhooks, uploads,
  real-clip caption provider hardening, production verification of
  the Prisma AI caption usage ledger, and broader PostPeer social posting still
  need provider-level testing before production use. PostPeer profiles now satisfy
  the required name contract without exposing the Firebase UID/email and ensure
  the local User first; accepted async posts are polled for roughly two minutes,
  never receive a fabricated external id, and expose persisted per-platform
  results through `GET /posts`. One Staging YouTube Shorts Private immediate
  connected-account E2E passed; broader platform and Production E2E is pending.
- Social-post safety now has an authenticated configuration preflight. Mobile
  checks it before upload; `POST /posts`, `PATCH /posts/:id`, and
  `POST /posts/:id/publish-now` authoritatively return
  `503 SOCIAL_PUBLISHING_UNAVAILABLE` while the publisher is disabled, and
  cancel remains available. This prevents new false queued failures in the
  current client but does not enable or verify PostPeer. Old clients or a config
  race can still leave a temporary uploaded object.
- Local publish-draft implementation is present in the current working tree:
  video/cover/manifest copies live in Application Support under a stable
  authenticated UID, with no server `DRAFT` post or publish-side
  API/R2/provider/queue/quota
  effect when saving. Drafts do not sync across devices and OS backup may include
  them. Destination selection now starts empty, review states each platform's
  outcome, schedules must be future and within the plan's window (Starter 10
  days, Pro 15, Business 30 since 2026-12-09), and queued schedules have
  a dedicated publish-now command. The result UI distinguishes queued,
  publishing, published, and partial outcomes and retains a draft for an unknown
  status. Focused automated coverage exists; the final combined suites,
  real-device verification, and provider E2E remain open until recorded against
  the release candidate.
- Phase 2 per-platform configuration is implemented in the working tree without
  filling the main Upload page with every field: selecting a destination reveals
  one summary/settings action and opens that platform's sheet. Since
  2026-12-15 every post goes out public (owner decision): TikTok Direct Post
  whenever the server offers it (inbox draft only while it is closed);
  YouTube always public with complete title/kids/AI-media answers (the
  separate certification tick was removed 2026-11-15); Instagram
  share-to-feed; and Facebook Page Reels published on the Page. The TikTok Direct flow adds creator-info,
  consent and revision checks and is delivered to Staging API/Android. It is
  gated by the server switch `TIKTOK_DIRECT_POST_ENABLED`, which is off by
  default and in Production; provider
  audit/public publication, iOS and other-environment rollout still need
  verification. Review names the connected account/channel/page and blocks
  missing identity, incomplete settings, or an unknown outcome. Provider drafts
  are remote submissions that upload, enqueue, and consume quota—not PostDee
  local drafts.
- The API advertises `platformSettingsVersion: 1`, persists settings plus an
  internal immutable connected-account snapshot, revalidates it before commit
  and provider call, and redacts provider account/post ids from public responses.
  `deliveryOutcome` distinguishes live/private/unlisted/provider-draft delivery.
  The nullable Prisma migration preserves legacy rows, but legacy-null queued
  work has no target snapshot and must be inspected/drained before activation.
- Each local publish draft now persists a stable submit request ID. The API
  commits one deterministic owner-scoped post before enqueue: first success is
  `201`, a matching replay is `200 idempotentReplay: true` and repairs a missing
  queue job, while mismatched intent or a terminal failed replay returns `409`.
  Legacy clients may omit the key but get no deduplication guarantee. This
  protects post/quota state. New drafts persist completed R2 video/cover receipts
  with their source-media fingerprint before submit and reuse matching receipts.
  Interrupted uploads and old uncertain drafts without receipts still require
  recovery/orphan handling before explicitly starting another post.
- Mobile outage recovery bounds ordinary JSON requests to 20 seconds, AI
  transcription/prepare/plan/caption POSTs to 120 seconds, and legacy or
  per-part upload PUTs to 180 seconds. Client-local `API_REQUEST_TIMEOUT`/`408`
  cancels the pending request/body but does not prove server cancellation;
  explicit publish retry retains the original draft/request ID. Completed
  store purchases await backend confirmation and can retry confirmation
  without buying again; initial current-plan failures disable new purchases
  while retry/Restore remain available. Pending confirmation survives paywall
  reopening in a stable-UID memory cache, cleared on sign-out/account change;
  app restart recovery uses Restore. Failed connection-status reads remain
  unknown and block connection actions. Package rules, server/schema contracts,
  and existing provider/device acceptance gates are unchanged.
- Route/post lock maps remain process-local. The shared-drain implementation
  delivered to Staging
  adds PostgreSQL lifetime tickets and a cleanup claim across upgraded API/
  worker processes; crashes and unknown outcomes remain blocked without TTL.
  Account deletion and multi-instance/separate-worker activation still require
  the migration/all-process rollout and actual Redis/provider/Firebase, legacy
  upload/OAuth and device cleanup acceptance. Synthetic separate-process tests
  alone do not authorize activation.
- On 2026-08-10, the disabled Pixel 8 fail-fast check and an initial controlled
  action that stopped before upload were recorded on the earlier candidate.
  Follow-up Staging SHA `208b4e580ddd2291a7a32e718c2519d785730895`
  then logged `postpeer` mode plus an empty-backlog guard-pass before one
  separately authorized YouTube Shorts Private action reached terminal
  `PUBLISHED` with a real non-mock external reference. Fresh quota changed
  exactly once from `249/250` to `248/250`. The destination reported Private,
  and the current user had no new `QUEUED`/`PUBLISHING` post. Staging was
  restored to `disabled`; the first restoration deploy was ineffective and is
  recorded rather than hidden. See
  `docs/testing/results/2026-08-10-social-publishing-pixel8.md`.
- The deployed follow-up marks both readiness `200` and `503` responses
  `Cache-Control: private, no-store`, supplies one parsed config object to the
  app and scheduler diagnostics, and logs only the non-secret runtime mode,
  publisher, guard enforcement, and a post-start guard pass. The controlled
  retry verified those enabled/guard logs and the final disabled startup log;
  it does not identify caching as the cause of the earlier blocked action.
- The Production Blueprint currently selects `SOCIAL_PUBLISHER=postpeer` even
  though broader connected-account E2E and Production verification are pending.
  Treat this as a launch configuration risk; the repository cannot prove the
  live Render value, and the safety-gate
  work does not change that Blueprint.

## Backend Services Plan

Goal: keep the first production backend simple, hosted, and low-maintenance while avoiding custom infrastructure until the product proves real usage.

Primary backend choices:

| Area | Service | First production use | Current repo status | Notes |
| --- | --- | --- | --- | --- |
| API hosting | Render Web Service | Run the Node.js/Express API from `apps/api` | Render blueprint exists; web instance is pinned to 1 while `PUBLISH_QUEUE=memory` | Start with one API service. Add a separate worker service when BullMQ scheduling is enabled. |
| Database | Render PostgreSQL | Store users, posts, templates, subscriptions, and publish metrics through Prisma | Prisma schema and repositories exist | Use Render PostgreSQL first before considering Neon, Supabase, or self-hosted PostgreSQL. Set all Prisma-backed stores to `prisma` only after migrations and seed flow are verified. |
| Queue / scheduling | Upstash Redis + BullMQ | Schedule publish jobs and let a worker process delayed posts | BullMQ adapter exists; queue handoff failures return 503, stale rescheduled jobs are skipped, and config now requires shared Prisma posts for BullMQ. The deployed single-instance service currently uses an in-process scheduler that polls Prisma for due posts, so pending scheduled records survive an API restart, but execution is still tied to the web process. | Keep `PUBLISH_QUEUE=memory` for local development or the current one-instance deployment. Do not scale that mode above one API instance or treat it as an independently operated worker. Before multi-instance/worker isolation or stronger queue operations are required, use `PUBLISH_QUEUE=bullmq`, `POST_STORE=prisma`, `DATABASE_URL`, `REDIS_URL`, and a separate worker service. |
| Video storage | Cloudflare R2 | Store temporary upload videos and signed upload/download URLs | R2 adapter and managed multipart sessions exist | Use `VIDEO_STORAGE=r2` with `UPLOAD_PROTOCOL_MODE=dual` during rollout. New clients opt in to `multipart-v1`; move to strict `multipart` after old clients are retired. Keep videos temporary and delete after successful publishing where possible. |
| Auth | Firebase Auth | Google Sign-In, Firebase ID token verification, and Phone Auth for Basic quota unlock | Dedicated Android Debug Staging config and Google login/token/API smoke pass on Emulator; Production, iOS, Phone Auth, and physical-device tests remain | Keep Debug Staging on `com.postdee.postdee_mobile.staging`; do not mix its Dart defines with Profile/Release Firebase files. |
| AI caption from real clip | Gemini multimodal (listens to clip; Pro also sees frames) | Generate captions, SEO wording, hashtags, and hooks from a selected clip. Starter = audio only; Pro = audio + selected frames. | `POST /captions/generate-from-clip` sends MP4 within a 15,000,000-byte clip budget, or extracted M4A through additive `audioS3Key` for larger clips, to configured-primary Gemini 2.5 Flash-Lite; it retries transient failures, then falls back directly to the local template. Media keys are user-scoped, AI-only uploads can request cleanup, and quota is reserved before calling AI; Pro can add `selectedFrameKeys`. | Deploy the API before Mobile using `audioS3Key`; the per-clip cap does not guarantee the total inline request fits. Verify real-device audio/Pro frame flow, cleanup, Gemini quota/tier and the Prisma usage ledger before selling as production AI. |
| AI auto editing (retired 2026-10-05; history only) | ElevenLabs Scribe v2 + Gemini 3.5 Flash-Lite + mobile FFmpeg | Pro transcript/highlight planning, optional verified-silence/repeated-speech cleanup, AI-selected sound effects, subtitle burn-in, phone-side review, and video export | `/ai-edits/prepare`, fair quota outcomes, waveform-verified silence, safe repeated-speech review, atomic accepted-source state, subtitle-safe rendering, and local colour compatibility exist. AI SFX uses a separate catalog-only planner: it returns at most eight trusted `soundId + sourceSeconds` anchors; mobile fixes volume, maps through final cuts, and mixes bundled procedural WAVs. Manual SFX selection is removed. Production beat sync and the 3-second hook remain default-off. | Tasks 3–8 and deployed identity/health are verified. Pixel 8 `color-local` passed device/render checks, while the main matrix remains blocked: a new STT-only Staging key still received upstream HTTP `401`, PostDee quota stayed unchanged, and ElevenLabs showed only 6/10,000 workspace credits remaining. Wait for or restore provider quota, rerun the API-dependent matrix, then capture AI SFX Preview/full-export listening, peak, and A/V-sync evidence on Android and iPhone before Production. |
| Subscriptions | RevenueCat | Manage Starter, Pro and Business subscriptions, monthly or yearly, across Apple App Store and Google Play | Test Store purchase and true Restore/resync E2E pass on Emulator; RevenueCat Play config, production Android public SDK key, and signed AAB are ready; yearly products (2026-11-14) exist in code only | Verify Play Console access on a physical Android device, then create the Play app/subscriptions (monthly and yearly)/service credentials/internal testing and test lifecycle, monthly ↔ yearly switches, upgrades and downgrades plus real Google Play/App Store purchases before claiming production billing E2E. |
| Social posting | PostPeer API | Publish to TikTok, YouTube Shorts, Instagram Reels, and Facebook Page Reels through one provider | Per-user connect uses a native Android Custom Tab bridge with external-only fallback, trusted OAuth-host validation, fixed Android and iOS return targets and one authenticated return/resume/manual refresh, and provider-first disconnect; iOS opens the link in the in-app sign-in sheet (ASWebAuthenticationSession) with external-browser fallback; fresh users are ensured before a pseudonymous named profile is saved; `202` results poll for about two minutes without fake ids; `GET /posts` returns per-platform results; the config-only readiness gate and fail-fast create/reschedule path exist; Staging has an opt-in startup guard whose single atomic aggregate status-in query refuses PostPeer activation when any global `QUEUED` (including future) or `PUBLISHING` row exists, or when inspection fails; YouTube defaults private and TikTok SELF_ONLY for controlled testing; the disabled Mobile fail-fast passed, but the first controlled YouTube attempt stopped at readiness before upload and the runtime mode/guard pass were not observable, so connected-account E2E is still pending | Readiness does not probe PostPeer/accounts. Injected-URI warm return passed on the Staging APK; verify real provider/browser handoff, Open App confirmation, cold-start authentication, the iOS in-app sign-in sheet and its return, and manual fallback on physical devices. The fixed-target API is Live on Staging; other environments need API before mobile. Generate new links to use the return target. Keep Staging disabled except for a controlled run; require explicit runtime-mode and empty-backlog guard-pass evidence before another single private attempt. `FACEBOOK_REELS` always requests Page Reels via `contentType: 'reel'`, retaining publish/Page-draft choices with no Page feed fallback; real-account E2E remains pending. Retry only an explicitly safe pre-accept error; unknown outcomes require checking the destination first. |
| Social posting (replacement, not switched on) | PostProxy API (owner decision 2026-11-22) | Connect the same four platforms and let PostProxy hold the schedule and publish at the due time; PostProxy sets no YouTube limit of its own (PostPeer's Standard plan caps YouTube at 150 uploads a day) | Built behind `SOCIAL_PUBLISHER=postproxy` (PRs #265, #267, #275, #277): one PostProxy profile group per account set, an HTTPS connect return route, a Facebook Page picker, posts created when saved through a per-platform outbox with the post id as idempotency key, signed and de-duplicated result webhooks, a reconciler for late results, edits until 6 minutes and cancel until 5 minutes before the scheduled time, a post unit returned once for every platform post that never reached the platform, and automatic deletion of the groups of members who stopped using PostDee (`SOCIAL_GROUP_CLEANUP`, default `off`, warning 3 days ahead). TikTok Direct Post (with `TIKTOK_DIRECT_POST_ENABLED`) is public only, because PostProxy's TikTok accounts post through TikTok's Business API (live test 2026-11-23), and a TikTok inbox draft carries no caption (local candidate `claude/postproxy-tiktok-direct`); Facebook Reels publish immediately because PostProxy has no Page draft | Staging switch needs the owner: the PostProxy Business plan and live API key (set in Render by the owner), `PUBLIC_API_BASE_URL`, webhook registration and its secret, an APK that trusts `postproxy.dev`, the sandbox checks in the plan's §8, then real-account E2E. Customers must reconnect (tokens cannot move between providers). PostPeer code stays for a one-variable rollback until Production has run on PostProxy. |
| Error tracking | Sentry | Capture allowlisted backend, publisher/worker and Dart/Flutter errors | Clean Staging a0540a3 serves the CI-tested 12e0589 API tree; isolated ingestion and actual drained-main-process fatal/restart are verified, temporary hook removed | Native Crashlytics/APK12041 remain accepted. Crash during active publishing, forced HTTP-500 middleware and native/iOS runtime remain separate; tracing/logs/Replay stay off. |
| Push notifications | Firebase Cloud Messaging | Notify users about scheduled publish results and failures | Mobile registration, `POST /devices`, notifier, and firebase-admin sender exist; mock remains default | Add the service account, set `PUSH_SENDER=firebase`, enable APNs/iOS capabilities, and test on a real device. |

Render runtime hardening keeps `firebase-admin` Auth/FCM support but removes its
unused optional Firestore and Google Cloud Storage clients after the build and
Prisma migration. CI still installs platform-native optional build tools, while
the production dependency audit excludes optional modules that are not shipped
in the running service.

On 2026-10-04, the lockfile's compatible `@fastify/busboy` dependency was patched
from `3.2.0` to `3.2.1` to resolve the high severity CI audit blocker. The Render
Dashboard still reports the workspace suspended for non-payment, and Staging
returns HTTP `503` with `x-render-routing: suspend`; live deployment and current
provider tests remain blocked until the workspace is restored.

On 2026-10-06, pre-merge CI identified `GHSA-jqcg-44mw-7w3h` in `proxy-addr`.
The compatible lockfile patch to `2.0.8` and two security/rate-limit regressions
pass the backend suite. The high/critical production audit gate stays enabled;
four moderate dependency findings remain for separate follow-up. No API/schema
or trust-proxy configuration changes are part of this patch.

### AI auto-editing update (2026-08-08, retired feature; history only)

The table's earlier audio-only deployment note is superseded. ElevenLabs M4A
transcription uses balanced source-audio chunks no longer than 30 seconds.
The API shifts source-relative timestamps only when every timed item remains
intact; clipping, dropped evidence, overlap, backwards order, or malformed
provider timing marks the complete timeline untrusted and prevents AI planning
from cutting against a repaired-looking subset. All temporary chunks are still
cleaned on success or failure. Mobile now sends the actual
source duration for quota preflight and omits the target at the rightmost
“ไม่ย่อ” stop. This fixes
the observed long-form omission where active Thai speech at the start of the
2:30 fixture produced no subtitle until 22 seconds. Target-length cuts that land
inside a cue are moved before the cue and balanced at the tail. Shorter targets
also add a
whole-duration 360 px/1 fps MP4 proxy with complete audio. The API pairs that
proxy with timestamped transcript segments through Gemini Files API, falls back
to audio planning on any visual failure, and cleans temporary device/R2/Gemini
media best-effort. The remaining release gate is a deployed Pixel 8 rerun that
must open Subtitle Studio with the full opening cue, then an R2 + ElevenLabs +
Gemini validation across the licensed Thai fixture matrix, followed by physical Android
and iPhone rendering tests.

Recommended activation order:

1. Keep backend/mobile build, analyze, and tests green as changes land.
2. Replace the remaining health-only R2/Gemini/ElevenLabs values with real
   staging-only provider credentials and pass the functional smoke tests in
   `docs/STAGING.md`.
3. Recheck Render secrets and Prisma migrations against the live database only
   after the same release candidate passes Staging.
4. Add Upstash Redis and run the publish worker as a separate Render worker service when durable scheduling is needed.
5. Test Cloudflare R2 managed multipart upload/download in the full
   mobile-to-worker flow, including per-part retry, completion recovery, abort,
   and account deletion while an upload is active.
6. Enable and test Firebase Phone Auth, then add isolated iOS Staging config and
   repeat auth smoke tests on physical Android/iOS devices.
7. Verify Play Console access on a physical Android device, then create the Play
   app/subscriptions, configure service credentials, and open internal testing.
8. Upload the prepared signed AAB and test Starter/Pro purchase and Restore
   through Google Play internal testing; complete App Store configuration and
   physical-device sandbox testing separately.
9. Verify the opt-in Sentry candidate with synthetic local API and native Mobile
   events, review the outbound allowlist, then activate each authorized cloud
   environment. Native crashes/ANRs and performance tracing remain separate work.
10. While Staging is still disabled, install only its PostPeer key, connect and
    refresh disposable per-user accounts, and cancel old queued/scheduled work.
    Enable PostPeer only for a controlled real publish E2E. Confirm readiness,
    YouTube `private`, TikTok `SELF_ONLY`, Instagram Reels, Facebook Page Reels,
    the bounded async poll, and `GET /posts.platformResults`; then restore
    `disabled` and verify readiness returns `503` before enabling public claims.
11. Deploy and verify the real-clip AI caption usage ledger with `CAPTION_USAGE_STORE=prisma` before selling the paid AI caption quotas.
12. Retired, not a launch task: ~~Harden Pro AI auto editing with persistent job/session recovery, top-up handling, and real-device tests of the setup-to-review-to-post/manual-editor flow before production launch.~~

## Mobile UI Direction

Clip editor (2026-11-29): the owner asked for a phone video editor look when
trimming or selecting (dark screen, big preview, play line in the middle of a
scrolling frame strip, a white frame with handles on the selected clip, and
icon tiles: Deselect, Split, Crop, Delete), with adding more clips and without
text, music or stickers. Since 2026-11-30 it replaces the per-channel
"เลือกช่วงคลิป" trim screen instead of opening after a clip is picked, and
the clip step has no "ตัดต่อคลิป" button (owner decision): a plain part goes
to the over-length channels only, and any other edit replaces the clip on
every channel after the seller agrees. Since 2026-12-02 the composer's
full-screen preview has scissors in its top-right corner (owner request) so
a seller can cut parts out of a clip of any length, not only one too long
for a channel; an edit there replaces the clip on every channel. Since the
same day the editor's picture sits on a black upright stage (owner pick), so a
landscape clip no longer floats on the page. Since 2026-12-04 "ปรับ" on a
part of a split clip opens the same editor, looking and working as for trim
to fit (owner request: the frame-button screen was hard to use); the part's
edges stay between the parts beside it, crop is greyed out and the part must
end as one piece. Still open: a device check of real exports (speed and memory with several
4K pieces), of choosing a part in the editor on a phone, of the preview
scissors, and of adjusting a split part.

The current app uses the light theme by default and keeps dark theme support.
The dated 2026-06-06 ultra-dark implementation checklist is a historical visual
direction and is superseded wherever it conflicts with this light-default
product decision. Keep its verified navigation and behavior improvements, but
do not restore the older theme just because an unchecked historical step remains.

Goal: make the Flutter app feel like a polished mobile product for sellers in
Thailand and other countries before
connecting more production providers. This UI work should stay incremental and
must not change backend contracts, billing rules, auth rules, or social posting
behavior unless a later task explicitly says so.

Reference direction:

- Light/dark PostDee palettes with green accents, clear cards, thin borders, and
  small status indicators.
- Thai, English, Vietnamese and Filipino/Tagalog copy for every visible user flow, kept in localization
  helpers so more languages can be added.
- Bottom navigation has five entry points: Home, Calendar, Create post,
  Store link, and Account. Store link opens the internal link manager and Account
  opens the existing profile/settings screen. The full-width opaque dock extends
  through the bottom safe area, with rounded top corners, outline icons, a raised
  solid green upload action, and green selected icons/text/dots. The center
  action hides its visible label while retaining the tooltip and accessible name.
  The separate 2026-10-06 link-manager revision uses the selected Pinterest
  mobile Links-manager reference while retaining this dock and its clearance.
  The wider app redesign remains separate. The former publish-result and
  post-detail analytics entry points are removed by the 2026-11-01 retirement.
- Account uses four labeled groups: My account, Channels/tools, My package, and
  Settings/help. The current plan occupies one compact card; the existing
  paywall retains package comparison. Language/theme choices open on demand,
  with logout and confirmed account deletion kept separate at the bottom.
  Channels/tools contains the connection row; caption-template and profile-link
  shortcuts are removed from Account.
  See `docs/superpowers/plans/2026-10-07-grouped-account-ui.md`.
- Home keeps one direct Link in Bio shortcut followed by the latest posts.
  Monthly views/likes cards and their analytics request are removed from Home.
  Social post analytics is also retired from post details and publish results.
  Create post stays in the bottom navigation, while the future
  viral-alert preview stays off Home until its real end-to-end flow is ready.
- Keep AI captioning available from Upload after a clip is selected.
- Create post opens above the shell as a full-screen four-step flow; the dock
  stays on shell tabs and is hidden while composing. The final step contains
  scheduling and the shared review summary rather than another review page.
  AI starts only from the user's button, and local draft saving remains explicit.
  For a single clip sent to two or more channels, an optional switch gives each
  channel its own time and creates one post per channel from one upload.
  Since 2026-12-06 (owner decision) the steps are walked channels, clip,
  caption, review, so the clip step speaks about exactly the channels chosen;
  each Next checks its own step and entering review checks everything, taking
  the seller to the step that owns the first problem. A channel whose
  settings still need an answer (TikTok Direct Post, a first YouTube or
  Facebook answer) is asked right there, in its own settings sheet, and
  saving goes on to review; after being sent back a step, Next returns
  straight to the review check.
  Trim to fit (owner request 2026-11-22, simplified 2026-11-23): when the clip
  is longer than a chosen channel allows, a box above the clip step's
  length card offers "trim video to fit" beside "split into parts"
  (2026-12-06: the card lists the chosen channels, or the connected ones while
  none is chosen, and a first-time guide that can be closed explains both).
  Trim asks "trim automatically" (keep the start up to the limit) or a part
  picker; Next shows no prompt, and stays on the clip step while a chosen
  channel is too long with no part (since 2026-12-07, owner decision, the
  channels step shows no length warning and offers no trim; review's length
  notice sends the seller to the clip step); only the copy
  sent to that channel is cut, other channels keep the whole clip, and channels
  with different files go as one post per channel at the shared time on every
  plan. Splitting into parts stays available. Since 2026-12-08 (owner
  decision) such a send shows as one row in Home, All posts and Calendar:
  every per-channel post carries the send's `sendGroupId`, and lists join the
  ones that go at the same time.
  A clip set's review shows one short row per part (details in a sheet) and a
  "schedule the whole set" helper that fills every part's time from a start
  time and a spacing. When AI writes the set's caption, each part gets its
  own caption that starts with "EP 2" and an opening line AI writes for
  that part (no extra credit); the seller can change or delete both, and
  deleting EP is remembered (2026-12-11). Nothing is added at send.
- Caption templates are retired from the customer app (2026-11-15): Create
  post no longer offers them and no plan lists them; see Retired Features in
  `AGENTS.md`. Manage profile links through the Store link tab.
- Keep saved channel sets on the single-clip channels step: up to 3 per
  account on every plan (owner decision 2026-11-15; was 5), stored on the
  account, holding channels, accounts and reusable channel settings (owner
  decision 2026-11-14), including the YouTube, Instagram and Facebook AI
  answers since 2026-11-15. Only TikTok's per-clip choices stay unsaved
  under TikTok's rules. Offering
  them in clip sets is a possible follow-up.
- Legacy AI editing settings are no longer exposed from the active navigation.

Planned order:

1. Lock shared UI primitives: theme tokens, glass card, gradient button style,
   platform status chips, Thai navigation labels, and reusable mini chart/bar
   widgets.
2. Finish Home dashboard: greeting, plan card, latest-post status rows, quick
   actions, and connection summary.
3. Redesign Upload: full-screen destinations → clip → caption → review/send
   steps (destinations first since 2026-12-06), small local poster and full-screen player, manual AI, explicit draft
   save/changed-form exit, and a frame-only cover picker (one video
   frame rendered as a plain 1080x1920 image, secure upload, preview, and
   platform-aware delivery; cover text and styling were removed on
   2026-11-14), platform toggles,
   schedule/date/time controls capped at 14 days for Starter and 30 days for Pro,
   draft state, and a
   single clear final Post CTA. The four-step implementation now exists;
   final regression/build/native QA and real connected-account publishing
   verification remain separate release gates.
4. Refine Calendar and Upload AI Caption: the calendar now refreshes when
   visible, polls live post states, and opens completed results read-only;
   real connected-account verification and real-clip AI captioning after video
   selection remain.
5. Add Profile/navigation pass: replace the current Templates bottom tab with
   Profile, keep Templates reachable from Upload or AI tools, and make sure no
   current template feature disappears.
6. Verify each round on the Android emulator with Flutter analyze, widget
   tests, debug APK build, install, and screenshots.

## Global Readiness Plan

Goal (owner decision, 2026-11-05): serve sellers, creators, and affiliate
marketers in many countries, starting with Thailand. New work must not lock
the product to Thailand. Working rules are in `AGENTS.md` under
"Multi-Country Direction".

Current source state (verified baseline PR #64 and the pending-work integration):

- The interface supports Thai, English, Vietnamese, Filipino/Tagalog,
  Japanese, Latin-American Spanish and Brazilian Portuguese. Japanese is
  selectable in every build since 2026-12-03. Spanish and Portuguese,
  translated on 2026-12-03 and offered only in Staging builds and on the
  Staging website until then, are selectable in every build and on every
  website host since 2026-12-09; the first store build with them will be
  2021. Startup loads the
  saved language, then the first supported phone preference, then English.
  Unsupported/failed preference reads follow that fallback; owner content and
  in-progress forms are preserved during language changes.
- Schedules use UTC ISO-8601 and display/edit in the phone's local time zone.
- Phone verification has a country picker limited to the launch countries
  (Thailand, the other ASEAN member states except Brunei and Timor-Leste,
  Australia, New Zealand, the United Arab Emirates, Qatar, Kuwait, Sri Lanka,
  Japan, Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, Micronesia,
  Papua New Guinea, Belize, and since 2026-12-09 Mexico, Colombia, Chile, the
  Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia,
  Paraguay, Ecuador, Nicaragua and Brazil: 36 countries). It takes each country's local
  mobile format or a `+` number from one of them, shows that country's example
  and sends E.164; a `+` code from elsewhere is named as not open yet. A `+`
  number or device region from one of the 14 sale-only island countries
  shows that free credits are not offered there and opens the plans page
  (2026-12-10). Firebase's
  SMS region policy must allow the same list (`FIREBASE_SETUP.md`). From
  build 2014 the Android app carries the reCAPTCHA SDK for SMS fraud scoring
  (audit mode first, owner approval 2026-12-03).
- Checkout reads the selected store product's localized price; scheduling and
  top-up copy no longer hard-code THB amounts. Internal `priceThb` fields and
  Thailand reference prices retain their existing compatibility meaning.
- AI captions offer Automatic plus 109 selectable output languages, separate
  from UI language and detected speech. Per-language provider quality is not
  established by the catalog or script checks.
- Device push language follows the four interface languages; known in-app
  publish/support-reply/moved-account templates follow the current language.
  Automatic clip captions use app language as the final fallback after speech,
  main on-screen text and guidance; explicit output choice still wins. Old
  clients retain Thai behavior. API must precede Mobile; this extension needs
  no schema migration, backfill, configuration or dependency changes. See the
  [work record](docs/superpowers/plans/2026-11-13-vietnamese-filipino-ui.md).
- Public store pages and 404s negotiate Thai/English/Vietnamese/Filipino from `Accept-Language`,
  fall back to English, preserve owner-written text, and retain `Vary`,
  `no-store` and CSP/nonce. Staging read-only HTTP acceptance verifies four-language
  404 negotiation, aliases and quality-weight handling. Published-page owner text
  and CSP/nonce for the new languages are covered by the compiled loopback fixture;
  no hosted customer profile was created for this check.
- Plan ids remain provider-neutral: Basic, Starter, Pro, Business. Availability
  of stores, payments and platform permissions still needs each market's checks.
- Launch scope (owner decision, 2026-11-13): Thailand and the other ASEAN member
  states where the stores offer the app. On 2026-11-28 the owner added
  Australia and New Zealand, and on 2026-11-29 the United Arab Emirates, Qatar,
  Kuwait and Sri Lanka, after a second country check. That check found English
  works, Play sells subscriptions there, all four platforms work, and a small
  foreign provider needs no local registration or representative. Sri Lanka's
  PDPA applies from 2027-01-01 and asks for a published data protection
  officer contact. On 2026-12-03 the owner opened Japan: Japanese in every
  build, +81 phone verification, Google Play prices in yen (the same markups
  as every other country outside Thailand: plans Thai price + 50 baht,
  extra account sets Thai price + 20 baht, converted by Google) and the
  Japanese seller notice (特定商取引法に基づく表記) at
  `https://postdee.app/tokushoho`, linked from the paywall and Account. Also on 2026-12-03 the owner opened
  Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, Micronesia, Papua New
  Guinea and Belize (English works, no registration found; small markets with
  SMS-pumping risk, watched through the SMS fraud score and a monthly SMS
  budget alert). On 2026-12-10 the owner opened fourteen further
  islands for paid plans only (Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada): Google Play sells the twelve
  monthly products there, but with their high fake-SMS fraud risk they get
  no verification SMS and so no free welcome credits; the phone screen says
  so and links to the plans page. Google Play sells
  subscriptions in neither Brunei nor Timor-Leste (they sit only in its "Rest
  of the world" group, free downloads only), so on 2026-12-04 the owner closed
  phone verification there: no verification SMS where plans cannot be
  bought. Laos can now be priced in the Play subscription setup. On
  2026-12-09 the owner opened thirteen Latin-American countries ("do it
  all"): Mexico, Colombia, Chile, the Dominican Republic, Panama, Guatemala,
  Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua and Brazil.
  Spanish and Portuguese became selectable in every build, the phone list
  gained the thirteen (Portuguese-language phones start on Brazil and
  Spanish-language ones on Mexico when the device region is not open), the
  Terms, the Privacy Policy and the in-app summaries name them (no version
  change, as with earlier country additions), the Production Firebase SMS
  policy was set to the 36 countries, and the `monthly` base plans of all
  twelve Play subscriptions got prices there with the same markups (plans
  Thai price + 50 baht, extra account sets Thai price + 20 baht, converted by
  Google). The remaining release steps are listed under "Remaining gaps". Apart
  from the fourteen sale-only islands, no other region is open. Before Indonesia is switched on
  in the store, PSE registration with Komdigi must be settled; whether an
  individual developer can register is still being asked. Users must
  have reached the age of majority where they live and be at least 18. The app
  asks each account to confirm this once after sign-in (a self-declaration, no
  date of birth) and the API records when; nothing else is gated on it. The Thai
  legal drafts use Thai law with a consumer-rights carve-out, pending a lawyer's
  review. The full legal drafts are Thai with an English translation
  (`docs/TERMS_OF_SERVICE.en.md`, `docs/PRIVACY_POLICY.en.md`); the Thai version
  prevails. There is no full Vietnamese, Filipino, Japanese, Spanish or
  Portuguese version; the separate in-app Privacy/Terms summaries have all
  seven interface languages.

Remaining gaps:

- Chinese, Indonesian and Malay still have only a few app-wide labels
  and cannot be selected. Next languages (owner decision 2026-11-29):
  - Japanese first, together with opening Japan (done 2026-12-03).
  - Indonesian second, ready for when Komdigi answers on PSE registration.
  - Step 0, one language registry with per-language tables and an English
    fallback, is done; adding a language follows
    `docs/ADDING_A_UI_LANGUAGE.md`.
  - Japanese is selectable in every build since 2026-12-03 (copy complete
    2026-11-29: all app messages, dates, legal summaries, country names,
    pushes and the store page; iOS localizations added 2026-12-03). Still
    open: a layout check on a small phone, native review of the machine
    translation, a Japanese Play store listing, and the lawyer's answers for
    Japan (`docs/LEGAL_REVIEW_QUESTIONS.md`).
  - Latin-American Spanish (`es`) and Brazilian Portuguese (`pt`): translated
    2026-12-03 (all app messages, dates, legal summaries, country names,
    pushes, the store page and the website front page), selectable in
    Staging builds only until 2026-12-09 and in every build since, together
    with opening thirteen Latin-American countries. The Production API
    already knows both codes (every Production deploy since PR #485 carries
    them). Still open: native review of the machine translation, a
    small-phone layout check, iOS bundle localizations and permission strings
    (iOS has no store release yet), and entering the `es-419` and `pt-BR`
    store listing drafts (`docs/PLAY_STORE_LISTING.md`) in Play Console.
  - Simplified Chinese is not planned (mainland China blocks Google Play and
    the four platforms). Traditional Chinese (Taiwan, Hong Kong) comes after
    a review of the first two.
  Vietnamese/Filipino have a detailed model-assisted
  [copy review](docs/superpowers/plans/2026-11-13-vi-tl-copy-polish.md); source,
  editorial review and automated verification do not establish native-speaker
  review or physical-device/iOS acceptance.
- The Latin-American opening (owner decision 2026-12-09) does not reach
  customers yet. Waiting for the owner, who asked to wait while another fix
  is in progress:
  - app build 2021, the first store build with Spanish and Portuguese
    selectable and the thirteen phone countries. Installed builds up to 2020
    offer neither, so until 2021 ships nobody in those countries can verify a
    phone or use the app in their language;
  - adding the thirteen countries to the Play Production track (today a
    saved, unsent draft with build 2020 and the 23 earlier countries);
  - the Production API deploy, so `https://postdee.link/terms` and
    `/privacy` show the new country list, and the Production website upload.

  Also open: the data-protection and consumer-law check for the new countries
  (Brazil's LGPD and its 7-day withdrawal right, Mexico's 2025 data law,
  Chile's Law 21.719 in force from 2026-12-01, Colombia's database registry;
  questions in group M of `docs/LEGAL_REVIEW_QUESTIONS.md`), and the
  SMS-pumping watch: the monthly SMS budget alert exists, but reCAPTCHA SMS
  defense is still not switched on in any project.
- Monthly post-unit and caption-credit windows remain UTC calendar months
  (07:00 on the first in Thailand), rather than each user's local month.
- The owner-only admin console uses Thai date formatting and Bangkok time.
- The Production Firebase SMS region policy allows exactly the launch
  countries (`FIREBASE_SETUP.md`, Japan added 2026-12-03, the thirteen
  Latin-American countries 2026-12-10), but no OTP has been sent to a newly
  added country, Japan included.
- The Privacy Policy and Terms drafts now state the owner's country,
  governing-law, regulator and minimum-age choices (2026-11-13, see "Launch
  scope" above) and have English translations (2026-11-14, model-translated,
  not reviewed by a lawyer or a professional translator). They hold proposed
  text in place of every former lawyer `TODO` (2026-11-14, not lawyer-reviewed).
  On 2026-11-23 the owner approved them as version 1.0, effective
  24 November 2026 (the day the pages went live), with the provider address used on Google Play; the API
  publishes them at `/privacy` and `/terms` (English at `/en`), given to the
  stores as `https://postdee.link/privacy` and `/terms`. The promises listed at
  the top of `docs/LEGAL_REVIEW_QUESTIONS.md` must still be made true before
  real users, and no lawyer has reviewed them. The translated in-app summaries do not
  replace those documents.
- Physical-device/iOS acceptance, real-country store prices and real-store
  purchases remain separate from emulator/Test Store evidence. Disconnected
  legacy AI screens still contain old prices; they are not active entry points.
- The local push/caption-language candidate still needs review and later hosted
  delivery, real-device lock-screen acceptance and live-provider caption quality
  checks. The unused keyword-caption endpoint retains legacy Thai prompts.

Recommended order:

1. Localization foundation
   - Keep the four interface languages complete and preserve the saved/device-language flow.
   - Keep visible copy in localization helpers for future languages.
   - Add further interface/public-page languages only with complete copy and QA.

2. Country, timezone, and schedule handling
   - Store schedule times in UTC on the backend.
   - Display and edit schedules in the user's local timezone.
   - Decide/document whether quota windows should stay UTC or follow local months.

3. Currency and store subscription markets
   - Keep backend plan ids provider-neutral: Basic, Starter, Pro, Business.
   - Let App Store Connect and Google Play map localized prices per country.
   - Keep user-facing checkout prices sourced from store metadata and verify each
     target store/market; Test Store USD 0.99 is not a real-country price.

4. International phone and identity
   - Keep Firebase Phone Auth using international E.164 phone numbers.
   - Do not assume Thai-only phone prefixes. Opening a country outside the
     launch list means adding it to the app's phone country list and to the
     Firebase SMS region policy together.
   - Keep anti-abuse logic based on verified phone identity, not email alone.

5. Content and AI localization
   - Thai affiliate captions remain the first polished prompt style.
   - Automatic captioning infers language/market from the selected clip, with
     app language as the final language fallback in the local candidate; the
     optional output-language choice remains its explicit override.
   - Preserve public-page language negotiation without translating owner content.
   - Keep optional guidance as the simple override path for requests like
     "write this in English for the US market".
   - Add provider-tested language detection for high-priority markets such as
     English, Indonesian, Vietnamese, Japanese, Korean, and Arabic.
   - Keep AI keys on the backend only for every country.

6. Compliance and platform availability
   - Add a country launch checklist before opening each market.
   - Review privacy, tax, app-store subscription, consumer protection, and
     social platform policy requirements for that market.
   - Do not assume every social platform API or permission is available in every
     country.

7. Infrastructure and support readiness
   - Keep storage, queue, and API settings region-configurable.
   - Add status/support copy that can be localized.
   - Track country-specific provider issues separately from global app errors.

## Detailed Plan Files

These narrower plans live outside this roadmap. ROADMAP is the high-level map;
when product direction changes, update both the detailed plan and this file.

Plan status uses five groups:

- **ใช้งานอยู่**: current product or package direction.
- **ทำบางส่วน**: the core exists, but named release or follow-up work remains.
- **อนาคต**: a proposed direction that has not started. The reconciled capacity
  roadmap and remaining Phase 2/Global Readiness work do not activate providers
  or infrastructure by themselves.
- **ประวัติ**: completed implementation record; unchecked execution boxes do
  not mean that the capability is absent.
- **ถูกแทนที่**: an older approach that must not override the current runtime.

The plans and design specs for the retired AI video editing (auto editing,
Subtitle Studio, subtitle burn-in, sound effects, edit-planning models, editing
quota) were removed on 2026-12-16 and remain in git history.

| Plan file | Status | Notes |
| --- | --- | --- |
| `docs/superpowers/plans/2026-12-16-reminder-channels.md` | ทำบางส่วน | Reminder channels for Instagram personal accounts and Facebook profiles or groups: name-only connect, push at the post time, Android hand-off of clip and caption, member answer within 7 days; every plan, unit-free on Pro and Business, behind `REMINDER_CHANNELS` (off on Staging and Production). Built: API (PR #718) and app. Open: owner switches Staging on (and a real push), a Staging build on a real phone, Production API with the switch off, a Play build, then the owner switches Production on. |
| `docs/superpowers/plans/2026-12-04-plan-sales-limits-and-capacity-alerts.md` | ทำบางส่วน | Owner-set sales switch per paid plan (open, closed, capped at N paying members) and for extra account sets, on the admin page "ความจุและการขาย"; every plan open by default; member routes fail open. Capacity alerts on every channel every 15 minutes (push to owners and viewers, rows on the health page). Built: API, admin page, app label and readiness `plan`/`salesProtocol`. Open: Staging device check, Production (owner), the optional "tell me when it opens" list (not approved). |
| `docs/superpowers/plans/2026-12-01-threads.md` | ทำบางส่วน | Threads through PostProxy (paid plans): connect, posting with an optional topic, 500-character caption, 5-minute limit, copy in five languages. Open: a real Threads account test on Staging, legal/store copy with Production. |
| `docs/superpowers/plans/2026-12-01-post-stats.md` | ทำบางส่วน | Views, likes, comments and shares for paid members' PostProxy posts behind `POST_STATS_SYNC` (default `off`), Home card design B, stats screen, post detail numbers. Open: TikTok numbers need the `video.list` and `user.info.stats` scopes and a second TikTok review; the `platform_post.insights` webhook (owner); Production. |
| `docs/superpowers/plans/2026-12-01-free-plan-postpeer.md` | ทำบางส่วน | Free members (TikTok and YouTube Shorts) post through PostPeer, paid members through PostProxy, behind `SOCIAL_FREE_PLAN_PUBLISHER` (default `off`). Built: provider per member, platform lock, reconnect after a plan change, both pipelines, cleanup scope. Open: PostPeer cost guard and refunds, downgrade push copy, PostPeer BYOK TikTok keys (owner), PostPeer paid plan (owner), Production. |
| `docs/superpowers/plans/2026-11-22-postproxy-switch.md` | ทำบางส่วน | Steps 1–4 (config, connections, publishing with PostProxy holding the schedule, automatic group cleanup) are built behind `SOCIAL_PUBLISHER=postproxy`, which no environment uses yet. Paid extra sets (5), TikTok Direct Post (6, public only, built locally on `claude/postproxy-tiktok-direct`), the Staging switch (8) and Production (9) remain and need owner actions. |
| `docs/superpowers/plans/2026-10-14-shared-owner-operation-drain.md` | ทำบางส่วน | Source `7576ee3` is on main/Staging with migration 18; feature/main CI pass 1,909 API/2,189 Mobile, local two-process 10/10 and post-Live account/R2/native checks pass. Flags/account creation unchanged. Real Redis/provider/Firebase and legacy upload/OAuth acceptance remain. |
| `docs/superpowers/plans/2026-10-14-staging-regression-and-typecheck.md` | ทำบางส่วน | Typing commit `1b5a403` is included in main/Staging `7576ee3`; hosted CI and native draft/clip plus R2 part/recovery/abort pass. Upload completion, real Redis/provider drain and disposable-account deletion remain separate gates. No flag activation or new APK. |
| `docs/superpowers/plans/2026-07-17-scaling-roadmap.md` | อนาคต | Reconciled on 2026-10-08 against the active product and single-process owner boundary; capacity tiers require measured evidence and no scaling infrastructure is enabled. |
| `docs/superpowers/plans/2026-10-05-backend-hardening.md` | ประวัติ | Original isolated-branch verification is historical; the 2026-10-08 integration ports runtime hardening without its old dependency refresh. |
| `docs/superpowers/plans/2026-10-08-integrate-pending-main-work.md` | ประวัติ | Source/CI/native delivery is complete at `36dbacc`; the same runtime is Live on Staging at `9baa18c`/`dep-db3m2g59fdbs73ecbib0`. Readiness/auth/empty-owner contracts and separate R2 fixture delivery/cleanup pass. Nonempty native Home, two-owner isolation and provider/crash/scale/Production gates remain. |
| `docs/superpowers/plans/2026-06-04-store-subscription-billing.md` | ถูกแทนที่ | The direct Apple/Google verification scaffold code was removed on 2026-12-16 (in git history); RevenueCat is the production subscription direction. |
| `docs/superpowers/plans/2026-06-06-mobile-ui-refresh.md` | ถูกแทนที่ | The ultra-dark checklist is historical. The current app is light by default with optional dark theme; retain only behavior and navigation improvements that still match the current UI. |
| `docs/superpowers/plans/2026-06-13-subscription-packages-plan.md` | ใช้งานอยู่ | Current positioning source for Basic, Starter 199, Pro 299, quotas, paused AI audio review, and Team & Editor Access. Active paywalls must still hide benefits that are not end-to-end ready. |
| `docs/superpowers/plans/2026-06-21-production-foundation-revenuecat-plan.md` | ทำบางส่วน | Webhook, Test Store purchase, Restore/resync, Play configuration, and signed AAB foundations exist; physical Play Console verification and real Google Play/App Store purchases remain. |
| `docs/superpowers/plans/2026-06-26-postpeer-user-social-connections.md` | ถูกแทนที่ | The proposed signed-state callback flow was replaced by PostPeer profile state and explicit refresh polling. Use API/architecture docs for the runtime; real connected-account publishing remains a release test, not an unchecked-plan count. |
| `docs/superpowers/plans/2026-07-23-pro-entitlement-and-main-launcher.md` | ประวัติ | The package badge refresh and desktop launcher-to-`main` work are implemented; operational entitlement expiry still follows RevenueCat. |

## Planned Pricing

These tiers are the intended product packaging. The current package source of
truth is `docs/superpowers/plans/2026-06-13-subscription-packages-plan.md`.
The older AI Clip Review route, config, UI, and internal backend code have been
removed so this package plan does not compete with a separate review feature.

THB amounts below are Thailand reference prices; checkout uses localized store
metadata, so the store shows the real price per country (Apple price points can
differ slightly). Business is enabled for Staging Test Store only; its code
default and Production settings remain unchanged. Replacement top-ups and all
other add-on packs are retired from sale since 2026-11-24.

Package rules change 2026-11-24 (owner decisions, updated 2026-12-09): every
plan includes 1 account set (more are bought: Pro up to 1 more, Business up to
5 more, Starter and Basic none since 2026-12-09; every paid plan up to 10 in
total before); Business has 700 post units a month since 2026-12-09 (unlimited
from 2026-11-24; AI captions stay 220); add-on packs are no longer sold (leftover credits stay
usable and never expire); every plan may post at most 15 posts per connected
account per platform in any rolling 24 hours, and at most 5 TikTok inbox
drafts within those. API details: "Package rules (2026-11-24)" in `API.md`.

| Tier | Monthly | Yearly (built 2026-11-14; not on sale at launch, see below) | Main Value | Intended Limits |
| --- | ---: | ---: | --- | --- |
| Basic | Free | — | Try posting and AI captions, and publish a profile page | Phone verification unlocks one free welcome grant: 5 real-time post units and 5 AI caption credits, usable for 30 days, once per phone number, never refilled (since 2026-12-07; it was 3 posts every month); one profile page with up to 2 links |
| Starter | 199 THB/month | 1,990 THB/year | Practical daily posting plus AI caption from the real clip audio and still frames | 120 post units/month, no extra account sets (since 2026-12-09), scheduling up to 10 days ahead (14 before 2026-12-09), calendar, EP clip splitting UI, one profile page with up to 7 links, and 50 real-clip AI caption credits/month |
| Pro | 299 THB/month | 2,990 THB/year | More posting, longer scheduling, and AI captions from audio plus still frames; growth and team tools are planned | 250 post units/month, up to 1 bought extra account set (since 2026-12-09), scheduling up to 15 days ahead (30 before 2026-12-09), calendar, EP clip splitting, one profile page with up to 20 links, and 120 real-clip AI caption credits/month. Planned, not built: hashtag radar, AI comment center, viral alert, Team & Editor Access |
| Business | 399 THB/month reference | 3,990 THB/year reference | The most posting, the most account sets and higher caption capacity | 700 post units/month (since 2026-12-09; unlimited 2026-11-24 to 2026-12-09, 400 before), up to 5 bought extra account sets, scheduling up to 30 days ahead, audio plus selected-frame AI captions (220 credits/month), and one profile page with up to 50 links; real-store sales require their separate release gate |

Package rules:

- **Launch sells monthly billing only (owner decision 2026-11-29).** The
  yearly products stay created but inactive in Google Play, and they must not
  be deleted: Google never lets a product id be reused.
  - Reason: if a quota or rule has to change (for example platform posting
    limits or AI costs), monthly members get the new rule within 30 days, but
    yearly members would keep the old promise for up to 12 months. Prices are
    also still moving, and yearly plan changes have not been tested on a real
    store.
  - Review: once there are 2–3 months of real usage.
  - App and API: both keep full yearly support, so no code change is needed.
    The paywall hides the Monthly / Yearly switch while the store returns no
    yearly price.
  - Legal text: the Terms (section 8) and the in-app summaries say paid plans
    are billed monthly and there is no yearly billing at the moment.
- Yearly billing (built 2026-11-14, not on sale at launch): every paid plan has a yearly option next to the monthly one
  (`postdee_<plan>_yearly`, same RevenueCat entitlement as the monthly
  product). The yearly reference price is 10 × monthly, about 17% off ("two
  months free"); the app computes the saving from the two store prices and
  never from hard-coded amounts. Quotas are unchanged and still reset every
  UTC calendar month for yearly members; already-bought add-on credits never
  expire (add-on packs are not sold since 2026-11-24). A higher
  plan starts immediately (the store charges the prorated difference); a
  monthly ↔ yearly switch within a plan or a lower plan starts when the paid
  period ends, on Android and iPhone alike. The plans page opens on the
  monthly tab, and a member whose current subscription is yearly sees the
  yearly tab first. The Monthly / Yearly switch appears only when the yearly
  products load from the store.
- Shop-link 2/7/20/50 limits for Basic/Starter/Pro/Business are enforced by the
  current API. New additions
  count stored links including disabled links; publication counts only the
  enabled payload. Existing over-limit drafts and published pages follow the
  preservation and explicit-next-publish rules above, not automatic deletion.
- The active Paywall must show only end-to-end ready benefits. Local splitting
  and grouped review have emulator evidence; publishing the resulting parts
  still needs the relevant real-account release checks. EP link comments,
  hashtag radar, viral alerts, and team/editor access remain planned.
- Basic must verify a phone number before using the free welcome credits (owner
  decision 2026-12-07): 5 post units and 5 AI caption credits once, valid 30 days
  from the first time the server sees the verified Basic member, one grant per
  phone number and per account (a keyed one-way code of the number is kept after
  account deletion), no monthly refill. Afterwards a Basic member cannot post or
  use AI captions until they buy a plan. Existing free members get the grant the
  first time the server sees them after the deploy. Welcome AI captions work
  like paid ones (Standard 1 credit, Smart 2). The Terms (sections 8 and 9), the
  Privacy Policy (sections 2, 4, 5 and 8) and the in-app summaries say the same;
  legal questions E7 and H13 are open.
- Post units count by platform: posting one video to four platforms uses four
  units.
- Daily posting limit (owner decision 2026-11-24, every plan including
  Business): each connected account may post at most 15 posts per
  platform (TikTok, YouTube Shorts, Instagram Reels, Facebook Reels) in any
  rolling 24 hours, and at most 5 TikTok inbox drafts within those. One code
  table (`apps/api/src/modules/posts/platformDailyPostLimits.ts`) holds the
  numbers. The platforms' own published limits (researched 2026-11-24): TikTok
  about 15 posts per creator per day with at most 5 pending inbox shares,
  Instagram 50 to 100, Facebook 30 per Page, YouTube a per-channel limit with
  no published number (15 is commonly quoted, unconfirmed).
- Account sets (owner decision 2026-11-14): accounts are grouped in numbered
  sets ("account 1/2/3", renamable), each with at most one account per
  platform. Since 2026-11-24 every plan includes 1 set and more are bought
  (it was Basic and Starter 1, Pro 2, Business 3). One post goes to one
  set and never mixes sets; there is no check that a later post reuses a clip.
  After a downgrade the sets over the limit stay connected but locked (the
  member picks which set stays active, otherwise set 1), and a scheduled post
  bound to a locked set is not sent (`SOCIAL_ACCOUNT_LOCKED`). Built behind
  `SOCIAL_MULTI_ACCOUNT_ENABLED` (on for Staging only). The Terms and Privacy
  drafts (Thai and English) describe sets and the downgrade lock since
  2026-11-15; `docs/PLAY_STORE_LISTING.md` keeps sets in its "not yet for store
  copy" table with ready wording. Before Production and before the store copy
  mentions it: prove on Staging that one PostPeer profile keeps two accounts of
  the same platform. With PostProxy each set is its own profile group, so two
  accounts of one platform live in two groups.
- Paid extra account sets (owner decision 2026-11-22; built 2026-11-24 behind
  `SOCIAL_EXTRA_SETS_ENABLED`, see `docs/superpowers/plans/2026-11-23-paid-extra-account-sets.md`;
  since 2026-11-24 the only way to get more than 1 set): after the set every
  plan includes, a member can buy more as a monthly add-on. The first bought set costs 99 THB, the second
  89 THB, and each later set 79 THB (the floor). Caps per plan (owner decision
  2026-12-09): Pro up to 1 bought set (2 in total), Business up to 5 (6 in
  total), Starter and Basic none; sets bought above the cap stay connected but
  locked and the store keeps billing until the member lowers the purchase
  (from 2026-11-24 to 2026-12-09 every paid plan could buy up to 9, 10 in
  total). The store group holds 9 products (1–9 sets: 99, 188, 267, 346, 425,
  504, 583, 662, 741 THB); only 1–5 are offered now, and 6–9 stay for members
  already billed (never delete or repurpose them). The products were created by the owner first;
  design in `docs/superpowers/plans/2026-11-22-postproxy-switch.md` §6.
- Reminder channels (owner decisions 2026-12-16, `REMINDER_CHANNELS` on in
  Production since 2026-12-21): every plan may add and post to them, Basic included. On Pro and
  Business a reminder post uses no post unit (stored on the post at creation,
  `Post.unitFree`, so a later plan change never rewrites past months); on
  Basic (welcome credits) and Starter it counts like any post, one unit per
  platform. "Didn't post" and no answer within 7 days keep the unit; a
  reminder PostDee could not send (channel removed, set locked, owner
  unavailable, scheduled post no longer allowed by the plan) returns it.
  Reminder posts are exempt from the daily per-platform limit. Basic cannot
  schedule, so its reminder posts remind at once.
- Starter can schedule up to 10 days ahead, Pro up to 15 days and Business up
  to 30 days (owner decision 2026-12-09; Starter 14 and Pro 30 before).
  Previously accepted schedules retain their time after this policy change or
  a downgrade. New schedules and reschedules use the current plan's limit;
  these limits do not define R2 file retention. Hashtag radar,
  AI comment center, viral alert, and team access are planned as Pro-only
  and are not built yet.
- Paid-plan AI captioning reads the selected clip and returns SEO
  wording, hashtags, caption options, and hook ideas.
- Every paid plan (Starter, Pro, Business) sends audio plus up to 10 still frames from
  the clip (2026-11-08). The Smart mode also watches a 480p preview of large clips.
- AI caption credits count by generation and mode: Standard costs one
  credit and Smart two, regardless of how many channels are selected
  (2026-11-11). Repeating generation
  consumes the same selected cost; preview dismissal does not refund success.
- Upload AI captioning defaults to Automatic inference from the selected clip.
  Sellers can explicitly choose an output language and supply optional guidance.
- Do not sell prompt-only AI captioning as the main paid feature. Text guidance
  can exist only as an optional extra after the user selects a clip.
- Do not include a separate "AI audio clip review" feature in Starter or Pro
  package marketing for now.
- AI auto editing minutes/top-ups and social post analytics are retired from
  current package marketing. `canUseAnalytics` remains false for all plans.
- Secret AI keys must stay on the backend only. Team editors must never see the
  owner's social account passwords or tokens.

## Phase 2: Growth Features

Items 1-7 below are future growth features that should start after the core
posting and scheduling flow is usable with real provider APIs. Item 8 records
historical hardening for the retained AI editing implementation. The 2026-10-05
product decision above supersedes its active product/release priority.

Recommended order:

1. Link in Bio Generator
   - Publish merchant pages at the configured PostDee API domain `/p/store-name`.
   - Store affiliate links, product links, and campaign links.
   - Explicit publish/update/unpublish controls are included; scheduled-post
     auto-update and click/campaign insights remain future work.

2. EP Link Assistant
   - Help users split long videos into EP.1, EP.2, and later parts.
   - Generate an EP link comment such as "Watch EP.2 here: ...".
   - Require explicit user approval before posting any comment.
   - Support YouTube Shorts, Instagram Reels, and Facebook Reels/Page where official APIs and permissions allow it.
   - Do not auto-post EP link comments on TikTok in this phase.

3. Auto-Branding Watermark (dropped by the owner 2026-12-02)
   - Not planned: no plan includes a watermark, and the automatic PostDee
     watermark was retired (see "Retired Features" in `AGENTS.md`).

4. Trending Hashtag Radar
   - Track hashtag and keyword trends relevant to seller categories.
   - Keep this behind Pro until cost and data sources are clear.

5. AI Comment Center
   - Summarize comments across connected owned channels.
   - Report positive feedback, negative feedback, common questions, and suggested replies.
   - Start with daily reports and suggested replies before any auto-reply behavior.

6. Viral Alert Notification
   - Alert sellers when a post grows faster than expected.
   - Start with simple thresholds such as views increasing by more than 50 percent in one hour.

7. Team and Editor Access
   - Let owners invite editors or agency staff.
   - Editors can prepare posts and schedules without seeing social account passwords.
   - Use role-based access around connected OAuth accounts.

8. Harden the Existing AI Auto Editing System (retired 2026-10-05; history only, not planned work)
   - The existing ElevenLabs + Gemini + mobile FFmpeg flow lets Pro users request Thai transcription, receive internal silence candidates, verify those candidates against the source waveform, burn in subtitles, review the phone-rendered result, and remove supported AI edits they do not want. Only waveform-approved intersections become silence cuts; probe failure keeps the original audio and exposes a local retry that does not upload, prepare, or charge again. The verified Tasks 3–8 implementation is committed locally in `43fa6e0`; Task 9 Steps 1–5 and deployment evidence are complete. Pixel 8 `color-local` passed device/render checks with no quota change but still needs direct zero-upload/prepare log evidence. A new 30-day, Speech-to-Text-only Staging key was deployed on the unchanged SHA, yet `target-30` still failed closed/no-charge with upstream HTTP `401`; ElevenLabs showed 9,994/10,000 credits used. Provider-side quota exhaustion is therefore the leading diagnosis, but the missing upstream response detail prevents calling it confirmed. Wait for or restore provider quota under separate approval, then rerun once before continuing Steps 6–10.
   - Mobile starts every optional capability off. The seller can explicitly enable subtitles, silence cleanup, repeated-speech cleanup, or `AI ใส่เอฟเฟกต์เสียงให้`; with no optional capability selected, target-length shortening can still run by itself. The colour/light and audio-cleanup cards are hidden from setup, with restored values forced off, while legacy internal support remains intact. SFX is an AI analysis path: the server may return only an allowlisted PostDee sound ID at a trusted source anchor, mobile fixes volume at 25%, maps it through final cuts, and renders locally. The manual picker/Studio path is removed.
   - Backend handles auth, quota, temporary storage, ElevenLabs Scribe v2 transcription, Gemini 3.5 Flash-Lite visual/transcript planning with structured JSON and provider-default sampling (no explicit `temperature`), and deterministic rule fallback. It validates the complete timing timeline before using it for subtitles, planning, repeated-speech cleanup, or silence candidates; partial or damaged timing fails closed instead of falling back to a repaired-looking subset.
   - Mobile re-renders accepted capabilities from the original clip, then lets the user continue to posting or open the manual editor.
   - Review uses an adaptive 540p/20 fps preview for sources longer than one minute (720p/24 fps for shorter sources), reports FFmpeg processed-time progress, supports cancel/retry, and reuses identical results. Going to Post renders a separate full-source-dimension file.
   - The mobile target-length safety guard restores context around AI-selected moments when incomplete transcript timing would otherwise leave less than the slider-selected duration.
   - Target-length planning now rejects known prompt leakage and low-quality provider segments, omits those ranges from rendered subtitle lines, then selects one continuous story window. Changing only the duration slider reuses the current in-memory transcript through non-metered `/ai-edits/plan`, so the source audio is transcribed and charged once per analysis settings set.
   - Duration-only replanning also reuses the current source's local 360p visual proxy. Thai continuation-fragment openings receive a soft penalty in transcript and Gemini visual planning so a nearby complete sentence is preferred without hard-blocking a genuinely stronger hook.
   - Real Staging logs exposed repeated Gemini Files upload-start HTTP 400 responses from the hand-written resumable request. Upload, status polling, and deletion now use Google's official `@google/genai` SDK; a deployed device E2E remains the release gate before claiming visual planning is active.
   - The AI editing header shows exact Pro minutes remaining/used, refreshes from `GET /ai-edits/quota`, and adopts the latest `prepare` quota immediately after a metered analysis.
   - The pace tool now appears as “จัดการคำพูดซ้ำ” instead of a fixed filler-word list. The user chooses `AI เลือกให้`, which starts from safely timed adjacent-repeat recommendations, or `เลือกเอง`, which detects the same candidates but starts with no cuts. Both modes let the user keep/remove each safe occurrence before re-render, and manual mode ignores legacy automatic filler ranges. Distributed frequent words remain uncut; subtitle text and media cuts share the same validated range, while unsafe mapping keeps the word.
   - Android FFmpeg rendering supplies bundled Thai-safe Bai Jamjuree, Prompt, or Anuphan fonts to libass, supports validated active-word ASS with static SRT fallback, and compacts kept audio ranges alongside cut video. Transcript-derived gaps never enter that processor directly; every preview, review update, subtitle re-render, and export receives only waveform-verified silence ranges.
   - Android preview completion no longer depends only on the plugin callback: an exact FFmpeg `progress=end` marker exits polling, then the renderer probes the output and requires a video stream before accepting it. Pro preflight releases after 30 seconds; FFmpeg no-progress startup limits are 30 seconds for preview and 90 seconds for full export, but a terminal session or `progress=end` wins before timeout.
   - The render screen labels the final 99% output probe as “กำลังตรวจไฟล์วิดีโอ...” so normal mux/finalization work is not mistaken for a frozen render.
   - AI prepare now renders a lightweight result and opens result review first; Subtitle Studio opens only from the explicit review action. It provides local autosaved drafts, active-word live preview with safe static fallback, cue text and timing edits, add/delete/split/merge, undo/redo, Bai Jamjuree/Prompt/Anuphan selection, colours, fade/pop, outline, shadow, and draggable normalized placement. The pre-AI setup shows one real local frame, allows scrubbing and finger placement, exposes text/outline colours, removes the top/bottom buttons, and labels subtitle density truthfully as 1/3/5 words. The API prepares all three density variants from one transcript, so presentation/density changes in the same editing session do not call the provider or reserve minutes again. Custom placement stays in ASS and fails closed instead of silently falling back to an incorrectly positioned SRT. The implementation is in local commit `43fa6e0`; deployed identity/health match and local colour preview/export passed, while subtitle and API-dependent Pixel 8 parity remain blocked by the Staging transcription provider.
   - The 2026-07-28 integration adds authoritative optional `subtitles.segments[].words`, exact case-sensitive cue reconstruction, one-line 3/4/5-word style rules, display-oriented dimensions for rotated clips, a final subtitle-boundary tolerance, one retry for transient or unavailable media probes, and a hard requested-duration output cap. Focused mobile tests and `flutter analyze` pass; fresh Pixel 8 and physical-device acceptance remain required.
   - The 2026-07-29 live-clip quality fix caps multi-token Thai server cues at five semantic words and 20 graphemes; an indivisible longer brand/URL token remains whole in an isolated cue and mobile shrinks it to measured width. The fix also limits opening pre-roll to a real subtitle-free gap, preserves the Gemini-selected opening/Hook while moving only a dangling Thai tail to the first complete phrase (10% of target, bounded to 1–3 seconds), shares that allowance with the FFmpeg cap, and uses the longer media/transcript duration for planning and quota. API and Flutter automated suites pass; a fresh Staging Pixel 8 render of the same 2:30 clip remains the acceptance gate before release.
   - The duration used above is currently the longer of the official client's native FFprobe result and ElevenLabs' last-word endpoint. Add a server-side M4A/MP4 duration probe plus an API 600-second ceiling before public billing; client duration alone is not tamper-resistant.
   - Baseline Pixel 8 emulator acceptance before the 2026-07-29 quality fix used the 2:30 / 38 MB Thai clip, opened Subtitle Studio with 20 source-timeline cues, restored an autosaved Anuphan draft without another metered prepare, rendered an exact 30-second 2.4 MB preview, and reached result review with the new “แก้ข้อความและรูปแบบซับ” return action. The first run exposed overlapping combined plan/silence/filler cut ranges; the mobile recipe adapter now validates malformed ranges and merges valid overlaps before project validation.
   - The mobile dependency is pinned to `ffmpeg_kit_flutter_new_video` 2.3.2,
     which ships the FFmpeg 8.1.2 CVE-2026-8461 fix for Android and iOS. Store
     release remains blocked on native export smoke tests on physical Android
     and iPhone devices; until those pass, process only trusted team-created clips.
   - Transcript gaps are silence candidates only. The Android/iOS client confirms each candidate against the source waveform before rendering; failed or ambiguous verification keeps the original audio. Silence analysis uses `natural` (1.0 s), `balanced` (0.6 s default), or `compact` (0.4 s) thresholds, excludes leading/trailing gaps, and never places a candidate directly in executable cuts. Mobile applies safety padding, rejects source edges/protected speech, and distinguishes probe failure from a successful empty result. Successful results are cached for the exact source/evidence; failures can retry locally. Repeated-speech cleanup reconstructs Thai fragments only by exact NFC text in raw provider order, inside one reliable segment, with gaps no greater than 0.15 seconds. It recommends only safely timed adjacent words/phrases, keeps distributed frequent words, negation, emphasis, numbers/prices, timed audio-event barriers, and any fragment that cannot be proven exact, while retaining the old exact filler allowlist only for legacy clients. Fair-usage outcomes leave unavailable-only repeat/subtitle/silence requests unmetered, reject explicit empty or colour-only prepare calls before provider work, and preserve metering for legacy requests that omit capabilities.
   - Mobile fits and aligns AI story-plan cuts before applying verified silence and supported repetition cleanup. Dedicated repaired `transcript.boundarySegments` remain separate from visible subtitle cues, so opening/tail alignment still works when subtitles are off without rendering text. Missing or unsafe boundary evidence keeps the planner cut and shows a warning instead of falling back to raw provider segments. Pending setup source is separate from the accepted source/recipe/project; the accepted set changes atomically only after render success, so a failed new-source attempt cannot corrupt review or export.
   - Result review reports verified silence status/count/time and distinguishes “ตรวจแล้ว · ไม่พบช่วงเงียบที่ปลอดภัย” from a failed probe with retry. Repeated-speech summaries do not promise the exact exported savings. Independent rollback flags can disable verified silence or automatic repeat cuts; repeat rollback keeps detection groups visible but read-only and forces empty occurrence selections through every render/export path.
   - The tested color-only local route remains as internal/legacy compatibility but is no longer offered as a seller setup card. Its original-duration path still uses a cut-free recipe with no audio extraction/upload/prepare call; unknown enabled capabilities fail closed, a local retry repeats only rendering, a failed source B render preserves accepted source A, and output uses `_edited.mp4` unless real subtitle content is present. AI SFX now has a separate analysis/placement contract and quota outcome over the existing in-house procedural assets and local renderer. It never accepts provider-controlled volume/URL/path, never falls back to a random sound, and discards anchors removed by final cuts. Physical Android/iPhone listening/A-V-sync evidence remains required before Production.
   - Baseline Pixel 8 emulator verification before the 2026-07-29 quality fix reached an exact 30-second review preview (2.4 MB), showed live progress and recoverable cancellation, produced a 29.994667-second full export (about 14 MB), and opened the Post flow. The post-fix rerun and physical Android/iPhone export tests remain required before Store release.
   - Task 9 now records exact codec/FPS/file size/audio peak/timebase evidence for the `color-local` full export. Other paths and manual lip-sync remain pending; do not describe renderer acceptance as complete until the full matrix records real device evidence.
   - The 3-second hook remains `planned` with no renderer. Production keeps `ENABLE_EXPERIMENTAL_AI_HOOK=false`; `true` is internal setup-UI QA only.
   - Beat-sync setup can keep original audio or select an owned MP3/M4A/WAV file with a rights confirmation, plus cut intensity, music volume, and voice ducking. Production keeps this capability locked as `เร็ว ๆ นี้` because a verified cross-platform music catalog, beat detection, and real music mixing remain future work. Internal QA may expose only the setup UI with `ENABLE_EXPERIMENTAL_BEAT_SYNC=true`.

## Guardrails

- Do not use bot, scraper, or browser automation for social posting.
- Do not post comments or replies without explicit user approval.
- Do not add TikTok auto-comment support until official API support and policy review are clear.
- Keep secret keys only in backend environment variables, never in the Flutter app.
- Keep `ENABLE_EXPERIMENTAL_AI_HOOK` and `ENABLE_EXPERIMENTAL_BEAT_SYNC` absent or
  `false` in production until their real analyzers/renderers pass device tests.
- Keep Phase 2 behind Pro or future Agency plan gates where appropriate.
- Do not market separate AI audio review while real-clip AI captioning covers
  that user need. AI auto editing is retired and is not a substitute.
- Keep Pro-only social/team tools scoped so editors can prepare work without
  seeing owner credentials or tokens.

## Code Health Follow-ups (2026-11-29 check)

Done from the 2026-11-29 code health check: retired AI editing code deleted
(PR #382), iPhone screen-awake and native file digest (PR #380), and focused
lint rules (Dart `unawaited_futures` and friends; API ESLint promise and bug
rules, `npm run lint` in CI). Still open:

- **Giant files.** `uploader_screen.dart` (plus its `part` files) and
  `postdee_api_client.dart` are split gradually, one area at a time, when that
  area is being changed anyway. No big-bang rewrite.
- **iPhone native parity.** The fast clip cutter (Android Media3 `ClipCutter`)
  and the native clip picker still have no Swift version; iPhone uses FFmpeg
  and the plugin picker. Build them when a real iPhone is available to test,
  before the iOS launch.
- **Shared API contract (later).** Requests and responses are written by hand
  in both the Dart client and the TypeScript routes. An OpenAPI document with
  a generated Dart client would stop the two sides drifting apart.
- **FFmpeg package watch (later).** `ffmpeg_kit_flutter_new_video` is a
  community fork; on 2026-11-29 it was active (3.0.0 on 2026-11-20,
  4.0.0-beta.1 on 2026-11-21) while PostDee pins 2.3.2. Upgrade as its own
  task with device checks of clip split, AI caption audio and the
  cover editor.

## App Store & Google Play Compliance

To ensure the app passes store review guidelines, the following must be implemented before the first production release:
1. **Payments**: Use RevenueCat to process all digital subscriptions natively through Apple and Google to comply with in-app purchase rules.
2. **Authentication**: If Google Sign-In is offered, Apple Sign-In MUST also be implemented in the mobile UI (supported natively by Firebase Auth). Done in code and UI (2026-11-15): `FirebaseAppleAuthGateway` uses Firebase `signInWithProvider('apple.com')`, the iPhone sign-in screen shows "Sign in with Apple" first at the same size as Google, and `ios/Runner/Runner.entitlements` declares the capability. Still needs the Apple provider enabled in Firebase, the capability on the App ID/provisioning profile, and a real-iPhone test.
3. **Account Deletion**: Partially implemented and temporarily disabled in
   Production. The Profile screen warns that store subscriptions must be managed
   separately; iOS/macOS Apple users pass readiness, reauthenticate, and revoke
   Apple access before `DELETE /account`. Initial Firebase deletion must persist
   recent-authentication authorization; stale/missing-identity retries require
   that same UID's stored proof, not only a lifecycle tombstone. Apply migration
   `20261014003000_authorize_account_deletion` and regenerate Prisma before the
   patched API; existing tombstones receive no authorization backfill.
   The cleanup saga sets a durable marker
   for the managed-upload owner prefix, reconciles/aborts multipart sessions,
   disconnects PostPeer integrations, removes queued jobs/R2 objects/database
   data, and deletes the Firebase identity last. The shared-drain implementation
   delivered to Staging
   records operation lifetimes and exclusive cleanup claims in PostgreSQL,
   including worker provider calls. Keep `FIREBASE_AUTH_DELETE_ENABLED=false`
   until its additive migration and all-process upgrade/drain cover the target
   environment,
   then pass real Redis/provider/Firebase, physical-device, slow-network, OAuth
   and R2 lifecycle/legacy-upload tests. Unresolved tickets never auto-expire.
   Apple Sign-In remains unavailable on Android/web until server-side token
   revocation exists there. The repository Blueprint already selects strict
   `multipart` uploads; verify the deployed value and legacy-client rejection
   before claiming the rollout is complete.
   **App Store blocker (2026-11-16 check):** guideline 5.1.1(v) rejects an app
   whose in-app deletion does not work, and `FIREBASE_AUTH_DELETE_ENABLED` is
   still `false` on Staging and Production while the in-app Terms say deletion
   is turned off. Pass the disposable connected-account test on Staging, turn
   it on there and then in Production (owner approval), and update the Terms.
4. **Content & Safety**: Rely on Gemini's built-in safety filters to prevent abusive or explicit AI generation.
   Public store link pages carry a "Report inappropriate content" link, owners
   can take a reported page offline from the admin console, and the Terms state
   the page content rule (2026-11-16, guideline 1.2).
5. **Policies**: Version 1.0 of the Privacy Policy and Terms (2026-11-23,
   owner-approved, not lawyer-reviewed) is served by the API at `/privacy` and
   `/terms` (`https://postdee.link/privacy` for the stores), and the in-app
   summaries link to it. The promises at the top of
   `docs/LEGAL_REVIEW_QUESTIONS.md` still have to be made true first.
6. **iOS upload settings** (done in code 2026-11-15): `ios/Runner/PrivacyInfo.xcprivacy`
   declares no tracking, the collected data and the required-reason APIs
   (including for the FFmpeg frameworks, which ship no manifest);
   `ITSAppUsesNonExemptEncryption=false`; iPhone only until iPad layouts are
   tested. Keep the App Store privacy labels in step with the manifest and check
   the first upload for ITMS-91053 warnings. Camera and microphone purpose
   strings were added 2026-11-16 because FFmpeg and image_picker link those
   APIs (ITMS-90683); iPhone screens are portrait only.
7. **Third-party AI consent** (done 2026-11-15): the first AI caption per
   account asks before clip data goes to the external AI providers
   (guideline 5.1.2(i)). Since 2026-11-16 the Account page shows the answer
   and lets the seller withdraw it or agree without starting a caption.
8. **Subscription disclosures** (done in app 2026-11-15): the paywall shows the
   monthly and yearly auto-renewal notes and links Terms of service and Privacy
   policy. App Store Connect still needs the Terms (EULA) link in the
   description or a custom EULA. iPhone copy names only the App Store.
9. **Review build settings**: `build_ios.yml` builds without
   `REVENUECAT_IOS_API_KEY` or the store product ids, so App Review would see a
   paywall that cannot load prices. Add them (and signing) before submission.

## Immediate Next Steps

1. Sync remaining mobile and backend package copy with the new Starter 199 and
   Pro 299 positioning.
2. Test real-clip captioning against R2/Gemini with real videos, then harden
   spoken-language detection and market-aware prompting.
3. Verify the caption-usage migrations are applied in each target database and
   test persistent credit reservation, refunds, and quota enforcement against
   real PostgreSQL. `render.yaml` already selects `CAPTION_USAGE_STORE=prisma`.
4. Enable the Firebase providers/capabilities and run real-device auth tests;
   the project files are already present.
5. Verify the deployed upload mode matches `render.yaml`, which already selects
   `UPLOAD_PROTOCOL_MODE=multipart`. Test mobile multipart upload, retry,
   completion, abort/account cleanup, and the `426 UPLOAD_CLIENT_UPGRADE_REQUIRED`
   response for legacy clients against real R2. Cover publishing through the
   current in-process API scheduler; a separate BullMQ worker is optional.
6. Verify the per-user PostPeer connect/refresh flow while Staging remains
   disabled, cancel old queued/scheduled records, then run controlled real
   publishing with disposable connected accounts. Confirm readiness returns to
   `503` after restoring `disabled`. Verify `FACEBOOK_REELS` delivers Facebook
   Page Reels via `contentType: 'reel'` with no Page feed fallback, verify
   uncertain outcomes before retrying, and defer individual social
   API app reviews.
7. Finish the remaining live customization checks for published appearance,
   public images, browser copy/open and unpublishing on the deployed Staging
   version. Verify R2 lifecycle settings and confirm pages disappear on account
   deletion before claiming full release acceptance.
8. Retain legacy editing safety tests and shared media helpers without exposing
   editing, subtitles, music, or editing-minute top-ups as active product features.
9. Yearly billing: after the API and a compatible app build are out, the owner
   creates `postdee_starter_yearly`, `postdee_pro_yearly` and
   `postdee_business_yearly` in Google Play Console and App Store Connect
   (one App Store subscription group with the monthly products), attaches them
   to the existing RevenueCat entitlements, then runs sandbox tests on a real
   device: fresh yearly, monthly → yearly, yearly → monthly, upgrade,
   downgrade, cancel, restore and refund. The checklist is in
   `docs/PLAY_STORE_LISTING.md` section 9.
10. PostProxy switch: the owner buys the PostProxy Business plan and sets
    the live key in Render; then finish the sandbox checks in
    `docs/superpowers/plans/2026-11-22-postproxy-switch.md` §8, register the
    webhook, ship an APK that trusts `postproxy.dev`, drain PostPeer posts,
    switch Staging to `SOCIAL_PUBLISHER=postproxy`, reconnect test accounts
    and run `postdee-publish-e2e` on all four platforms with the owner's
    approval. Paid extra sets wait for the owner's 9 store products.
11. Reminder channels (`docs/superpowers/plans/2026-12-16-reminder-channels.md`):
    merge the API (PR #718) and deploy it to Staging with `REMINDER_CHANNELS`
    off; the owner approves switching Staging on (and a real push, since
    Staging pins `PUSH_SENDER=mock`); install a Staging build on a real
    Android phone and check the hand-off into Instagram and Facebook (posting
    to a real account is the owner's own action); then the Production API
    with the switch off, a Play build, and the owner's OK to switch
    Production on. Server always before app; turn the switch off before any
    rollback.
