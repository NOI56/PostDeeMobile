# Store link browser checks

Automated checks that open every public Store link page design (`/p/<slug>`)
in real browser engines, the way a shopper opens a seller's link. They catch
what the Vitest suite cannot see from the HTML alone: a page that looks broken
in Safari, text that spills sideways on a small phone, a link pushed off the
screen, a font or image the page's security policy blocks, and accessibility
problems found by axe-core.

Added 2026-12-01. The checks run on a developer machine; they are not part of
`ci.yml`, because GitHub Actions minutes are limited for this private
repository.

## What runs

- `apps/api/scripts/store-link-preview.ts` starts the real API in memory (mock
  sign-in, mock storage, no database, no credentials, no real accounts) on
  `http://127.0.0.1:4178`. It publishes one fixture page per design through the
  real `POST /link-in-bio/publish` route: the 7 simple themes, all 160
  templates of `shared/profile-templates.json`, and 9 pages with an uploaded
  logo, cover and background image (one per category). Every fixture owner
  gets a Pro trial, so 3D, Cartoon and Premium designs render as published.
  The fixture content (`browser-checks/storeLinkFixtures.ts`) is a Thai shop
  with a long name, a long unbroken Thai link title, a phone link, a mail link,
  categories and a featured link.
- `apps/api/browser-checks/storeLinkPages.check.ts` opens each page and checks:
  - the page answers 200 in Thai with the store name as its heading;
  - no console error, page error, failed request or 4xx/5xx file (this is how
    a font or image blocked by the page's Content-Security-Policy shows up);
  - every image loads;
  - nothing is wider than the screen;
  - every link is shown, starts and ends on screen, and is at least 44 px tall;
  - in the Android Chrome run only: axe-core rules for WCAG 2.0, 2.1 and 2.2
    levels A and AA.
  - Separately, the page chrome (footer, report link) follows the visitor's
    phone language for `th-TH`, `en-US`, `vi-VN`, `fil-PH` (served as `tl`) and
    `ja-JP`.
- Each check runs in five setups (`browser-checks/playwright.config.ts`):
  Android Chrome (Pixel 7, with axe-core), iPhone Safari engine (iPhone 13;
  the same engine runs inside the TikTok, Instagram and LINE in-app browsers
  on iPhone), Android-size Firefox (360 px), a 320 px small phone, and desktop
  Chrome.

## Run it

From `apps/api`, in PowerShell. On the owner's PC keep the browsers on drive E,
because drive C fills up; elsewhere the default location is fine.

```powershell
cd apps/api
$env:PLAYWRIGHT_BROWSERS_PATH='E:\PostDeeWork\playwright-browsers'
npm.cmd run check:store-link-pages:install
npm.cmd run check:store-link-pages
```

The install step downloads Chromium, Firefox and WebKit once (about 1.3 GB)
and is needed again only after `@playwright/test` is upgraded. The check starts
the preview server by itself (or reuses one already running on port 4178) and
takes a few minutes for all five setups. To run one setup or one design:

```powershell
npm.cmd run check:store-link-pages -- --project=iphone-safari
npm.cmd run check:store-link-pages -- -g "cartoon"
```

Results: the terminal lists each failure with the reason. A browsable report
with screenshots and a step-by-step trace of each failure is written to
`browser-checks/report` (`npx.cmd playwright show-report browser-checks/report`).
Both output folders are ignored by git.

To look at the fixture pages yourself, run `npm.cmd run store-link:preview` and
open `http://127.0.0.1:4178/`, which lists every page.

## Known issues

None today. `knownAxeViolations` in `storeLinkPages.check.ts` can hold a
problem that waits for an owner decision. A listed rule on a listed page is
reported as an annotation instead of a failure; any other rule on that page
still fails. When a listed problem is fixed, the check fails until its entry is
removed, so the list cannot go stale.

First run, 2026-12-01: all pages loaded in every setup; axe-core found colour
contrast below 4.5:1 on six designs. The owner approved darkening them the same
day, and they were fixed in the server and app presets and previews:

| Page | Problem | Fix |
| --- | --- | --- |
| Simple theme `shop` | White link text on the orange button 3.48:1; "featured" label 2.94:1 | Button `#e85d24` → `#c44918` (4.87:1) |
| Simple theme `garden` | White link text on the olive button 3.92:1; "featured" label 3.35:1 | Button `#718852` → `#5f7444` (5.16:1) |
| Simple theme `pastel` | "featured" label 3.93:1 | Label no longer faded to 86% |
| Simple theme `pink` | "featured" label 3.91:1 | Label no longer faded to 86% |
| Simple theme `cards` | Description 4.49:1; "featured" label 3.44:1; "open link" hint 4.46:1 | Description and footer `#796b87` → `#736581`; label `#8053b0` → `#7448a3`; hint `#8b67b5` → `#7c5ba8` |
| Template `minimal-side-lines` | Description 4.29:1 on the grey header band | The ribbon layout's header band steps from a 12% to an 8% tint (4.58:1) |

The "featured" label used to be faded to 86% on every design; it now uses the
link text colour at full strength. The new simple-theme preset colours apply
when a seller picks the design; pages already saved keep the colours stored
with them, and the simple themes have not been offered in the app since
2026-10-26.

Published template colours are frozen (`scripts/generate-profile-templates.test.mjs`)
because saved pages are compared with them, so the template fix is in the
layout instead: the ribbon layout tints its header band with the category
colour at 12% and now steps to 8%, 4% or no band when the seller's name or
description would fall below 4.5:1 on it (a diagonal page gradient is judged
at its midpoint). This applies to saved pages too, and the app preview
follows the same rule. It also lightened `cute-thin-ribbon` (4.37:1 on its
gradient), which axe-core could not judge because text on a gradient is
"needs review".

## When to run

Run it before merging a change to `apps/api/src/modules/linkInBio/` styles or
the renderer, to `shared/profile-templates.json`, to the profile fonts,
decorations or platform logos, or to the public page's security headers, and
after upgrading `@playwright/test` or `@axe-core/playwright`.

## Limits

- Fixture content only. A seller's real text, images and colour choices can
  still produce problems the fixtures do not.
- Text over an uploaded photo cannot be judged by axe-core; it is listed as
  "needs review", not failed.
- The iPhone run uses Playwright's WebKit on Windows, which matches Safari's
  layout engine but is not a real iPhone; Samsung Internet is not covered.
- The checks do not cover the Flutter app or website, the admin console, or
  live Staging/Production pages.
- The styled "store not found" page (added 2026-12-08) is not part of this
  check yet. It was checked once by hand with a scratch Playwright script
  (Chromium, Firefox and WebKit, light and dark, 320 and 412 px, all 7
  languages, axe WCAG 2.2 AA: no problems); adding it to
  `browser-checks/storeLinkPages.check.ts` is a follow-up.
