---
name: postdee-production-release
description: Carry out an owner-approved PostDee release by deploying an exact main commit of the API to the Render Production service, building the signed Android release bundle and sending it to Google Play, verifying each step, and recording it. Use only after the owner approves that exact action in the current task, normally after a postdee-release-check report; it does not change Production settings, prices, or store products.
---

# PostDee Production release

`postdee-release-check` decides readiness; this skill is what happens after the owner says go. It follows the record in `docs/PRODUCTION.md`, and says "not recorded" where that record is silent.

## Approval

Every action here is on the "Still ask the owner first for" list in `AGENTS.md`; the standing delivery authorization covers none of it. Approval is per action and per task: deploying Production, each environment-variable change (exact key and value), a store upload, sending a release for review, and moving a release to another track are separate approvals. An approval from an earlier day or for another action does not carry over. Quote the owner's words in the record. The owner types or pastes every secret themselves; read only key names and non-secret values.

## Order

1. Record the rollback point first: the Production Live deploy ID and its commit.
2. Environment keys that the new code's startup needs go in before the deploy. Startup refuses missing required keys (`docs/RENDER_ENVIRONMENT_KEYS.md`, "How To Check The Live Render Dashboard"), and `render.yaml` notes that `PUSH_SENDER=firebase` or `FIREBASE_AUTH_DELETE_ENABLED=true` without `FIREBASE_SERVICE_ACCOUNT_JSON` crashes it. A value the Live code does not understand must not reach the Live code: on 2026-11-24 `TRANSCRIPTION_PROVIDER=disabled` was saved while the service was suspended, and only a deploy of current `main` could start with it.
3. API before Mobile: installed builds keep calling the API (release-check gate 3).

## Production API deploy

Service `postdee-api`, Blueprint `render.yaml`: `autoDeployTrigger: "off"`, `numInstances: 1` (the in-process scheduler would publish twice with more), `preDeployCommand` runs `prisma migrate deploy`, `healthCheckPath: /health`.

1. Find the service by name with the Render tools (`list_services`, `get_service`) every time. Read whether it is running or suspended and its Live deploy and commit (`list_deploys`).
2. Fix the candidate: `origin/main` SHA with the CI evidence of release-check gate 1. Main-first rule 4 applies.
3. List the migrations between the Live commit and the candidate (`git diff --name-only <live>..<candidate> -- apps/api/prisma/migrations`). A failed migration blocks the deploy. If there are any, ask the owner whether to take a fresh logical export in the database's Recovery page first, as was done before the first Production migrations (2026-11-24; Render keeps it at least 7 days; it was not downloaded because it holds user data).
4. Confirm the required key names exist without printing values. On 2026-11-24 this was done in the owner's Chrome on the Environment page, names only. `scripts/check-render-env.ps1` also prints names only, but needs a Render API key in the terminal and its required list predates `render.yaml` (it skips the `ADMIN_*` keys and `REVENUECAT_REST_API_V1_KEY`); compare with the `sync: false` keys in `render.yaml` and "Production Dashboard Secrets To Confirm In Render" too.
5. Start the deploy. The only Production deploy recorded since auto-deploy was switched off is `service_resumed`: "Resume service" in the Dashboard deployed the tip of `main` (2026-11-24). `trigger_deploy` (used on Staging, see `postdee-staging-deploy`) takes no commit argument, and no record shows it used on Production. With either, start only while `origin/main` is the candidate. Resuming a suspended service is its own owner decision.
6. Follow it with `get_deploy` until Live or failed. The Live commit must equal the candidate; anything else is a failed release.
7. Verify, as the 2026-11-24 record did:
   - logs: the migration summary ("All migrations have been successfully applied."), `Social publishing startup: ...`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, and no error or warn lines;
   - `https://postdee-api.onrender.com/health` 200; `/ready` 200 with `database: ok`, `queue: ok` and `Cache-Control: no-store`;
   - `/posts` and `/publishing/readiness` without a token 401;
   - `/privacy`, `/terms`, `/account-deletion` and `/admin` 200 HTML;
   - the owed `Proxy chain shape` check (release-check gate 2).

### Environment variables on Production

- Recorded ways: Dashboard edit and Save (a suspended service offers only Save and no deploy followed); the Render tool `update_environment_variables`, which saved the value but then answered `400 cannot deploy suspended service` because it deploys after saving. Check the Environment page afterwards.
- On Staging the tool's update triggers a deploy and the Dashboard's "Save only" does not (`postdee-staging-deploy`; `docs/PRODUCTION.md`, 2026-11-24). No change on a running Production service is recorded, nor which commit a tool-triggered deploy would build there, so do not use the tool on running Production unless the owner chooses that with a deploy in mind.
- List-valued keys: read and append, never overwrite (`postdee-staging-deploy`).
- Update `render.yaml` (with `renderConfig.test.ts`, release-check gate 2) and `docs/RENDER_ENVIRONMENT_KEYS.md` in a pull request when a value changes. The `postdee-production` Blueprint syncs only by hand; do not sync it.

### Never part of a release

Each is its own owner decision: resuming or suspending the service or database, the database `ipAllowList`, auto-deploy, a Blueprint sync, dropping `[skip render]`, switching on publishing (`SOCIAL_PUBLISHER`), Business billing (`BILLING_BUSINESS_ENABLED`), App Check enforcement, Firebase Production settings, Play prices, countries and base plans.

## If the deploy goes wrong

- Stop and report with the deploy ID and the log lines. Ask the owner before any rollback action.
- What happens on failure is recorded for Staging only: a failed migration or start does not go Live and the previous instance keeps serving (`postdee-staging-deploy`). No failed Production deploy and no Production rollback have been recorded; check the service state rather than assuming it.
- Migrations only go forward. The previous code must keep working on the migrated schema, which is why `postdee-api-schema-change` requires additive, populated-table-safe migrations.

## Android release to Google Play

Read [Play release](references/play-release.md) before building or uploading: version code, the production build helper and signing files, upload and review in Play Console, tracks, and the checks after review.

## iOS

`build_ios.yml` builds an unsigned IPA when started by hand (release-check gate 7). No App Store upload has been recorded; there is no procedure here for it.

## Record

Add a newest-first dated Thai section to `docs/PRODUCTION.md` in its existing style: the owner's approval in their words, what was done, deploy ID, commits, AAB SHA-256, the checks with results, and what was not done or not touched. `docs/PRODUCTION.md` is documentation under the `ci.yml` path filters, so a change to it alone starts no CI (unlike `docs/STAGING.md`). Deliver it with `postdee-pr-delivery`, keeping `[skip render]` in the commit and merge subjects.
