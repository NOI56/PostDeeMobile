# GO_LIVE.md — Production Integration Checklist

Most external integrations have a real adapter behind a config flag. A flag and
credentials are not proof that the full feature is production-ready: each row
below lists the remaining provider/device verification. Social post analytics
is retired; platform metric ingestion is no longer a launch task.
Sentry error reporting is implemented but opt-in:
set `SENTRY_DSN` together with `SENTRY_ENVIRONMENT` (`development`, `staging`
or `production`; the API refuses to start with a DSN but no environment) for the
API and the Mobile Sentry define per environment, then
verify delivery before relying on it. AI video editing (including beat/hook
rendering, editing minutes, and top-ups) is retired; see the Retired Features
table in `AGENTS.md`.

Default values keep everything in mock/local mode so the app runs without any
third-party accounts.

**Google Play closed test needs Production (2026-11-24).** Play distributes only
the release package `com.postdee.postdee_mobile`, which uses the Production
Firebase project and API, so closed testers and the Google reviewer account run
against Production. Production (`postdee-api` and `postdee-postgres`) has been
running since 2026-11-24; `docs/PRODUCTION.md` is the newest-first record of
every Production change. The ordered setup, with the owner decisions it needs,
is in `docs/superpowers/plans/2026-11-24-production-for-play-closed-test.md`.

## Security integration gate (2026-10-13)

Port only the applicable earlier security fixes onto verified main `f5dea16`
(initial preparation started from `c4e5220`);
retain current Store link/composer, scheduling/idempotency, auth timeouts and
billing pending-confirmation behavior. The source port has no new migration,
dependency change, provider activation or Production release. Existing
`FIREBASE_AUTH_DELETE_ENABLED=false` and infrastructure gates remain.

Purchase readiness is additive; keep legacy GET preparation until incompatible
buying builds are retired. Deploy protocol-1 API first, then the updated Staging
APK. Require source-specific full checks and exact package/API/Firebase/signature
build checks before deployment, then retained-data device smoke against the
compatible API before declaring delivery complete; do not count old CI or the earlier 180 unrun
audit cases as delivery evidence. The existing Actions workflow is not proof
of all OS sandbox controls required by the installed audit skill. The user
explicitly approved normal host/CI test/build execution for this delivery.

API tests/build/schema and Flutter tests/analyze pass. Runtime `9244f16` is
pushed to main, Staging Live and installed as exact APK8017 with retained-data
basic Emulator smoke. See the actual SHA/checks/deployment/APK
receipt in `superpowers/plans/2026-10-13-security-main-delivery.md`. Remaining
cross-process Redis/provider drain and OS background notification guarantees
are not closed by a source review. Existing token rotation and authenticated
unregistration are retained; runtime verification of that lifecycle is pending.

## Pending-work integration gate (2026-10-08)

Mobile cleanup is already integrated/pushed on main at `b1f793c`, with app-source
CI `37749129032` at `aafd076`. Source integration
`36dbaccb1d23ee46f9c970f2fdd8fff3d32b01d0` is now pushed/on main, with
exact-source CI `37754460435` passing both API/Mobile jobs. It adds readiness/lifecycle
hardening, mutating-read owner guards and opt-in owner media previews without a new
migration, dependency refresh, provider activation or infrastructure change.
Its dated source/test/delivery record is
`superpowers/plans/2026-10-08-integrate-pending-main-work.md`.

Staging deployment is now complete at source
`9baa18c3483b2abd9b6f0ac619e74c00e15cbec6` (same API/runtime as `36dbacc`),
Render `dep-db3m2g59fdbs73ecbib0` on 2026-10-08. Health/readiness, authenticated
empty-owner contracts and separate R2 fixture delivery/range/cleanup pass;
configuration remains unchanged. The owner has zero posts, so nonempty native
Home/two-owner checks remain unverified. Full evidence is in the integration
plan; these checks do not close Redis/provider/crash/Production gates.

Verify case/trailing-slash variants of mutating social/billing reads and
`GET`/`HEAD` upload-status reconciliation preserve the account deletion barrier,
including deletion that begins while the read is running. Main already prepares
Users in the individual Prisma routes after their own validation/quota gates;
this integration preserves that behavior without a generic duplicate upsert.

Keep the memory scheduler at one API instance. Drill orderly shutdown and
restart with complete saved receipts, then separately handle uncertain provider
acceptance under maintenance. An uncertain `PUBLISHING` row is left untouched,
keeps readiness unavailable and must not be automatically resent. Restore
readiness only after verifying the actual provider result and restarting.
Real Redis worker drain/stalled jobs and a shared owner mutation/deletion barrier
remain gates before independent workers or multiple API processes.

Local verification now passes 1,609 API tests, 1,588 Flutter tests, analysis,
build/schema/catalog checks and the final 45-test badge/Home run. Compiled
mock-safe entry-point health/readiness/auth and SIGTERM smoke pass. The Staging
APK updates with the existing signature and retains account/profile/session
state. Native smoke observes Home/Calendar/Store/Account, four-step full-screen
composer without a dock, and close returning Home without edits. No save,
publish, purchase, OTP or connection mutation was performed. Exact APK/source
receipt is in the integration plan; CI passed API/Mobile and intentionally
skipped APK build, which was validated locally. These checks do not replace
the live release gates above. Never uninstall/clear data to bypass an
update-signature failure. Production has no Staging marker by default. The user
separately authorized the Staging deployment/media check; its cleanup and
remaining device/owner/provider gates are recorded in the integration plan.

## Profile Page Replacement Gate (2026-10-05)

Profile link replaces AI editing/Subtitle Studio in the active app. The editing
verification notes later in this document are historical compatibility gates,
not requirements for shipping this replacement. AI captions remain active.

- Staging migration applied: `20261005180000_add_link_in_bio_profile`; Render
  logs confirm all 13 migrations completed. Production still requires the
  additive migration/generated Prisma client and `POST_STORE=prisma` for durable
  public pages before deploying this feature there.
- Signed-in Firebase Android Staging publishing, republishing, updating an
  already-published snapshot, and confirmed-URL copy passed. Republish → rename
  to `PostDee Demo Updated` → update → authenticated owner GET retained the same
  confirmed URL/copy/open controls with no pending-change or unknown-state
  warning. Anonymous HTTP `200` with `no-store`/CSP passed in the first publish
  run; opening/rendering the confirmed `/p/<slug>` URL in a live browser remains
  a separate unverified acceptance check.
- Check duplicate slugs, invalid destinations, offline/timeout recovery, and
  separation between local draft changes and the last public snapshot.
- Verify unpublish, reload, and account deletion make the public URL unavailable,
  and switching accounts never reveals the previous owner's draft/page controls.
  App unpublish passed through confirmation and the DELETE response: unpublished
  status replaced the URL/copy/open controls while retaining the inputs and one
  canonical link. Authenticated owner GET after unpublish passed, then a
  force-stop/start without clearing data retained the signed-in account,
  unpublished API state, store/slug, and canonical link after opening the Home
  card. After the later published-snapshot update, unpublish confirmation and
  authenticated owner GET passed again with copy/open controls removed. The
  final private sample is `PostDee Demo Updated`, the original slug, and one
  canonical link, left unpublished. Live public `404` has not been requested
  because the domain block remains in place; automated tests do not replace
  these live gates. Keep Firebase
  account deletion disabled until its durable owner barrier and existing release
  gates are complete.
