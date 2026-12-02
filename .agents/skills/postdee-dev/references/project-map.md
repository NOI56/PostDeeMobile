# PostDee source map

Paths are relative to the repository root. Confirm a path still exists before relying on it; the current code wins over this map.

## Where to start reading

| Work area | Starting points |
| --- | --- |
| Product scope and rules | `AGENTS.md`, then only the relevant sections of `ROADMAP.md` and `README.md` (both current state; their dated delivery records are in `docs/history/ROADMAP-history.md` and `docs/history/README-history.md`); `LAUNCH_CHECKLIST.md` before real-user launch work; `docs/ADDING_A_UI_LANGUAGE.md` to add an interface language |
| Architecture, API, deployment | `ARCHITECTURE.md`, `API.md` (both current state; dated records are in `docs/history/ARCHITECTURE-history.md` and `docs/history/API-history.md`), `docs/STAGING.md`, `docs/PRODUCTION.md` (newest-first record of every Production change), `docs/RENDER_ENVIRONMENT_KEYS.md` (Render environment keys for Production and Staging, no secret values), `docs/GO_LIVE.md`, `FIREBASE_SETUP.md` |
| API composition and configuration | `apps/api/src/app.ts`, `apps/api/src/server.ts`, `apps/api/src/config/env.ts`, `apps/api/package.json` |
| API sign-in and App Check | `apps/api/src/modules/auth/` (mock/Firebase token verifiers, auth middleware factory, `GET /auth/me`), `apps/api/src/modules/appCheck/` (Firebase App Check verifier and middleware on signed-in routes, `APP_CHECK_MODE` = `off`/`monitor`/`enforce`, default `off`) |
| Schema and persistence | `apps/api/prisma/schema.prisma`, `apps/api/prisma/migrations/`, the feature's memory store and Prisma repository |
| Mobile app shell, theme, localization | `apps/mobile/lib/app.dart`, `apps/mobile/lib/features/splash/`, `apps/mobile/lib/features/age_confirmation/` (one-time age self-declaration after sign-in: gate, screen, per-account local store), `apps/mobile/lib/features/onboarding/`, `apps/mobile/lib/features/shell/`, `apps/mobile/lib/core/theme/`, `apps/mobile/lib/core/localization/`, `apps/mobile/lib/core/motion/` (shared motion tokens and press feedback) |
| Mobile platform helpers | `apps/mobile/lib/core/platform/` (Apple-platform check that is false on the website, keep-screen-on during long work, Android system photo picker, FFmpegKit job history size) |
| Website (same Flutter code built for web) | `apps/mobile/lib/core/layout/` (web-only layout decisions; Android and iOS never take a web branch), `apps/mobile/lib/features/web/` (website pages and their own content navigator beside the sidebar), `apps/mobile/lib/features/web_composer/` (browser create-post page: one video file, channels, caption, post now or schedule); see `postdee-web-deploy` |
| Public legal pages and official website | `apps/api/src/modules/legal/` (`/privacy`, `/terms` and their `/en` pages from `legalDocuments.generated.ts`; `officialWebsite.ts` is the home page that `linkInBio/linkInBioPublicHost.ts` serves at `/`) |
| In-app privacy policy and terms | `apps/mobile/lib/features/legal/legal_document_screen.dart`; full drafts in `docs/PRIVACY_POLICY.md` and `docs/TERMS_OF_SERVICE.md` (Thai, prevails) with English translations in `docs/PRIVACY_POLICY.en.md` and `docs/TERMS_OF_SERVICE.en.md`; change both languages together |
| Create post: upload, captions, channels, scheduling | `apps/mobile/lib/features/uploader/`, `apps/mobile/lib/features/captions/`, `apps/mobile/lib/features/templates/` (retired caption templates, unreachable; see Retired Features in `AGENTS.md`), `apps/mobile/lib/features/platforms/`, `apps/mobile/lib/features/posts/`, `apps/mobile/lib/features/calendar/` |
| Mobile networking and sign-in | `apps/mobile/lib/core/network/postdee_api_client.dart`, `apps/mobile/lib/core/auth/`, `apps/mobile/lib/features/auth/` |
| API uploads, captions, connections, publishing | `apps/api/src/modules/uploads/`, `apps/api/src/modules/storage/` (mock/R2/legacy S3 video storage, storage key policy), `apps/api/src/modules/captions/`, `apps/api/src/modules/captionStyles/` (caption style memory, `/caption-style-memory` routes with memory and Prisma stores; the store follows the `TEMPLATE_STORE` switch), `apps/api/src/modules/templates/` (`/templates`, kept for older builds after caption templates were retired), `apps/api/src/modules/channelPresets/` (saved channel setups, `/channel-presets`), `apps/api/src/modules/socialConnections/`, `apps/api/src/modules/tikTok/` (direct TikTok through PostDee's own TikTok app), `apps/api/src/modules/posts/`, `apps/api/src/modules/platformPublishes/`, `apps/api/src/modules/queue/` (memory/BullMQ publish queue, `/queue/jobs`), `apps/api/src/workers/` |
| API rate limit, secret checks, error monitoring | `apps/api/src/modules/security/` (`rateLimit.ts`, `secretCompare.ts`), `apps/api/src/monitoring/` (opt-in Sentry and Sentry signals); Mobile telemetry in `apps/mobile/lib/core/monitoring/` |
| Retired social post analytics | `apps/api/src/modules/analytics/`: `GET /analytics/summary` answers `410 ANALYTICS_RETIRED`; stores remain for account deletion (see Retired Features in `AGENTS.md`) |
| Billing, quotas, trials | `apps/api/src/modules/subscriptions/`, `apps/api/src/modules/billing/`, `apps/api/src/modules/admin/trialAccess.ts`, `apps/mobile/lib/features/billing/` |
| Store link and account | `apps/api/src/modules/linkInBio/` (browser checks in `apps/api/browser-checks/`), `apps/api/src/modules/users/`, `apps/mobile/lib/features/link_in_bio/`, `apps/mobile/lib/features/profile/` |
| Account deletion | `apps/api/src/modules/account/` |
| Admin, support, push, service notices | `apps/api/src/modules/admin/` (UI in `admin/web/`; extension pages `web/admin-<name>.js` with routes in `adminExtensions.ts`; cost and profit page `adminCosts.ts`, `adminCostStore.ts`, `adminCostRoutes.ts`, `web/admin-costs.js`; revenue page `adminRevenue.ts`, `adminRevenueStore.ts`, `adminRevenueRoutes.ts`, `web/admin-revenue.js`; growth page `adminGrowth.ts`, `adminGrowthStore.ts`, `adminGrowthRoutes.ts`, `web/admin-growth.js`; system health page `adminHealth.ts`, `adminHealthStore.ts`, `adminHealthRoutes.ts`, `web/admin-health.js`), `apps/api/src/modules/supportChat/`, `apps/api/src/modules/supportBot/`, `apps/api/src/modules/notifications/`, `apps/api/src/modules/devices/`, `apps/api/src/modules/serviceStatus/`, `docs/ADMIN_CONSOLE.md` |
| Mobile support and notices | `apps/mobile/lib/features/support/`, `apps/mobile/lib/features/notifications/`, `apps/mobile/lib/features/home/home_service_status_banner.dart` |
| Shared Mobile widgets | `apps/mobile/lib/features/shared/` |
| Device build helpers | `apps/mobile/tool/` (see `postdee-android-build`) |
| Tests and CI | API tests sit next to the code (`*.test.ts`, `*.database.test.ts`); Mobile tests in `apps/mobile/test/`; CI in `.github/workflows/ci.yml` (runs on pull requests and by hand, not on pushes to `main`; skipped when only documentation changes; the "Flutter Mobile" job is skipped when a pull request changes only `apps/api/` and documentation, decided by `scripts/ci-changed-areas.mjs`) and the manually started iOS build `build_ios.yml` |

Retired AI-editing code (`apps/api/src/modules/aiEdits`, `apps/mobile/lib/features/ai_editing`) is compatibility code that live features still use; see the table in `AGENTS.md` before touching it. AI Clip Review is fully removed; an empty `clipReviews` folder left in an older checkout is not tracked source. `apps/mobile/lib/features/ai/ai_tools_screen.dart` is unreachable: nothing in `lib/` opens `AiToolsScreen`; only `test/ai_tools_screen_test.dart` uses it.

## Contracts with a non-obvious shape

These are pointers to the code that owns each rule, not a frozen specification.

### Publishing

- PostPeer request mapping and result interpretation: `apps/api/src/workers/postPeerPublisher.ts`. Per-platform settings and validation: `apps/api/src/modules/posts/platformSettings.ts`, `platformTargets.ts`, `platformCaptionValidation.ts`, `tikTokDirectSettings.ts`.
- PostProxy (`SOCIAL_PUBLISHER=postproxy`): Staging runs it since 2026-11-24 through a Render dashboard value (`docs/STAGING.md`); both Blueprint files (`render.yaml`, `render.staging.yaml`) still pin `disabled`, and Production keeps publishing disabled during the closed test (`docs/PRODUCTION.md`). Code: `apps/api/src/modules/postProxy/`. Our scheduler does not send these posts at the due time; PostProxy holds the schedule. `postProxyPublishing.ts` owns the per-platform outbox (`PlatformPublish` provider columns), result webhooks, reconciler, settle sweep and unit refunds; `postProxyPostMapping.ts` maps platform settings; `postProxyGroupCleanup.ts` deletes the groups of members who stopped using PostDee. Connections live in `apps/api/src/modules/socialConnections/postProxyConnectionFlow.ts`.
- Direct TikTok (`TIKTOK_PUBLISHER=direct`, default `postproxy`): `apps/api/src/modules/tikTok/`. It requires `SOCIAL_PUBLISHER=postproxy` and every `TIKTOK_*` key (`env.ts`); the other platforms stay on PostProxy. `tikTokConnectionFlow.ts` connects, `tikTokTokenBox.ts` seals stored tokens with `TIKTOK_TOKEN_KEY` (losing the key means every member reconnects), `tikTokTokenService.ts` and `tikTokRefreshSweeper.ts` refresh them, `tikTokPublishing.ts` publishes. Until `TIKTOK_APP_AUDITED=true`, only private (`SELF_ONLY`) posts are offered.
- A post stores a snapshot of its targets. A connection removed or changed after review must make the post fail closed, never silently pick another account.
- A connection's existence does not prove it can publish. Readiness comes from `GET /social-connections/publishing-readiness` (`publishingReadinessRoutes.ts`) and `GET /publishing/readiness` (`postRoutes.ts`). Readiness reads must not create provider profiles or repair connections.
- `POST /posts` uses a stable `clientRequestId` for idempotent replay. A lost-response retry must return the same post, and quota must count once.

### Billing, captions, store links

- `apps/api/src/modules/subscriptions/subscriptionStore.ts` separates effective access from `getPurchasedPlan`. A Pro trial unlocks features without proving a purchase; purchase and restore confirmation must use paid evidence.
- Current plan limits live in `apps/api/src/modules/subscriptions/subscriptionEntitlements.ts`. Read them; never copy numbers or prices from old chats or dated docs.
- Caption generations: `apps/api/src/modules/captions/captionRoutes.ts` prices Standard at 1 and Smart at 2 credits per generation, independent of channel count. New Mobile confirms the advertised `per_generation` model and exact `expectedCredits`; legacy requests may confirm their exact older higher quote but are charged the lower new price. Credits are reserved atomically and refunded on failure. Deploy API before Mobile and preserve pricing capability when copying quota results.
- Store links: a plan downgrade keeps saved links and their publication state. Do not delete user data to fit a lower plan.

### Account deletion

- Deleting the `User` row clears the user's data through `onDelete: Cascade` relations (`accountRoutes.ts`). A new user-owned model must cascade from `User` or be handled explicitly in account deletion, with a test.

### Admin and support

- Admins are owners (`ADMIN_OWNER_UIDS`) or viewers (`ADMIN_VIEWER_UIDS`). Owner-only operations answer `403 ADMIN_OWNER_REQUIRED`; decide which role a new operation needs and test both roles. Preview the viewer role with `npm.cmd run admin:preview -- --viewer`.
- New admin features plug in through `adminExtensions.ts` (an `AdminApiExtension` gets the protected `/admin/api` router after the built-in routes, with `ownerOnly`, `recentSignIn` and `fail`) and a `web/admin-<name>.js` page on `globalThis.PostDeeAdminPages`, loaded by a script tag in `web/admin.html` before `admin.js`. Page files must stay classic scripts because `adminBrowserHarness.mts` runs them in `node:vm`. The owner-only cost and profit page is the reference example.
- Support "waiting for reply" counts and unread counts are different concepts with different triggers.
- Service notices are visible to every customer. Dot (`supportBot`) sends chat text to an external provider when switched on; it is off unless an owner enables it.
- Push text must not reveal a customer's chat content or identity on a lock screen.
