---
name: postdee-web-deploy
description: Build the PostDee website from an exact main commit, upload it to the Staging site at app.postdee.link on Cloudflare Pages, and prove the site serves that build. Use when the owner asks to put a change on the Staging website or to check what the website runs; there is no Production website, and API deploys use postdee-staging-deploy.
---

# PostDee website deploy (Staging)

## What the site is

The website is the Flutter app built with `flutter build web`; there is no second codebase (`apps/mobile/README.md`, "Website, phase 1"). It exists on Staging only: Cloudflare Pages project `postdee-web-staging` (production branch `main`), served at `https://app.postdee.link` (proxied CNAME) and `https://postdee-web-staging.pages.dev`. It talks to the Staging API and the Staging Firebase project. There is no Production website; creating one, or a Production domain, is a new owner decision and out of scope here.

## Authorization

Since 2026-11-30 the owner's standing delivery authorization (`AGENTS.md`, "Standing Delivery Authorization") covers the upload to the Staging site: a commit on `origin/main` with the CI evidence that `postdee-staging-deploy` requires may be built and uploaded without asking first; report it afterwards. The local web build must succeed first, because CI does not build the web. If the web change needs an API change, deploy the API to Staging first (`postdee-staging-deploy`). A branch build still needs the owner to ask for it, and an owner "wait" overrides this. Changing Firebase authorized domains, the R2 CORS rule, DNS, or Cloudflare zone settings always needs the owner's approval for the exact change. Never print secret values or the contents of `staging.local.json`.

## Build

1. Work in a clean worktree at an exact `origin/main` commit and record its SHA. A branch build is allowed only when the owner asked for it; record the branch, commit, and the main it contains.
2. Use the workspace Flutter SDK (see `postdee-dev`, "Flutter SDK"). From `apps/mobile`:

   ```powershell
   <root>\.tools\flutter\bin\flutter.bat build web --release --no-pub --dart-define-from-file=<root>/apps/mobile/staging.local.json --dart-define=SENTRY_DSN= --dart-define=POSTDEE_STAGING_BUILD=true
   ```

   `staging.local.json` is gitignored and lives only in the root checkout. `POSTDEE_STAGING_BUILD=true` selects the "PostDee Web Staging" Firebase web app (`lib/core/auth/firebase_web_options.dart`) and shows the STAGING strip; Sentry stays off on the web.
3. The upload folder is `build/web` plus a `_headers` file (not in the repo; add it each time) with `X-Robots-Tag: noindex, nofollow`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Frame-Options: DENY`, and `Cache-Control: no-cache`. Flutter web file names carry no version, so without `no-cache` browsers keep an old app.
4. `ci.yml` does not build the web. This local build is the only compile check for web-only code (conditional imports, `PostDeeLayout` web branches); a failed build is a blocker, not a deploy problem.

## Upload

```powershell
node <npx cache>\...\wrangler\bin\wrangler.js pages deploy <folder> --project-name postdee-web-staging --branch main --commit-hash <sha> --commit-dirty false
```

On Windows run the npx cache copy of `wrangler.js` with `node`; `npx.cmd` breaks on the arguments. Wrangler signs in once per machine with `wrangler login --device --scopes account:read user:read pages:write`, and the owner approves in the Cloudflare dashboard. If Wrangler is not signed in, stop and ask the owner; never sign in with wider scopes. Record the deployment id the command prints.

## Verify

- `main.dart.js` served by both hosts has the same SHA-256 as `build/web/main.dart.js` (download each with `curl.exe` to a scratch folder outside the repository, compare `Get-FileHash -Algorithm SHA256`).
- Responses for `/` and `main.dart.js` carry `cache-control: no-cache` and `x-robots-tag: noindex, nofollow` (`curl.exe -sI`).
- The sign-in page renders in a browser with the STAGING strip and no console errors.
- Say plainly what was not proven: a real-account sign-in on the website is the owner's to do, and so are flows that need it (posting, connecting a channel).

## Traps

- Staging has its own Firebase project. Never add the site's domains to the Production Firebase project; it happened once and was reverted (`docs/STAGING.md`, the 2026-11-29 phase 1 website record).
- The `postdee.link` zone's Browser Cache TTL must stay "Respect Existing Headers", or browsers keep the old build for hours.
- The R2 CORS rule for browser uploads (`postdee-website-uploads`) exists only on the Staging bucket `postdee-staging`; the Production bucket has none.
- The web build has no FFmpeg and sells no plans (`PostDeeLayout.canBuyPlans` is false on the web); trimming, splitting and buying stay in the phone app. Read `postdee-ui-design` → `references/web.md` before changing web screens.

## Record

Add a newest-first section to `docs/STAGING.md` in the style of the existing website sections (Thai, dated heading): source commit (and branch if not main), Cloudflare Pages deployment id, the `main.dart.js` SHA-256 prefix, the checks above with results, and what was not proven or not touched (API, environment, Production). Commit that note with `[skip render]` in the message. `docs/STAGING.md` is one of the two documents that still start CI (see the path filters at the top of `.github/workflows/ci.yml`), so the record's pull request needs a green run like a code change.
