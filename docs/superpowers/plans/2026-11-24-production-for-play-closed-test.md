# Production setup for the Google Play closed test

Written 2026-11-24 at the owner's request ("Yes, draft the plan"). This is a
plan, not a record of work done. Every step that touches Production needs the
owner's approval first (`AGENTS.md`, Standing Delivery Authorization).

## Why Production, not Staging

Google Play only accepts the release package `com.postdee.postdee_mobile`.
That build uses the Production Firebase project (`postdee-3c163`,
`apps/mobile/android/app/google-services.json`), and
`apps/mobile/tool/postdee-production.ps1` refuses any `API_BASE_URL` other than
`https://postdee-api.onrender.com`. Staging builds are a different package
(`com.postdee.postdee_mobile.staging`, Firebase project
`project-798caf7e-85b8-45e3-af7`), so Play cannot distribute them.

So the 12 closed testers, the Google reviewer account and every Play
purchase run against the Production API, database, Firebase project and
RevenueCat Play Store app. The closed test cannot start until Production
works.

## State on 2026-11-24 (read-only checks)

| Piece | State |
| --- | --- |
| Render `postdee-api` (Production) | Suspended by the owner; last Live deploy `dep-d9g4dl58nd3s73enhf60` = `a43ce6aa` (2026-07-22); auto-deploy off |
| Render `postdee-postgres` (Production) | Suspended; `basic_256mb`, 15 GB, PostgreSQL 18, IP allow list empty |
| Code on `main` | `3d4ceb17`; 49 Prisma migrations; Production schema is from July and many migrations behind |
| `render.yaml` | `FIREBASE_AUTH_DELETE_ENABLED=false`, `PUSH_SENDER=mock`, `SOCIAL_PUBLISHER=postpeer`, `CAPTION_PROVIDER=gemini`, `PUBLISH_QUEUE=memory` |
| Firebase `postdee-3c163` | Android app `com.postdee.postdee_mobile` with 3 SHA-1 and 3 SHA-256 fingerprints; the Play App Signing key does not exist yet |
| RevenueCat `proj4685f495` | Play Store app `appeb4bfab255` exists; `play_service_account_credentials_configured: false`; no App Store app |
| Play Console | App "PostDee" is a draft; App content 7 of 11 saved; no build uploaded; closed testing locked |
| `postdee.link` | Attached to Staging only; serves `/privacy`, `/terms`, `/account-deletion` and store pages |
| Mobile version | `pubspec.yaml` `0.1.0+1` |

## Owner decisions before starting

**Decided 2026-11-24** (the owner accepted every recommendation below):

1. Posting stays off on Production for the closed test (`SOCIAL_PUBLISHER=disabled`).
   Changed later the same day, because there is no budget for PostProxy yet.
   The owner will explain this to the testers, who mostly know them. Switch
   to PostProxy when the plan is bought; PostPeer stays unused.
2. A billing-enabled Gemini key.
3. Keep the Production database and migrate it forward.
4. Move `postdee.link` to Production when it goes up.
5. Push stays off (`PUSH_SENDER=mock`) for the closed test.
6. Business stays off.

These choices do not approve any Production action by themselves. Each step
in Phase A still needs its own OK.

Owner tasks that can start now, before Production is up:

- Later, when there is budget: buy the PostProxy plan. The switch then needs
  `POSTPROXY_API_KEY`, the webhook secret from registering the Production
  webhook, and `SOCIAL_PUBLISHER=postproxy` (owner approval).
- Turn on billing for the Gemini key that Production will use, or create a
  new key in a billing-enabled Google Cloud project.
- Create the Google Cloud service account for RevenueCat and invite it in
  Play Console (Users and permissions).
- Collect at least 12 testers' Google account emails (14 or more leaves room
  for drop-outs).

1. **Publisher for Production.** Use PostProxy (the code path Staging runs now;
   it needs a paid plan, API key and webhook secret entered by the owner), or
   PostPeer (Production's current value; about 20 posts a month on the
   current plan). Recommendation: PostProxy if the plan is bought before the
   test starts.
2. **AI caption key.** Production needs a billing-enabled Gemini key. The
   Privacy Policy 1.0 promises a paid tier with no training on member content
   (`docs/LEGAL_REVIEW_QUESTIONS.md`).
3. **Production database.** Keep the July data and migrate it forward
   (recommended, nothing is lost), or start a new empty database.
