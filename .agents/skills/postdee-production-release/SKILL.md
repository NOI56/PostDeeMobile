---
name: postdee-production-release
description: Carry out an owner-approved PostDee release by deploying an exact main commit of the API to the Render Production service, building the signed Android release bundle and sending it to Google Play, verifying each step, and recording it. Use only after the owner approves that exact action in the current task, normally after a postdee-release-check report; it does not change Production settings, prices, or store products.
---

# PostDee Production release

`postdee-release-check` decides readiness; this skill is what happens after the owner says go. It follows the record in `docs/PRODUCTION.md`.

Two marks are used. "As on 2026-11-29" (or another date) means done and recorded on that date. "(default, 2026-11-30)" means a safe default the assistant chose after the owner delegated the open questions on 2026-11-30 ("อันไหนที่คิดว่าดีทำให้เลย แต่ต้องเข้าใจก่อนว่าฉันไม่เข้าใจเรื่องโค้ดอะไรเลย"); "not yet exercised" means never run on Production. A default sets how a step is done, never whether it needs approval.

## Approval

Every action here is on the "Still ask the owner first for" list in `AGENTS.md`; the standing delivery authorization covers none of it. Approval is per action and per task: deploying Production, each environment-variable change (exact key and value), a store upload, sending a release for review, and moving a release to another track are separate approvals. An approval from an earlier day or for another action does not carry over. Quote the owner's words in the record. The owner types or pastes every secret themselves; read only key names and non-secret values.

## Asking the owner

(default, 2026-11-30; `AGENTS.md`, "Language and Explanations".) The owner has no coding background. Never ask them to choose between technical mechanisms (which tool, which button, which flag): pick the mechanism from this skill and name it in the record. Ask one plain Thai question per decision, answerable with yes or no, that says what will happen, what testers or customers will notice, what could go wrong, how it would be undone, and what you recommend.

## Order

1. Record the rollback point first: the Production Live deploy ID and its commit.
2. Environment keys that the new code's startup needs go in before the deploy. Startup refuses missing required keys (`docs/RENDER_ENVIRONMENT_KEYS.md`, "How To Check The Live Render Dashboard"), and `render.yaml` notes that `PUSH_SENDER=firebase` or `FIREBASE_AUTH_DELETE_ENABLED=true` without `FIREBASE_SERVICE_ACCOUNT_JSON` crashes it. A value the Live code does not understand must not reach the Live code: on 2026-11-24 `TRANSCRIPTION_PROVIDER=disabled` was saved while the service was suspended, and only a deploy of current `main` could start with it.
3. API before Mobile: installed builds keep calling the API (release-check gate 3).

## Production API deploy

Service `postdee-api`, Blueprint `render.yaml`: `autoDeployTrigger: "off"`, `numInstances: 1` (the in-process scheduler would publish twice with more), `preDeployCommand` runs `prisma migrate deploy`, `healthCheckPath: /health`.

