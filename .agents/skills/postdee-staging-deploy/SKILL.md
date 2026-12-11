---
name: postdee-staging-deploy
description: Deploy an exact main commit of the PostDee API to the Render Staging service, change Staging environment variables, and prove the deploy is healthy. Use when the owner asks to put a change on Staging or check what Staging runs; Production changes are out of scope.
---

# PostDee Staging deploy

## Services

| Service (Render name) | Blueprint | Branch | Deploys |
| --- | --- | --- | --- |
| `postdee-api-staging` | `render.staging.yaml` | `main` | Manual only (`autoDeployTrigger: "off"`) |
| `postdee-api` (Production) | `render.yaml` | `main` | Manual only since 2026-11-17 (`autoDeployTrigger: "off"`); `[skip render]` on commits to `main` stays as a second guard |

Find services by name with the Render tools (`list_services`, `get_service`) every time; do not reuse a remembered service ID or state. Production is out of scope here (see `postdee-production-release`): never trigger, resume, or change it from this workflow, and keep `[skip render]` on commits to `main`.

The Staging website (Cloudflare Pages, `staging.postdee.link`) is a separate target with its own skill, `postdee-web-deploy`.

Staging has its own database (`postdee-postgres-staging`), R2 bucket, Firebase project, and RevenueCat sandbox. Never point Staging at Production resources or at users' real PostPeer connections.

## Authorization

A Staging deploy changes what testers and the owner's installed Staging app talk to. Under the owner's standing delivery authorization (`AGENTS.md`, "Standing Delivery Authorization"), a commit on `origin/main` may be deployed to Staging without asking first when it has CI evidence; report the deploy afterwards. CI no longer runs on pushes to `main`, so the evidence is the green `ci.yml` run of the pull request that produced the merge commit, plus proof that the merge added nothing but documentation to the tested head: `git diff --name-only <pr-head> <merge>` lists nothing, or only documentation files as defined by the path filters in `.github/workflows/ci.yml`. A documentation-only commit gets no CI run (see the path filters in `.github/workflows/ci.yml`); for such a SHA, use the newest earlier merge commit on `main` that has that evidence and confirm with `git diff --name-only <merge>..<sha>` that every later commit changed documentation only. If the evidence is missing, start `ci.yml` by hand on `main` (`gh workflow run ci.yml --ref main`) and wait for it to pass before deploying. Right before triggering, read `list_deploys` and `origin/main` again, because the other assistant may already be deploying the same commit. An environment-variable change still needs the owner's approval for the exact key and value; never print secret values.

## Deploy

1. Record the intended SHA (`git rev-parse origin/main`) and the currently Live Staging deploy and commit (`list_deploys`), so you can report the change and roll back.
2. Trigger the deploy (`trigger_deploy`) and follow it (`get_deploy`) until it is Live or fails. Staging runs `prisma migrate deploy` at the start of `startCommand` (Production uses `preDeployCommand` instead); a failed migration fails the start, the deploy does not go Live, and the previous instance keeps serving.
3. Confirm the Live deploy's commit equals the intended SHA. A Live deploy of a different commit is a failed delivery.

## Environment variables

- A value set in the Render Dashboard wins over the Blueprint file, and the two are never synced automatically. For example, Staging has run `SOCIAL_PUBLISHER=postproxy` from the dashboard since 2026-11-24 while `render.staging.yaml` still pins `disabled`. Read the live key names and non-secret values with the Render tools; do not trust the file.
- Render's update merges by key, but **replaces a key's whole value**, and it triggers a deploy. For list-valued keys such as `ADMIN_OWNER_UIDS` and `ADMIN_VIEWER_UIDS`, read the current value and append; never overwrite with only the new entry.
- If the service does not see a value the owner says they added, check that it was added to `postdee-api-staging` itself and not to another service or environment group before retrying.
- A failed start after a variable change keeps the old instance serving. Read the deploy logs, revert the change if needed, and report.
- **PostProxy switch** (`SOCIAL_PUBLISHER=postproxy`): every key needs the owner's approval, and the owner enters the secrets (`POSTPROXY_API_KEY`, `POSTPROXY_WEBHOOK_SECRET`) in Render themselves; never type or print them. The service refuses to start unless `POSTPROXY_API_KEY`, `PUBLIC_API_BASE_URL` (this service's public origin) and `PUBLISH_QUEUE=memory` are set and no `POSTPEER_*_ACCOUNT_ID` is; with `NODE_ENV=production` it also needs `POSTPROXY_WEBHOOK_SECRET`. Order and checks are in `docs/superpowers/plans/2026-11-22-postproxy-switch.md` (Delivery step 8) and `docs/RENDER_ENVIRONMENT_KEYS.md`. `SOCIAL_GROUP_CLEANUP` deletes customers' PostProxy groups: keep `off` at the switch, then `dry_run`, and set `on` only with the owner's approval.

## Verify

- `GET https://postdee-api-staging.onrender.com/health` returns 200.
- `GET /ready` returns 200 with database and queue `ok`, and `Cache-Control: no-store`.
- An unauthenticated `GET /posts` returns 401.
- Logs for the deploy window (`list_logs`) show migrations applied and no application errors.
- To explain an AI caption result on Staging, search the app logs for `AI caption trace`: one line per request with tier, outcome, timings and each Gemini call's result and token counts, and since 2026-12-12 `tokenUsage` with the caption's token totals and `estimatedUsd` (format in `API.md`, "Caption trace log"). No line for an attempt means the request never reached the API.
- To explain a failed social account connection on Staging, search the app logs for `Social connection trace`: one line per connect, refresh or disconnect with its outcome (for example `already_linked`, `attempt_expired`, `provider_failed` with PostPeer's status) and no user data (format in `API.md`, "Social connection trace log"). A PostProxy refusal also names the failing step in `providerOperation`; `providerReason: limit_reached` means the PostProxy plan is full (check Billing & Usage at app.postproxy.dev).
- To see whether a rate limit refused requests on Staging, search the app logs for `Rate limit trace`: one line per account or client address per window, written on its first refusal, with the bucket and limit and no user data (format in `API.md`, "Rate Limits"). Render keeps no request logs for this service, so a `429` leaves no other record.
- To check that the trusted hop count still matches the forwarding chain, search the app logs for `Proxy chain shape`: one line per distinct chain shape, without addresses; `resolved` must equal the `cf-connecting-ip` position (both 2 on Render). If they differ, address-keyed rate limits are shared or forgeable, so stop and report (same section of `API.md`).

Health is not feature proof. Publishing, billing, and push still need their own checks (`postdee-publish-e2e`, device tests via `postdee-android-build`).

## Record

Add a newest-first section to `docs/STAGING.md` in its existing style (Thai, dated heading): deploy ID with dashboard link, source SHA, Live time in Thai time and UTC, migrations, the checks above with results, and what was not done (for example no APK distributed, Production untouched). Commit that note with `[skip render]` in the message.
