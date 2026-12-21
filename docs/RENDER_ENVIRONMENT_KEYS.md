# Render Environment Keys

Repository configuration reviewed: 2026-08-01; keys the code reads were
re-synced on 2026-11-01 (see "Optional Keys Read By The Code"), and the three
optional yearly product keys were added there on 2026-11-14. The only recorded Render API
snapshot in this file is from 2026-07-03; it is historical evidence, not proof
of the current Dashboard state.

This file is the shared checklist for PostDee Render environment variables.
Do not paste real secret values into this file. Store real values only in the
Render Dashboard or another approved secret manager.

Production uses `render.yaml`. Staging uses `render.staging.yaml` with separate
resource names and separate provider credentials; see `docs/STAGING.md`. Never
copy `DATABASE_URL`, R2 bucket credentials, Firebase service-account JSON,
RevenueCat webhook/REST secrets, or PostPeer user connections between
environments.

## What Was Checked

- `render.yaml`
- `render.staging.yaml`
- `apps/api/.env.example`
- `apps/api/src/config/env.ts`
- `apps/api/src/config/renderConfig.test.ts`
- `docs/GO_LIVE.md`
- `API.md`

Important limit: this repo can confirm what the Render blueprint expects. It
cannot prove which hidden secret values are already present in the live Render
Dashboard unless someone checks the dashboard or provides safe read-only Render
access. Treat every `sync: false` key below as "must confirm in Render".

Dependency boundary: CI installs optional native build/test packages, then
audits the runtime dependency set with optional packages excluded. Both Render
blueprints keep those build packages through Prisma migration and run
`npm prune --omit=dev --omit=optional` before starting the API. PostDee uses
`firebase-admin` Auth/FCM only, so its optional Firestore and Google Cloud
Storage clients are intentionally absent from the running service. Cloudflare
R2 remains the video storage provider.

## Status Legend

- `Blueprint value`: committed in `render.yaml`; Render should set it from the
  blueprint.
- `Render-managed`: supplied by Render, such as a PostgreSQL connection string.
- `Dashboard secret`: declared as `sync: false`; the name is in the blueprint,
  but the real value must be manually entered in Render.
- `Default in code`: not required in Render unless you want to override the
  backend default.
- `Do not set`: unsafe or forbidden in production.

## Production Blueprint Values Already Declared

These are present in `render.yaml` with fixed values or a Render-managed source.

| Key | Status | Current blueprint value | Notes |
| --- | --- | --- | --- |
| `NODE_ENV` | Blueprint value | `production` | Enables production safety guards. |
| `DATABASE_URL` | Render-managed | `postdee-postgres.connectionString` | Required because Prisma stores are enabled. |
| `DATABASE_CONNECTION_LIMIT` | Blueprint value | `20` | Added to the Blueprint 2026-11-24 (owner approval; set on the Production service the same day). Prisma pool for the one API instance. |
| `TEMPLATE_STORE` | Blueprint value | `prisma` | Uses PostgreSQL. |
| `POST_STORE` | Blueprint value | `prisma` | Uses PostgreSQL. |
| `SUBSCRIPTION_STORE` | Blueprint value | `prisma` | Uses PostgreSQL. |
| `ANALYTICS_STORE` | Blueprint value | `prisma` | Uses PostgreSQL. |
| `CAPTION_USAGE_STORE` | Blueprint value | `prisma` | Persists paid AI caption quota. |
| `AI_EDIT_USAGE_STORE` | Blueprint value | `prisma` | Keeps historical minute rows of the retired AI editing feature so account deletion can clear them. |
| `PUBLISH_QUEUE` | Blueprint value | `memory` | Intentional for one Render web instance. |
| `VIDEO_STORAGE` | Blueprint value | `r2` | Requires Cloudflare R2 keys below. |
| `CAPTION_PROVIDER` | Blueprint value | `gemini` | Requires `GEMINI_API_KEY`. |
| `AI_CAPTION_SMART_ENABLED` | Blueprint value | `true` | Offers the Smart AI-caption tier in Production since 2026-12-01 (owner approval; it was `false`). Code default is `false`; Smart is offered only when this is `true` and `GEMINI_CAPTION_SMART_MODEL` names a model. |
| `TIKTOK_DIRECT_POST_ENABLED` | Blueprint value | `true` | Offers member-chosen TikTok Direct Post since 2026-12-01 (owner approved, with posting opened). Code default is `false`. Inbox drafts and the legacy default are unaffected. |
| `TRANSCRIPTION_PROVIDER` | Blueprint value | `disabled` | Owner decision 2026-11-24: AI captions send the clip to Gemini directly, so Production builds no speech client and needs no `ELEVENLABS_API_KEY`. The value `elevenlabs` would only serve as the AI-caption fallback when Gemini is not configured, and needs that key. |
| `SOCIAL_PUBLISHER` | Blueprint value | `postproxy` | `postpeer` until 2026-11-24. The owner turned posting off for the Google Play closed test (no PostProxy budget yet); the app says publishing is not open yet before any upload. `postproxy` since 2026-12-01 (owner approved: free members through PostPeer with `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`, paid plans through PostProxy, `POST_STATS_SYNC=on`, all declared in `render.yaml`). |
| `PUBLIC_API_BASE_URL` | Blueprint value | `https://postdee-api.onrender.com` | Added 2026-11-24. Where PostProxy returns the browser after a connect. |
| `SOCIAL_GROUP_CLEANUP` | Dashboard value (the Blueprint still says `off`) | `on` | Added 2026-11-24, pinned off at the switch. Owner approved switching it on on 2026-12-10 so that the PostProxy groups of members who left stop being billed: `dry_run` first, then `on` (record in `docs/PRODUCTION.md`). `render.yaml` still pins `off` because the Blueprint does not sync automatically; a Blueprint sync would turn cleanup off, which deletes nothing. Update `render.yaml` and `renderConfig.test.ts` in the next code pull request. |
| `REMINDER_CHANNELS` | Blueprint value | `on` | Added 2026-12-16; switched on in Production by the owner on 2026-12-21 (`docs/PRODUCTION.md`), before a real-phone hand-off test. Setting it back to `off` stops new reminder channels and posts. Reminder channels: members add an Instagram personal account or a Facebook profile or group by name, and PostDee pushes a reminder at the post's time instead of posting (see `API.md`, "Reminder channels"). Code default is `off`; `on` needs `PUBLISH_QUEUE=memory`. Turning it on needs the owner's approval and a Mobile build that sends the `REMINDER` platform token; reminders already scheduled still fire after it is turned off. Not a secret. |
| `AUTH_PROVIDER` | Blueprint value | `firebase` | Requires `FIREBASE_PROJECT_ID`. |
| `FIREBASE_AUTH_DELETE_ENABLED` | Blueprint value | `true` | On since 2026-11-24 (owner approval for the Google Play closed test; set on the Production service the same day), after the Staging in-app runs passed (Staging on since 2026-11-23). Startup fails without `FIREBASE_SERVICE_ACCOUNT_JSON`, which must hold the Firebase Authentication Admin role. Social provider cleanup with a connected account is still unproven. |
| `ADMIN_CONSOLE_ENABLED` | Blueprint value | `true` | Added 2026-11-24. Serves the owner admin console on the Production API host (reviewer Pro trial, emailed deletion requests). Needs the values below plus `ADMIN_OWNER_UIDS` and `ADMIN_FIREBASE_WEB_CONFIG` in the Dashboard. |
| `TRIAL_ACCESS_ENABLED` | Blueprint value | `true` | Added 2026-11-24. Required by the admin console. |
| `ADMIN_CONSOLE_ORIGIN` | Blueprint value | `https://postdee-api.onrender.com` | Added 2026-11-24. |
| `ADMIN_ENVIRONMENT` | Blueprint value | `PRODUCTION` | Added 2026-11-24. |
| `PUSH_SENDER` | Blueprint value | `firebase` | Real push notifications since 2026-12-03 (owner set it in the Render Dashboard; a support reply push was received on a real phone the same day), sent with `FIREBASE_SERVICE_ACCOUNT_JSON`; startup fails without that key. `mock` sends nothing and is the way back. |
| `BILLING_PROVIDER` | Blueprint value | `revenuecat` | Requires the webhook token; current Restore also needs the server REST key below. Production startup refuses `mock` and `store` (direct store verification is not wired into the server). |
| `REVENUECAT_STARTER_ENTITLEMENT_ID` | Blueprint value | `starter` | Maps RevenueCat entitlement to Starter. |
| `REVENUECAT_PRO_ENTITLEMENT_ID` | Blueprint value | `pro` | Maps RevenueCat entitlement to Pro. |
| `REVENUECAT_STARTER_PRODUCT_ID` | Blueprint value | `postdee_starter_monthly` | Maps RevenueCat product to Starter. |
| `REVENUECAT_PRO_PRODUCT_ID` | Blueprint value | `postdee_pro_monthly` | Maps RevenueCat product to Pro. |

