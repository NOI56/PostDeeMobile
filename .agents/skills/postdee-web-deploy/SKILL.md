---
name: postdee-web-deploy
description: Build the PostDee website from an exact main commit, upload it to the Staging site at staging.postdee.link or, with the owner's approval, the Production site at postdee.app (also app.postdee.link) on Cloudflare Pages, and prove the site serves that build. Use when the owner asks to put a change on a website or to check what a website runs; API deploys use postdee-staging-deploy.
---

# PostDee website deploy (Staging and Production)

## What the site is

The website is the Flutter app built with `flutter build web`; there is no second codebase (`apps/mobile/README.md`, "Website, phase 1"). Since 2026-12-03 the root of each site (`/`) is a plain HTML front page (`apps/mobile/web/site/`, built into `build/web/site/`) and the app runs at `/app/`, both from the one `index.html` (`apps/mobile/README.md`, "Website front page"); old `/#/...` links are sent to `/app/#/...`. Pages serves `index.html` for unknown paths, so do not add a `404.html` or a `/app/` folder. There are two sites, both Cloudflare Pages projects with production branch `main` in the account that holds `postdee.link` and `postdee.app`:

| Site | Pages project | Hosts | Talks to |
| --- | --- | --- | --- |
| Staging | `postdee-web-staging` | `https://staging.postdee.link` (proxied CNAME), `https://postdee-web-staging.pages.dev` | Staging API and Staging Firebase project |
| Production (since 2026-12-01) | `postdee-web` | `https://postdee.app` (main address since 2026-12-02; proxied apex CNAME in the `postdee.app` zone), `https://app.postdee.link` (proxied CNAME), `https://postdee-web.pages.dev` | Production API and Production Firebase project |

`app.postdee.link` was the Staging site until 2026-12-01.

## Authorization

Since 2026-11-30 the owner's standing delivery authorization (`AGENTS.md`, "Standing Delivery Authorization") covers the upload to the Staging site only: a commit on `origin/main` with the CI evidence that `postdee-staging-deploy` requires may be built and uploaded without asking first; report it afterwards. The local web build must succeed first, because CI does not build the web. If the web change needs an API change, deploy the API to Staging first (`postdee-staging-deploy`). A branch build still needs the owner to ask for it, and an owner "wait" overrides this. An upload to the Production site is a Production change: ask the owner first, every time, and upload only an `origin/main` commit. Changing Firebase authorized domains, the R2 CORS rules, DNS, or Cloudflare zone settings always needs the owner's approval for the exact change. Never print secret values or the contents of `staging.local.json` or `production.local.json`.

## Build

1. Work in a clean worktree at an exact `origin/main` commit and record its SHA. A branch build is allowed only when the owner asked for it; record the branch, commit, and the main it contains.
2. Use the workspace Flutter SDK (see `postdee-dev`, "Flutter SDK"). From `apps/mobile`:

   ```powershell
   <root>\.tools\flutter\bin\flutter.bat build web --release --no-pub --dart-define-from-file=<root>/apps/mobile/staging.local.json --dart-define=SENTRY_DSN= --dart-define=POSTDEE_STAGING_BUILD=true
   ```

   `staging.local.json` is gitignored and lives only in the root checkout. `POSTDEE_STAGING_BUILD=true` selects the "PostDee Web Staging" Firebase web app (`lib/core/auth/firebase_web_options.dart`) and shows the STAGING strip; Sentry stays off on the web.

   The Production site uses `--dart-define-from-file=<root>/apps/mobile/production.local.json --dart-define=SENTRY_DSN=` and no `POSTDEE_STAGING_BUILD`, which selects the Production web app "PostDee Web". Before uploading, check that `main.dart.js` names only `postdee-api.onrender.com` and has no `STAGING` text.