1. Find the service by name with the Render tools (`list_services`, `get_service`) every time. Read whether it is running or suspended and its Live deploy and commit (`list_deploys`).
2. Fix the candidate: `origin/main` SHA with the CI evidence of release-check gate 1. Main-first rule 4 applies.
3. List the migrations between the Live commit and the candidate (`git diff --name-only <live>..<candidate> -- apps/api/prisma/migrations`); a failed migration blocks the deploy. Database export (default, 2026-11-30): decide by the kind of migration and say so in the approval question; never ask the owner to judge it. Additive only (new tables, nullable or defaulted columns, new indexes): no export, as on 2026-11-29. Anything that rewrites, backfills, renames, retypes or drops existing data: first a fresh logical export on the database's Recovery page, as before the first migrations on 2026-11-24 (Render keeps it at least 7 days); do not download it, it holds user data.
4. Keys. As on 2026-11-29, check that the candidate needs no new key (`git diff <live>..<candidate> -- apps/api/src/config/env.ts render.yaml docs/RENDER_ENVIRONMENT_KEYS.md`); that day's new keys mattered only with `APP_CHECK_MODE` or `TIKTOK_PUBLISHER=direct`, which Production does not set. Confirm the required key names exist without printing values, as on 2026-11-24 in the owner's Chrome (Environment page, names only), against the `sync: false` keys in `render.yaml` and "Production Dashboard Secrets To Confirm In Render". `scripts/check-render-env.ps1` has a stale required-key list and is not relied on (default, 2026-11-30; fixing it is a later code pull request).
5. Start the deploy. As on 2026-11-29: confirm with `git ls-remote origin refs/heads/main` that the tip of `main` is the approved candidate, then `trigger_deploy` (no commit argument; it deploys the tip). If `main` has moved past it (default, 2026-11-30): do not use `trigger_deploy`; deploy the approved commit with the Dashboard's Manual Deploy, "Deploy a specific commit", in the owner's Chrome with their approval (used on Staging on 2026-11-13, `docs/STAGING.md`; not yet exercised on Production), or give the newer tip its own evidence and approval. A Dashboard specific-commit deploy switched Staging's auto-deploy off (`docs/STAGING.md`, 2026-10-06); confirm Production's stays off. Resuming a suspended service is its own owner decision (2026-11-24: "Resume service" deployed the tip, `service_resumed`).
6. Follow it with `get_deploy` until Live or failed. The Live commit must equal the candidate; anything else is a failed release.
7. Verify, as the 2026-11-24 and 2026-11-29 records did:
   - logs: the migration summary when there were migrations ("All migrations have been successfully applied."), `Social publishing startup: ...`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, and no error or warn lines;
   - `https://postdee-api.onrender.com/health` 200; `/ready` 200 with `database: ok`, `queue: ok` and `Cache-Control: no-store`;
   - `/posts` and `/publishing/readiness` without a token 401; the retired `/ai-edits/prepare` 410 (added 2026-11-29);
   - `/privacy`, `/terms`, `/account-deletion` and `/admin` 200 HTML;
   - `Proxy chain shape` in the logs: `resolved` must equal the `cf-connecting-ip` position, as measured on 2026-11-29; otherwise address-keyed rate limits are shared or forgeable, so stop and report (release-check gate 2; `API.md`, "Rate Limits").

### Environment variables on Production

- Default (2026-11-30; not yet exercised on running Production): edit the value in the Render Dashboard with "Save only" in the owner's Chrome, then start a deliberate deploy through step 5, so the commit that restarts is known. No change on running Production is recorded; the 2026-11-29 deploy made none.
- The Render tool `update_environment_variables` deploys right after saving: use it only when the Live commit already equals the tip of `main` and the owner approved the change together with the restart. On the suspended service (2026-11-24) it saved, then answered `400 cannot deploy suspended service`; there the Dashboard offers only Save. Check the Environment page afterwards.
- List-valued keys: read and append, never overwrite (`postdee-staging-deploy`).
- Update `render.yaml` (with `renderConfig.test.ts`, release-check gate 2) and `docs/RENDER_ENVIRONMENT_KEYS.md` in a pull request when a value changes. The `postdee-production` Blueprint syncs only by hand; do not sync it.

### Never part of a release

Each is its own owner decision: resuming or suspending the service or database, the database `ipAllowList`, auto-deploy, a Blueprint sync, dropping `[skip render]`, switching on publishing (`SOCIAL_PUBLISHER`), Business billing (`BILLING_BUSINESS_ENABLED`), App Check enforcement, Firebase Production settings, Play prices, countries and base plans.

## If the deploy goes wrong

- Stop and report with the deploy ID and the log lines; ask the owner one plain question (roll back or fix forward, with your recommendation) before any rollback action.
- Default (2026-11-30, not yet exercised): roll back when testers or customers are blocked, fix forward for a minor fault. A rollback does not undo migrations. No Production rollback has been performed.
- Deciding, rolling back and verifying: [Rollback](references/rollback.md).

## Android release to Google Play

Read [Play release](references/play-release.md) before building or uploading.

## iOS

`build_ios.yml` builds an unsigned IPA when started by hand (release-check gate 7). No iOS store release is planned or recorded; it starts only when the owner starts it, and until then there is nothing to do here.

## Record

Add a newest-first dated Thai section to `docs/PRODUCTION.md` in its existing style: the owner's approval in their words, what was done and with which mechanism, deploy ID, commits, AAB SHA-256, the checks with results, and what was not done or not touched. `docs/PRODUCTION.md` is documentation under the `ci.yml` path filters, so a change to it alone starts no CI (unlike `docs/STAGING.md`). Deliver it with `postdee-pr-delivery`, keeping `[skip render]` in the commit and merge subjects.