## Production Dashboard Secrets To Confirm In Render

These keys are declared with `sync: false` in `render.yaml`. Their names are in
the blueprint, but the real values are hidden and must be confirmed in the
Render Dashboard.

| Key | Needed for | Required now? | Notes |
| --- | --- | --- | --- |
| `CLOUDFLARE_R2_BUCKET` | R2 video storage | Yes | Bucket name; not a password, but kept out of git. |
| `CLOUDFLARE_R2_ACCOUNT_ID` | R2 video storage | Yes | Cloudflare account id. |
| `CLOUDFLARE_R2_ACCESS_KEY_ID` | R2 video storage | Yes | R2 S3-compatible access key id. |
| `CLOUDFLARE_R2_SECRET_ACCESS_KEY` | R2 video storage | Yes | Secret key. |
| `CLOUDFLARE_R2_ENDPOINT` | R2 video storage | Usually optional | Override endpoint when needed. If blank, backend can use the default account endpoint. |
| `GEMINI_API_KEY` | AI caption from the real clip | Yes | Required because `CAPTION_PROVIDER=gemini`. Edit planning uses it only under the retired-feature rollback switch. |
| `ELEVENLABS_API_KEY` | Scribe v2 transcription | No | Removed from the Production Blueprint on 2026-11-24 with `TRANSCRIPTION_PROVIDER=disabled`. Needed again only if Production transcription is switched back to `elevenlabs`. Staging still uses it. |
| `POSTPROXY_API_KEY` | Social publishing | Set 2026-12-01 | Key "PostDee Production" (all groups) of the paid Business account, which Staging shares (owner decision 2026-12-01, `docs/GO_LIVE.md`). That account must hold no BYOK keys while Production uses it: BYOK keys apply to every new connect of the account. The owner pasted the value. |
| `POSTPROXY_WEBHOOK_SECRET` | PostProxy result webhooks | Set 2026-12-01 | Production startup fails without it in postproxy mode. Secret of the webhook "PostDee Production" (`https://postdee-api.onrender.com/webhooks/postproxy`, the six events Staging uses); the owner pasted the value. |
| `POSTPEER_API_KEY` | Free (Basic) members' publishing through PostPeer, and cleanup of PostPeer profiles | Required with `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` | A live publishing key again since 2026-12-01 (free plan on PostPeer, on PostPeer's free tier until the owner picks a plan); account deletion also removes PostPeer profiles with it. |
| `ADMIN_OWNER_UIDS` | Admin console owner rights | Yes (console on) | Firebase UIDs of the Production project; not committed. |
| `ADMIN_FIREBASE_WEB_CONFIG` | Admin console sign-in | Yes (console on) | JSON `apiKey`, `authDomain`, `projectId`, `appId` of the "PostDee Web" app in `postdee-3c163`; `projectId` must equal `FIREBASE_PROJECT_ID`. |
| `FIREBASE_PROJECT_ID` | Firebase Auth token verification | Yes | Project id, not a private key. |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | Firebase account deletion and the push sender | Yes (deletion is on since 2026-11-24) | Must belong to `postdee-3c163` and hold the Firebase Authentication Admin role. Push stays mocked. |
| `REVENUECAT_WEBHOOK_AUTH_TOKEN` | RevenueCat webhook auth; since 2026-12-07 also the key for the one-way phone codes of free plan welcome credits (`FreeWelcomeGrant.phoneHash`, an HKDF subkey of this value; no separate variable) | Yes | Production startup fails without this when `BILLING_PROVIDER=revenuecat`. Rotating it changes every stored phone code, so each phone number that already had the free welcome credits can receive them once more. Rotate only for a real leak, on purpose. |
| `REVENUECAT_REST_API_V1_KEY` | RevenueCat subscriber lookup: Restore, plan-change reconciliation, and ending Starter/Pro access on a refund | Before enabling Restore or selling subscriptions | Server-only secret. Never use the mobile/Test Store SDK key here and never expose it to Flutter. Without it, `POST /billing/revenuecat/resync` returns `501 REVENUECAT_RESYNC_NOT_CONFIGURED`. Production: the owner pasted a new V1 secret key "PostDee Production server" on 2026-11-24 (`docs/PRODUCTION.md`, "เปิด Production"); not re-read since, and Business sales (open on Production since 2026-12-01) depend on it. |
| `GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN` | Legacy Google Play RTDN endpoint | Only if that endpoint is used | Blueprint declares it; RevenueCat is still the preferred billing path. |