4. **`postdee.link`.** Move it from Staging to Production when Production goes
   up (recommended, because the store listing already points there).
   Afterwards Staging store links fall back to `/p/<slug>` on the Staging host.
5. **Push notifications.** Turn them on (`PUSH_SENDER=firebase`) or keep them
   off for the closed test.
6. **Business plan** stays off (`BILLING_BUSINESS_ENABLED` unset).

## Phase A: bring Production up

Each step needs the owner's OK; the owner types every secret in the Render
Dashboard. Assistants never print secret values.

1. Resume `postdee-postgres`. Take a logical backup before any migration and
   record where it is kept (the policy allows at most 30 days).
   **Done 2026-11-24:** resumed with the owner's OK. A Render export was made
   at 09:22 Thai time, and Render keeps it for at least 7 days. Details are in
   `docs/PRODUCTION.md`.
2. Compare the Production Dashboard keys (names only) with
   `docs/RENDER_ENVIRONMENT_KEYS.md`, "Production Dashboard Secrets To Confirm
   In Render". Then add or fix:
   - R2: the Production bucket and keys, never the Staging bucket.
   - Firebase: `FIREBASE_SERVICE_ACCOUNT_JSON` for `postdee-3c163`, with the
     Firebase Authentication Admin role, as done for Staging on 2026-11-23.
   - No publisher keys for now (decision 1: posting off). For the later
     PostProxy switch: `POSTPROXY_API_KEY` and `POSTPROXY_WEBHOOK_SECRET`
     (`PUBLIC_API_BASE_URL` is already set).
   - The Gemini key for decision 2.
   - RevenueCat: `REVENUECAT_REST_API_V1_KEY` and `REVENUECAT_WEBHOOK_AUTH_TOKEN`.
   - `ADMIN_OWNER_UIDS`: the owner's UID in the Production Firebase project.
   - `DATABASE_CONNECTION_LIMIT=20`, which is recommended before launch.
   - The admin console, which is needed for the reviewer's Pro trial:
     `ADMIN_CONSOLE_ENABLED`, `TRIAL_ACCESS_ENABLED`, `ADMIN_CONSOLE_ORIGIN`,
     `ADMIN_ENVIRONMENT=PRODUCTION`, and `ADMIN_FIREBASE_WEB_CONFIG` from the
     "PostDee Web" app of `postdee-3c163`.
   - The Blueprint keys still missing on Production. Remove `GROQ_API_KEY`.

   **Checked 2026-11-24** (names only): the list of present, missing and
   to-confirm keys is in `docs/PRODUCTION.md`. The `postdee-production`
   Blueprint last synced about 3 months ago, so `render.yaml` edits reach
   Production only through a manual sync.
3. Update `render.yaml` in a pull request so the Blueprint matches:
   `FIREBASE_AUTH_DELETE_ENABLED=true`, the chosen `SOCIAL_PUBLISHER`, and the
   chosen `PUSH_SENDER`. Keep `[skip render]`; auto-deploy stays off.
   **Done 2026-11-24:** `render.yaml` matches the values set on the service
   (posting off, PostProxy settings ready for the later switch, deletion on,
   admin console, connection limit 20, group cleanup off; push stays `mock`). Secrets are declared `sync: false`. A Blueprint
   sync is no longer harmful, but it is still not needed.
4. Resume `postdee-api` and deploy the exact `origin/main` SHA.
   `preDeployCommand` applies the migrations. Startup must pass the Production
   guards, which refuse mock auth, billing, publisher and storage.