3. The upload folder is `build/web` plus a `_headers` file (not in the repo; add it each time) with `X-Robots-Tag: noindex, nofollow`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Frame-Options: DENY`, and `Cache-Control: no-cache`. Flutter web file names carry no version, so without `no-cache` browsers keep an old app.

   The Production `_headers` file has one more rule after that `/*` block, because the owner opened the front page to search engines on 2026-12-22. Leaving it out hides `postdee.app` from Google again:

   ```text
   https://postdee.app/
     ! X-Robots-Tag
   ```

   It opens only `/` on `postdee.app`. `/app/`, `/tokushoho`, unknown paths, `app.postdee.link` and `*.pages.dev` stay hidden. Never add it to the Staging folder. In the real file the first line starts at column 1 and the second is indented by two spaces.
4. `ci.yml` does not build the web. This local build is the only compile check for web-only code (conditional imports, `PostDeeLayout` web branches); a failed build is a blocker, not a deploy problem.

## Upload

```powershell
node <npx cache>\...\wrangler\bin\wrangler.js pages deploy <folder> --project-name <postdee-web-staging | postdee-web> --branch main --commit-hash <sha> --commit-dirty false
```

On Windows run the npx cache copy of `wrangler.js` with `node`; `npx.cmd` breaks on the arguments. Wrangler signs in once per machine with `wrangler login --device --scopes account:read user:read pages:write`, and the owner approves in the Cloudflare dashboard. If Wrangler is not signed in, stop and ask the owner; never sign in with wider scopes. Record the deployment id the command prints.

## Verify

- `main.dart.js` served by both hosts of the site has the same SHA-256 as `build/web/main.dart.js` (download each with `curl.exe` to a scratch folder outside the repository, compare `Get-FileHash -Algorithm SHA256`).
- Responses for `/` and `main.dart.js` carry `cache-control: no-cache` and `x-robots-tag: noindex, nofollow` (`curl.exe -sI`), except `https://postdee.app/`, which must have no `x-robots-tag` at all. Right after an upload some answers still carry the previous headers for a minute or so; repeat the check until it is steady.
- `/` shows the front page (headline, plans, questions) with no console errors and no app files loaded, and `/app/` shows the sign-in page with no console errors: with the STAGING strip on Staging, without it on Production. `/#/calendar` must end at `/app/#/calendar`. A brand-new Pages project can answer 522 for a minute or two after its first upload.
- Say plainly what was not proven: a real-account sign-in on the website is the owner's to do, and so are flows that need it (posting, connecting a channel).

## Traps

- Staging has its own Firebase project. Staging hosts belong in the Staging project only and Production hosts in the Production project only; a Staging host was once added to Production by mistake and reverted (`docs/STAGING.md`, the 2026-11-29 phase 1 website record). Staging authorizes `staging.postdee.link` and `postdee-web-staging.pages.dev`; Production authorizes `postdee.app`, `app.postdee.link`, `postdee-web.pages.dev` and `postdee.link`.
- The Browser Cache TTL of both zones, `postdee.link` and `postdee.app`, must stay "Respect Existing Headers", or browsers keep the old build for hours. A new zone starts at 4 hours: `postdee.app` served `main.dart.js` with `max-age=14400` until it was set on 2026-12-02. Check `cache-control: no-cache` on `/` and `main.dart.js` for every host.
- Each bucket has two R2 CORS rules for the same website origins: `postdee-website-uploads` (`PUT` with header `content-type`, exposes `ETag`) for browser uploads, and `postdee-website-reads` (`GET`, `HEAD`, added 2026-12-10 with the owner's approval) so the website can draw post thumbnails, which load from the bucket through signed links. `postdee-staging` allows `https://staging.postdee.link`, `https://postdee-web-staging.pages.dev` and `http://localhost:5273`; the Production bucket `postdee` allows `https://postdee.app`, `https://app.postdee.link` and `https://postdee-web.pages.dev`. The Cloudflare API call that sets CORS replaces every rule of the bucket, so read the rules first and send all of them back. Without the read rule, post lists on the website show empty thumbnail boxes and the console shows CORS errors for `postdee-thumbnail.jpg`.
- Keep the Production website's app code at the commit the Production API runs. When `main` has app code that needs API work Production does not have yet (2026-12-03: PR #470 chat stickers and pictures), and the owner approves only a change in `apps/mobile/web/`, build from the Production API commit with only `apps/mobile/web/` taken from `main`, after checking that no other commit since then touched that folder and that the assets it names exist there. `main.dart.js` must then equal the hash already served, and the record names both commits (`docs/PRODUCTION.md`, the 2026-12-03 front page record).
- The web build has no FFmpeg and sells no plans (`PostDeeLayout.canBuyPlans` is false on the web); trimming, splitting and buying stay in the phone app. Read `postdee-ui-design` → `references/web.md` before changing web screens.

## Record

For the Staging site, add a newest-first section to `docs/STAGING.md` in the style of the existing website sections (Thai, dated heading): source commit (and branch if not main), Cloudflare Pages deployment id, the `main.dart.js` SHA-256 prefix, the checks above with results, and what was not proven or not touched (API, environment, Production). Commit that note with `[skip render]` in the message. `docs/STAGING.md` is one of the two documents that still start CI (see the path filters at the top of `.github/workflows/ci.yml`), so the record's pull request needs a green run like a code change.

For the Production site, add a newest-first section to `docs/PRODUCTION.md` (Thai, dated) with the owner's approval, the same facts, and the rollback (move the domain back or re-upload the previous deployment). `docs/PRODUCTION.md` alone is documentation, so its pull request needs no CI run.