## Staging Blueprint Differences

`render.staging.yaml` deliberately does not use every Production value. Keep
these differences when syncing the Staging Blueprint:

| Key | Staging blueprint value | Difference from Production |
| --- | --- | --- |
| `DATABASE_URL` | `postdee-postgres-staging.connectionString` | Uses the isolated Staging database. |
| `SOCIAL_PUBLISHER` | `disabled` | Fails closed unless an operator intentionally enables a controlled PostPeer test. No `POSTPEER_API_KEY` is declared by the Staging Blueprint. |
| `SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG` | `true` | Before a controlled `postpeer` activation, the in-process memory scheduler runs one atomic global aggregate count with status in `QUEUED` or `PUBLISHING` (including future schedules). A non-zero total or inspection failure blocks startup before the HTTP listener. This flag is absent from Production. |
| `FIREBASE_AUTH_DELETE_ENABLED` | `true` | On since 2026-11-23 (owner request); the in-app deletion test passed that day (see `docs/STAGING.md`). Needs `FIREBASE_SERVICE_ACCOUNT_JSON` with the Firebase Authentication Admin role in the Staging Firebase project. Any signed-in Staging account can now be deleted from the app. |
| `PUSH_SENDER` | `mock` | Does not send real push notifications (Production sends them since 2026-12-03). |
| `REMINDER_CHANNELS` | `off` | Same as Production (added 2026-12-16): reminder channels stay off until the owner turns them on for a Staging test. Pinned in the Blueprint, so a Dashboard value is replaced on the next Blueprint sync. |
| `AI_CAPTION_SMART_ENABLED` | `true` | Offers the Smart AI-caption tier on Staging; Production has `true` too since 2026-12-01. |
| `TIKTOK_DIRECT_POST_ENABLED` | `true` | Offers member-chosen TikTok Direct Post on Staging; Production's Blueprint has `true` since 2026-12-01. |
| `POSTPROXY_TIKTOK_PRIVATE_ONLY` | not set (`false`) | Added 2026-11-30; `true` on Staging since 2026-11-30 (owner approved), because the Staging PostProxy account holds PostDee's TikTok Sandbox app keys (BYOK): TikTok Direct Posts are then offered and sent as Only me. Set `true` only while such Sandbox (or unaudited) keys are saved at that PostProxy account. Owner decisions 2026-12-01: Production runs without BYOK (free plan on PostPeer, paid plans on PostProxy, each through the provider's own apps) and keeps it unset. Staging and Production then shared the paid PostProxy account, the Sandbox keys were removed from it, and Staging went back to `false`. A later BYOK test needs a separate PostProxy account. Changing it needs the owner's approval. |
| `POSTPROXY_INSTAGRAM_ONBOARDING` | not set | Added 2026-12-16. Which sign-in PostProxy uses when a member connects Instagram: `facebook` signs in through Facebook (the Instagram professional account must be linked to a Facebook Page the member manages), `instagram` through Instagram's own sign-in, and not set leaves the choice to PostProxy (today Instagram's own sign-in). Only Instagram connects change; Threads and the other platforms do not. Added after a real-phone test on 2026-12-16: on a phone with the Instagram app, Instagram's own sign-in handed the step after the password to that app (or, with its links set to open in the browser, came back to an empty sign-in form), so the connect never returned to PostDee. The connect trace shows `onboarding` when it is set. Startup fails on any other value. Try `facebook` on Staging first; rollback is removing the key. Changing it on any service needs the owner's approval. Not declared in either Blueprint. |

The Staging Blueprint declares its own `sync: false` entries for R2,
`GEMINI_API_KEY`, `ELEVENLABS_API_KEY`, `FIREBASE_PROJECT_ID`, and the two
RevenueCat server secrets. Their values must belong to Staging and must be
confirmed in the Staging service Dashboard. It intentionally does not declare
`FIREBASE_SERVICE_ACCOUNT_JSON` or `POSTPEER_API_KEY` while deletion is off and
social publishing is disabled.

## Model Defaults and Explicit Blueprint Pins

Production and Staging explicitly pin the four Gemini model values below in
their blueprints. `gemini-3.5-flash-lite` edit requests keep structured JSON output
and omit `generationConfig.temperature`. Each caption tier hedges with the
backup model: the backup starts when a primary stage is still running after the
tier's hedge delay, when the primary fails, or at the latest while enough of
the route deadline remains for the backup to finish. The API refuses to start unless
each timeout is at least 8000 ms and its hedge delay is shorter than that
timeout minus 3000 ms.