5. Check `/health` and `/ready` (database and queue `ok`, `Cache-Control:
   no-store`). Check that `/posts` without a token answers 401. Read the
   startup log lines for publishing, cleanup and the scheduler, and the proxy
   chain shape.
   **Done 2026-11-24 (steps 4 and 5):**
   - "Resume service" deployed main `497e4225` as `dep-dc2mijcs728c73b1tqsg`.
   - 40 migrations applied.
   - `/health` and `/ready` return ok, and `/posts` without a token returns 401.
   - Publishing starts `disabled`, and there are no error or warn logs.
   - Before that, transcription was switched off (PR #306), so Production needs no ElevenLabs key.
   - Details are in `docs/PRODUCTION.md`.

6. If decision 4 is yes, move `postdee.link`:
   - Detach it from Staging and attach it to Production.
   - Point the Cloudflare CNAMEs at the Production `onrender.com` name.
   - Set `PUBLIC_STORE_LINK_BASE_URL` on Production and remove it from Staging.
   - Recheck `/privacy`, `/terms` and `/account-deletion`.
   - The steps are in `docs/GO_LIVE.md`, "Profile Page Replacement Gate".
7. Record everything in a new Production record, in the style of
   `docs/STAGING.md`.

## Phase B: prove Production with the owner's own account

Run these on the POCO M6 Pro, the real phone. The build is a Production APK
built from the same commit as the AAB.

1. Google sign-in and email sign-in, the age confirmation, and phone OTP. The
   Firebase SMS region policy (Thailand and the other ASEAN countries) needs the
   owner's approval.
2. Upload a clip, write an AI caption, choose a cover, and schedule a post on
   the calendar.
3. Delete a throwaway account end to end: R2 objects, database rows, the
   Firebase identity and the store page.
4. Real posting to each platform the store copy names. This needs the owner's
   separate OK under `postdee-publish-e2e`.

## Phase C: store billing

1. The owner creates a Google Cloud service account, grants it access in Play
   Console (Users and permissions), and uploads its JSON to the RevenueCat
   Play Store app `appeb4bfab255`.
2. After the first AAB is uploaded (Play needs a build with the billing
   permission), create the subscriptions in Play Console:
   - `postdee_starter_monthly` and `postdee_pro_monthly`, plus the yearly ids
     in `docs/PLAY_STORE_LISTING.md` section 9.
   - Prices for Thailand and the other ASEAN countries.
   - No free trial.
3. In RevenueCat, import the products, attach them to `starter` and `pro`, and
   set the webhook to `https://postdee-api.onrender.com/billing/revenuecat/webhooks`
   with the bearer token.
4. Add the owner and the testers as Play license testers, so closed-test
   purchases cost nothing. Test buying, restoring, cancelling and refunding.

## Phase D: release build and closed test

1. Pick the version name (suggestion: `1.0.0`) and a versionCode. Every later
   upload must use a higher versionCode.
2. Run `tool/postdee-production.ps1 -Command build-appbundle` with the
   Production defines (Firebase on, RevenueCat Production Android key,
   Production API). The script obfuscates Dart and keeps the symbol files.
   Record the source SHA and the AAB SHA-256.
3. Upload the AAB to the closed testing track (owner OK) and accept Play App
   Signing. Then add the Play app-signing SHA-1 and SHA-256 to the Firebase
   Android app, or Google sign-in fails on builds installed from Play.
4. In App Bundle Explorer, check:
   - permissions: no `AD_ID` since PR #293
   - target SDK 36
   - 64-bit libraries
   - the Permissions declaration form, if Play shows it
5. Finish App content and the store listing:
   - **Advertising ID:** "not used".
   - **Data safety:** answers in `output/play-store/play-console-answers.md`,
     deletion URL `https://postdee.link/account-deletion`.
   - **App access:**
     1. The owner signs up `postdee.support+playreview@gmail.com` in the
        Production app with a password they choose, and confirms 18+.
     2. An assistant grants a 30-day Pro trial from the admin console (it can
        be extended up to 90 days ahead).
     3. The owner types the password into the form. Assistants never set or
        type it.
     4. RevenueCat promotional entitlements do not work for this: the API
        refuses entitlements without store provenance.
   - **Target audience:** 18+. It opens only after App access is done.
   - **Store listing:** feature graphic 1024×500, at least 2 phone
     screenshots from the real app, short and full description.
   - **Countries:** Thailand and the other ASEAN countries.
6. Send the closed-test release for review. Invite at least 12 testers (an
   email list or a Google Group) and share the opt-in link. Each tester must
   stay opted in for 14 days in a row.
7. On day 14, apply for production access and answer Play's questions about
   the test. Before that, run `postdee-release-check` for a go/no-go report.

## Promises that must be true before testers arrive

From `docs/LEGAL_REVIEW_QUESTIONS.md`:

- Account deletion works on Production (Phase A step 3, Phase B step 3).
- The AI provider is a paid tier with no training on member content
  (decision 2).
- Rights requests to `postdee.support@gmail.com` are answered within 30 days.

## Rough timeline

| Step | Time |
| --- | --- |
| Decisions and Phase A | 1–3 days, depending on when the owner can enter keys |
| Phase B and C | 1–2 days |
| Closed-test review | Up to about a week |
| Closed test | 14 days |
| Production access review | Up to about a week |

Earliest public release: about 3–4 weeks after Phase A starts.

## Not covered here

The App Store (iOS) setup, App Check (PR #279) and the durable queue are
separate work. None of them blocks the Android closed test.