- No third-party statistics API is required. The owner bought `postdee.link`
  on 2026-11-15 for short store links (`https://postdee.link/<slug>`); the code
  supports it behind `PUBLIC_STORE_LINK_BASE_URL` (see `API.md`, "Short store
  links"). Steps 1-4 below were done on Staging on 2026-11-16 with the
  owner's approval (see `docs/STAGING.md`): `postdee.link` is attached to
  `postdee-api-staging` and the variable is set there. Production has neither,
  and installed app builds keep showing the API-host `/p/<slug>` link until a
  build with the trusted-host check is installed. Activation, each step with
  the owner's approval:
  1. Attach `postdee.link` as a custom domain to the Render service that should
     answer it (Staging first, as done on 2026-11-16).
  2. In the domain's DNS zone add a CNAME `@` and a CNAME `www`, both pointing
     to that service's `*.onrender.com` name (Render's guide, checked
     2026-11-16; Render redirects `www` to the root), set to "DNS only" (not
     proxied), remove any AAAA records, and set SSL/TLS encryption to "Full".
  3. Wait until Render shows the domain verified and its certificate issued,
     then check `https://postdee.link/health`. Proxying can be switched on
     afterwards; it is optional.
  4. Set `PUBLIC_STORE_LINK_BASE_URL=https://postdee.link` on that service and
     redeploy; open a published store at `https://postdee.link/<slug>`.
  5. Ship a Mobile build that contains the trusted-host check; older builds keep
     showing the API-host link.
  Before Production launch, move the domain from Staging to Production:
  detach it from Staging, attach it to Production, point both CNAMEs at the
  Production `*.onrender.com` name, then set the variable on Production and
  unset it on Staging (Staging links fall back to `/p/<slug>`). Between
  steps 1 and 4 the domain answers every API path, like the API host does.
  This feature's API/migration is deployed on Staging; Production remains
  suspended and has not been deployed in this run.