| Key | Default | Notes |
| --- | --- | --- |
| `GEMINI_CAPTION_MODEL` | `gemini-2.5-flash-lite` | Explicit Production and Staging caption-model pin (Standard tier). |
| `GEMINI_CAPTION_SMART_MODEL` | `gemini-3.5-flash-lite` | Explicit Production and Staging pin for the Smart tier primary. `none`, `off`, `false` or blank hides the Smart tier. |
| `GEMINI_CAPTION_FALLBACK_MODEL` | `gemini-3.1-flash-lite` | Explicit Production and Staging pin for the backup model of both tiers. `none` disables the backup. |
| `GEMINI_CAPTION_HEDGE_DELAY_MS` | `8000` | Standard tier: when the backup model starts. Not set in either blueprint. |
| `GEMINI_CAPTION_SMART_HEDGE_DELAY_MS` | `16000` | Smart tier: when the backup model starts. Not set in either blueprint. |
| `CAPTION_GENERATION_TIMEOUT_MS` | `55000` | Standard tier route deadline (the default was `25000` until 2026-11-28). Not set in either blueprint. |
| `CAPTION_SMART_GENERATION_TIMEOUT_MS` | `85000` | Smart tier route deadline (the default was `50000` until 2026-11-28). Not set in either blueprint. |
| `ELEVENLABS_TRANSCRIPTION_MODEL` | `scribe_v2` | ElevenLabs model for the AI-caption transcription fallback. |
| `ELEVENLABS_TRANSCRIPTION_KEYTERMS` | empty | Optional brand terms. Keep blank until measured because keyterm prompting adds provider cost. |
| `POSTPEER_API_BASE_URL` | `https://api.postpeer.dev` | PostPeer API host. |
| `POSTPROXY_API_KEY` | unset | Added 2026-11-22; set on Staging 2026-11-24 (key "PostDee Staging"); declared `sync: false` in the Production Blueprint since 2026-11-24, value not entered (Production posting is off); for the PostProxy switch. Server-only PostProxy API key (secret). Required by `SOCIAL_PUBLISHER=postproxy` (connections and publishing); in other modes (a rollback) it keeps the PostProxy outbox, result webhooks, reconciler, owed deletes and schedule guard running for posts already made for PostProxy, and deletes a member's stored PostProxy groups at account deletion. Production needs a key of a PostProxy account that holds no BYOK keys and that Staging no longer uses. At go-live the paid Business account bought 2026-12-01 becomes Production's, and Staging moves to a separate free account carrying the BYOK test keys (owner decision 2026-12-01, steps in `docs/GO_LIVE.md`). Setting it needs the owner's approval. |
| `PUBLIC_API_BASE_URL` | unset | Added 2026-11-22; Staging `https://postdee-api-staging.onrender.com` and Production `https://postdee-api.onrender.com` (Blueprint and service) since 2026-11-24; for the PostProxy switch. Public origin of this API (for example the Staging service's `https://<name>.onrender.com`); PostProxy returns the browser to `<origin>/social-connections/postproxy/return`. Required by `SOCIAL_PUBLISHER=postproxy`; startup fails unless it is a bare origin (https in production). |
| `POSTPROXY_API_BASE_URL` | `https://api.postproxy.dev` | Added 2026-11-22; not set yet; for the PostProxy switch. Optional origin override; startup fails unless it is a bare origin (https in production). Not declared in either Blueprint. |
| `POSTPROXY_WEBHOOK_SECRET` | unset | Added 2026-11-22; set on Staging 2026-11-24 (webhook "PostDee Staging" with the six handled events); declared `sync: false` in the Production Blueprint since 2026-11-24, value not entered; for the PostProxy switch. Secret returned once when the PostProxy webhook is registered. Unset, `POST /webhooks/postproxy` answers `503 POSTPROXY_WEBHOOK_NOT_CONFIGURED`, so no publishing result arrives. Production startup requires it with `SOCIAL_PUBLISHER=postproxy`; optional elsewhere. Setting it needs the owner's approval. |
| `SOCIAL_GROUP_CLEANUP` | `off` | Added 2026-11-23; not set yet; for the PostProxy switch. Automatic deletion of the PostProxy groups of members who stopped using PostDee, and of empty groups nobody uses (PostProxy bills an empty group too, 2026-12-01) (rules in `API.md`, "PostProxy group cleanup"): `off`, `dry_run` (logs `SOCIAL_GROUP_CLEANUP_DRY_RUN` lines with what it would warn or delete, sends nothing, deletes nothing) or `on` (warning pushes, then deletion). Runs only with `SOCIAL_PUBLISHER=postproxy`; any other value fails startup. Startup prints `Social group cleanup startup: mode=<mode>` in postproxy mode. The Production Blueprint pins `off` since 2026-11-24, but the Production service runs `on` since 2026-12-10 (owner approval; Staging stays `dry_run`); changing it on any service needs the owner's approval. Run `dry_run` on Staging first. Before rolling the API back to a build older than paid extra account sets (2026-11-24) after anyone has bought sets, set it to `dry_run` first (see `SOCIAL_EXTRA_SETS_ENABLED`). |
| `TIKTOK_PUBLISHER` | `postproxy` | Added 2026-11-26 (direct TikTok plan, step 1); not set on any service. `direct` sends TikTok through PostDee's own TikTok app and keeps the other platforms on PostProxy; startup fails unless `SOCIAL_PUBLISHER=postproxy` and the four `TIKTOK_*` values below are set. Since step 2 TikTok connects through it; posting to a direct TikTok account is refused until step 3 ships. Setting it needs the owner's approval. |
| `TIKTOK_APP_AUDITED` | `false` | Added 2026-11-26 (step 2); not set. Leave unset (`false`) until TikTok approves PostDee's app audit: until then publishing options for direct TikTok accounts offer only `SELF_ONLY`. Read only with `TIKTOK_PUBLISHER=direct`. Setting it needs the owner's approval. |
| `TIKTOK_CLIENT_KEY` | unset | Added 2026-11-26; not set. TikTok app client key (Sandbox key on Staging). Needs the owner's approval. |
| `TIKTOK_CLIENT_SECRET` | unset | Added 2026-11-26; not set. TikTok app client secret (secret, `sync: false`). The owner pastes it; needs the owner's approval. |
| `TIKTOK_TOKEN_KEY` | unset | Added 2026-11-26; not set. Base64 of 32 random bytes (secret, `sync: false`) sealing stored TikTok tokens; startup fails on any other length. Generate once per service and never change it casually: a new key forces every member to reconnect TikTok. Needs the owner's approval. |
| `TIKTOK_REDIRECT_URI` | unset | Added 2026-11-26; not set. Must equal the redirect URI registered in the TikTok portal (https, no query or fragment) and use the path `/social-connections/tiktok/callback` (startup fails otherwise), on the API host or the short-link host, for example `https://postdee.link/social-connections/tiktok/callback`. Needs the owner's approval. |
| `CLOUDFLARE_R2_UPLOAD_EXPIRES_SECONDS` | `300` | Five-minute signed upload URL lifetime; mobile retries once only when the URL explicitly expires. |
| `UPLOAD_PROTOCOL_MODE` | `legacy` | Both Blueprints use `multipart` so account deletion can abort every client upload (Staging since 2026-11-23). Every app build since 2026-07 uploads in multipart. |
| `MULTIPART_UPLOAD_PART_SIZE_BYTES` | `16777216` | Uniform 16 MiB R2 parts; the final part may be smaller. |
| `MULTIPART_UPLOAD_SESSION_EXPIRES_SECONDS` | `3600` | One-hour server-managed upload session lifetime. |
| `UPLOAD_MAX_SIZE_BYTES` | `524288000` | 500 MiB upload metadata limit. |
| `RATE_LIMIT_WINDOW_MS` | `60000` | Global rate limit window. |
| `RATE_LIMIT_MAX_REQUESTS` | `300` | Global rate limit max requests: per address for anonymous requests, per account for signed-in requests. |
| `RATE_LIMIT_ADDRESS_MAX_REQUESTS` | `3000` | Added 2026-11-18. Per-address ceiling for requests carrying a sign-in token, and separately for store visitors, so customers on one mobile-network address do not share the 300 limit. Unset, it never falls below `RATE_LIMIT_MAX_REQUESTS`; startup fails if it is set below it. No service needs a value. Not declared in either Blueprint. |
| `REDIS_URL` | `redis://localhost:6379` | Not used while `PUBLISH_QUEUE=memory`; required if switching to BullMQ. |

## Optional Keys Read By The Code

Added 2026-11-01 from `apps/api/src/config/env.ts`, `apps/api/src/modules/admin/adminConfig.ts`,
and `apps/api/src/monitoring/`. None of these are declared in `render.yaml` except
`REVENUECAT_SUBSCRIPTION_ENVIRONMENT`. When a key is unset the default applies, so
leaving them out keeps each feature off. Confirm values in the Dashboard without
printing secrets.

| Key | Default when unset | Purpose and notes |
| --- | --- | --- |
| `ADMIN_CONSOLE_ENABLED` | off | `true` serves the private admin console. It then requires Firebase auth, `TRIAL_ACCESS_ENABLED=true`, an exact HTTPS `ADMIN_CONSOLE_ORIGIN`, `ADMIN_ENVIRONMENT` (`STAGING` or `PRODUCTION`; `LOCAL` is rejected in production), `ADMIN_FIREBASE_WEB_CONFIG` for the same Firebase project as the API, and `ADMIN_OWNER_UIDS`. See `docs/ADMIN_CONSOLE.md`. |
| `ADMIN_OWNER_UIDS` | — | Comma-separated Firebase UIDs with owner rights. |
| `ADMIN_VIEWER_UIDS` | empty | Comma-separated Firebase UIDs with viewer rights. Render replaces a key's whole value on update, so append to the current list instead of overwriting it. |
| `ADMIN_COST_RATES_JSON` | no cost estimate | Optional JSON with `captionRequestUsd`, `editMinuteUsd`, and `postUnitUsd` (each 0–1000) for cost estimates in the admin usage report. It only feeds the Reports page's estimated USD column; the cost and profit page uses amounts saved in the console and needs no environment variable. |
| `TRIAL_ACCESS_ENABLED` | off | `true` lets owners grant Pro trials from the admin console. Needs `DATABASE_URL`. |
| `SUPPORT_BOT_PROVIDER` | `off` | `off`, `mock`, `openai` or `gemini` (added 2026-12-09) for the Dot support helper. `mock` is rejected in production. `openai` sends support chat text to OpenAI and needs `OPENAI_API_KEY`; `gemini` sends it to Google Gemini with the existing `GEMINI_API_KEY` (the caption key, so no new secret). An owner must also switch Dot on in the admin console. Neither service sets it in its Blueprint. |
| `OPENAI_SUPPORT_BOT_MODEL` | `gpt-4o-mini` | Model for Dot when `SUPPORT_BOT_PROVIDER=openai`. |
| `GEMINI_SUPPORT_BOT_MODEL` | `gemini-3.5-flash-lite` | Model for Dot when `SUPPORT_BOT_PROVIDER=gemini` (owner's pick 2026-12-09: about 0.1 baht per reply). |
| `GEMINI_SUPPORT_BOT_FALLBACK_MODEL` | `gemini-3.1-flash-lite` | Dot's backup on Gemini, tried once when the main model fails within its first 12 seconds; `none` turns it off, and the main model's own name is ignored. |
| `SENTRY_DSN` | off | Enables API error reporting (errors only). `SENTRY_ENVIRONMENT` (`development`, `staging` or `production`) is then required in every environment, not inferred from `NODE_ENV`; `SENTRY_RELEASE` is optional. Set on Staging, and on Production since 2026-12-08 (owner approval; `SENTRY_ENVIRONMENT=production`): both use the `Default` client key of the Sentry project `postdee-api`, set in the Dashboard only (not declared in either Blueprint). |
| `SENTRY_SIGNALS_TOKEN` | off | Read-only token for the admin status tab's Sentry signals. Needs `SENTRY_DSN`. Optional `SENTRY_SIGNALS_PROJECT_IDS` (numeric ids) and `SENTRY_SIGNALS_WINDOW_MINUTES` (5–240, default 30). |
| `REVENUECAT_SUBSCRIPTION_ENVIRONMENT` | `PRODUCTION` | `SANDBOX` or `PRODUCTION`. Declared in both Blueprints; Staging uses `SANDBOX`. |
| `BILLING_ADDONS_ENABLED` | off | Retired 2026-11-24: add-on packs are no longer sold and `GET /billing/addons` reports sales off whatever this value; leave it off. Formerly monthly add-on purchases. `REVENUECAT_ADDON_PRODUCT_ID` (default `postdee_post100_caption50`) must differ from the subscription product ids; `REVENUECAT_ADDON_ENVIRONMENT` defaults to `PRODUCTION`. |
| `BILLING_ADDON_TIERS_ENABLED` | off | Retired 2026-11-24 with add-on sales (every product reports off); leave it off. Formerly the additional sale gate for replacement 40/25, 90/50 and 190/100 consumables; also requires existing add-on/provider readiness. Keep off until all API instances use grant snapshots, store products are configured and verified, and activation is authorized. It never blocks confirmation of an already charged receipt. |
| `BILLING_BUSINESS_ENABLED` | off | `true` lets members buy the Business plan. Purchase readiness also requires `BILLING_PROVIDER=revenuecat` and `REVENUECAT_REST_API_V1_KEY`; otherwise it answers `409 BUSINESS_PLAN_UNAVAILABLE`. `true` on Staging since 2026-11-04 and on Production since 2026-12-01 (owner: "เอาอันนี้กลับมา"; the 2026-11-24 decision was only meant to drop yearly), declared in `render.yaml`. Buying still needs the Google Play base plan `postdee_business_monthly` to be active. |
| `REVENUECAT_BUSINESS_ENTITLEMENT_ID` / `REVENUECAT_BUSINESS_PRODUCT_ID` | `business` / `postdee_business_monthly` | RevenueCat entitlement and product mapped to Business. Startup fails if an entitlement or product id maps to more than one plan. |
| `REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID` | `extra_account_sets` | Added 2026-11-24; not set (the default is used). RevenueCat entitlement of the paid extra account set products `postdee_extra_sets_1_monthly` ... `postdee_extra_sets_9_monthly`. Startup fails if it collides with a plan entitlement or a plan, add-on or extra-sets product id. Not declared in either Blueprint. |
| `REVENUECAT_STARTER_YEARLY_PRODUCT_ID` / `REVENUECAT_PRO_YEARLY_PRODUCT_ID` / `REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID` | `postdee_starter_yearly` / `postdee_pro_yearly` / `postdee_business_yearly` | Added 2026-11-14. RevenueCat yearly products mapped to Starter, Pro and Business (the same entitlements as the monthly products). Startup fails if a yearly id equals a monthly id or an add-on id, or maps to more than one plan; Google Play ids of the form `<subscription_id>:<base_plan_id>` are compared by the part before `:`. Staging and Production need no new value while the store products use these default ids, so they are deliberately not declared in either Blueprint. Set them only if the store ids differ. |
| `STORE_STARTER_MONTHLY_PRODUCT_ID` / `STORE_PRO_MONTHLY_PRODUCT_ID` / `STORE_BUSINESS_MONTHLY_PRODUCT_ID` | `postdee_starter_monthly` / `postdee_pro_monthly` / `postdee_business_monthly` | Store product ids mapped to Starter, Pro and Business. Legacy direct-store path only, which stays monthly-only (no yearly keys). |
| `POSTPEER_LEGACY_RECOVERY_FINGERPRINT` / `POSTPEER_LEGACY_RECOVERY_PROFILE_ID` | unset | One-off recovery that maps one member, identified by a 64-hex HMAC fingerprint of their user id keyed with `POSTPEER_API_KEY`, to an existing legacy-named PostPeer profile with that exact profile id. Set both or neither; needs `POSTPEER_API_KEY`. Treat both as sensitive. Not declared in either Blueprint. |
| `APPLE_APP_STORE_ENVIRONMENT` | `sandbox` | `sandbox` or `production`; startup still rejects any other value. Belonged to the direct store-verification scaffold, whose code was removed 2026-12-16; see the next row. |
| `APPLE_APP_BUNDLE_ID`, `APPLE_APP_APPLE_ID` (positive integer), `APPLE_APP_STORE_ISSUER_ID`, `APPLE_APP_STORE_KEY_ID`, `APPLE_APP_STORE_PRIVATE_KEY` (secret), `APPLE_APP_STORE_ROOT_CERTIFICATES_BASE64`, `GOOGLE_PLAY_PACKAGE_NAME`, `GOOGLE_PLAY_SERVICE_ACCOUNT_KEY_JSON` (secret), `GOOGLE_PLAY_ACCESS_TOKEN` (secret) | unset | Belonged to the legacy direct store-verification scaffold (`BILLING_PROVIDER=store`). The scaffold code (the Apple and Google verifiers and the Google service-account token helper) was removed on 2026-12-16 and remains in git history; `env.ts` still parses these variables, but they are no longer read for anything. Removing them from the services is a separate owner decision. Not a production path: production startup refuses `BILLING_PROVIDER=store`; not declared in either Blueprint. |
| `SOCIAL_EXTRA_SETS_ENABLED` | `false` | Added 2026-11-24; `true` on Staging since 2026-11-24 (with `SOCIAL_PUBLISHER=postproxy`) and on Production since 2026-12-01 (owner approval; the Production Blueprint pins it, the Google Play products `postdee_extra_sets_1_monthly` ... `postdee_extra_sets_9_monthly` exist with inactive base plans, so nothing sells until they are activated). Sells paid extra account sets (since 2026-12-09 capped per plan: Pro 1, Business 5, Starter and Basic none; up to 10 sets in total before) and counts bought sets toward the set limit (see `API.md`, "Paid extra account sets"). Takes effect only with `SOCIAL_MULTI_ACCOUNT_ENABLED=true`, `BILLING_PROVIDER=revenuecat` and `REVENUECAT_REST_API_V1_KEY`. Off: every answer is as before. Not declared in `render.staging.yaml`. Changing it on any service needs the owner's approval. Keep it off unless `SOCIAL_PUBLISHER=postproxy` (PostPeer was checked with 2 accounts per platform only); with `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` only paid plans can buy sets, and paid plans post through PostProxy. **Rollback:** before rolling the API back to a build older than paid extra account sets (2026-11-24) after anyone has bought sets, set `SOCIAL_GROUP_CLEANUP=dry_run` first: the older cleanup only knows plan limits and would delete the PostProxy groups of bought sets members still pay for. |
| `SOCIAL_MULTI_ACCOUNT_ENABLED` | `false` | Account sets ("account 1", "account 2", ..., each with one account per platform). Since 2026-11-24 every plan includes 1 set (it was Pro 2, Business 3) and more sets come only from `SOCIAL_EXTRA_SETS_ENABLED`. Off means one set for every plan, as before. Staging has `true` since 2026-11-14 (owner approval) and Production since 2026-12-01 (owner approval; the Production Blueprint pins it). Not declared in `render.staging.yaml`. Changing it on any service needs the owner's approval. With PostPeer as the only publisher it needs a Staging check that one PostPeer profile keeps two accounts of the same platform (see `API.md`, "Account sets"); with `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` the free plan keeps one set, so PostPeer never holds a second set. |
| `POST_STATS_SYNC` | `off` | Added 2026-12-01; declared `on` in `render.yaml` since 2026-12-01, not in `render.staging.yaml`. Post stats on Home for paid plans (see `API.md`, "Post Stats"): `on` runs the hourly in-process sync that reads views, likes, comments and shares of published posts from PostProxy (`GET /api/posts/stats`, at most 20 calls of 50 posts per run) and opens `/post-stats/*`; `off` answers `NOT_ENABLED` and the app keeps today's Home. Needs `SOCIAL_PUBLISHER=postproxy`, or startup fails; any value other than `off` or `on` fails startup. Stats are included in the PostProxy plan (no extra cost). `on` on Staging and, since 2026-12-01 (owner approved), on Production; changing it needs the owner's approval. Turning it back off stops the reads at once; stored numbers stay until account deletion. |
| `SOCIAL_FREE_PLAN_PUBLISHER` | `off` | Added 2026-12-01; `postpeer` on Staging and, since 2026-12-01 (owner approved, PostPeer free tier for now), on Production. `postpeer` connects and posts free (Basic) members through PostPeer, to TikTok and YouTube Shorts only, while paid plans stay on PostProxy (see `API.md`, "Free plan on PostPeer"). Startup fails on any other value, and with `postpeer` unless `SOCIAL_PUBLISHER=postproxy` and `POSTPEER_API_KEY` are set; it cannot be combined with `TIKTOK_PUBLISHER=direct`. In postproxy mode startup prints `Free plan publisher: <off|postpeer>`. With it on, `POSTPEER_API_KEY` is a live publishing key again (and account deletion needs it), and group cleanup deletes every PostProxy set of a member whose paid plan ended after the grace. Rollback: `off` (new connects go to PostProxy again). Declared `postpeer` in `render.yaml` since 2026-12-01, not in `render.staging.yaml`. Setting it on any service needs the owner's approval, after a PostPeer plan is bought and a Mobile build that reads `planLocked` and `reconnectReason` is installed; Staging first. |
| `POSTPEER_TIKTOK_APP_ID` | unset | Added 2026-12-01 (local candidate); not set on any service. PostPeer id of PostDee's own TikTok app saved at PostPeer (BYOK). When set, PostPeer TikTok connect URLs carry `appId=<id>`, so TikTok's consent page names PostDee; unset uses PostPeer's own TikTok app. One printable token without spaces, at most 256 characters (startup fails otherwise). Not a secret, but use the id of the matching TikTok app (Sandbox on Staging). Before setting it, PostDee's TikTok app must list PostPeer's callback `https://api.postpeer.dev/v1/connect/tiktok/callback`. Not declared in either Blueprint. Setting it needs the owner's approval. |
| `PUBLIC_STORE_LINK_BASE_URL` | off | Added 2026-11-16. Origin of the short public store links, for example `https://postdee.link`. Must be a bare `https` origin with a domain name (no path, port, query, credentials or IP address); startup fails otherwise. When set, store-link responses add `publicUrl` (`<origin>/<slug>`) and that host redirects `/` to the PostDee website (`https://postdee.app/`, since 2026-12-08) and serves store pages and their assets, `/health`, the legal pages, and `/account-deletion`. Set it only after the domain is attached to the same Render service as a custom domain and its certificate is issued, or new app builds would show links that do not open. Unset keeps today's `/p/<slug>` links on the API host. Changing it on any service needs the owner's approval. Not declared in either Blueprint. Staging has `https://postdee.link` since 2026-11-16 (owner approval; domain attached to `postdee-api-staging`); Production does not have it. See `API.md`, "Short store links". Since 2026-12-01 (owner approval) `postdee.link` and `www.postdee.link` are attached to the Production service (DNS CNAME to `postdee-api.onrender.com`) and Production has `https://postdee.link`, declared in `render.yaml`; Staging has it empty, so Staging links use its onrender host again. |

| `PUBLISH_MAX_CONCURRENT` | `4` | Added 2026-11-17. Posts the in-process scheduler publishes at once on the one API instance (1–32; startup fails outside that range). A waiting publish holds no database connection; the limit protects the publishing provider, whose own concurrent-request limit is not published. Raise it in steps (for example 4 → 8 → 16) and watch publish errors. Changing it on any service needs the owner's approval. Not declared in either Blueprint. Staging has `16` since 2026-11-18 (owner approval); Production does not have it. Since PR #238 a provider refusal pauses all publishing for 30 s to 10 min, so if `Social publishing paused` with `PUBLISH_PROVIDER_RATE_LIMITED` appears at busy times, lower the value instead of raising it. |
| `AI_CAPTION_MAX_CONCURRENT` | unset (sized from memory) | Added 2026-11-17. AI caption requests that may hold clip media at once on one API instance (1–64 since 2026-12-07, was 1–16; startup fails outside that range); since 2026-11-18 an extra request waits up to 10 s for a slot before getting `503 AI_MEDIA_BUSY` (since 2026-11-28 only while the AI work can still finish, and as long as its remaining time allows when the app sends `clientTimeoutMs`; the caption trace's `slotWaitMs` shows how long requests wait). Since 2026-11-28 leave it unset: the API sizes it at startup from the instance's memory limit ((limit − 250 MB) ÷ 80 MB per request, 1–64), so changing the Render instance type adjusts it after the restart (3 on 512 MB, 22 on 2 GB, 48 on 4 GB; 3 when the limit cannot be read). The ceiling of 64 (owner, 2026-12-07) fits the Gemini Tier 1 quota of the Production project; check that quota again before a larger instance or a different Gemini project. Check the startup log line `AI caption slots` for `slots` and `source` (`memory`, `setting`, `fallback`). Set it only to force a number; changing it on any service needs the owner's approval. Not declared in either Blueprint. |
| `AI_CAPTION_MEDIA_INPUT` | `inline` | Added 2026-11-28. How the clip reaches Gemini: `inline` (default) downloads it and sends its bytes; `url` sends a signed storage link Gemini fetches itself, so a caption request holds about 8 MB instead of about 80 MB and `AI_CAPTION_MAX_CONCURRENT` can then go far higher on the same instance. Since 2026-12-12 only tiers whose primary model is Gemini 3 or later get the link: with the default models Smart does, and Standard (`gemini-2.5-flash-lite`, about three times slower by link) still downloads its clip, so keep `AI_CAPTION_MAX_CONCURRENT` sized for inline Standard captions. Startup fails on any other value. Turn on in Staging first and check the caption trace (`mediaInput: "url"`, outcome `ok`); rollback is removing the key. Changing it on any service needs the owner's approval. Not declared in either Blueprint. |
| `DATABASE_CONNECTION_LIMIT` | unset | Added 2026-11-17. Prisma connection pool size for each API or worker process (1–100; startup fails outside that range). The API adds it to `DATABASE_URL` as `connection_limit`, so the Render-managed connection string never has to be copied or edited; a `connection_limit` already in the URL wins. Unset keeps Prisma's default (twice the CPUs the host reports, plus one), which Render's shared hosts make unpredictable. The 2026-11-17 load test stalled at about 100 requests per second with a pool of 9 while CPU sat idle, and ran clean with 25. **Recommended before the Production launch: `20`** on the one API instance; the current `basic_256mb` database allows 100 connections, which leaves room for migrations, the dashboard and a future worker. Setting it on any service needs the owner's approval. Production Blueprint and service: `20` since 2026-11-24. |

Local development or legacy only, not for Render: `PORT`, `MOCK_USER_ID`,
`TEMPLATE_STORE_USER_ID`, `SEED_USER_EMAIL`, `SEED_USER_DISPLAY_NAME`, the legacy
S3 storage keys (`AWS_REGION`, `AWS_S3_BUCKET`, `AWS_S3_UPLOAD_EXPIRES_SECONDS`),
and the legacy OpenAI caption/edit keys (`OPENAI_CAPTION_MODEL`,
`OPENAI_EDIT_PLAN_MODEL`, `WHISPER_MODEL`).

## Do Not Set In Production

These values either fail startup in production or are intentionally not in
`render.yaml`.

| Key or value | Why |
| --- | --- |
| `AUTH_PROVIDER=mock` | Production startup rejects mock auth. |
| `BILLING_PROVIDER=mock` | Production startup rejects mock billing. |
| `VIDEO_STORAGE=mock` | Production startup rejects mock storage. |
| `SOCIAL_PUBLISHER=mock` | Production startup rejects mock publishing. |
| `SOCIAL_PUBLISHER=disabled` | Explicit fail-closed mode for initial Staging or maintenance; it never reports fake publish success. Production used it from 2026-11-24 to 2026-12-01 for the Google Play closed test (owner decision); it is the value for turning posting off again. |
| `SOCIAL_PUBLISHER=postproxy` | Added 2026-11-22. Connects accounts and publishes through PostProxy (PostProxy holds the schedule). Requires `POSTPROXY_API_KEY`, `PUBLIC_API_BASE_URL` and `PUBLISH_QUEUE=memory` in every environment, and `POSTPROXY_WEBHOOK_SECRET` in production. Staging or Production use needs the owner's approval. Staging uses it since 2026-11-24 (owner approved; was `postpeer`) and Production since 2026-12-01 (owner approved; was `disabled`). |
| `POSTPEER_TIKTOK_ACCOUNT_ID` | Shared operator account ids are forbidden in production. |
| `POSTPEER_YOUTUBE_ACCOUNT_ID` | Shared operator account ids are forbidden in production. |
| `POSTPEER_INSTAGRAM_ACCOUNT_ID` | Shared operator account ids are forbidden in production. |
| `POSTPEER_FACEBOOK_ACCOUNT_ID` | Shared operator account ids are forbidden in production. |

## How To Check The Live Render Dashboard

1. Open Render Dashboard.
2. Open service `postdee-api`.
3. Go to Environment.
4. Confirm every key in "Dashboard Secrets To Confirm In Render" exists.
5. Do not reveal or copy the secret values into chat; only confirm present or
   missing.
6. Confirm forbidden `POSTPEER_*_ACCOUNT_ID` values are not present.
7. Deploy and open logs. These startup errors tell you exactly what is missing:
   - `DATABASE_URL is required when any Prisma-backed store is enabled`
   - `REVENUECAT_WEBHOOK_AUTH_TOKEN is required when BILLING_PROVIDER=revenuecat in production`
   - `AUTH_PROVIDER=mock is not allowed when NODE_ENV=production`
   - `BILLING_PROVIDER=mock is not allowed when NODE_ENV=production`
   - `VIDEO_STORAGE=mock is not allowed when NODE_ENV=production`
   - `SOCIAL_PUBLISHER=mock is not allowed when NODE_ENV=production`
   - `POSTPEER_*_ACCOUNT_ID cannot be used in production`
   - `POSTPROXY_WEBHOOK_SECRET is required when SOCIAL_PUBLISHER=postproxy in production`
   - `POSTPROXY_API_KEY is required when SOCIAL_PUBLISHER=postproxy`
   - `PUBLIC_API_BASE_URL is required when SOCIAL_PUBLISHER=postproxy`
   - `SOCIAL_PUBLISHER=postproxy requires PUBLISH_QUEUE=memory`
8. After deploy, check `/health` on the Render service URL.

## How To Check With The Render API

Use `scripts/check-render-env.ps1` when you have a Render API key. The script
prints only environment variable names and status. It does not print secret
values.

In PowerShell:

```powershell
$env:RENDER_API_KEY='paste-render-api-key-here'
.\scripts\check-render-env.ps1
```

If the service name is not `postdee-api`, pass the name:

```powershell
.\scripts\check-render-env.ps1 -ServiceName 'your-service-name'
```

If multiple services share the same name, set the service id:

```powershell
$env:RENDER_SERVICE_ID='srv_xxxxxxxxxxxxx'
.\scripts\check-render-env.ps1
```

After checking, close that terminal or clear the token:

```powershell
Remove-Item Env:\RENDER_API_KEY
Remove-Item Env:\RENDER_SERVICE_ID
```

Notes:

- Do not commit or paste the real Render API key into chat or repo files.
- The Render API endpoint used by the script returns variables directly on the
  service. It does not include variables from linked environment groups.
- Render API docs:
  <https://api-docs.render.com/reference/list-services> and
  <https://api-docs.render.com/reference/get-env-vars-for-service>.

## Historical Live Render Check

Recorded Render API check: 2026-07-03. Do not use this snapshot to infer which
secrets are present now; the committed Blueprint requirements have changed
since it was captured.

Service: `postdee-api`
Service id: `srv-d8uf2sbtqb8s73b6ptmg`

Result at that time: the keys required by the backend configuration then in use
were present. No secret values were copied into this file. The snapshot did not
check `REVENUECAT_REST_API_V1_KEY` and predates the current explicit Production
safety setting `FIREBASE_AUTH_DELETE_ENABLED=false`.

Confirmed present only in that historical snapshot:

- `CLOUDFLARE_R2_BUCKET`
- `CLOUDFLARE_R2_ACCOUNT_ID`
- `CLOUDFLARE_R2_ACCESS_KEY_ID`
- `CLOUDFLARE_R2_SECRET_ACCESS_KEY`
- `GEMINI_API_KEY`
- `ELEVENLABS_API_KEY`
- `POSTPEER_API_KEY`
- `FIREBASE_PROJECT_ID`
- `REVENUECAT_WEBHOOK_AUTH_TOKEN`

Historical missing/unconfirmed keys:

- `CLOUDFLARE_R2_ENDPOINT` is present.
- `FIREBASE_SERVICE_ACCOUNT_JSON` was missing in the 2026-07-03 snapshot. The
  current committed Production Blueprint keeps account deletion disabled and
  push mocked, so this does not block the safe configuration. Recheck it before
  enabling either Firebase Admin feature.
- `GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN` is missing, which is acceptable while
  RevenueCat is the main billing path.
- `REVENUECAT_REST_API_V1_KEY` was not confirmed in the dated snapshot. Recorded
  Staging tests say Restore/resync was configured later, but current Staging and
  Production presence must still be checked independently in Render.
  Dashboard check on 2026-11-16 (key names only, no value opened): the key is
  listed on `postdee-api-staging` and is **not listed** on `postdee-api`
  (Production, suspended), which also has no secret file and no linked
  environment group. Until it is added there, Production answers Restore with
  `501 REVENUECAT_RESYNC_NOT_CONFIGURED`, keeps the event-based handling for
  plan changes, and a refunded Starter or Pro plan lasts until it expires.

Forbidden production keys confirmed absent:

- `POSTPEER_TIKTOK_ACCOUNT_ID`
- `POSTPEER_YOUTUBE_ACCOUNT_ID`
- `POSTPEER_INSTAGRAM_ACCOUNT_ID`
- `POSTPEER_FACEBOOK_ACCOUNT_ID`

Important security note: the Render API key used for this check was shared in
chat. Revoke or rotate that API key in Render before relying on it again.

## Current Repo-Based Conclusion

From `render.yaml`, the production blueprint already declares the correct key
names for database persistence, R2 video storage, Gemini captions/edit planning,
ElevenLabs transcription, PostPeer publishing, Firebase auth, RevenueCat billing, and AI edit
usage persistence.

Both blueprints declare `REVENUECAT_REST_API_V1_KEY` as `sync: false`. The
historical Render API snapshot does not prove the current value of that key or
`FIREBASE_SERVICE_ACCOUNT_JSON`. `FIREBASE_AUTH_DELETE_ENABLED` is `true` in both
Blueprints since 2026-11-24; recheck `postdee-api-staging` and
`postdee-api` independently without printing any value, and record the check
date rather than replacing repository requirements with an unverified Live
claim.