Staging evidence recorded 5 October 2026, **18:26 Asia/Bangkok**: PR
[#13](https://github.com/NOI56/PostDeeMobile/pull/13), `main`
`97a7b89b0984f7e41b0422a9c542d6cc9f91e0c9` (same API/mobile tree as feature
`43773ba`), Render service `srv-d9bb72ojs32c739osa5g`, deploy
`dep-db1ohp142hec73dksqqg` Live. Firebase publishing succeeded for `PostDee Demo`,
slug `postdee-demo-20261005`; `https://EXAMPLE.com` normalized to
`https://example.com/` and URL copy displayed the native confirmation toast.
Flutter 1,048 tests/API 1,106 tests, analyze/build/schema/helper checks, PR/main CI,
and unsigned iOS build passed. The unsigned build is not iPhone device evidence.
Local public-page browser QA passed at mobile and desktop sizes. Live browser
access was rejected by saved user-permission blocks even after permission in
this session; no alternate browser or HTTP workaround was used. Live visual
rendering/open-link/public-`404` checks remain unverified. The final sample
`PostDee Demo Updated` was left **unpublished** in the private builder after
republish/update/unpublish and owner reload; the earlier anonymous `200` is dated
publication evidence, not a claim that its public page is still live. No service
plan, payment, or configuration was changed. See `docs/STAGING.md` for the
remaining live gates.

## Staging Gate

The repository defines an isolated Staging Blueprint/database and records a
successful API `/health` check. It also records earlier Android Debug
Firebase/Google login, RevenueCat Test Store purchase, and Restore/resync tests
through Staging. Those records are not proof that the hidden credentials or the
same E2E flows still pass for the current release candidate; recheck the Render
Dashboard without exposing values and rerun the applicable smoke tests. Project
records say the RevenueCat Play app/products/entitlements/default offering,
production Android public SDK key, and signed AAB were prepared; recheck the
provider dashboard and build artifact. Play Console app/subscriptions, internal
testing, service credentials, real Google Play purchase, lifecycle, physical
Android, R2, Gemini/ElevenLabs,
Phone Auth, and the remaining provider-level social publishing paths still need current-candidate tests. Hidden
Staging credentials must be confirmed in the Dashboard before those tests.
Mock push and Firebase deletion remain off,
and social publishing stays fail-closed `disabled` except during a controlled
test account run. In this mode authenticated publishing readiness, post create,
post reschedule, and publish-now return `503 SOCIAL_PUBLISHING_UNAVAILABLE`;
post cancel stays available. Current mobile clients preflight before
preparing or uploading the video, but this is only a configuration gate and is not proof that
PostPeer, storage, the queue/worker, or an account connection is healthy.
Complete `docs/STAGING.md` before deploying this release candidate to Production;
never point Staging at the Production database, R2 bucket, Firebase project, or
user-owned PostPeer connections.

## Status

| Area | Status | Switch |
| --- | --- | --- |
| Database (Postgres/Prisma) | Staging 13 migrations confirmed 5 October 2026; Production Live check required | `*_STORE=prisma` + Render-managed `DATABASE_URL` |
| Link in Bio | Staging app publish/republish/update/copy/unpublish/owner reload/restart and earlier anonymous HTTP `200` passed; updated sample left unpublished; live browser/open-link/public `404` gates pending; not Production accepted | `POST_STORE=prisma` + LinkInBioProfile migration/generated client |
| Scheduling worker | ⚙️ configured in-process; current Live check required | one instance with `PUBLISH_QUEUE=memory` |
| Caption from keywords (Gemini) | ⚙️ repo-ready, Live secret/function check required | Render declares `CAPTION_PROVIDER=gemini` and `GEMINI_API_KEY` as a hidden value; confirm the key in each environment and run the current release candidate |
| Social publishing (PostPeer) | earlier controlled YouTube Private E2E passed; Phase 2 release blocked | Apply the settings/outcome migration and API first, verify readiness version 1, inspect legacy backlog, then test TikTok inbox draft, YouTube compliance/visibility, Instagram, Facebook Page publish/draft, target revalidation, scheduling/recovery, and Production. TikTok Direct Post stays off in Production through `TIKTOK_DIRECT_POST_ENABLED=false` |
| Video upload (Cloudflare R2) | ⚙️ ready | `VIDEO_STORAGE=r2` + R2 creds |
| Auth (Firebase) | ⚙️ recorded Android Debug Staging Google pass; rerun current candidate; Production/iOS/Phone/physical-device tests remain | `AUTH_PROVIDER=firebase` + environment-specific project |
| Account deletion | Staging real-service acceptance passed 2026-10-26 (in-app and admin paths) and 2026-11-14 (in-app UI on an emulator, recent-login guard, a real R2 object under the owner prefix removed); PostPeer cleanup with a connected social account not exercised; Staging switched on to stay on 2026-11-23 after a third in-app run passed (store page and logo gone, success only after identity removal; social provider cleanup still not exercised); Production switched on 2026-11-24 with the owner's approval (Blueprint and service; not yet proven on Production) | The cleanup saga, deletion authorization proof and durable PostgreSQL owner-operation drain (`ManagedOwnerOperation`/`ManagedOwnerDeletionRun`, migration 18) are Live on Staging since 2026-10-14. Since 2026-10-25 the saga also deletes the emptied PostPeer profile after disconnecting its integrations. Both services have `FIREBASE_AUTH_DELETE_ENABLED=true` (Staging 2026-11-23, Production 2026-11-24); a Production run with a throwaway account is Phase B of `docs/superpowers/plans/2026-11-24-production-for-play-closed-test.md`. The public `GET /account-deletion` page (contact `postdee.support@gmail.com`) and the owner-only admin console deletion action for verified email requests (`POST /admin/api/account-deletions`, migration `20261026010000_admin_account_deletions`) were added on 2026-10-26 and share the same flag and saga. Late legacy signed-PUT uploads are closed in the Production Blueprint by strict `UPLOAD_PROTOCOL_MODE=multipart` (2026-10-25) |
| Subscriptions (RevenueCat / App Store / Play) | ⚙️ recorded Test Store purchase + Restore/resync pass and prepared Play configuration/AAB; recheck provider/build state and rerun current candidate; real-store/device tests pending; yearly products (2026-11-14) exist in code and in the RevenueCat Test Store (USD 9.90 test price, entitlements attached, no offering), while Play Console and App Store Connect products and real-store sandbox tests are pending (section 5); since 2026-11-26 the Play merchant account exists and all six Play subscriptions (Starter, Pro and Business, monthly and yearly) exist but no base plan is active, and launch sells monthly only (owner decision 2026-11-29; the yearly base plans stay inactive and are not deleted); the current sale countries and prices are in `docs/PRODUCTION.md`; RevenueCat has the Play products attached to their entitlements; since 2026-12-01 it also holds the Play service-account key (`revenuecat-play@postdee-3c163`; the subscription-purchase check still waits for Google's permission propagation) and an active Production webhook whose test event got `202`, and since 2026-12-03 the monthly base plans are active, real-time developer notifications reach RevenueCat, and one real Starter purchase granted the plan and its refund ended it at once; renewal, self-cancel, restore, extra sets, Pro and Business are not yet tested with real money (`docs/PRODUCTION.md`, 2026-12-03) | `BILLING_PROVIDER=revenuecat` + environment-specific webhook token + server REST key |
| TikTok ad measurement (Android store builds) | built 2026-12-10, off: TikTok App ID made 2026-12-10 but not in any build yet; never run on a phone | The owner's TikTok Ads Manager account exists since 2026-12-10 (Thailand, THB, Bangkok time). Build 2021, the first public release, ships with `TIKTOK_APP_ID` empty and the SDK off. Once that listing was public, the app was added in Events Manager (Connect data source > App > TikTok SDK, 2026-12-10): TikTok App ID `7717622325583069236` for `com.postdee.postdee_mobile`. The plain listing URL failed ("crawl app info failed") because Play does not sell the app in TikTok's crawler country; the URL with `&gl=TH` worked. Events Manager also issued an App Secret, shown only once; the owner keeps it, and it is not in the repository. The cached SDK 1.7.1 signs event uploads with that secret (`X-TT-Signature`, HMAC-SHA256 keyed by the `TTConfig` access token), so since 2026-12-10 the app passes it as `TIKTOK_APP_SECRET` and stays off without it, and `tool/postdee-production.ps1` refuses an ID without a well-formed secret. Put both `TIKTOK_APP_ID` and `TIKTOK_APP_SECRET` in `production.local.json` of the build checkout and build a bundle numbered 2022 or higher. After release, check Events Manager shows the install and launch events from a real install, and never leave Events Manager's test mode on for the store app. Ads also wait for TikTok billing (taxpayer ID typed by the owner, address, payment method) and for the "ad placement agreement is not effective" banner to clear |
| Durable queue / publish concurrency | current single-process path only; multi-instance/separate real worker blocked | BullMQ exists, but production scale also requires a database/Redis owner lease or transactional outbox/claim-and-drain boundary across API mutation, worker provider call, and account deletion |

## 1. Gemini caption (free key — easiest)

- `CAPTION_PROVIDER=gemini` (already set)
- `GEMINI_API_KEY=...` — hidden Dashboard secret declared by both Blueprints;
  repository files cannot confirm its current value or validity
- `GEMINI_CAPTION_MODEL=gemini-2.5-flash-lite` (explicitly pinned in Production and Staging)
- Caption tiers (2026-11-08), pinned in both Blueprints:
  `GEMINI_CAPTION_SMART_MODEL=gemini-3.5-flash-lite`,
  `GEMINI_CAPTION_FALLBACK_MODEL=gemini-3.1-flash-lite`, and
  `AI_CAPTION_SMART_ENABLED` (`true` on Staging, `false` on Production until the
  owner approves Smart). Optional tuning with code defaults:
  `GEMINI_CAPTION_HEDGE_DELAY_MS=8000`, `GEMINI_CAPTION_SMART_HEDGE_DELAY_MS=16000`,
  `CAPTION_GENERATION_TIMEOUT_MS=25000`, `CAPTION_SMART_GENERATION_TIMEOUT_MS=50000`.
- A stalled or failing primary starts the backup model in parallel; the first
  valid caption wins and is charged once. If both fail, the request falls back
  to the uncharged local template. Older notes about "no secondary model" are
  superseded.
- **Before real customers:** every caption model must run on a billing-enabled
  Gemini key. The free tier allows 20 requests per day per model (one caption
  uses 3 or more) and lets Google use submitted media to improve its products.

## 2. Social publishing — PostPeer (unlocks real posting)

- Sign up at https://postpeer.dev and connect the TikTok / YouTube / Instagram /
  Facebook accounts there.
- `SOCIAL_PUBLISHER=postpeer`
- `POSTPEER_API_KEY=...`
- Optional: `POSTPEER_API_BASE_URL` (default `https://api.postpeer.dev`)
- `GET /publishing/readiness` is an authenticated config preflight. Its `200`
  response `{ "status": "ok", "acceptingPosts": true,
  "platformSettingsVersion": 1 }` means only that the API
  process is not set to `SOCIAL_PUBLISHER=disabled`; it does not probe PostPeer,
  R2/S3, the queue/worker, or user connections.
- Apply `20260811130000_add_platform_publish_configuration`, deploy the API, and
  verify version `1` before releasing Phase 2 Mobile. Current Mobile checks both
  `acceptingPosts` and version >= 1 and fails closed before upload otherwise.
- Both readiness `200` and disabled `503` responses set
  `Cache-Control: private, no-store`. Treat this as a defensive no-storage rule,
  not proof that caching caused an earlier mismatch.
- `POST /posts`, `PATCH /posts/:id`, and `POST /posts/:id/publish-now` enforce
  the same gate at the write boundary and return
  `503 SOCIAL_PUBLISHING_UNAVAILABLE` before post/quota/queue mutation.
  `DELETE /posts/:id` remains available to clear old work.
- Old clients do not preflight, and configuration can change after a new client
  preflights. An object uploaded before the authoritative `503` is not removed
  by the post route; verify temporary-object cleanup/lifecycle behavior.
- Before switching Staging to `postpeer`, inspect and cancel every old `QUEUED`
  or scheduled record. The current single-instance in-process scheduler polls
  Prisma for due posts, so old work can be submitted shortly after the switch.
- Keep Staging `SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG=true`. A guarded PostPeer
  deploy starts only when one atomic global aggregate count with status in
  `QUEUED` or `PUBLISHING` is zero; future schedules are included. A query failure
  also blocks startup before the scheduler and HTTP listener; the check returns
  no post/user/media details. This guard is for `PUBLISH_QUEUE=memory` only and
  is not added to the Production Blueprint.
- Startup reads config once and passes the same object to the app and scheduler
  diagnostics. Capture the non-secret `mode`, `publisher`, and
  `emptyBacklogGuard` startup line. Count activation as passed only when the
  separate guard-pass line appears after scheduler startup; a Live deploy or
  generic scheduler/listener log is insufficient.
- Do not add shared `POSTPEER_*_ACCOUNT_ID` values to production. The per-user
  connect/refresh/disconnect flow is implemented and must be verified with a
  connected test account before production publishing is enabled.
- A fresh authenticated user is ensured in the local User store before the
  PostPeer profile is saved. The provider profile gets a stable pseudonymous
  required name, not the Firebase UID, email, phone, or display name.
- If one older 40-bit PostPeer profile lost its local mapping, configure both
  `POSTPEER_LEGACY_RECOVERY_FINGERPRINT` (the 64-hex
  `HMAC-SHA256(POSTPEER_API_KEY, "postdee-legacy-recovery:<firebase-user-id>")`)
  and `POSTPEER_LEGACY_RECOVERY_PROFILE_ID`, refresh that signed-in user once,
  verify the connection, then remove both variables. Never leave partial
  values configured or use the short legacy profile name as ownership proof.
- Social post analytics is retired: authenticated `GET /analytics/summary`
  returns `410 ANALYTICS_RETIRED`, and `canUseAnalytics` remains `false` for
  every plan. Historical metric storage and publishing delivery-status records
  remain for compatibility and account deletion; Firebase app telemetry and
  error monitoring keep their existing settings. See
  [Retired Features in AGENTS.md](../AGENTS.md#retired-features-do-not-revive).
- The backend calls `POST /v1/posts` with the `x-access-key` header, sends
  `content`, `platforms`, `mediaItems`, and `publishNow`, and resolves uploaded
  video keys to signed R2/S3 download URLs before calling PostPeer.
- A `202 pending/publishing` response is polled through
  `GET /v1/posts/{postId}` for roughly two minutes. The worker accepts success
  only with a real platform URL/id and never creates a fake external id.
- Phase 2 exact intent is TikTok `INBOX_DRAFT`; YouTube title,
  Private/Unlisted/Public, made-for-kids and the AI-media answer (the
  community-guidelines tick was removed on 2026-11-15); Instagram share-to-feed; and Facebook
  Page Reels `PUBLISH|PAGE_DRAFT`. The two-field TikTok `DIRECT_POST/SELF_ONLY`
  shape remains only for legacy persisted work.
- TikTok Direct Post with a member-chosen audience, interactions, disclosure
  and consent is gated by `TIKTOK_DIRECT_POST_ENABLED` (code default `false`;
  `render.yaml` pins `false`, `render.staging.yaml` pins `true`). While it is
  `false`, the API answers `403 TIKTOK_DIRECT_POST_DISABLED` to the publishing
  options lookup and to `POST /posts` with Direct Post settings, the worker
  fails an already queued Direct Post without calling the provider, and Mobile
  hides the choice. Keep it `false` in Production until the provider's TikTok
  audit approval is recorded and one controlled public Direct Post has passed.
  Turning it on is an environment-variable change that needs the owner's
  approval. Confirm the value on the service itself: when
  `AI_CAPTION_SMART_ENABLED` was introduced, the value in the Blueprint was not
  applied to the existing Staging service until it was set by hand (see
  `docs/STAGING.md`).
- Use empty disposable accounts: Instagram has no per-post Private mode, and
  YouTube may keep requested Unlisted/Public uploads Private until API audit.
- `FACEBOOK_REELS` retains its existing value and always sends PostPeer
  `platform: 'facebook'` with `platformSpecificData.contentType: 'reel'`. A video
  is required and there is no Page feed fallback. Existing `PUBLISH|PAGE_DRAFT`
  (`published: false` for the draft) and optional explicit `isAiGenerated` remain
  unchanged. Real-account Page Reel and Page-draft E2E is still pending.
  Optional signed `videoThumbnailUrl` remains best effort; display on a Reel
  needs real-account verification, and the provider may choose the cover. Do not
  apply Page Video duration/width limits to Page Reels.
- Deployment note: updated publishers also route existing queued/scheduled
  `FACEBOOK_REELS` jobs to Page Reels, preserving their accepted settings and
  target snapshots. No new client fields, environment variables or migrations
  are required. Deploy every publisher before treating the new route as active;
  deployment/health alone does not prove Reel delivery or production readiness.
- Mobile publish drafts are app-owned Application Support files scoped by the
  stable authenticated user ID. Saving one must not create an API post, upload to R2,
  contact the provider, enqueue work, or consume post quota; the backend has no
  `DRAFT` post status. They do not sync between devices, OS backup may include
  them, queue acceptance deletes the active draft, and a failure before queue
  acceptance retains it. Verify all of those statements on the release candidate and reconcile
  Android/iOS backup rules with Privacy/Data Safety before launch.
- TikTok inbox and Facebook Page drafts are provider drafts, not the local store:
  pressing Post uploads, queues, calls PostPeer, and consumes one unit per
  destination. Run provider E2E and verify explicit final draft evidence.
- Connected destinations must start unselected. Review must show TikTok
  inbox draft, the completed YouTube visibility/compliance choice, Instagram
  share-to-feed, and Facebook Page publish/page-draft before confirmation.
  Details appear only after selecting a row and opening its platform sheet;
  every row also names its connected account/channel/page. A missing display
  name/external account id, unknown outcome, or incomplete setting stays blocked
  and requires refresh/reconnect or correction. Create/reschedule accepts only
  future times within 14 days for Starter or 30 days for Pro; scheduled post
  detail uses the owner-scoped
  publish-now command rather than rescheduling to the current time.
- The post result must preserve the returned lifecycle: queued is not published,
  publishing is not complete, partial is not full success, and an unknown status
  must retain the draft and block a success view. A replay must be labelled as
  the existing item.
- Each local draft persists one stable `clientRequestId`. The API commits one
  deterministic owner-scoped post before enqueue: first success returns `201`,
  a matching retry returns `200 idempotentReplay: true` and repairs a missing
  `QUEUED` job, while recognized intent mismatch or terminal failed replay
  returns `409`. Legacy no-key calls remain compatible but are new attempts with
  no deduplication guarantee. Verify this with Prisma, queue failure, app/API
  restart, lost response, and exactly-once post-unit evidence.
- New posts persist explicit settings and an internal target snapshot, recheck
  the connection before commit, and revalidate it again before the provider
  call. `platformTargets` and `providerPostId` must never appear in public
  post/queue/result responses. `deliveryOutcome` is the public truth
  (`LIVE|PRIVATE|UNLISTED|DRAFT`); internal `PUBLISHED` means requested delivery
  completed, not necessarily public visibility. Inspect/drain legacy-null
  queued posts because they have no immutable target snapshot.
- This idempotency does not cover remote objects. Mobile does not persist
  completed remote video/cover keys in the draft, so a lost response can cause
  replacement uploads before the existing post is recovered. Production needs
  key reuse or superseded-object cleanup plus verified R2 lifecycle evidence.
- The current owner/post locks are process-local and the worker does not hold
  them across the provider call. They cover authenticated route mutations and
  RevenueCat webhook application only inside one API process; a mutation already
  running in another instance can pass the durable-marker check before deletion
  and commit afterward. Do not enable
  production account deletion, multiple API instances, or a separate real
  publisher worker until a durable repository owner barrier/lease or equivalent
  transactional outbox/claim-and-drain protocol rejects new writes and drains
  every in-flight user mutation. Test same- and separate-process races.
- Only errors explicitly proving that a provider post was not accepted may be
  retried. For an unknown network/polling outcome, check PostPeer and the social
  account before retrying manually. `GET /posts` exposes the persisted,
  user-scoped `platformResults` used for that check.
- On 2026-08-10, exact Staging SHA
  `208b4e580ddd2291a7a32e718c2519d785730895` logged `postpeer` mode and a
  successful empty-backlog guard before one separately authorized YouTube
  Shorts Private immediate post. One submit reached terminal post/platform
  `PUBLISHED`, returned a real non-mock external reference, and the destination
  reported Private. Fresh post units changed exactly once from `249/250` to
  `248/250`; there was no retry. Staging was then restored to `disabled` with
  exact disabled-mode/listener/health evidence. The first restoration deploy
  incorrectly remained enabled and is retained in the result chronology rather
  than hidden. See
  `docs/testing/results/2026-08-10-social-publishing-pixel8.md`.
- This is one controlled Staging capability pass, not launch approval. Use
  disposable test accounts and verify the final provider URL/status separately
  for TikTok, Instagram, Facebook, scheduling, and failure recovery. Direct
  authenticated post-rollback readiness/header evidence remains open.

Configuration: `render.yaml` commits `SOCIAL_PUBLISHER=postproxy`,
`SOCIAL_FREE_PLAN_PUBLISHER=postpeer`, `POST_STATS_SYNC=on` and
`TIKTOK_DIRECT_POST_ENABLED=true` for Production since 2026-12-01 (owner
approval; it was `disabled` from 2026-11-24 for the Google Play closed test and
`postpeer` before). No real-account post has passed on Production yet. The repository cannot confirm the currently deployed Render
value or secret. This publishing-safety change does not alter that Blueprint;
resolve the Production fail-closed policy and verify the Dashboard before any
public rollout. Do not treat `acceptingPosts: true` as launch approval.

Provider apps at launch (owner decision 2026-12-01):
- Production publishes through the providers' own apps, without BYOK: free (Basic) members through PostPeer (`SOCIAL_FREE_PLAN_PUBLISHER=postpeer`), paid plans through PostProxy. TikTok and YouTube then need no approval of PostDee's own apps before launch. TikTok's consent page shows the provider's name, not PostDee.
- Staging and Production share the paid PostProxy Business account (bought 2026-12-01: $49 a month, 20 groups included). The owner chose this over a separate free account for Staging (2026-12-01, "ถ้าใช้ตัวเสียตังค์ไปเลยได้ไหม" / "Yes, do it"). Sharing is safe in code:
  - each server acknowledges, without changes, webhook events for posts it did not create (`findEventRow` in `postProxyPublishing.ts`);
  - group cleanup and the stats sync touch only groups and posts stored in their own database;
  - PostDee never lists all groups of the account.
- The account must hold no BYOK keys while Production uses it, because BYOK keys apply to every new connect of the account. The TikTok Sandbox keys were removed on 2026-12-01; no profile had connected through them. Staging went back to `POSTPROXY_TIKTOK_PRIVATE_ONLY=false`, and Production keeps it unset.
- Done on 2026-12-01:
  - the API key "PostDee Production" and the webhook "PostDee Production" (`https://postdee-api.onrender.com/webhooks/postproxy`, the six events Staging uses) were created on the shared account; the owner pasted both secrets into the Production service ("Save only");
  - Production publishing was switched on: `SOCIAL_PUBLISHER=postproxy`, `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` (PostPeer free tier for now), `POST_STATS_SYNC=on`, `TIKTOK_DIRECT_POST_ENABLED=true`;
  - group cleanup stayed `off`. The record is in `docs/PRODUCTION.md`.
- Group cleanup on Production: `SOCIAL_GROUP_CLEANUP=on` since 2026-12-10 (owner: "เปิดสวิตช์ก่อนเลย", after a `dry_run` start the same day). It deletes only groups stored in Production's own database, so Staging's groups on the shared account are never touched. Members get a warning push 3 days ahead, and a group goes only once its warning is at least 48 hours old; an empty group with no saved account goes without a warning. The record is in `docs/PRODUCTION.md`.
- A later BYOK test (for example the demo video for TikTok's review) needs a separate PostProxy account: never save BYOK keys on the shared account while Production uses it.
- Moving Production to BYOK later is a separate owner decision. It needs PostDee's own TikTok/YouTube apps approved first. Only profiles connected after the keys are saved use PostDee's app; earlier profiles keep the provider's app until they reconnect.

### Account sets (`SOCIAL_MULTI_ACCOUNT_ENABLED`, built 2026-11-14)

Code default and both Blueprints leave it off, so every plan connects one
account set (one account per platform). Turning it on is an environment change that needs the
owner's approval. Order:

1. Deploy the API with migrations `20261114120000_social_connection_multi_account`
   and `20261114170000_social_account_sets` (switch still off) and confirm
   nothing changed for existing members. (Done on Staging; the switch is on
   there since 2026-11-14.)
2. On Staging only, with disposable accounts: use a paid test member with one
   bought extra set (since 2026-11-24 every plan includes only 1 set), connect a
   TikTok account in account 1 and another TikTok account in account 2 (then
   the other platforms), and confirm PostPeer keeps both integrations in the
   one profile (`GET /social-connections` shows both sets, a refresh keeps
   both). If PostPeer replaces the first account instead, switch off again: the
   design then needs one PostPeer profile per account set.
3. A controlled post to account 2 (`postdee-publish-e2e`, owner approval), then
   a check after the bought set ends: account 2 shows as locked and a scheduled post on it
   fails with `SOCIAL_ACCOUNT_LOCKED` without sending.
4. Only then plan the Production switch and move the account-set wording in
   `docs/PLAY_STORE_LISTING.md` from its "not yet for store copy" table into
   the store text. The Terms and Privacy drafts (Thai and English) already
   describe sets and the downgrade lock (2026-11-15), and the Paywall shows the
   per-plan set line by itself once the API reports it.

## 3. Video upload — Cloudflare R2

- Create an R2 bucket + S3 API token in the Cloudflare dashboard.
- `VIDEO_STORAGE=r2`
- `CLOUDFLARE_R2_BUCKET`, `CLOUDFLARE_R2_ACCOUNT_ID`,
  `CLOUDFLARE_R2_ACCESS_KEY_ID`, `CLOUDFLARE_R2_SECRET_ACCESS_KEY`,
  `CLOUDFLARE_R2_ENDPOINT`

## 4. Auth — Firebase (unlocks Apple Sign-In, phone OTP, push)

The recorded Staging setup used Firebase project
`project-798caf7e-85b8-45e3-af7` and Android Debug application id
`com.postdee.postdee_mobile.staging`. It records Email/Password and Google as
enabled plus an Emulator login/token/API pass. Confirm the current hidden
`FIREBASE_PROJECT_ID`, provider state, and API-key restrictions before rerunning;
the historical result does not prove Production, Phone Auth, iOS, or
physical-device readiness.

- Create a Firebase project, enable Google + Apple + Phone sign-in.
- Set Authentication > Settings > SMS region policy to "Allow" only the 36
  launch countries the app's phone picker lists (Thailand, the other ASEAN
  member states except Brunei and Timor-Leste, Australia, New Zealand, the
  United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, the
  Bahamas, the Solomon Islands, Vanuatu, Micronesia, Papua New Guinea,
  Belize, Mexico, Colombia, Chile, the Dominican Republic, Panama, Guatemala,
  Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua and Brazil;
  see `FIREBASE_SETUP.md`), in every Firebase project
  that sends real SMS. The app check is only a form check; this policy is what
  stops SMS to other countries and the cost of SMS-pumping fraud. Production
  `postdee-3c163` has had exactly this list since 2026-12-10 (the seven from
  Hong Kong to Belize added on 2026-12-03, Brunei and Timor-Leste removed on
  2026-12-04, the thirteen from Mexico to Brazil added on 2026-12-10; app
  builds up to 2020 do not offer the thirteen, build 2021 is the first that
  does). Staging still has an empty "Allow" list.
- Keep the 14 sale-only island countries out of the SMS region policy (owner
  decision 2026-12-10: Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada). Google Play sells
  plans there, but no verification SMS is sent, so there are no free welcome
  credits; the app says so on the phone screen.
- Turn on reCAPTCHA SMS defense in audit mode (`FIREBASE_SETUP.md`, "SMS fraud
  check"), Staging first, once build 2014 (the first with the reCAPTCHA SDK)
  is out; move to blocking only with the owner's approval after most installs
  run 2014 or later.
- `AUTH_PROVIDER=firebase`
- `FIREBASE_PROJECT_ID=...`
- Production has `FIREBASE_AUTH_DELETE_ENABLED=true` since 2026-11-24 (owner
  approval for the Google Play closed test; Blueprint and service), so its
  `FIREBASE_SERVICE_ACCOUNT_JSON` must hold the Firebase Authentication Admin
  role before the API starts. Staging has `true` since 2026-11-23 (owner
  request, in-app deletion test passed; social provider cleanup not exercised).
- Staging declares the service-account secret as a Dashboard secret.
- `FIREBASE_AUTH_DELETE_ENABLED=true` enables Firebase UID deletion and Admin
  token revocation/user-existence checks. Never enable it in an environment
  before that environment's service account is installed and the durable
  mutation-drain design has passed same-process and cross-process race tests.
  The delete endpoint fails closed without mutating data while disabled.
- Mobile: build with `--dart-define=ENABLE_FIREBASE_AUTH=true` and add the real
  `google-services.json` / Firebase config. See `FIREBASE_SETUP.md`.
- Set an R2 lifecycle rule for `uploads/` as a race-condition safety net, then
  test that deleting one account removes only that encoded UID prefix and the
  Firebase Authentication user.
- Test that every PostPeer integration under the user's stored profile is
  disconnected across multiple list pages, and that a late RevenueCat renewal
  is ignored instead of recreating the deleted user.
- Test per-platform disconnect with a disposable connection: PostPeer deletion
  must succeed before the local row disappears, a second DELETE must remain
  successful, and refresh must not bring the connection back.
- Test the recent-login guard: a Firebase session older than five minutes must
  ask the user to sign in again, while a lost response after UID deletion must
  complete through the account-only retry path.
- On iOS/macOS, test an Apple-linked account too: readiness must pass before the
  app shows Apple reauthentication and revokes access. Keep Apple Sign-In off on
  Android/web until server-side Apple token revocation is implemented.

## 5. Subscriptions — RevenueCat

Project records say RevenueCat Test Store Starter/Pro products, entitlements, a
current offering, and an authenticated sandbox-only Staging webhook were set up.
They also record an HTTP 202 transport test, an Emulator Test Store purchase,
and a later true Restore/resync run with a Firebase uid. Treat these as dated
evidence: confirm the current Dashboard configuration and rerun the current
release candidate. The same records say the Play Store app, products,
entitlements, default offering, production Android public SDK key, and signed
AAB were prepared. Renewal, cancel, refund, Play Console app/subscriptions,
internal testing, Google service credentials, real Google Play purchase, and
physical Android remain unverified.

- `BILLING_PROVIDER=revenuecat`
- `REVENUECAT_WEBHOOK_AUTH_TOKEN=...`
- `REVENUECAT_REST_API_V1_KEY=...` (server-only subscriber read key; never put it
  in Flutter and do not reuse the Test Store mobile SDK key)
- `GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN=...` if the legacy direct Google Play notification path is enabled
- `REVENUECAT_STARTER_ENTITLEMENT_ID=starter`
- `REVENUECAT_PRO_ENTITLEMENT_ID=pro`
- `REVENUECAT_STARTER_PRODUCT_ID=postdee_starter_monthly`
- `REVENUECAT_PRO_PRODUCT_ID=postdee_pro_monthly`
- **Launch sells monthly billing only (owner decision 2026-11-29).** Leave
  the Google Play `yearly` base plans inactive and do not create the App Store
  yearly products until the owner reopens yearly. The steps below are kept
  for that day.
- Yearly products (2026-11-14): `postdee_starter_yearly`, `postdee_pro_yearly`
  and `postdee_business_yearly` map through the optional
  `REVENUECAT_STARTER_YEARLY_PRODUCT_ID`, `REVENUECAT_PRO_YEARLY_PRODUCT_ID` and
  `REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID`, whose defaults are those ids, so no
  Render value is needed while the store ids match. They do not exist in any
  store yet: after the API and a compatible app build are out, create them in
  Google Play Console (one auto-renewing yearly base plan each, suggested id
  `yearly`) and App Store Connect (the same subscription group as the monthly
  products, Business > Pro > Starter with both periods of a plan on one level),
  attach each to its plan's existing entitlement in RevenueCat, and run the
  real-device sandbox tests listed in `docs/PLAY_STORE_LISTING.md` section 9
  (fresh yearly, monthly → yearly, yearly → monthly, upgrade, downgrade,
  cancel, restore, refund). Keep `REVENUECAT_REST_API_V1_KEY` configured:
  with it the webhook reconciles plan and period changes from a fresh
  subscriber snapshot, and a refund also ends Starter/Pro access at once;
  without it a refunded plan lasts until it expires.
- The RevenueCat-side Play Store products, entitlements, and default offering are
  already prepared for the monthly products. Create the matching Play Console
  app/subscriptions after the
  developer account is verified on a physical Android device; an Emulator cannot
  complete that verification. App Store Connect setup remains separate.
- Set the RevenueCat app user id to the Firebase uid so webhook
  `event.app_user_id` matches the PostDee user id.
- Configure the RevenueCat webhook URL:
  `https://<api-host>/billing/revenuecat/webhooks`.
- Configure RevenueCat to send `Authorization: Bearer <token>` matching
  `REVENUECAT_WEBHOOK_AUTH_TOKEN`.
- A recorded Staging run passed mobile SDK restore → authenticated
  `POST /billing/revenuecat/resync` → `GET /billing/subscription`. Before
  Production, confirm `REVENUECAT_REST_API_V1_KEY` is still present in the
  intended environment and rerun that flow on the current release candidate.
  Do not treat an SDK-only callback or the historical run as sufficient proof.
- Mobile has a `purchases_flutter` gateway behind
  `ENABLE_REVENUECAT_BILLING=true`. For local Test Store runs, pass the ignored
  `apps/mobile/revenuecat.local.json` file with
  `--dart-define-from-file=revenuecat.local.json`.
- Keep `revenuecat.local.json` for Test Store only. Production Android uses its
  RevenueCat public SDK key through the ignored production config, and the signed
  AAB is ready; do not commit either local config or any server secret. Configure
  the iOS platform key separately before App Store submission.
- Keep the existing `/billing/store/verify` path only as a legacy route. It is
  not a production billing path: a production API refuses to start with
  `BILLING_PROVIDER=store`. The direct App Store / Google Play verifier scaffold
  code was removed on 2026-12-16 (in git history), so the
  `APPLE_APP_STORE_*`, `APPLE_APP_BUNDLE_ID`, `APPLE_APP_APPLE_ID`,
  `GOOGLE_PLAY_PACKAGE_NAME`, `GOOGLE_PLAY_SERVICE_ACCOUNT_KEY_JSON` and
  `GOOGLE_PLAY_ACCESS_TOKEN` variables are no longer read for anything
  (`GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN` still guards the Google Play
  notification endpoint).
- **Business plan (optional, off by default).** The API offers Business only
  when `BILLING_BUSINESS_ENABLED=true`, `BILLING_PROVIDER=revenuecat` and
  `REVENUECAT_REST_API_V1_KEY` are all set; neither Render Blueprint sets the
  switch, and the direct `/billing/store/verify` path does not support Business.
  To sell it, create the store subscriptions `postdee_business_monthly` and
  `postdee_business_yearly` and the RevenueCat entitlement `business` (or set
  `REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID`, `STORE_BUSINESS_MONTHLY_PRODUCT_ID`,
  `REVENUECAT_BUSINESS_PRODUCT_ID` and `REVENUECAT_BUSINESS_ENTITLEMENT_ID` to the
  ids you created; the entitlement must differ from `starter` and `pro`), attach
  it to the offering, and run the same purchase, renewal, cancel, refund and
  restore checks on a real device before switching it on in Production.

## 6. AI auto editing — retired (history only)

**Status (2026-11-01): retired, not a launch item.** The navigation entry was
removed on 2026-10-05 and every `/ai-edits/*` request answers
`410 AI_EDITING_RETIRED`. The editing code and its rollback switch
`AI_EDITING_ENABLED` were deleted 2026-11-29; `EDIT_PLAN_PROVIDER` and
`GEMINI_EDIT_PLAN_MODEL` are no longer read. `TRANSCRIPTION_PROVIDER` and `ELEVENLABS_API_KEY` remain only as the
fallback transcription path for AI captions when the Gemini clip-caption provider
is not configured. Production sets `TRANSCRIPTION_PROVIDER=disabled` since
2026-11-24 (owner decision), so it needs no ElevenLabs key; Staging keeps
`elevenlabs`. Everything below in this section is the historical record.

Backend transcription is ready (`POST /ai-edits/transcribe`, Pro-gated), and the
UI-facing recipe endpoint is ready (`POST /ai-edits/prepare`, Pro-gated with
outcome-based minute metering). Local defaults return a mock Thai transcript;
the Render blueprint uses ElevenLabs Scribe v2 for timed transcription and
Gemini for both visual and transcript planning.

- `TRANSCRIPTION_PROVIDER=elevenlabs`
- `EDIT_PLAN_PROVIDER=gemini`
- `ELEVENLABS_API_KEY=...`
- `GEMINI_API_KEY=...`
- `GEMINI_EDIT_PLAN_MODEL=gemini-3.5-flash-lite` (explicitly pinned in Production and Staging)
- Optional: `ELEVENLABS_TRANSCRIPTION_MODEL` (default `scribe_v2`)
- Keep `VIDEO_STORAGE=r2` configured so the backend can create signed download
  URLs for the bounded temporary M4A chunks sent to ElevenLabs and the visual
  proxy sent to Gemini. The original video remains on the phone for preview and
  final export.
- Gemini 3.5 transcript and visual requests keep structured JSON output and
  use provider-default sampling: omit `generationConfig.temperature`.

Mobile flow is wired. Every optional capability starts off and the seller-facing
setup currently lets the user explicitly enable subtitle, silence, or
repeated-speech; target-only shortening remains valid with all three off. The
older colour renderer remains available only for internal/legacy verification,
while the seller-facing colour and audio-cleanup cards are hidden. The screen calls
`/ai-edits/prepare` when target planning or an audio-dependent capability is
needed. `/ai-edits/transcribe` remains an authenticated backend/compatibility
endpoint and API-client method; it is not a separate user-facing path.

Color-only edits at original duration render locally for Pro users and do not
consume AI editing minutes. This route builds a cut-free full-duration recipe
without extracting audio, uploading media, or calling `/ai-edits/prepare`.
Colour plus shortening remains on the normal prepare path, while an unknown
enabled capability fails closed before either route starts side effects. The
phone uses `_subtitled.mp4` only when real subtitle content is rendered;
otherwise it uses `_edited.mp4`.

The FFmpeg export renders trim + speed + volume + optional subtitle burn-in and
verified silence/repeated-speech cuts into the real MP4
(`buildEditFfmpegArguments`, unit-tested). Transcript gaps are silence
candidates only. The Android/iOS client confirms each candidate against the
source waveform before rendering; failed or ambiguous verification keeps the
original audio. Mobile uses FFmpeg `silencedetect`, safety padding, protected
speech, and source-edge checks, then forwards only verified intersections to
preview, review update, subtitle re-render, and export. A successful empty probe
is distinct from failure; retry repeats only the local verifier/renderer and
does not extract, upload, prepare, or charge again. Subtitles are burned before
the video `select` filter, so accepted subtitle pixels stay with their frames.

The prepare recipe now supports honest pace controls. `silencePreset` uses
`natural` = 1.0 s, `balanced` = 0.6 s (default/missing), or `compact` = 0.4 s as
the minimum validated word-timing gap, with segment gaps as a conservative
fallback. Leading and trailing gaps are excluded, and overlapping timing ranges
are merged before internal candidates are calculated.
Provider word timings drive gaps, while subtitle text falls back to readable
transcript segments when word coverage is incomplete. ElevenLabs receives only
the bounded audio and optional approved keyterms.

`recipe.transcript.boundarySegments` is separate from visible subtitle cues and
lets Mobile align target-only cuts while subtitles are off. Unsafe or missing
boundary evidence keeps the planner cut and shows a warning; Mobile never
substitutes raw transcript segments. Thai fragments used for repeated-speech
timing must match exact NFC text in raw provider order, remain inside one
reliable segment, and stay within the allowed internal gap. Unprovable evidence
fails closed instead of becoming a cut.
Current mobile offers `AI เลือกให้` and `เลือกเอง`; both send
`speechReductionMode: auto` and do not show fixed word chips. The backend may
recommend removing only adjacent repeated Thai words or
one-to-three-word phrases backed by complete trusted timing. It keeps the last
occurrence, reports distributed frequent words without cutting them, and fails
closed for negation, `ๆ`, numbers/prices, sentence boundaries, fragmented
tokens, or unsafe timing. Legacy `fillerWords` remains accepted only for older
clients.
AI mode starts with safe recommendations selected. Manual mode starts empty,
ignores legacy-only filler ranges, and waits for explicit user selection.
Mobile then lets the user keep/remove every safe occurrence. It fits the AI story
window first, removes the same selected word from source-timeline subtitles,
and unions validated silence/repetition cuts afterward. Do not restore or
shrink any cleanup range merely to reach the selected duration. If a subtitle
word cannot be mapped safely, reject that media cut too; a slightly shorter
result is expected and truthful.

Result review displays waveform-verified silence counts, selected/sanitized
repeated-speech occurrences, and their merged/clamped time before rendering. Raw
silence candidates from the recipe are never counted as approved cuts. Treat this
as an analysis summary, not an exact promise about how many seconds the exported
clip will lose.

The shared FFmpeg pipeline supports color presets, brightness/contrast,
centered `drawtext` overlays, and up to eight bundled procedural sound effects.
The seller does not place sounds manually: a dedicated AI analysis may return
only a validated PostDee sound ID and trusted source timestamp. Mobile fixes the
volume, maps anchors through final cuts, delays and mixes the surviving effects
with source audio, limits the result, encodes AAC, and reuses the same recipe
across preview/review/export. Provider/timing/parse failure must stay fail closed
and an unavailable-only request must not be metered. Physical Android/iPhone
listening, level, and A/V-sync evidence is still pending, so do not mark AI SFX
release-accepted until that matrix passes. The current AI `_renderPreparedRecipe`
path applies supported visual adjustments but does not yet pass CTA, price, or
watermark text overlays into the renderer. Do not present those overlays as
applied in the AI preview until that wiring exists.

Production security gate: the mobile app now pins
[`ffmpeg_kit_flutter_new_video` 2.3.2](https://pub.dev/packages/ffmpeg_kit_flutter_new_video/changelog),
which wires the [FFmpeg 8.1.2 security fixes](https://ffmpeg.org/security.html),
including CVE-2026-8461, into Android and iOS. A signed Android release APK builds
successfully with this dependency. An Android API 34 emulator smoke test also
selected a 720×1280 clip, read its metadata, rendered the AI MP4, and played the
result preview. Do not accept untrusted user video in a store release until native
export is also smoke-tested on physical Android and iPhone devices. Internal
testing should use only team-created/trusted clips until then.

The beat-sync advanced UI now supports original audio or an owned MP3/M4A/WAV
selection with explicit rights confirmation, and carries beat intensity, music
volume, and voice-ducking settings in the prepare recipe. This is setup only:
there are no licensed catalog tracks in production yet, and the current FFmpeg
renderer does not analyze beats, mix the chosen music, or apply ducking. A
catalog track must carry verified rights for TikTok, YouTube Shorts, Instagram
Reels, Facebook Page Reels, Shopee Video,
and Lazada Video before the app enables it.
Production builds must keep `ENABLE_EXPERIMENTAL_BEAT_SYNC` absent or `false`;
the app then locks beat sync and labels it `เร็ว ๆ นี้`. Internal QA may build
with `--dart-define=ENABLE_EXPERIMENTAL_BEAT_SYNC=true` to inspect the setup UI,
but that does not enable real beat-sync rendering. Advanced settings are shown
as a single-open accordion with no section expanded by default.

Production builds must also keep `ENABLE_EXPERIMENTAL_AI_HOOK` absent or
`false`. The 3-second opening hook has no highlight analysis/timeline renderer;
the API marks an internally requested hook as `planned` and emits no hook render
hint. Setting the flag to `true` is allowed only for internal setup-UI QA and
does not make the hook work.

A per-minute Pro quota ledger is live: `POST /ai-edits/transcribe` and
`POST /ai-edits/prepare` can meter minutes (200/month) and
`GET /ai-edits/quota` reports usage; the Profile quota card reads it. Prepare
reserves minutes only when at least one requested outcome succeeds. An
unavailable-only repeat/subtitle/silence result is unmetered; safe silence
analysis that succeeds with zero candidates remains metered. Explicit empty or
colour-only API requests stop before provider work, the local colour route is
unmetered, and legacy requests that omit capabilities keep their prior metered
behaviour. The ledger persists when `AI_EDIT_USAGE_STORE=prisma` (add it to
`.env` alongside the other `*_STORE=prisma` settings; default is memory). The
`AiEditUsage` table migration is already applied.

Current Task 9 preparation is recorded in
`2026-08-08-ai-edit-correctness-pixel8.md` (removed 2026-12-16; in git history): the verified
implementation is in local commit `43fa6e0`, automated API/mobile checks pass,
fresh APK/fixture hashes are recorded, and candidate/deployed Staging SHA
`6695e5f1d6050e0656c2bfd591fbbad745d80963` plus health evidence match. The
Pixel 8 `color-local` passed device/render checks without a quota change, but
direct zero-upload/prepare log evidence remains pending. `target-30` is blocked
after a new 30-day, Speech-to-Text-only Staging key was installed and an
environment-only deploy went live on the unchanged SHA. Health returned HTTP
200, but the 21:57 ICT rerun still failed closed with upstream HTTP `401`, no
output, and no PostDee quota change. ElevenLabs showed 9,994/10,000 workspace
credits used (6 remaining), so provider-side quota exhaustion is the leading
diagnosis; the upstream response detail was not captured to prove the exact
cause. No payment, plan upgrade, or key revocation was performed. Wait for or
restore provider quota only with separate approval, then rerun `target-30` once.
This partial evidence does not authorize Production deployment.

Still TODO for full AI editing: verify ElevenLabs Thai timing, fragmented-token
fallback, Gemini cut quality, and the PostDee-rule fallback with natural speech
on physical phones; record fresh output codec, FPS, file size, audio peak, and
A/V sync evidence from the Task 9 Pixel 8 matrix (none of those acceptance
checks is claimed fixed yet);
turn planned recipe capabilities such as beat sync, auto-reframe, audio
cleanup, music selection, and
translation into real processors; sticker image overlays;
music upload/storage ownership checks plus a verified cross-platform catalog;
real top-up purchase through RevenueCat; and verifying FFmpeg on real low-end devices.
Do not enable the beat-sync flag in a production build until beat analysis,
mixing, ducking, licensing, and real-device export are all verified.
Do not enable the AI-hook flag in production until highlight selection, timeline
reordering, result review, and real-device export are implemented and verified.

## 7. Durable queue and multi-process coordination — Upstash Redis + BullMQ

BullMQ is needed when publishing moves to a separate worker, but enabling it is
not by itself sufficient for a safe production scale-out. The current in-process
scheduler can recover due posts from Prisma in a strictly one-instance setup;
its route/account locks are still local memory, and the worker does not hold one
through the external provider call. The API locks cannot drain a mutation already
running in another instance, so this remains an account-deletion release blocker
and a scaling concern.

- `PUBLISH_QUEUE=bullmq`
- `POST_STORE=prisma`
- `DATABASE_URL=...` (shared PostgreSQL used by the API and worker)
- `REDIS_URL=...` (Upstash)
- Run the worker: `node dist/workers/publishWorkerRunner.js` as a second service.

Before actually running multiple API instances or the separate real publisher
worker—or enabling production account deletion—add a durable repository owner
barrier/lease or equivalent transactional outbox/claim-and-drain protocol. It
must span every user mutation family, worker claim/provider call, and deletion;
atomically stop new writes, drain in-flight work, then take the cleanup snapshot.
Prove same-process, separate-process, and crash/restart behavior.

## Highest-leverage order

1. **Reconfirm Staging secrets and rerun AI/R2 tests** — use the current release
   candidate and the Thai real-clip rubric; do not copy secrets into logs.
2. **Play Console and RevenueCat real-store testing** — complete physical-device
   account verification, Internal Testing purchase/restore, and lifecycle events.
3. **Verify local drafts and scheduling safety** — capture real-device
   save/restore/account-isolation/backup behavior, zero publish-side effects
   while saving, progressive per-platform settings, exact-account review plus
   missing-identity/unknown-outcome blocking, local-versus-provider draft wording,
   future/+14-day Starter and +30-day Pro boundaries, preservation of previously
   accepted schedules after downgrades, and publish-now compensation on the
   release candidate.
4. **Finish PostPeer controlled publishing** — keep Staging disabled by default.
   Apply/verify the migration and readiness version first; inspect legacy
   backlog. The earlier YouTube Private path passed, but now test TikTok inbox
   draft, YouTube compliance/visibility, Instagram, Facebook Page publish/draft,
   target change/redaction, scheduling, and recovery with explicit authorization.
5. **Firebase production/device completion** — test Google, Apple, Phone Auth,
   and FCM/APNs on supported devices. Account deletion's durable owner drain is
   implemented and passed Staging real-service acceptance on 2026-10-26
   (PostPeer/R2 object cleanup not exercised). Production has it on since
   2026-11-24 (owner approval); prove it there with a throwaway account and a
   confirmed service account, then run worker, slow-network, and
   physical-device deletion races.
6. **R2 isolation and cleanup** — verify environment-specific buckets, temporary
   object cleanup, and safe lifecycle prefixes.
7. **Close publish concurrency and orphan-media gates** — add the durable
   owner/outbox boundary before multi-instance/separate-worker rollout, verify
   stable-request replay across process restarts, and prove that response-lost
   replacement uploads are reused or cleaned from R2.
8. **Finalize legal/store privacy copy** — version 1.0 of the Privacy Policy and
   Terms (effective 24 November 2026, owner-approved, not lawyer-reviewed) is
   hosted at `https://postdee.link/privacy` and `/terms` once the API with
   `modules/legal` is live there, and the in-app summaries link to it. Still
   make the promises at the top of `docs/LEGAL_REVIEW_QUESTIONS.md` true before
   real users (including closed testers), then reconcile Android/iOS backup,
   Data Safety, and App Privacy disclosures with local draft media.
