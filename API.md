# API.md

This file is the current API contract. Dated change records are kept, newest
first, in [docs/history/API-history.md](docs/history/API-history.md); add new
ones there, not here, and update the endpoint sections below in place. The
"Retired Features" table in [AGENTS.md](AGENTS.md) wins over anything in
either file. Keep contracts country-neutral: ISO-8601 timestamps stored in UTC
and provider-neutral plan ids (`BASIC`, `STARTER`, `PRO`, `BUSINESS`), and no
Thailand-only fields or formats.

## Base URL

Local default:

```text
http://localhost:4000
```

Backend path:

```text
apps/api
```

## Profile Links (2026-10-05)

Profile links replace AI video editing in the active mobile product. Since
2026-10-24 the AI editing routes documented later answer `410
AI_EDITING_RETIRED`; their code and the `AI_EDITING_ENABLED` rollback switch
were deleted 2026-11-29. They are not package benefits.
One profile page per authenticated account is available on every package.
Production persistence follows `POST_STORE=prisma` and requires the new
LinkInBioProfile migration; memory mode is development-only scaffolding.

| Route | Authentication | Behavior |
| --- | --- | --- |
| `GET /link-in-bio` | Required | Return only the current account's profile, or `profile: null` |
| `POST /link-in-bio/publish` | Required | Atomically create/update and publish the current account's page |
| `DELETE /link-in-bio/publish` | Required | Hide the page while retaining its saved links and reserved slug |
| `GET /p/:slug` | Public | Serve responsive HTML only for a published page; missing/hidden pages return 404 |
| `GET /:slug` on the short-link host only | Public | With `PUBLIC_STORE_LINK_BASE_URL` set, the same page as `/p/:slug`; see Short store links |
| `POST /link-in-bio/images` | Required | Validate/store a draft PNG and return its owned storage key |
| `PUT /link-in-bio/draft-images` | Required | Protect up to three owned image keys used by a device-local draft from pruning (see Profile images) |
| `GET /link-in-bio/image?key=...` | Required | Preview an image belonging to the current account |
| `GET /p/:slug/images/:slot` | Public | Serve only the current published logo, cover, or background image |
| `GET /profile-fonts/:file` | Public | Serve a whitelisted bundled font |
| `GET /profile-platforms/:file` | Public | Serve one of 100 allowlisted bundled platform PNGs |
| `GET /profile-decorations/:file` | Public | Serve one allowlisted bundled decorative PNG: eight shared decorations plus one per 3D, Cartoon and Premium template (60) |

Publish body:

```json
{
  "storeName": "ร้านตัวอย่าง",
  "slug": "example-shop",
  "links": [{ "id": "shop", "title": "เลือกซื้อสินค้า", "url": "https://example.com/shop" }]
}
```

`storeName` and each link title are trimmed, 1–80 characters. The slug is
trimmed/lowercased ASCII, 3–40 characters, using letters/numbers and internal
hyphens. The structural publish input accepts 1–50 links, each with a unique
nonempty id up to 80 characters. Destinations are up to 2048 characters:
absolute HTTP(S) without
embedded credentials, a safe plain `mailto:` address, or a safe `tel:` number.
`mailto:` accepts one ASCII email address, without query, fragment, percent
encoding or multiple recipients; malformed address/domain syntax is rejected.
The address is at most 254 characters. Its local part is 1–64 letters, digits,
periods, underscores, pluses or hyphens, without leading/trailing/consecutive
periods; domain labels are 1–63 letters/digits with internal hyphens, and a
2–63-letter final suffix is required.
`tel:` accepts only an optional leading `+` and 7–15 digits; spaces, separators,
extensions, percent encoding and dial-control characters are rejected. Empty
contacts and other schemes, including javascript/data/file/sms, are rejected
before changing the published snapshot. The server does not fetch linked sites.
The mobile destination field normalizes a plain email address or a phone number
to `mailto:` or `tel:` before saving/publishing; the API itself accepts the
explicit schemes, not raw email/telephone strings. Only enabled custom links
are sent by the app. HTTP(S) opens with
noopener/noreferrer; email/phone links invoke the visitor's installed handler
without opening a new browser tab.

Shop-link plan limits (2026-10-26, API on Staging at `f4f39922`): every new
`POST /link-in-bio/publish`, including an update of an existing page, is limited
to Basic/free 2, Starter 7, Pro 20, or Business 50 links. The request array is the enabled
subset selected by Mobile; the API does not count disabled local draft links.
The server resolves the authenticated owner's current effective plan through
the existing paid/trial rules, including active valid trials. Expired paid
access falls back to Basic unless another valid entitlement applies. Requests
within the 20-link structural ceiling but above the plan limit return HTTP 403
with the standard error `code: LINK_IN_BIO_LINK_LIMIT_EXCEEDED`, before changing
the published snapshot. The error envelope includes top-level `plan`
(`BASIC|STARTER|PRO|BUSINESS`), numeric `maxProfileLinks`, and numeric `requestedLinks`
for the enabled payload count. If the server cannot verify the owner's
entitlement, publish returns HTTP 503 with
`code: LINK_IN_BIO_ENTITLEMENTS_UNAVAILABLE` and leaves the previous snapshot
unchanged. Production does not accept a client/header plan override.

A downgrade does not trim, hide or rewrite an already published page. Its next
explicit publish/update must use an enabled subset within the new limit.
Existing local drafts retain their links, including disabled links, for
view/edit/reorder/delete/disable. New additions count all stored links and are
blocked while that total is at or above the current 2/7/20/50 limit. The hard
storage/input ceiling is 50, the Business limit; this does not migrate or delete
stored content. Deploy this API enforcement before the corresponding Mobile
build. Older Mobile receives the 403 safely; updated Mobile can map a missing
`maxProfileLinks` field from an older API only after a successful fresh
subscription read. This change adds no endpoint, schema migration,
dependency or provider. Exact deployment, checks and live-auth acceptance limits
are recorded in the
[implementation and compatibility plan](docs/superpowers/plans/2026-10-26-shop-link-plan-limits.md).

Success uses `{ "status": "ok", "profile": ... }`. Profile contains
`storeName`, `slug`, `links`, `isPublished`, nullable `publishedAt`, `updatedAt`,
and `publicPath` (`/p/<slug>` only when published, otherwise null). When
`PUBLIC_STORE_LINK_BASE_URL` is set it also contains `publicUrl` (below). It does
not include the owner's email or tokens. The client resolves `publicPath` against
its configured API origin. A changed slug makes the old URL unavailable.

#### Public legal pages

`GET`/`HEAD /privacy` and `/terms` serve the published Thai Privacy Policy and
Terms of Service as HTML without sign-in; `/privacy/en` and `/terms/en` serve
the English translations (the Thai version prevails). An optional trailing
slash is allowed. Responses carry `Cache-Control: public, max-age=300` and the
same nonce-only, script-free Content Security Policy as `/account-deletion`.
The pages also answer on the short-link host (for example
`https://postdee.link/privacy`, the address given to the stores); `privacy` and
`terms` are reserved store names, so no store page can take those paths.
Each page has a small header whose "PostDee" name links to
`https://postdee.app/`, and a "back to the PostDee home page" link under the
document (2026-12-08).

The HTML is generated from `docs/PRIVACY_POLICY*.md` and
`docs/TERMS_OF_SERVICE*.md` into
`apps/api/src/modules/legal/legalDocuments.generated.ts` by
`npm run legal:generate`. Generation refuses raw HTML, a remaining `TODO` or
`PLACEHOLDER`, and links other than `https:`, `mailto:` or the four documents.
A test fails while the generated file and the Markdown disagree.

#### Short store links

On the configured short-link host, `GET /` and `HEAD /` answer a permanent
redirect (`301`) to the PostDee website, `https://postdee.app/`, with
`Cache-Control: public, max-age=3600` (2026-12-08; it used to serve an older
Thai-only page). The address is a constant in
`apps/api/src/modules/legal/officialWebsite.ts`, not a setting. Store pages,
the legal pages and `/account-deletion` keep answering on that host. The API
host keeps its existing root behavior. No database migration or mobile build is
needed.

`PUBLIC_STORE_LINK_BASE_URL` (optional, off by default) names the origin of the
short links members paste into their social bios, for example
`https://postdee.link`. Startup fails unless it is a bare `https` origin with a
domain name: no path, port, query, fragment, credentials or IP address. The
domain must be attached to the same API service, because the short-link host
is answered by the same process.

- Responses of `GET /link-in-bio`, `POST /link-in-bio/publish` and
  `DELETE /link-in-bio/publish` add `publicUrl`: `<origin>/<slug>` (for example
  `https://postdee.link/mina-shop`) when published, otherwise `null`.
  `publicPath` keeps its exact `/p/<slug>` value, because installed app builds
  accept only that and keep showing the API-host link. When the setting is
  unset, `publicUrl` is absent and every response is unchanged.
- Requests whose `Host` header names that domain are routed separately:
  `GET`/`HEAD /<slug>` (an optional trailing slash and any query string, such as
  tracking parameters added by social apps, are allowed) serves the same page,
  headers and 404 as `/p/<slug>`. `/p/<slug>`, `/p/<slug>/images/<slot>`,
  `/profile-fonts/*`, `/profile-decorations/*`, `/profile-platforms/*`,
  `/health`, the legal pages (`/privacy`, `/terms` and their `/en` versions,
  see Public legal pages) and the account deletion request page
  (`/account-deletion`, with an optional trailing slash) pass through unchanged. Every other path and method answers an empty
  `404` there, so API routes and the admin console never appear under the short
  name and a store name can never shadow one of them. This is routing, not access
  control: every route stays reachable on the API host as before.
- `health` and `account-deletion` join the reserved store names (see the slug
  conflicts below), because `/health` and `/account-deletion` keep answering on
  the short-link host. Existing holders keep them.
- Mobile shows `publicUrl` only when it is exactly `https://<trusted host>/<slug>`,
  `https://<trusted host>/p/<slug>` or the API-host `/p/<slug>` URL. The trusted
  host is the build define `PUBLIC_STORE_LINK_HOST` (default `postdee.link`).
  Any other value is ignored and the verified API-host link is shown instead.
  The existing `publicPath` checks still reject the whole response.
- Deploy order: API first, then set the variable once the domain serves the
  API over HTTPS, then ship Mobile. Old and new builds work in any order,
  because old builds ignore `publicUrl`.

Since 2026-12-08 (pre-launch audit B18):
- A slug with capitals (`/p/MinaShop`, or `/MinaShop` on the short-link host)
  answers `301` to the lowercase address when that store exists, keeping the
  path shape and the query string, with `Cache-Control: no-store`.
- A missing or unpublished page is a styled `text/html` 404 (it was
  `text/plain`) in the visitor's language, with a link to
  `https://postdee.app/`, `noindex`, `no-store`, `Vary: Accept-Language` and
  the store pages' nonce-only CSP. On the short-link host a single name that
  can never be a store (`/ab`, `/my--shop`) gets the same page; file names
  and deeper paths keep the empty 404.
- Published pages carry link-preview tags: `description`, `og:type`,
  `og:site_name`, `og:title` (the store name), `og:description` (the
  seller's description, else the localized default) and the matching
  `twitter:*` tags. Only when `PUBLIC_STORE_LINK_BASE_URL` is set they also
  carry `og:url` and `<link rel="canonical">` (`<origin>/<slug>`), and
  `og:image` / `twitter:image` pointing at the page's own public
  `/p/<slug>/images/cover` (else `logo`) when the page shows that picture;
  never a storage key.

Public `GET /p/:slug` and its missing/unpublished-page 404 negotiate only the
page chrome through `Accept-Language`: `th`, `en`, `vi`, `tl`, `ja`, `es` and `pt`
(including regional forms such as `es-MX` and `pt-BR`, and the `fil` alias for
`tl`). A `*` wildcard still falls back only to the earlier four. Quality/header order and existing wildcard
exclusions are preserved; unsupported or absent preferences fall back to English.
Quality parameters accept optional spaces/tabs and case-insensitive `q` names:
`vi; q=0.2, en; q=0.9` selects English, just like the compact header without spaces.
The HTML `lang`, default description, footer, link action and image labels follow
the visitor's language. Owner-written names, descriptions and link labels remain
unchanged. Responses retain `Vary: Accept-Language`, `Cache-Control: no-store`
and the existing CSP/nonce. No profile data is rewritten.

Since 2026-11-16 every page footer also has a localized "Report inappropriate
content" `mailto:` link to the support address, with the slug in the subject
(App Store guideline 1.2). Its style rule resets every inherited link property
and is the last rule in the page, so no theme can turn it into a button.
Owners take a reported page offline with `POST /admin/api/store-pages/unpublish`.
Since 2026-12-08 the footer's "Create your Store link with PostDee" line is a
link to `https://postdee.app/` that opens in a new tab (`rel="noopener"`), with
the same style reset as the report link.

Slug conflicts return HTTP 409 with `LINK_IN_BIO_SLUG_TAKEN`. Since 2026-10-24
the same response also covers:
- A slug another owner released less than 30 days ago, by renaming or deleting
  their account. The previous owner may take back a slug they renamed away
  from; after account deletion nobody may claim it until the 30 days end. Each
  owner keeps at most their 3 most recent released slugs reserved.
- A reserved name for a new claim: `admin`, `support`, `help`, `api`,
  `health`, `official`, `www` and similar, or any slug containing `postdee`. An owner who
  already holds such a slug may keep republishing it.

Since 2026-12-23 a publish may name the copy of the page it was made from, so
a phone that still holds an older copy cannot overwrite a page published from
the website (or the other way round). The optional `expectedUpdatedAt` is the
`updatedAt` of that copy (RFC 3339), or `null` when the device saw no page.
When the stored page has another `updatedAt` by then, because it was published
or hidden elsewhere, the answer is `409 LINK_IN_BIO_CHANGED_ELSEWHERE` and
nothing changes; the client reloads the page and lets the seller choose. A
request that repeats exactly what the stored page already shows is not a
conflict: it answers `200` with that page and writes nothing, so sending a
publish again after its answer was lost works. The check and the write are one
transaction, so of two devices publishing different content from the same copy
(or both making the first page) only one succeeds. A value that is not `null` or a full time is
`400 LINK_IN_BIO_INVALID_INPUT`. A request without the field, as every app
before 2026-12-23 sends, publishes as before. Deploy the API first: an older
API ignores the field.

Unpublishing still keeps the slug held by its owner. Invalid payloads
return 400. An unavailable durable repository returns 503 with
`LINK_IN_BIO_UNAVAILABLE`; it never silently falls back to in-memory publication.
Owner/public responses disable caching. Unpublishing or deleting an account
makes its public page unavailable. Mobile request timeouts do not prove a
publication was canceled: the app preserves the local draft and reloads server
state before subsequent publication actions.

### Customization (all packages)

Each link optionally adds `category` (0–60 characters), `icon`
(`auto|link|website|email|phone` or one of the 100 brand IDs in
`shared/profile-platforms.json`), `font`,
`textColor` and `buttonColor`. The array remains the display order; only enabled
links are published. Optional per-link styles override the corresponding page
style. Fonts are `anuphan|prompt|system`; colors are exact `#RRGGBB` values.

Publish optionally includes an `appearance` object; profile responses return
its normalized version. Omission of the entire appearance object retains previous settings.
Null/absent appearance on old rows maps to the original theme. A partial
appearance request starts from the specified preset; the current mobile client
sends the complete object:

```json
{
  "version": 1,
  "themeId": "minimal",
  "description": "สินค้าพร้อมส่ง ติดต่อได้ทุกวัน",
  "logoKey": null,
  "coverKey": null,
  "background": {
    "mode": "solid", "color": "#fff8ef", "gradientColor": "#f4e3c7",
    "imageKey": null, "overlay": 30
  },
  "surfaceColor": "#ffffff",
  "buttonColor": "#305d36",
  "buttonRadius": "rounded",
  "nameStyle": { "color": "#253529", "font": "anuphan" },
  "descriptionStyle": { "color": "#687065", "font": "anuphan" },
  "categoryStyle": { "color": "#537844", "font": "anuphan" },
  "buttonStyle": { "color": "#ffffff", "font": "anuphan" },
  "brandStyle": { "color": "#687065", "font": "anuphan" },
  "featuredLinkId": null,
  "featuredLabel": "โปรวันนี้",
  "effects": {
    "background": false, "entrance": false, "featured": false,
    "stickers": "none"
  }
}
```

Themes: `minimal|shop|pastel|dark|pink|garden|cards`; backgrounds: `solid|gradient|image`; overlay:
integer 0–80 percent black; button shape: `rounded|pill|square`. Description is
0–280 characters, featured label 0–40. A non-null featured ID must name an enabled
link in the publish request. Images are registered owned keys, never URLs.
Unknown/other-owner/missing image references fail with HTTP 400 before publication.
Malformed appearance returns 400 `LINK_IN_BIO_INVALID_INPUT`.

Optional version-1 `effects` accepts only boolean `background`, `entrance`, and
`featured`, and `stickers: none|hearts|flowers|sparkles`. Invalid types/null
objects/unsupported values fail before publication. Partial appearance requests
start from the selected preset. Earlier presets default all effects off; pink
and cards enable background/entrance with hearts/sparkles, garden enables
entrance/flowers. Featured movement defaults off. Normalized responses include
all four fields. Omission of the entire appearance retains the saved snapshot,
including effects, for legacy-client publication. Public motion uses CSS under
the nonce CSP with `prefers-reduced-motion`; no script
or third-party media fetch is introduced. Deploy API before Mobile. No schema
migration is needed; old mobile clients must update to understand new theme IDs.

The template-category revision adds optional nullable `appearance.templateId`
to version 1. Within a supplied appearance object, omitted/null `templateId`
selects the legacy theme; a non-null ID must exist in
the shared template catalog (see "Template catalog releases and premium
themes" below). Omitted
`themeId` defaults to that template's legacy base; an explicitly mismatched
theme/unknown ID fails with HTTP 400 before writing. Layout fields are trusted
catalog values, not client-supplied CSS. All existing appearance overrides and
owned images remain supported. Omitting the entire appearance atomically
retains the saved template and customization. Public/native pause controls are
removed; owner effects controls and OS reduced motion remain. No migration is
required. Deploy this API/catalog revision before distributing the new Mobile
build. The earlier seven-theme API can accept the legacy base theme but silently
discard `templateId`, losing the selected layout. An older mobile client that
reads a new template and sends a complete appearance without `templateId` can
also clear that selection on the new API. Only omission of the entire appearance
preserves it; update clients before editing new-template profiles and avoid an
API rollback after they are used. See
`docs/superpowers/plans/2026-10-07-profile-template-categories.md`.

Mobile picker visibility (2026-10-26 candidate) is limited to the twenty
minimal (`เรียบง่าย`) templates. The other category controls and legacy-theme
chooser are hidden in Mobile; the API still accepts all 100 known template IDs
and seven legacy theme IDs under the same validation and appearance-version
rules. Existing saved appearances and drafts are not automatically converted.
This presentation change adds no endpoint, schema, migration or configuration.

Staging deploy `dep-db302kqd0e5s73elbv9g` became Live on 2026-10-07 at
15:24:38 GMT+7 using `8d96ea66d8086c66bf800920871ac5d71c65b209`, with no pending
database migrations. This resolves the prior theme-contract mismatch: the
previous deployed code rejected `pink|garden|cards` with the generic 400 input
message. Existing failed-request messages in an open app clear on a new attempt;
deployment does not automatically publish a user's private draft.

The subsequent 100-template revision became Live at 16:18:19 GMT+7 on
2026-10-07: deploy `dep-db30rph42hec7386vvrg`, source
`fc087c4119cd46503c569879e61cddf99e402fb2`. Exact-commit CI passed and the
running Staging service normalized/rendered all 100 templates in five groups
of twenty, with no pause markup. This read-only check did not publish a test
page or change customer data. Startup reported fourteen migrations and no
pending migrations; public Staging browser/image checks remain unverified.

### Template catalog releases and premium themes

The shared catalog `shared/profile-templates.json` is version 5: 160
templates, twenty in each of eight categories. The classic categories
`minimal`, `cute`, `nature`, `luxury` and `creative` are release 1. The
`dimensional` (3D) category's first ten templates are release 2 and its other
ten carry `"since": 3`; `cartoon` carries `"since": 4` and `premium`
`"since": 5`.

Authenticated `GET /link-in-bio`, `POST /link-in-bio/publish` and
`DELETE /link-in-bio/publish` read `X-PostDee-Profile-Catalog`. Only an exact
release number from `2` to `5` counts; a missing, malformed or other value
means release 1. A saved template from a later release than the client's is
returned with `appearance.templateId: null` and the same editable appearance;
storage and `/p/:slug` keep the real design. `/link-in-bio` responses are
`no-store` and vary on this header. When such a client publishes a `minimal`
appearance with `templateId: null` while the saved template is one it cannot
see, an exact replay of the fallback it was served keeps the stored styling,
and any other appearance returns `409 LINK_IN_BIO_APPEARANCE_CONFLICT` without
writing. Template IDs the client knows and legacy theme IDs remain explicit
replacements.

Only the `minimal` category is free: a template from any other category,
including an unknown one, or a legacy `themeId` other than `minimal` needs an
effective Starter, Pro or Business plan, from a purchase or an active admin
trial. Development plan headers and purchased credits never count.
`GET /billing/subscription` reports this as
`subscription.canUsePremiumProfileThemes`. On `POST /link-in-bio/publish`:

- A new or changed premium style without membership returns
  `403 LINK_IN_BIO_PREMIUM_THEME_REQUIRED`, or
  `503 LINK_IN_BIO_ENTITLEMENTS_UNAVAILABLE` when membership cannot be read.
- An omitted appearance, or an edit that changes only content (description,
  logo, cover, featured link or label, background image), keeps an existing
  premium style. If the stored style changed meanwhile, the write returns
  `409 LINK_IN_BIO_APPEARANCE_CONFLICT`.

Public `/p/:slug` checks the page owner's membership, never the visitor's.
Without it, or when the lookup fails, the page renders a Simple appearance that
keeps the owner's text, links and images; nothing is written to storage, so the
design returns when membership does.

### Composition revision — 2026-10-07 (corrected Staging delivery)

The user accepted all fifteen A1–E3 short-page directions and their expansion
to one hundred choices. The authored catalog now assigns each category twenty
distinct allowlisted `layout.composition` values instead of the previous
five-header/four-link-treatment combinations. Composition is internal catalog
metadata, not a new publish-request field, CSS input or schema column. Existing
published template IDs are retained. The `appearance.version: 1`,
`templateId`, legacy-theme fallback and mismatch-rejection contracts above
remain unchanged. Public HTML, generated Mobile definitions, chooser thumbnails
and draft previews resolve the same catalog.

The new read-only public `GET /profile-decorations/:file` is limited to the
eight bundled PNG filenames in `apps/api/assets/profile-decorations`. Allowed
filenames are `botanical-frame.png`, `forest.png`, `meadow.png`, `paper.png`,
`letter-frame.png`, `collage-tape.png`, `gold-seal.png` and `tag-cord.png`.
Successful responses use `Content-Type: image/png`,
`Cache-Control: public, max-age=86400` and
`X-Content-Type-Options: nosniff`; unknown filenames return 404. It serves no
arbitrary path, remote URL, user upload or Pinterest image. Matching decoration
bytes are bundled in `apps/mobile/assets/images/profile_decorations`; text,
platform marks, links and page structure remain real HTML/native elements.
The existing self-only image CSP and private ownership checks for uploaded
profile images remain separate from these public built-in decorations.

There is no new database migration, credential, external provider or dependency,
and the hundred existing brand-logo files are unchanged. These are short link
pages using the existing content fields, not multi-section store websites.
Ship the revised API renderer and its bundled assets before the matching Mobile
build. Local QA passes: 1,555 API tests (104 files), 179 focused renderer/routes
tests, API build and schema/helper checks, plus the actual hundred-page 320px
browser matrix. Asset tests verify PNG headers, byte parity and filename/path
rejections. Pre-integration native tests/analysis and the local Staging APK
build also passed; that APK is not the combined release artifact. The prior
`fc087c4` CI/deploy receipt does not verify these new compositions or asset
responses. Initial integrated source `9c7fa74` passed exact-source CI `37623591224`
(1,555 API / 1,556 Flutter tests) and became Live on Staging deployment
`dep-db342ek9v7es73astung`. Read-only fixtures against compiled modules in that
instance verify all 100 templates, retained IDs, five groups of twenty distinct
compositions, eight bundled PNGs, seven legacy themes, omitted-appearance
preservation and safe route headers. Header checks use synthetic responses;
public browser/proxy and owned-image checks remain unverified under the existing
browser restriction. No live user profile is modified by these fixtures.
Manual APK CI `37627939566` also passed and built the same `9c7fa74` Mobile
source. After local re-signing, its verified APK is installed on emulator-5556
with account/draft/Flutter preferences unchanged. Native QA passes all fifteen
base previews but exposes cropped shop logos in tall frames. The follow-up
composition CSS fits uploaded `img.logo` with centered `contain` across all
100 templates; cover/background-photo cropping, initials, legacy themes and
frame geometry remain unchanged. Local API regression/full suite (1,556 tests)
and build pass. Corrected source `ae65b9d5eacddf6f9cf000bdb4efb44b4e82b3e0`
passes exact-source CI `37633935019` (104 API files / 1,556 tests, Flutter
analyze / 1,559 tests and Staging APK build) and is Live on
`dep-db35c71srm7s73e5sf1g`. Read-only compiled fixtures in the running instance
confirm all 100 owned-logo contain rules, preserved cover cropping, retained
IDs and eight PNGs; they do not make public HTTP or user-profile requests.
The matching verified/re-signed APK is installed in place on emulator-5556
with account/draft/preferences unchanged immediately after installation.
The preceding `9c7fa74` APK receipt is historical; public browser/owned-image,
iOS and physical-device checks remain unverified.
Evidence is in
`docs/superpowers/plans/2026-10-07-profile-template-categories.md`.

### Profile images

`POST /link-in-bio/images` accepts `{ "slot": "logo", "imageBase64": "..." }`,
where slot is `logo|cover|background`. The mobile gallery picker normalizes PNG
bytes before this request. Strict base64, PNG chunk structure, maximum 512 KiB
and 1280 pixels on either side are validated. SVG and arbitrary URLs are rejected.
Success is HTTP 201 `{ "status": "ok", "image": { "key": "uploads/<owner>/<uuid>/profile-logo.png" } }`.
The mobile logo-positioning follow-up crops the confirmed preview to a square
PNG of at most 512 pixels per side before applying the existing normalization.
Cancel sends no upload. This adds no server field or endpoint and leaves cover
and background selection unchanged. Delivery:
`docs/superpowers/plans/2026-10-13-shop-logo-position-main.md`.
The key can be used in any image slot owned by that account. Uploading it alone
does not publish it. Owner previews return `image/png`, and another owner gets 404.
Public image routes exist only while that slug is published and that slot has a
saved key. Page and owner responses are no-store; images have nosniff.
Since 2026-11-18 a public image answers `Cache-Control: private, max-age=300`
with a strong `ETag` (a hash of the storage key, never the key itself); a
request whose `If-None-Match` matches gets `304` without the image being read
from storage, and error answers stay no-store without an ETag. `private` keeps
shared caches from holding a page's image after the seller removes it. The
public page lookup by slug, the page owner's membership answer and public
image bytes are kept briefly in process (page and membership 10 s, images
10 min, at most 64 images): a publish, unpublish or account deletion through
the API clears the page cache at once, and a plan change shows within 10 s. A
failed membership lookup is not kept.

Image bytes use private R2/S3 storage in durable deployments. The API never
returns bucket URLs. Missing image repositories fail closed with 503
`LINK_IN_BIO_IMAGES_UNAVAILABLE`. Invalid bytes/keys return 400
`LINK_IN_BIO_IMAGE_INVALID`; unknown owner images return 404
`LINK_IN_BIO_IMAGE_NOT_FOUND`; reaching 20 managed images or 20 retained legacy
images returns 429 `LINK_IN_BIO_IMAGE_LIMIT` for that upload class. Total retained
metadata is bounded at 40 during transition. The store-link image rate limit
applies (60 requests per hour per account; see Rate Limits).
On subsequent upload/publication, only managed images older than 24 hours without
saved profile, pinned-device-draft or newest-slot references can be pruned.
`POST /link-in-bio/publish` places a temporary reference on each image it uses
until its write ends. A refused publish (any 4xx, for example
`409 LINK_IN_BIO_SLUG_TAKEN`) removes its own reference at once; an uncertain
write keeps it. Every accepted publish clears all of the owner's leftover
publication references. An image already at the 32-reference cap has its
leftover publication references cleared when a publish next uses it, so it can
publish again.
Legacy images stay because an offline old-client draft can still use them.
Inactive accounts are not periodically swept. Account deletion clears all images
and metadata. Explicit legacy-image cleanup remains future work.

Apply migration `20261005193000_customize_link_in_bio_profile`, regenerate Prisma,
deploy API plus bundled font assets, and only then distribute the new mobile build.
Fonts/images are served from the page origin under the existing nonce CSP.
There is no arbitrary CSS, script, custom font upload, product-card pricing,
or new paid provider in this contract.

### `PUT /link-in-bio/draft-images`

Protects images that a device-local draft uses, so pruning cannot remove them
before the draft is published. Authenticated, `no-store`, and covered by the
store-link image rate limit. Body: `{ "draftId": "...", "keys": [], "mode": "add" }` or
`"mode": "replace"`.

- `draftId` is 8–80 letters, digits, `_` or `-`. Current Mobile sends a
  32-hex device base plus `_<revision>`, where the revision is a positive safe
  integer that only increases.
- `keys` holds at most three of the caller's registered image keys (each at
  most 512 characters). `add` adds this draft's reference to each key.
  `replace` does the same and then removes this base's references at this
  revision or earlier from every other image, so a delayed request cannot
  release a newer revision's or another device's references.
- Success is `{ "status": "ok" }`. A malformed body returns
  `400 LINK_IN_BIO_DRAFT_IMAGES_INVALID`; an unknown, other-owner or
  already-claimed key returns `400 LINK_IN_BIO_IMAGE_INVALID`; an image already
  referenced by 32 drafts returns `429 LINK_IN_BIO_DRAFT_IMAGE_LIMIT`.

`POST /link-in-bio/images` accepts the same optional `draftId` (same format,
otherwise `400 LINK_IN_BIO_DRAFT_IMAGES_INVALID`). Uploads without it are kept
as legacy images for older clients.

### Bundled platform marks (2026-10-07)

`GET /profile-platforms/:file` requires no authentication and accepts only the
100 `<id>.png` filenames in `shared/profile-platforms.json`. This catalogue
retains the earlier `youtube.png`, `shopee.png`, `lazada.png`, `line.png`,
`tiktok.png`, `instagram.png`, `facebook.png`, `messenger.png`, `whatsapp.png`
and `google_maps.png` bytes and adds 90 regional/global destination marks.
The five values `auto|link|website|email|phone` have no PNG route entries;
the link `icon` contract therefore has 105 accepted values. Unknown IDs are
rejected before updating the published snapshot. Successful asset responses
use `image/png`,
`X-Content-Type-Options: nosniff` and `Cache-Control: public, max-age=86400`;
unknown filenames return 404. These files are fixed bundled assets, independent
of owner-uploaded profile images and their private storage provider. The route
does not fetch destination URLs or third-party favicons.

The renderer selects a known mark using an explicit `icon` value or
recognized destination-domain rules. Automatic HTTP(S) destinations outside
those rules use the website vector icon; `mailto:` and `tel:` use email and phone
vectors. Explicit `icon: "link"` retains the generic icon, and manual brand
overrides remain available. Brand images are decorative beside the existing link
title and use a transparent 40 x 40 slot without recoloring. Explicit trusted
source bounds for all 100 marks fit the visible artwork's longest side to 40
and center it while preserving its original aspect ratio. Larger image elements
may extend beyond the slot to omit transparent canvas margins; visible artwork
is never clipped. Full-canvas app icons retain contain sizing.
The page's `img-src 'self'` CSP remains unchanged. Existing appearance fields,
owner scope and publication semantics are retained; the contact expansion adds
the icon values and safe destination schemes documented above.

Automatic contact-brand detection uses strict host/path matching, not substring
matching: Messenger accepts `m.me`, `messenger.com` and their subdomains, plus
Facebook's `/messages` path family; WhatsApp accepts `wa.me`, `whatsapp.com` and
their subdomains. Google Maps accepts the `/maps` path family on exact hosts
`google.com`, `www.google.com`, `google.co.th` and `www.google.co.th`, plus
`maps.google.com`, `maps.google.co.th`, `maps.app.goo.gl`, and the `/maps` path
family on `goo.gl`. Arbitrary Google subdomains, non-map Google paths and
lookalike hosts do not select brand
artwork. These are local destination rules; no third-party metadata is fetched.
The mobile empty-title suggestions use recognized platform names from the
shared catalogue, plus `ส่งอีเมล` and `โทรหาร้าน`, retaining custom titles and
hostname fallback. A searchable logo picker finds names, aliases and countries;
an explicit brand or generic override remains separate from automatic matching.
Every host rule uses an exact match or a dot-delimited hostname suffix, with the
existing explicit Messenger/Maps path rules retained. For example `band.us` is
BAND while `band.com` is excluded; QQ matches `im.qq.com`/`qm.qq.com`, not all
`qq.com`; Trip.com recognizes `trip.com`, not the distinct `ctrip.com` brand.
`eleme` displays Taobao Instant Commerce, retaining searchable Ele.me aliases
after that service's December 2025 rebrand.

The earlier seven-mark background correction uses the original transparent official YouTube PNG.
Its renderer URL is `/profile-platforms/youtube.png?v=2`, bypassing the prior
one-day image cache without changing that release's seven-filename allowlist.
The other six files were unchanged. Only the added white frame fill is removed; white artwork
that belongs to a platform mark is retained.
The earlier size-normalization follow-up changed rendering geometry only,
preserving all seven PNG bytes, asset URLs, filename allowlist and response/cache
headers. The 2026-10-06 contact expansion added three filenames for its
ten-file allowlist. The 2026-10-07 expansion adds 90 more for the current
100-file allowlist; all ten earlier asset bytes and all cache headers remain.

Deploy the updated API with `apps/api/assets/profile-platforms` before expecting
new marks on the public site. Existing published profiles need no republish;
these follow-ups require no schema change or migration. Deploy the global
expansion's API/assets before distributing Mobile: older APIs reject its new
icon IDs. The earlier contact expansion also required API-first delivery for
`mailto:`/`tel:` URLs. Existing HTTP(S) payloads and icon
values remain accepted. Mobile uses byte-identical local assets, with provenance
and parity recorded in that asset folder's README. No chat/maps/email/telephone
provider integration or paid API is added. The source catalogue generates the
TypeScript/Dart definitions; `node scripts/generate-profile-platforms.mjs --check`
validates 100 unique brand IDs, generated output, PNG hashes/byte parity and
source bounds. It never fetches external assets at runtime. The curated 100
marks are not a statistical world popularity ranking. Verification and release
status are recorded in
`docs/superpowers/plans/2026-10-07-global-profile-platform-logos.md`.

## Mobile Request Deadlines

The Flutter client bounds ordinary JSON requests to 20 seconds end to end,
including authentication refresh, connection, and response-body completion.
`POST /ai-edits/transcribe`, `/ai-edits/prepare`, `/ai-edits/plan`, and caption
generation POSTs allow 120 seconds. Upload PUTs (legacy and each multipart
part) follow progress instead of a whole-request deadline (since 2026-12-03):
one times out only when no body bytes move for 60 seconds, or when no answer
comes within 180 seconds (or as long as the body took to send, if longer)
after the last byte. On the website, where the browser reports no upload
progress, a multipart part allows 180 seconds × 3 parts in flight and a legacy
PUT 180 seconds. Timeout aborts a pending request or cancels the body
subscription and raises client-local `API_REQUEST_TIMEOUT` with `ApiException`
status `408`; this is not a new server response or a guarantee that an accepted
mutation was canceled. `POST /posts` is not automatically retried, and the draft
retains its original `clientRequestId` for explicit recovery. Multipart
completion status reconciliation and signed-URL expiry retry remain unchanged.
The existing request-deadline behavior itself needs no server/schema migration
or package change. Profile-page publication separately requires its migration.

## Current Status

The backend currently supports:

- Health checks
- Mock or Firebase authentication
- Upload metadata validation, legacy mock/R2/S3 signed upload, managed R2
  multipart sessions, and signed read access scaffolding
- Authenticated config-only publishing preflight, post creation, and queue handoff
- Caption generation through mock, Gemini, or legacy OpenAI providers. The
  product direction is real-clip captioning after a video is selected. Remote
  providers retry transient failures (e.g. a Gemini 503) with backoff. Gemini
  uses the configured primary `gemini-2.5-flash-lite`, then
  `POST /captions/generate` degrades directly to the local template caption;
  no secondary Gemini model is attempted.
- Real-clip caption flow at `POST /captions/generate-from-clip`, with
  Starter (audio) / Pro and Business (audio plus frames) mode selection,
  Automatic or explicit output language, authenticated media-key ownership checks,
  optional temporary AI media cleanup, and monthly quota reservation through
  memory or Prisma-backed usage storage.
- Saved templates (no longer offered by the mobile app since 2026-11-15; kept
  for older builds and account deletion)
- Saved channel setups ("channel presets", up to 3 per account)
- Saved AI-caption writing style ("caption style memory", one copy per
  account split by account set and caption language)
- Public store-link pages (`/p/:slug`) with Thai/English/Vietnamese/Filipino language negotiation
  and owner-managed themes; owner-written content is not translated
- Support chat, the optional Dot helper, service status notices, and the
  private admin console (see "Support Chat And Service Status" and "Admin
  Console")
- Basic/Starter/Pro/Business plans (paid plans monthly or yearly through
  RevenueCat) and paid extra account sets; offer availability follows the
  target environment's configured sales switches. Consumable top-ups (add-on
  packs) are retired from sale since 2026-11-24; already-bought credits remain
  usable
- Authenticated retired-analytics compatibility response (`410 ANALYTICS_RETIRED`)
- Post stats on Home for paid plans (`POST_STATS_SYNC`, off by default; see
  "Post Stats"): views, likes, comments and shares of posts published through
  PostProxy, read hourly by PostProxy's own refresh rhythm
- Legacy store subscription verification route for Apple App Store and Google
  Play (its verifier scaffold was removed on 2026-12-16; it answers `501`
  outside local mock billing)
- Store server notification routes for renewal, cancel, refund, and grace-period handoff

The backend must not publish through shared PostPeer account ids in production
(startup rejects them). Production publishing resolves per-user social
connections. The existing `FACEBOOK_REELS` value requests Facebook Page Reels
through PostPeer `platform: 'facebook'` with
`platformSpecificData.contentType: 'reel'`; there is no Page feed fallback.
Provider-level approval is still blocked on broader per-user platform,
scheduling, failure-recovery, and
Production tests. One controlled Staging YouTube Shorts Private immediate E2E
passed on 2026-08-10 with a real non-mock external reference; this is not launch
approval for other paths. The repository's Production Blueprint nevertheless
selects `SOCIAL_PUBLISHER=postpeer`; treat that mismatch as a configuration risk,
not evidence that the deployed environment is ready. This change does not alter
the Production Blueprint.

`SOCIAL_PUBLISHER=postproxy` (2026-11-22, local candidate) connects social
accounts through PostProxy instead of PostPeer and hands every new post to
PostProxy, which holds the schedule and publishes at the scheduled time;
results arrive by signed webhook. See "PostProxy connections" under Devices
And Social Connections and "PostProxy publishing" right after it.

## Authentication

### Mock Auth

Default local mode:

```env
AUTH_PROVIDER="mock"
MOCK_USER_ID="local-dev-user"
```

`AUTH_PROVIDER=mock` is rejected at startup when `NODE_ENV=production`.

Development headers:

| Header | Purpose |
| --- | --- |
| `x-postdee-user-id` | Override the mock user id |
| `x-postdee-email` | Optional mock email |
| `x-postdee-display-name` | Optional mock display name |
| `x-postdee-subscription-plan` | Simulate `BASIC`, `STARTER`, or `PRO` in memory mode |
| `x-postdee-phone-verified` | Use `true` to simulate phone verification |
| `x-postdee-phone-number` | Optional mock phone number |

### Firebase Auth

Production direction:

```env
AUTH_PROVIDER="firebase"
FIREBASE_PROJECT_ID="your-firebase-project-id"
```

Authenticated requests must include:

```http
Authorization: Bearer <firebase-id-token>
```

The backend reads `phone_number` from the verified Firebase ID token and treats it as phone verification for the Basic free quota.

Since 2026-10-24 (security Batch 4) the backend stores the token's `email` only
when the token also carries `email_verified: true`. Otherwise the account keeps
the fallback address `firebase-<uid>@postdee.local`, so an unverified sign-up
cannot occupy another person's address in the unique `User.email` column. If a
verified address is still held by a different PostDee row (for example a
deleted Firebase identity whose PostDee data remains), the new account also
gets the fallback address instead of a `500`. Admin search and member trial
confirmation therefore show the fallback address for unverified accounts.

The built-in verifier (used when no Firebase service account is configured)
shares one certificate refresh between concurrent requests, aborts the Google
certificate fetch after 5 seconds, and reuses a failed refresh for 5 seconds.
In-process rate limiters sweep expired entries at most once per window and
remember at most 10,000 keys (accounts or client addresses) each, evicting the
oldest first. See Rate Limits.

### Firebase App Check (since 2026-11-25, off by default)

Signed-in requests from the mobile app may also carry a short-lived App Check
token that Google (Android, Play Integrity) or Apple (iOS, DeviceCheck for now)
issued to the genuine store app:

```http
X-Firebase-AppCheck: <app-check-token>
```

The app adds the header only when the SDK returns a token within about 3
seconds; otherwise the request goes out without it. Signed storage upload URLs
never get the header.

The API checks it right after the sign-in check and before the per-account
rate limit, on every signed-in route except account deletion. Public routes
(`/health`, store pages and the short-link host, `/account-deletion`,
`/support/status`, billing and PostProxy webhooks, the admin console) never ask
for it.

| `APP_CHECK_MODE` | Behaviour |
| --- | --- |
| `off` (default, unset) | The header is ignored. |
| `monitor` | Verifies the header when present and records valid, missing, invalid or unavailable (counter plus a sampled log line without the token). Requests always continue. |
| `enforce` | A missing or invalid token gets `403 APP_NOT_VERIFIED`. If Google's verifier cannot be reached, the request continues and the error is reported. |

`APP_CHECK_ALLOWED_APP_IDS` lists the Firebase app ids (comma-separated) whose
tokens count as valid; a valid token from any other app counts as invalid.
`monitor` and `enforce` refuse to boot without Firebase Admin credentials or
without this list. The mobile app shows "This copy of PostDee can't be
verified. Install it from Google Play or the App Store." for
`APP_NOT_VERIFIED` and does not sign the member out. Rollout plan:
`docs/superpowers/plans/2026-11-23-app-check.md`.

## Plans And Entitlements

This table records the intended package contract, not a claim that every listed
benefit is production-ready. The active paywall must advertise only features
whose complete provider/device flow has passed its release gate.

THB amounts are Thailand reference prices. The price a member pays in each
country comes from App Store / Google Play product metadata, and the app
computes the yearly saving from the two store prices; Apple price points can
differ slightly from these numbers.

| Feature | Basic | Starter | Pro |
| --- | --- | --- | --- |
| Price | Free | 199 THB/month or 1,990 THB/year | 299 THB/month or 2,990 THB/year |
| Phone verification | Required for the welcome credits | Not required for quota | Not required for quota |
| Monthly post units | None; one-time welcome grant of 5 post units for 30 days after phone verification (since 2026-12-07; 3 a month before) | 120 | 250 |
| Real-time posting | Yes | Yes | Yes |
| Cloud scheduling | No | Yes | Yes |
| Calendar for scheduled posts | No | Yes | Yes |
| AI caption from real clip | Only from the one-time welcome grant: 5 credits for 30 days after phone verification, audio + still frames, same per-generation prices (since 2026-12-07) | Audio + still frames, 50 credits/month; Standard costs 1 and Smart 2 per generation, regardless of selected channels; production provider/device verification remains | Audio + still frames, 120 credits/month; same per-generation rule; production provider/device verification remains |
| Public profile link page | One page, up to 2 links | One page, up to 7 links | One page, up to 20 links |
| AI audio review as a separate feature | No | No | No |
| Social post analytics (retired) | No | No | No |
| Post stats on Home (`POST_STATS_SYNC=on`, since 2026-12-01) | No (teaser) | Yes | Yes |
| Hashtag radar and AI comment center | No | No | Planned, not built |
| Team and editor access | No | No | Planned, not built |

Important rules:

- Basic users get no monthly allowance. After verifying a phone number they get
  the one-time welcome grant (5 post units and 5 AI caption credits for 30
  days; one grant per phone number and per account); see "Free plan welcome
  credits (2026-12-07)".
- Basic users can only post in real time.
- Post units count by platform. One video posted to four platforms uses four
  units.
- Starter users can post immediately, schedule posts, use the calendar, and use
  real-clip AI captioning from audio after a selected clip.
- All packages can save, publish, update, and unpublish one profile link page.
  The 2026-10-26 candidate sets link limits to Basic 2 / Starter 7 / Pro 20;
  draft additions count all stored links, publication only the enabled payload.
  Existing over-limit published pages remain until the next explicit update;
  existing drafts are retained rather than trimmed.
  AI video editing is retired from the active product; its internal legacy APIs
  do not grant an advertised package benefit.
- Pro users unlock visual-frame AI captioning subject to its listed release
  gates. Social post analytics is retired for every plan; its successor, post
  stats on Home (see "Post Stats"), is a Starter, Pro and Business benefit
  (purchase or admin trial) while `POST_STATS_SYNC=on`. Hashtag radar, AI
  comment center, and team/editor access remain planned
  package benefits and must not appear as active paywall promises yet.
- Prompt-only caption generation may still exist in the API while the app
  transitions, but it should not be the main paid package promise.
- Secret provider keys must stay on the backend, never inside the Flutter app.
- Business (`BUSINESS`) is a fourth paid plan (399 THB/month or 3,990 THB/year
  reference): 700 post units per month (since 2026-12-09; unlimited from
  2026-11-24, 400 before; subject to the daily per-platform limit) and 220 AI
  caption credits per month, up to 50 profile links, a 30-day schedule window
  and Pro's caption mode. New Business sales are offered only when
  `subscription.businessPlanAvailable` is true (see
  `POST /billing/purchase-readiness`).
- Launch sells monthly billing only (owner decision 2026-11-29). The yearly
  store products stay inactive, and the API keeps accepting the yearly ids
  below so yearly can reopen without an API change. See `ROADMAP.md`
  "Package rules".
- Starter, Pro and Business can each be bought monthly or yearly (2026-11-14);
  Basic stays free. The yearly reference price is 10 × the monthly one (about
  17% off, "two months free"). Both periods grant the same plan and the same
  quotas: included post units and AI caption credits are counted per UTC
  calendar month for yearly members too, and purchased add-on credits never
  expire (add-on packs are no longer sold since 2026-11-24). Moving to a higher plan takes effect immediately (the store charges
  the prorated difference); switching period within a plan, or moving to a
  lower plan, takes effect when the current paid period ends. The stores apply
  that timing; see "Subscription products and billing periods".

## Standard Error Shape

Most errors follow this format:

```json
{
  "status": "error",
  "code": "PAID_PLAN_REQUIRED",
  "message": "Cloud Scheduling requires the Starter or Pro plan"
}
```

Some validation errors include only `status` and `message`.

## Rate Limits

All windows are fixed and counted in process, per API instance. A refused
request gets `429` with `{ "status": "error", "code": "RATE_LIMITED",
"message": "Too many requests. Please try again shortly." }`, `Retry-After` and
the `RateLimit-*` headers. The signed-in limits are counted per account; they
run after the token check and before the account lock.

| Scope | Key | Window | Limit |
| --- | --- | --- | --- |
| Every route except `GET /health`, without a sign-in token | address | `RATE_LIMIT_WINDOW_MS` (1 min) | `RATE_LIMIT_MAX_REQUESTS` (300) |
| Every route except `GET /health`, with `Authorization: Bearer …` | address | `RATE_LIMIT_WINDOW_MS` (1 min) | `RATE_LIMIT_ADDRESS_MAX_REQUESTS` (3,000) |
| Store pages and their assets (`/p/*`, `/profile-fonts/*`, `/profile-decorations/*`, `/profile-platforms/*`, and the short-link host) | address | `RATE_LIMIT_WINDOW_MS` (1 min) | `RATE_LIMIT_ADDRESS_MAX_REQUESTS` (3,000) |
| Every signed-in route | account | `RATE_LIMIT_WINDOW_MS` (1 min) | `RATE_LIMIT_MAX_REQUESTS` (300) |
| `/auth/*` | address | 10 min | 30 |
| `/ai-edits/*` (retired) | address | 1 hour | 60 |
| `/admin/api/*` | address | 1 min | 90 |
| `/uploads/*` | account | 1 hour | 1,200 |
| `PUT /link-in-bio/draft-images`, `POST /link-in-bio/images` | account | 1 hour | 60 |
| `POST /captions/generate`, `POST /captions/generate-from-clip` | account | 1 hour | 60 |
| `/social-connections/*` writes (not GET/HEAD) | account | 10 min | 30 |
| `/social-connections/*` reads (GET/HEAD) | account | 10 min | 120 |
| `POST /billing/revenuecat/resync` and `POST /billing/extra-account-sets/refresh` (one shared count since 2026-11-24) | account | 10 min | 10 |
| `POST /support/chat/messages`, `POST /support/chat/images`, `POST /support/chat/handoff` (one shared count) | account | 1 min | 20 |
| `POST /support/chat/typing` | account | 1 min | 30 |

The upload limit leaves room for one AI caption with frames (up to 11 small
files at 3 `/uploads` requests each, 33) and for managed video uploads (one
request per 16 MiB part plus two). Opening the create-post screen makes 3
social-connection reads (connections, publishing readiness and TikTok options).
`GET /captions/quota` and `POST /captions/generate-from-clip/cancel` are not
counted by the caption limit, and store-link images
have their own bucket, separate from uploads.

On Render the API sits behind two forwarding hops: the edge network and
Render's load balancer. `trust proxy = 2` resolves the caller's own address,
which is always the second entry from the right in `X-Forwarded-For`; entries a
caller forges land further left and are ignored. Address-keyed limits therefore
count per caller address. Callers that share one public address (for example a
carrier NAT) share those limits.

Since 2026-11-18 the global limit counts each address in three separate groups,
so that customers on one mobile network do not use up each other's limit:
anonymous API requests keep `RATE_LIMIT_MAX_REQUESTS` per address; requests that
carry a sign-in token, and store visitors, each get the larger
`RATE_LIMIT_ADDRESS_MAX_REQUESTS` per address, which only stops floods. Every
signed-in request is also counted per account (bucket `account`,
`RATE_LIMIT_MAX_REQUESTS`) once its token is checked, so one account still gets
the same 300 requests per minute as before. The group is chosen from the
`Authorization` header before the token is checked; a request with a false token
is refused by sign-in and still counts toward its address ceiling. Global
refusals log bucket `global` (anonymous), `global-signed-in` or
`global-store-page`.

Two operations log lines never contain an account id, an address or a header
value:

- `Rate limit trace {"bucket":"...","keyedBy":"account"|"address","limit":N,"windowSeconds":N}`
  is written once per key per window, on the first refused request. Render keeps
  no request logs for the API service, so this line is the only record of a `429`.
- `Proxy chain shape {...}` is written once per distinct shape of the forwarding
  chain (at most 8 per process, sampled from the first 500 requests that carry
  `X-Forwarded-For`), with `forwardedEntries`, `fromRight`, `peer`, `resolved`
  and `edgeClient`. It shows whether the trusted hop count still matches the
  chain: `resolved` must equal the `cf-connecting-ip` position (both 2 on Render).

## Error Code Reference

Codes that the endpoint sections below do not list in a table of their own, as
of 2026-11-13; many are also described in their endpoint section. Status is the
HTTP status the code is sent with; `ignored` rows are success bodies
(`status: "ok"`, `ignored: true`) that carry a `code`. Codes listed in an
endpoint section's own table (for example the social-connection refresh codes)
are not repeated here.

### Posts and scheduling (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `INVALID_PLATFORMS` | 400 | `POST /posts`: `platforms` has no supported platform, or repeats one while `clientRequestId` is sent |
| `UPLOAD_MEDIA_EXPIRED` | 409 | `POST /posts` (new post only, not a replay): `videoS3Key`, `coverImageS3Key` or a `platformVideoS3Keys` value (since 2026-11-22) is a file that media retention already deleted after an earlier post using it finished, or (since 2026-11-22) one of those files belonged to a deleted post and its deletion has started (see "Files of deleted posts"), or (since 2026-12-03) it was a completed upload no post named whose deletion has started (see "Unused uploads"); upload the clip again (since 2026-11-17). Mobile drops the draft's upload receipt on this answer, so its next send uploads again (2026-12-03) |
| `POST_THUMBNAIL_INVALID` | 400/403/409 | `POST /posts`: the optional display-only `thumbnailS3Key` is malformed or the same as the video/cover (400), belongs to another owner (403), or is not a finished `image/jpeg` upload of at most 256 KiB (409), or (since 2026-11-22, 409) belonged to a deleted post whose files are being deleted; send the post again without it (since 2026-11-18) |
| `INVALID_PLATFORM_SETTINGS` | 400 | `POST /posts`: `platformSettings` is not exactly one valid object per selected platform |
| `INVALID_CLIENT_REQUEST_ID` | 400 | `POST /posts`: `clientRequestId` is not 1-128 ASCII letters, digits, `.`, `_`, `:` or `-` |
| `INVALID_SEND_GROUP_ID` | 400 | `POST /posts`: `sendGroupId` is present (not `null`) but not 1-128 ASCII letters, digits, `.`, `_`, `:` or `-`; nothing is created |
| `INVALID_MEDIA_CONTENT_FINGERPRINT` | 400 | `POST /posts`: `mediaContentFingerprint` is present but not a lowercase SHA-256 hex digest |
| `INVALID_PLATFORM_VIDEO_KEYS` | 400 | `POST /posts`: `platformVideoS3Keys` is not an object, names a platform that is not in `platforms`, holds an empty or non-string key, or reuses `videoS3Key` or `coverImageS3Key` (since 2026-11-22) |
| `SCHEDULE_MUST_BE_FUTURE` | 400 | `POST /posts` and `PATCH /posts/:id`: `scheduledAt` is not later than the server time (checked again after the owner lock) |
| `PLATFORM_TARGET_LOOKUP_FAILED` | 503 | `POST /posts`: the selected connected accounts could not be read; retryable |
| `POST_LIMIT_REACHED` | 402 | `POST /posts`: the post needs more units than are left. Basic (since 2026-12-07): the welcome grant is used up, ended or was given to the number before; the body adds `freeWelcomeStatus` (`ACTIVE`, `EXPIRED` or `PHONE_ALREADY_USED`). See `POST /posts` |
| `FREE_WELCOME_UNAVAILABLE` | 503 | `POST /posts` (Basic, new post) and `POST /captions/generate-from-clip` (Basic): the free plan welcome grant could not be read or claimed; nothing is stored or charged; retryable (since 2026-12-07) |
| `PLATFORM_TARGET_UNAVAILABLE` | 409 | `POST /posts`: a selected platform has no connected account (in the chosen `accountSet`), or the account changed between the first check and the write |
| `PLATFORM_DAILY_LIMIT_REACHED` | 409 | `POST /posts`, `PATCH /posts/:id` (reschedule), `POST /posts/:id/publish-now` and the read-only preflight `POST /posts/daily-limit-check`: the post would make one connected account exceed 15 posts on a platform (or 5 TikTok inbox drafts) in a rolling 24 hours; the body adds `platform`, `limit`, `accountSet` and optional `draft`. Nothing is queued or charged |
| `INVALID_DAILY_LIMIT_CHECK` | 400 | `POST /posts/daily-limit-check`: the body is not `{ posts: [...] }` with 1 to 50 valid items |
| `ACCOUNT_SET_INVALID` | 400 | `POST /posts`: `accountSet` is present but not an integer from 1 to 3 (1 to 10 while paid extra account sets are on; the message names the cap) |
| `SOCIAL_ACCOUNT_LOCKED` | 409 | `POST /posts` and `GET /social-connections/TIKTOK/publishing-options`: the chosen account set (or the account's set) is locked for the plan (see "Account sets"). As a platform result `errorMessage` it means the account's set was locked when the post came due; nothing was sent |
| `SOCIAL_ACCOUNT_RECONNECT_REQUIRED` | 409 | `SOCIAL_PUBLISHER=postproxy` only. `POST /posts`: a selected account was saved through PostPeer and must be connected again first (with `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`: through the provider the member's plan does not use, see "Free plan on PostPeer"). As a platform result `errorMessage` it means the account could not be used when the post was handed over (a PostPeer account, a missing PostProxy group or Facebook Page, or a post queued before the switch); nothing was sent |
| `PLAN_PLATFORM_NOT_INCLUDED` | 403 | `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` only (since 2026-12-01, local candidate). `POST /posts` and `POST /posts/daily-limit-check`: a Basic (free) member selected a platform the free plan does not include (`INSTAGRAM_REELS` or `FACEBOOK_REELS`). Fixed message `This platform needs a paid plan`. Nothing is stored, charged or queued |
| `FACEBOOK_PAGE_DRAFT_UNAVAILABLE` | 400 | `SOCIAL_PUBLISHER=postproxy` only. `POST /posts`: `FACEBOOK_REELS.publishMode` is `PAGE_DRAFT`; PostProxy publishes Facebook Reels at once. (From 2026-12-16 to 2026-12-18 also a post to a Facebook reminder channel; reminder platforms take no `publishMode` now) |
| `FIRST_COMMENT_NOT_AVAILABLE` | 409 | `POST /posts`: `INSTAGRAM_REELS`, `FACEBOOK_REELS`, `TIKTOK`, `YOUTUBE_SHORTS` or `THREADS` settings carry `firstComment`, but the post would not be published by PostProxy (`SOCIAL_PUBLISHER` is not `postproxy`, or the member posts through PostPeer with `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`), or `TIKTOK` settings carry it and the TikTok row would be delivered by PostDee's own TikTok runner (`TIKTOK_PUBLISHER=direct` with a direct TikTok account; checked after the account lookup). Fixed message `Automatic first comments are not available for this account yet. Remove the first comment and try again.` Nothing is stored, charged or queued (since 2026-12-17, local candidate, see "Automatic first comment") |
| `REMINDER_CHANNEL_APP_UPDATE_REQUIRED` | 409 | `POST /posts`: a selected platform is a reminder platform (`INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`) the request does not name in `X-PostDee-Platforms`; nothing is stored (since 2026-12-16, by platform since 2026-12-18, see "Reminder channels"). Also the reminder channel routes |
| `REMINDER_CHANNEL_SEPARATE_POST` | 409 | `POST /posts`: the selected platforms mix reminder platforms and automatic platforms; nothing is stored (since 2026-12-16) |
| `REMINDER_CHANNELS_DISABLED` | 409 | `POST /posts`: a post to a reminder channel while `REMINDER_CHANNELS` is off; nothing is stored (since 2026-12-16). Also the reminder channel routes |
| `REMINDER_POST_NOT_FOUND` | 404 | `GET /posts/:id/reminders` and `POST /posts/:id/reminders/:platform/result`: no owned reminder post (with that platform) |
| `REMINDER_RESULT_INVALID` | 400 | `POST /posts/:id/reminders/:platform/result`: `result` is not `POSTED` or `NOT_POSTED` |
| `REMINDER_NOT_DUE` | 409 | `POST /posts/:id/reminders/:platform/result`: the reminder has not been pushed yet |
| `REMINDER_ALREADY_FINISHED` | 409 | `POST /posts/:id/reminders/:platform/result`: the row already has a different final result; adds `state` |
| `REMINDER_NOT_POSTED`, `REMINDER_EXPIRED` | result | Platform result `errorMessage` of a reminder row the member answered `NOT_POSTED`, or left unanswered for 7 days after the push; the unit is kept |
| `REMINDER_CHANNEL_REMOVED`, `REMINDER_NOT_SENT` | result | Platform result `errorMessage` of a reminder PostDee could not deliver: the bound reminder channel was removed or replaced, or the owner could not be served; the unit was returned (`refunded: true`) |
| `SCHEDULED_POST_NOT_FOUND` | 404 | `POST /posts/:id/publish-now`: no owned `QUEUED` post with a schedule (`PATCH /posts/:id` answers the same case with 404 and no `code`) |
| `PLATFORM_CAPTION_INVALID` | 400 | `POST /posts` and `PATCH /posts/:id/caption`: an effective caption breaks a platform limit; the body adds `platform`, `reason` and optional `maxLength`/`unit` (see `POST /posts`) |
| `PLATFORM_NOT_AVAILABLE` | 409 | `POST /posts`, `POST /posts/daily-limit-check` and `POST /social-connections/:platform/connect`: the request names `THREADS` while the server does not publish through PostProxy (`SOCIAL_PUBLISHER` is not `postproxy`). Fixed message `Threads is not available yet`. Checked right after `platforms` is read; nothing is stored, charged, queued or asked of a provider (since 2026-12-01, see "Threads") |
| `THREADS_TOPIC_INVALID` | 400 | `POST /posts`: `THREADS.topicTag`, after removing every leading `#` (and the spaces around them) and trimming, is empty, longer than 50 characters (code points) or contains `.` or `&` (since 2026-12-01, see "Threads") |
| `INVALID_CAPTION` | 400 | `PATCH /posts/:id/caption`: `caption` is not a string, or is blank when the post is not a YouTube-only post with a title |
| `INVALID_PLATFORM_CAPTIONS` | 400 | `PATCH /posts/:id/caption`: `platformCaptions` is not an object, names a platform the post does not use, or holds a value that is neither `null` nor a string (blank allowed only for YouTube) |
| `INVALID_YOUTUBE_TITLE` | 400 | `PATCH /posts/:id/caption`: `youtubeTitle` is sent for a post without YouTube, or is not 1-100 characters without `<` or `>` |
| `INVALID_FIRST_COMMENT` | 400 | `PATCH /posts/:id/caption`: `firstComment` is not a string or `null`, is longer than 2,196 UTF-16 units after trimming (2,200 until the automatic first comment, 2026-12-17), or is sent for a post without a reminder platform (since 2026-12-17). An automatic first comment (Instagram, Facebook, TikTok, YouTube or Threads) is not editable here |
| `INVALID_REMINDER_NOTE` | 400 | `PATCH /posts/:id/caption`: `note` is not a string or `null`, is longer than 1,000 UTF-16 units after trimming, or is sent for a post without a reminder platform (since 2026-12-17) |
| `INVALID_EXPECTED_UPDATED_AT` | 400 | `PATCH /posts/:id/caption`: `expectedUpdatedAt` is `null` or not a valid ISO date |
| `POST_NOT_EDITABLE` | 409 | `PATCH /posts/:id/caption`: the post is no longer `QUEUED` |
| `POST_CAPTION_EDIT_WINDOW_CLOSED` | 409 | `PATCH /posts/:id/caption`: the post has no schedule, or is due in 60 seconds or less (checked again at the write) |
| `POST_EDIT_WINDOW_CLOSED` | 409 | PostProxy posts only (`SOCIAL_PUBLISHER=postproxy`). `PATCH /posts/:id/caption` and `PATCH /posts/:id`: the post's current time is 6 minutes away or less, already past, or the post is set to publish now; also when PostProxy refuses the change (`422`). The body adds `minutesBefore: 6`. Nothing changed |
| `POST_CANCEL_WINDOW_CLOSED` | 409 | PostProxy posts only. `DELETE /posts/:id`: the post's time is 5 minutes away or less (or past, or publish now) and PostProxy already holds at least one of its platforms. Platforms still only in our outbox can always be cancelled |
| `POST_ALREADY_PUBLISHED` | 409 | `DELETE /posts/:id`: at least one platform of the waiting post already received it (or failed with its post unit kept). The post is kept with those results and their units; on PostProxy posts the platforms still waiting were cancelled and their units returned, on other posts nothing is cancelled. The body adds `cancelledPlatforms` (possibly empty) and the latest `post`. Message `This post already reached at least one platform, so it was kept.`, plus ` Platforms still waiting were cancelled.` when `cancelledPlatforms` is not empty (see `DELETE /posts/:id`) |
| `POST_CAPTION_CONFLICT` | 409 | `PATCH /posts/:id/caption`: `expectedUpdatedAt` differs from the stored `updatedAt`, the post has no `updatedAt`, or the atomic write lost a race |
| `INVALID_POST_SUBMISSION_RECOVERY` | 400 | `POST /posts/submissions/recover`: missing `clientRequestId`, `caption`, `videoS3Key` or valid `platforms` (duplicates included), or a malformed optional field |
| `POST_SUBMISSION_NOT_FOUND` | 404 | `POST /posts/submissions/recover`: the caller has no post with that `clientRequestId` |
| `POST_SUBMISSION_RECOVERY_UNAVAILABLE` | 503 | `POST /posts/submissions/recover`: the lookup failed; retryable |

### TikTok direct posting (mobile app)

These come from `GET /social-connections/TIKTOK/publishing-options` and from
`POST /posts` with explicit TikTok `DIRECT_POST` settings.

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `TIKTOK_DIRECT_POST_DISABLED` | 403 | Both routes: `TIKTOK_DIRECT_POST_ENABLED` is not `true`. Fixed message: `TikTok Direct Post is not available. Send the video to TikTok as a draft instead.` Nothing is read from the provider, stored, charged or queued |
| `TIKTOK_CONNECTION_UNAVAILABLE` | 409 | Publishing options: the user has no TikTok connection |
| `TIKTOK_CONNECTION_CHANGED` | 409 | Both routes: the connected TikTok account changed during the request, or `creatorInfoRevision` no longer matches it |
| `TIKTOK_PUBLISHING_UNAVAILABLE` | 503 | Both routes: no PostPeer key or no TikTok target/resolver is configured. (From step 2 until step 3 of direct TikTok, also `POST /posts` and `POST /posts/daily-limit-check` for a direct TikTok account; since step 3 those are accepted, see "Direct TikTok publishing") |
| `TIKTOK_CREATOR_INFO_UNAVAILABLE` | 503 | Both routes: the PostPeer creator-info lookup failed; also the fallback for any unexpected error |
| `TIKTOK_CREATOR_INFO_INVALID` | 502 | Both routes: PostPeer returned a malformed, oversized or unusable creator-info payload |
| `TIKTOK_DIRECT_SETTINGS_INVALID` | 409 | `POST /posts`: the chosen privacy, interaction, duration, music or branded-content settings no longer fit the creator info (with `SOCIAL_PUBLISHER=postproxy`, the fixed public-only options; for a direct TikTok account with `TIKTOK_PUBLISHER=direct`, TikTok's own creator info, `SELF_ONLY` only while `TIKTOK_APP_AUDITED` is not `true`) |
| `TIKTOK_CAPTION_TOO_LONG` | 400 | `POST /posts` and `PATCH /posts/:id/caption` with TikTok `DIRECT_POST`: the effective TikTok caption is longer than 2,200 UTF-16 units; the worker repeats the check |

### Social connections (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `PUBLISHING_READINESS_UNAVAILABLE` | 503 | `GET /social-connections/publishing-readiness`: the provider lookup is not configured or failed |
| `SOCIAL_CONNECTIONS_CHANGED` | 409 | `GET /social-connections/publishing-readiness`: the caller's PostPeer profile or a saved connection changed during the lookup |
| `SOCIAL_CONNECTION_TRANSFER_CHANGED` | 409 | `POST /social-connections/transfer`: the attempt no longer has exactly one new integration, or the holder's connection changed before the write; nothing is written |
| `SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE` | 409 | `POST /social-connections/transfer`: another member still holds the account but it cannot be moved (for example the holder's account is being deleted, or the provider integration id is the same); nothing is written |
| `SOCIAL_ACCOUNT_SET_INVALID` | 400 | `POST /social-connections/:platform/connect` (`setNumber`) and `PATCH /social-connections/account-sets/:setNumber`: the set number is not an integer from 1 to 3 (1 to 10 while paid extra account sets are on; the message names the cap) |
| `SOCIAL_ACCOUNT_SET_LOCKED` | 409 | `POST /social-connections/:platform/connect`: the chosen account set is locked for the plan; the body adds `accountSetLimit` |
| `PLAN_PLATFORM_NOT_INCLUDED` | 403 | `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` only (since 2026-12-01, local candidate). `POST /social-connections/:platform/connect`: a Basic (free) member asked to connect `INSTAGRAM_REELS` or `FACEBOOK_REELS`. Fixed message `This platform needs a paid plan`; no attempt is created and no provider is called |
| `SOCIAL_CONNECTION_LOGIN_INVALID` | 400 | `POST /social-connections/:platform/connect`: `instagramLogin` is present but not `instagram` or `facebook`; nothing is created (since 2026-12-16) |
| `SOCIAL_CONNECTION_LOGIN_NOT_AVAILABLE` | 409 | `POST /social-connections/INSTAGRAM_REELS/connect` with `instagramLogin: "facebook"` for a member who connects through PostPeer, which has only Instagram's own sign-in; nothing is created (since 2026-12-16) |
| `SOCIAL_CONNECTION_RETURN_TARGET_INVALID` | 400 | `POST /social-connections/:platform/connect`: `returnTarget` is present but not `android`, `android-staging`, `ios` or `ios-staging`; nothing is created. APIs from before 2026-11-28 also refuse `ios` and `ios-staging` |
| `SOCIAL_CONNECTION_ID_INVALID` | 400 | `DELETE /social-connections/:platform` and `GET /social-connections/TIKTOK/publishing-options`: `connectionId` is present but empty or longer than 256 characters |
| `SOCIAL_ACCOUNT_SETS_INVALID` | 400 | `PUT /social-connections/account-sets/active`: `setNumbers` is not 1 to `accountSetLimit` unique integers from 1 to 3 (while paid extra account sets are on: listed sets, 1..max(3, `accountSetLimit`) or a set that holds an account or was chosen before) |
| `SOCIAL_ACCOUNT_SET_NAME_INVALID` | 400 | `PATCH /social-connections/account-sets/:setNumber`: `name` is missing, not a string or null, longer than 40 characters, or contains control characters |
| `SOCIAL_CONNECTION_PENDING` | 409 | `SOCIAL_PUBLISHER=postproxy` only. `POST /social-connections/refresh`: PostProxy reported the connect but has not listed a usable profile yet, or a Facebook profile's Pages are still syncing. The body adds `retryAfterSeconds` (a number, today 5); refresh again with the same nonce |
| `SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED` | 409 | `SOCIAL_PUBLISHER=postproxy` only. `POST /social-connections/refresh`: the Facebook account manages several Pages. The body adds `pages: [{ id, name, avatarUrl }]` (`avatarUrl` is an https URL or `null`); the attempt stays open for `POST /social-connections/FACEBOOK/page` |
| `SOCIAL_FACEBOOK_PAGE_MISSING` | 409 | `SOCIAL_PUBLISHER=postproxy` only. `POST /social-connections/refresh`: the Facebook account finished syncing and manages no Page |
| `SOCIAL_FACEBOOK_PAGE_INVALID` | 400 | `SOCIAL_PUBLISHER=postproxy` only. `POST /social-connections/FACEBOOK/page`: `pageId` is missing, not a string, longer than 256 characters, or not one of the account's Pages |
| `REMINDER_CHANNEL_PLATFORM_UNSUPPORTED`, `REMINDER_CHANNEL_APP_UPDATE_REQUIRED`, `REMINDER_CHANNEL_NAME_INVALID`, `REMINDER_CHANNEL_KIND_INVALID`, `REMINDER_CHANNEL_CHANGE_EMPTY`, `REMINDER_CHANNEL_NOT_FOUND`, `SOCIAL_SLOT_OCCUPIED`, `REMINDER_CHANNELS_DISABLED` | 400/404/409 | `POST`/`PATCH /social-connections/:platform/reminder` (since 2026-12-16; reminder platforms since 2026-12-18); see "Reminder channels" for each |
| `DEVICE_CAPABILITIES_INVALID` | 400 | `POST /devices`: `capabilities` is not a list of at most 16 short lowercase words (since 2026-12-16) |

### Uploads (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `UPLOAD_PROTOCOL_INVALID` | 400 | `POST /uploads`: `uploadProtocol` is present but not the multipart protocol |
| `UPLOAD_POST_THUMBNAIL_INVALID` | 400 | `POST /uploads` with `purpose: "post-thumbnail"`: not a `.jpg`/`.jpeg` `image/jpeg` file of at most 256 KiB, or only one dimension or non-integer dimensions (since 2026-11-18) |
| `UPLOAD_PARTS_INVALID` | 400 | `POST /uploads/:uploadId/complete`: `parts` is not an array, misses a part, or has non-consecutive numbers or invalid ETags |
| `UPLOAD_SESSION_NOT_ACTIVE` | 409 | Part, complete or delete request for a session that has left `UPLOADING` (completed, aborted or retired) |
| `UPLOAD_COMPLETION_IN_PROGRESS` | 409 | Complete or `DELETE /uploads/:uploadId` while a completion that started less than two minutes ago is still `COMPLETING` with no result yet; read `GET /uploads/:uploadId` |
| `UPLOAD_COMPLETION_FAILED` | 409 | `POST /uploads/:uploadId/complete`: the object store rejected the completion; the session is `UPLOADING` again, so complete it again or `DELETE /uploads/:uploadId` |

### Captions (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `MEDIA_KEY_FORBIDDEN` | 403 | `POST /captions/generate-from-clip`: `videoS3Key` or a selected frame key does not belong to the caller |
| `PAID_PLAN_REQUIRED` | 402 | `POST /captions/generate-from-clip`: Basic without an `ACTIVE` welcome grant; since 2026-12-07 the body adds `freeWelcomeStatus` (`PHONE_REQUIRED`, `EXPIRED` or `PHONE_ALREADY_USED`) |
| `FREE_WELCOME_UNAVAILABLE` | 503 | `POST /captions/generate-from-clip` (Basic): the welcome grant could not be read; nothing is charged; retryable (since 2026-12-07) |
| `AI_CAPTION_TRANSCRIPTION_FAILED` | 502 | `POST /captions/generate-from-clip`: the transcription provider failed for a reason other than media download; reserved usage is released |

### Channel presets (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `CHANNEL_PRESET_INVALID` | 400 | `POST /channel-presets` and `PUT /channel-presets/:id`: the body breaks a rule in "Channel Presets" (name, channel count, platform, `connectionId`, or a settings object that is not exactly the allowed keys and values); `message` says which, in English; nothing is stored |
| `CHANNEL_PRESET_LIMIT_REACHED` | 409 | `POST /channel-presets`: the caller already has 3 or more presets; delete one first. Accounts above 3 from the earlier limit of 5 keep their presets and can still update and delete them |
| `CHANNEL_PRESET_NOT_FOUND` | 404 | `PUT` and `DELETE /channel-presets/:id`: no preset with that id belongs to the caller (missing, or another member's) |

### Caption style memory (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `CAPTION_STYLE_INVALID` | 400 | `PUT /caption-style-memory/slots/:accountSet/:captionLanguage`, `PUT /caption-style-memory/settings` and `POST /caption-style-memory/import`: a path value or the body breaks a rule in "Caption Style Memory" (account set, language code, tone, length, emoji, more than 3 examples or pinned examples, a non-string entry, an example over 2,000 characters before cleaning or 500 after it, or a missing boolean `rememberEdits`); `message` says which, in English; nothing is stored |
| `CAPTION_STYLE_SLOT_LIMIT` | 409 | `PUT /caption-style-memory/slots/:accountSet/:captionLanguage`: the account already holds 30 slots and this account set and language pair is new; updating an existing slot is always allowed |

### Account (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `ACCOUNT_UPLOAD_STATE_CLEANUP_FAILED` | 503 | `DELETE /account`: data and sign-in were removed but the final upload/owner state cleanup failed; retry the request |
| `INVALID_AGE_CONFIRMATION` | 400 | `POST /account/age-confirmation`: the body is not exactly `{ "confirmed": true }`; nothing is stored |
| `AGE_CONFIRMATION_UNAVAILABLE` | 503 | `GET` or `POST /account/age-confirmation`: the account store failed; retry later |

### Billing and add-ons (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `BILLING_ADDONS_DISABLED` | 403 | `POST /billing/addons/confirm`: add-on verification is not configured |
| `ADDON_PURCHASE_INVALID` | 400 | `POST /billing/addons/confirm`: missing/untrimmed `productId` or `transactionId`, unknown `transactionIdKind`, or a product that is not configured and has no earlier grant |
| `ADDON_STORE_UNSUPPORTED` | 403 | `POST /billing/addons/confirm`: the purchase came from a store/environment that may not sell add-ons (the RevenueCat webhook answers the same case with 202 `ignored`) |
| `ADDON_PURCHASE_MISMATCH` | 409 | `POST /billing/addons/confirm`: the RevenueCat purchase belongs to another user, product, transaction or environment |
| `ADDON_PURCHASE_REVOKED` | 409 | `POST /billing/addons/confirm`: the transaction was refunded or revoked |
| `PURCHASE_ALREADY_LINKED` | 409 | `POST /billing/addons/confirm`, `POST /billing/store/verify` and the RevenueCat webhook: the purchase is already linked to another account |
| `MOCK_BILLING_DISABLED` | 403 | `POST /billing/mock-success` outside local mock billing |
| `BUSINESS_DIRECT_STORE_UNSUPPORTED` | 409 | `POST /billing/store/verify` with the Business product outside local mock billing |
| `STORE_VERIFIER_NOT_CONFIGURED` | 501 | `POST /billing/store/verify` when no store verifier is available (see that endpoint) |
| `STORE_VERIFICATION_FAILED` | 502 | `POST /billing/store/verify`: any other verifier failure |
| `BUSINESS_PLAN_UNAVAILABLE` | 409 | `POST /billing/purchase-readiness` with `plan: "BUSINESS"` while `subscription.businessPlanAvailable` is false: the environment gate is off (any request), or Business is closed or full for the caller and the request lacks `salesProtocol: 1` |
| `PURCHASE_READINESS_UNSUPPORTED` | 409 | `POST /billing/purchase-readiness`: the caller's effective plan differs from the purchased plan (an active admin trial) and the request lacks `purchaseConfirmationProtocol: 2` |
| `PURCHASE_PLAN_INVALID` | 400 | `POST /billing/purchase-readiness`: `plan` is present but is not `STARTER`, `PRO`, `BUSINESS` or `EXTRA_ACCOUNT_SETS` |
| `PLAN_SALES_CLOSED` | 409 | `POST /billing/purchase-readiness`: an owner closed new sales of the requested `plan` (its `subscription.planSales` entry has reason `CLOSED`); or a request without `plan` from a caller who pays for nothing while neither Starter nor Pro is open (`plan: null`). The body carries `plan` |
| `PLAN_SALES_FULL` | 409 | `POST /billing/purchase-readiness`: the requested `plan` reached the cap an owner set (its `subscription.planSales` entry has reason `FULL`). The body carries `plan` |
| `EXTRA_ACCOUNT_SETS_PRODUCT_UNAVAILABLE` | 409 | `POST /billing/purchase-readiness` with `plan: "EXTRA_ACCOUNT_SETS"` and a `productId` the member is not offered right now (2026-12-10) |
| `EXTRA_ACCOUNT_SETS_NOT_CONFIGURED` | 501 | `POST /billing/extra-account-sets/refresh`: paid extra account sets are off (`SOCIAL_EXTRA_SETS_ENABLED` and its prerequisites) or no RevenueCat REST key is configured |
| `EXTRA_ACCOUNT_SETS_REFRESH_FAILED` | 502 | `POST /billing/extra-account-sets/refresh`: the RevenueCat read failed or listed an extra-sets subscription it could not read; nothing is written, retry |

### Support chat and service status (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `SUPPORT_CURSOR_INVALID` | 400 | `GET /support/chat`: `after` is longer than 200 characters or is not a cursor this API issued |
| `SUPPORT_MESSAGE_INVALID` | 400 | `POST /support/chat/messages`: `id` is not a UUID, or `body` is empty, over 1,000 characters after trimming, or holds a control character other than a newline. The admin reply and close routes send the same code for a bad message id or body |
| `SUPPORT_MESSAGE_CONFLICT` | 409 | `POST /support/chat/messages` (and the admin reply route): the message `id` already exists with other content or another sender |
| `SUPPORT_MESSAGE_LIMIT` | 429 | `POST /support/chat/messages`: the member already sent 100 messages in the last 24 hours |
| `SUPPORT_THREAD_NOT_FOUND` | 404 | `POST /support/chat/handoff` before the member's first message |
| `SUPPORT_STICKER_INVALID` | 400 | `POST /support/chat/messages`: `sticker` is not one of the app's sticker ids |
| `SUPPORT_IMAGE_INVALID` | 400 | `POST /support/chat/images`: the body is not a still JPEG, PNG or WebP picture by its own bytes (a video, an animated WebP, another file or a wrong `Content-Type`), is broken, or is larger than 4,096 pixels on a side |
| `SUPPORT_IMAGE_TOO_LARGE` | 413 | `POST /support/chat/images`: the body is over 1 MB (1,048,576 bytes) |
| `SUPPORT_IMAGE_LIMIT` | 429 | `POST /support/chat/images`: the member already sent 20 pictures in the last 24 hours. Text and stickers still go through |
| `SUPPORT_IMAGE_NOT_FOUND` | 404 | `GET /support/chat/images/:imageId`: no picture with that id in the caller's own conversation |
| `SUPPORT_IMAGE_EXPIRED` | 410 | `GET /support/chat/images/:imageId`: the picture's file was deleted after the 30-day retention period |
| `SUPPORT_IMAGES_UNAVAILABLE` | 503 | `POST /support/chat/images` and `GET /support/chat/images/:imageId`: picture storage is not configured or could not be read |
| `SUPPORT_CHAT_PAID_PLAN_REQUIRED` | 403 | `POST /support/chat/messages`, `/images`, `/typing` and `/handoff`: the member's stored plan is the free plan (Basic); the chat is part of Starter, Pro and Business (2026-12-09). The `message` is Thai and names the support email |
| `SERVICE_STATUS_UNAVAILABLE` | 503 | `GET /support/status`: the notice store could not be read; sent with `Cache-Control: no-store` |

### Post stats (mobile app)

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `INVALID_POST_STATS_RANGE` | 400 | `GET /post-stats/summary` and `GET /post-stats/posts`: `range` is present but not `7d` or `30d` (checked only when stats are available to the member) |
| `INVALID_POST_STATS_ACCOUNT_SET` | 400 | `GET /post-stats/summary` and `GET /post-stats/posts`: `accountSet` is present but not one whole number from 1 to 10 (checked after `range`, only when stats are available to the member) |
| `POST_STATS_SYNC_PROVIDER_UNAVAILABLE` | log | Internal: the stats sync stopped because PostProxy was down, refused the key or rate limited; the next hourly run tries again |
| `POST_STATS_SYNC_BATCH_SKIPPED` | log | Internal: a post PostProxy still has could not be read, or the run's call bound ended the search for the post behind a failed batch; those posts are read again at their next turn |
| `POST_STATS_SYNC_POST_GONE` | log | Internal: a post whose stats call failed on its own is no longer at PostProxy (`404`); its rows are never asked again |

### Store purchase verification (`POST /billing/store/verify`)

The legacy Apple and Google verifiers raised these codes, and the route passes
a verifier's code through with the status shown. The verifier scaffold code was
removed on 2026-12-16 (in git history), so no server builds a verifier: outside
local mock billing the route answers `501 STORE_VERIFIER_NOT_CONFIGURED`, and
these codes are reachable only where a test injects its own verifier. A
production API does not start with `BILLING_PROVIDER=store`.

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `APPLE_IOS_ONLY` | 400 | Apple verifier received a non-iOS purchase |
| `APPLE_TRANSACTION_ID_REQUIRED` | 400 | iOS purchase without `transactionId` |
| `APPLE_VERIFICATION_FAILED` | 502 | App Store Server API answered with a non-2xx status |
| `APPLE_SIGNED_TRANSACTION_MISSING` | 502 | App Store response has no `signedTransactionInfo` |
| `APPLE_SIGNED_TRANSACTION_VERIFICATION_FAILED` | 502 | The signed transaction failed Apple signature verification |
| `APPLE_ROOT_CERTIFICATES_NOT_CONFIGURED` | 501 | No Apple root certificates were given to the decoder |
| `APPLE_TRANSACTION_ID_MISMATCH` | 400 | The verified transaction id differs from the requested one |
| `APPLE_BUNDLE_ID_MISMATCH` | 400 | The transaction belongs to another bundle id |
| `APPLE_PRODUCT_MISMATCH` | 400 | The transaction is for another product |
| `APPLE_SUBSCRIPTION_EXPIRED` | 402 | The transaction has no future `expiresDate` |
| `GOOGLE_PLAY_ANDROID_ONLY` | 400 | Google verifier received a non-Android purchase |
| `GOOGLE_PLAY_PURCHASE_TOKEN_REQUIRED` | 400 | Android purchase without `purchaseToken` |
| `GOOGLE_PLAY_ACCESS_TOKEN_NOT_CONFIGURED` | 501 | No Google Play API access token is available |
| `GOOGLE_SERVICE_ACCOUNT_KEY_INVALID` | 501 | The Google service-account key JSON is unparsable or lacks `client_email`/`private_key` |
| `GOOGLE_ACCESS_TOKEN_REQUEST_FAILED` | 502 | Google OAuth token request answered with a non-2xx status |
| `GOOGLE_ACCESS_TOKEN_RESPONSE_INVALID` | 502 | Google OAuth response lacks `access_token` or a positive `expires_in` |
| `GOOGLE_PLAY_VERIFICATION_FAILED` | 502 | Google Play subscriptions API answered with a non-2xx status |
| `GOOGLE_PLAY_SUBSCRIPTION_NOT_ACTIVE` | 402 | The subscription state is not an active state |
| `GOOGLE_PLAY_PRODUCT_MISMATCH` | 400 | No line item matches the requested product |
| `GOOGLE_PLAY_SUBSCRIPTION_EXPIRED` | 402 | The matching line item has no future `expiryTime` |

### RevenueCat webhook and store notifications (machine callers)

Caller is RevenueCat (`POST /billing/revenuecat/webhooks`), Google Pub/Sub
(`POST /billing/google-play/notifications`) or Apple
(`POST /billing/apple/notifications`). A 4xx/5xx makes the provider retry; a
202 `ignored` body acknowledges the event without changing entitlements.

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `REVENUECAT_WEBHOOK_NOT_CONFIGURED` | 501 | RevenueCat webhook: `REVENUECAT_WEBHOOK_AUTH_TOKEN` is not set |
| `REVENUECAT_WEBHOOK_UNAUTHORIZED` | 401 | RevenueCat webhook: the bearer token does not match |
| `REVENUECAT_WEBHOOK_INVALID` | 400 | RevenueCat webhook: missing type, user id or ordering metadata (for `TRANSFER`: id, timestamp or both user arrays) |
| `REVENUECAT_PRODUCT_NOT_MAPPED` | 202 `ignored` | RevenueCat webhook: product/entitlement maps to no PostDee plan |
| `REVENUECAT_EVENT_NOT_ACTIONABLE` | 202 `ignored` | RevenueCat webhook: the event changes no entitlement (for example `SUBSCRIPTION_PAUSED`, a `BILLING_ISSUE` without a `grace_period_expiration_at_ms` still in the future, a `CANCELLATION` when no subscriber lookup is configured, or an add-on event that is neither purchase nor revocation) |
| `REVENUECAT_SUBSCRIPTION_ENVIRONMENT_MISMATCH` | 202 `ignored` | RevenueCat webhook: subscription event from another environment than `REVENUECAT_SUBSCRIPTION_ENVIRONMENT` |
| `REVENUECAT_SUBSCRIPTION_STORE_UNSUPPORTED` | 202 `ignored` | RevenueCat webhook: subscription event from a store not allowed in that environment |
| `REVENUECAT_ADDON_ENVIRONMENT_MISMATCH` | 202 `ignored` | RevenueCat webhook: add-on event from another environment than the configured add-on environment |
| `REVENUECAT_USER_NOT_FOUND` | 202 `ignored` | RevenueCat webhook (including `TRANSFER`): the PostDee user does not exist or is being deleted |
| `REVENUECAT_SUBSCRIPTION_RECONCILIATION_FAILED` | 502 | RevenueCat webhook: Business-plan or plan-change reconciliation (`PRODUCT_CHANGE`, `EXPIRATION`, or a plan that differs from the current purchased plan) against the subscriber readback failed, was older than the event, or showed an eligible plan entitlement that maps to no plan (an active extra-sets entitlement never counts, so a plan expiry next to bought sets gives BASIC); retryable |
| `REVENUECAT_TRANSFER_NOT_CONFIGURED` | 503 | RevenueCat `TRANSFER`: no server subscriber client (REST key) is configured |
| `REVENUECAT_TRANSFER_RECONCILIATION_FAILED` | 502 | RevenueCat `TRANSFER`: subscriber lookup failed, was older than the transfer, showed an eligible but unmapped plan entitlement (an extra-sets entitlement never counts), or listed an unreadable extra-sets subscription; retryable |
| `REVENUECAT_EXTRA_SETS_NOT_CONFIGURED` | 503 | RevenueCat webhook, extra-sets event: no server subscriber client (REST key) is configured; retryable |
| `REVENUECAT_EXTRA_SETS_RECONCILIATION_FAILED` | 502 | RevenueCat webhook, extra-sets event: the subscriber lookup failed, was older than the event, or listed an extra-sets subscription it could not read; retryable |
| `GOOGLE_PLAY_NOTIFICATION_AUTH_NOT_CONFIGURED` | 501 | Google notifications: `GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN` is not set |
| `GOOGLE_PLAY_NOTIFICATION_UNAUTHORIZED` | 401 | Google notifications: the bearer token does not match |
| `GOOGLE_PLAY_NOTIFICATION_INVALID` | 400 | Google notifications: no `message.data`, or data that is not base64 JSON for an object |
| `APPLE_NOTIFICATION_DECODER_NOT_CONFIGURED` | 501 | Apple notifications: no signed-notification decoder is injected; this is the current server's answer to every request |
| `APPLE_NOTIFICATION_INVALID` | 400 | Apple notifications: body has no `signedPayload` (reachable only with an injected decoder) |
| `STORE_NOTIFICATION_FAILED` | 502 | Google or Apple notifications: any other handling failure |

### PostProxy webhook (machine caller)

Caller is PostProxy (`POST /webhooks/postproxy`). Any non-2xx answer makes
PostProxy retry the delivery (up to 5 attempts over about 2.6 hours). With
`SOCIAL_PUBLISHER=postproxy` the `platform_post.*` and `media.failed` handlers
record publishing results (see "PostProxy publishing"). Whenever a PostProxy
key is configured, `profile.disconnected` and `profile.connected` keep a
connected account's "disconnected at the platform" state and push the member
(see "`POST /webhooks/postproxy`", since 2026-12-15). Other event types are
recorded and acknowledged only.

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `POSTPROXY_WEBHOOK_NOT_CONFIGURED` | 503 | `POSTPROXY_WEBHOOK_SECRET` is not set |
| `POSTPROXY_WEBHOOK_SIGNATURE_INVALID` | 401 | `X-Postproxy-Signature` is missing, malformed, or no `v1` value matches the raw body |
| `POSTPROXY_WEBHOOK_TIMESTAMP_INVALID` | 401 | The signature is valid but its `t` is more than 6 hours old or more than 5 minutes ahead |
| `POSTPROXY_WEBHOOK_PAYLOAD_INVALID` | 400 | The body is not a JSON object with a string `id` (at most 200 characters), a string `type` (at most 100) and an object `data` |
| `POSTPROXY_WEBHOOK_STORE_UNAVAILABLE` | 503 | The delivery could not be recorded or marked processed; retryable |
| `POSTPROXY_WEBHOOK_HANDLER_FAILED` | 500 | A registered event handler failed; the delivery stays unprocessed so the retry runs it again |

### Admin console (private administrator browser)

`/admin/api/*` errors are `{ "code": "..." }` only, without `status` or
`message`. A signed-in user who is not a Firebase user, or whose identity was
already deleted, receives a bare 403 with no body.

`POST /admin/api/store-pages/unpublish` (owners only, added 2026-11-16) takes a
reported public store page offline. Body: `{ "slug": "...", "reason": "..." }`.
`slug` accepts the slug, `/p/<slug>`, the API-host page URL or the short-link
URL (`<PUBLIC_STORE_LINK_BASE_URL>/<slug>`); `reason` is 3-300
characters without `@`. The route unpublishes the page through the owner's
lifetime lock, keeps its content so the member can fix it and publish again,
logs `Store page takedown` with the actor UID, member UID, slug and reason,
writes a `STORE_PAGE_UNPUBLISH` row (with the slug and reason) to the admin
action log (see "Admin action log" under "Admin Console" below), and
answers `{ "status": "ok", "page": { "slug": "...", "isPublished": false } }`.

Usage figures (2026-11-23). `quotaPostUnits` in report rows and the report
`summary` of `POST /admin/api/view` (`view: "reports"`), and `quotaPostUnits`
plus its legacy alias `postUnits` in `POST /admin/api/member`, sum the selected
platforms of posts created in the window minus the units returned because the
post never reached a platform (PostProxy publishing and, since 2026-12-06,
failed platforms of the in-process publisher, `Post.refundedPlatforms`):
each returned platform counts once, only while it is still selected, and no post
goes below zero, the same rule as the app's monthly count. Add-on units are not
subtracted; the figure is selected channel units actually used, whether the
monthly allowance or an add-on paid for them. The additive `refundedPostUnits`
(rows, `summary` and member detail) is that returned count for the same posts,
and the report CSV gains the column. Report `postUnits` (recorded
`PlatformPublish` rows) and `estimatedUsd` are unchanged. No schema or
environment change.

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `ADMIN_ACCESS_DENIED` | 403 | Any `/admin/api/*` route: the Firebase UID is not in `ADMIN_OWNER_UIDS` or `ADMIN_VIEWER_UIDS` |
| `ADMIN_ORIGIN_REQUIRED` | 403 | Any `/admin/api/*` POST without the exact `Origin`, `X-PostDee-Admin: 1` and a JSON content type |
| `ADMIN_FILTER_INVALID` | 400 | `POST /admin/api/view`, `/member` and the support routes: bad view, query, cursor, status, platform, date range, `reportScope`, `userId` or `enabled`; `POST /admin/api/costs/report`: `month` is not `YYYY-MM` from `2026-01` to the current UTC month, or the body is not a JSON object; `POST /admin/api/revenue/report`: the body is not a JSON object; `POST /admin/api/growth/report`: a key other than `days`, `days` not `30` or `90`, or the body is not a JSON object; `POST /admin/api/health/report` and `/capacity/report`: the body is not an empty JSON object; `POST /admin/api/directory/search` and `/directory/export`: the body is not a JSON object, has an unknown key (`cursor` is accepted by search only), a value of the wrong type or outside its choices, a `query` over 120 characters, a day that is not a real `YYYY-MM-DD`, `signedUpFrom` after `signedUpThrough`, or a bad `cursor`; `POST /admin/api/notes/list` and `/notes/delete`: the body is not exactly `{ userId }` / `{ id, userId }`, `userId` is empty or over 128 characters, or `id` is not a UUID; `POST /admin/api/history/list`: an unknown key, a `category` or `actor` outside its choices, a `query` over 120 characters, a bad day, `from` after `through`, or a bad `cursor` |
| `ADMIN_EXPORT_INVALID` | 400 | `POST /admin/api/view` with `csv: true` for a view other than `reports` |
| `ADMIN_DATA_UNAVAILABLE` | 503 | `POST /admin/api/view` and `/member`: the read failed, or the incident/support store is not configured |
| `ADMIN_TRIAL_INVALID` | 400 | `POST /admin/api/trials`: malformed command, `days` not 7/14/30, or `reason` not 3-500 characters |
| `ADMIN_TRIAL_ALREADY_ACTIVE` | 409 | `POST /admin/api/trials`: `GRANT` while the member already has an active trial |
| `ADMIN_TRIAL_NOT_ACTIVE` | 409 | `POST /admin/api/trials`: `EXTEND` or `REVOKE` without an active trial |
| `ADMIN_TRIAL_EXTENSION_LIMIT` | 400 | `POST /admin/api/trials`: the new expiry would be more than 90 days ahead |
| `ADMIN_MEMBER_CHANGED` | 409 | `POST /admin/api/trials` and `/account-deletions`: `expectedEmail` no longer matches the member |
| `ADMIN_DELETION_INVALID` | 400 | `POST /admin/api/account-deletions`: malformed `requestId`, `userId` or `expectedEmail`, or an invalid `reason` |
| `ADMIN_ACCOUNT_DELETION_UNAVAILABLE` | 503 | `POST /admin/api/account-deletions`: deletion is not wired, the audit record is missing, an unexpected error occurred, or the saga failed without a code |
| `ADMIN_OWNER_REQUIRED` | 403 | `POST /admin/api/trials`, `/account-deletions`, `/incidents`, `/support/bot-settings`, `/store-pages/unpublish`, `/costs/report`, `/costs/settings`, `/revenue/report`, `/directory/export`, `/capacity/settings` and `/capacity/alert-push` called by a viewer |
| `ADMIN_REAUTH_REQUIRED` | 401 | `POST /admin/api/trials`, `/account-deletions` and `/directory/export`: the Firebase sign-in (`auth_time`) is more than 15 minutes old |
| `ADMIN_MEMBER_NOT_FOUND` | 404 | `POST /admin/api/member`, `/trials`, the first `/account-deletions` call, `/notes/list` and `/notes/add`: no member has that `userId` |
| `ADMIN_TRIAL_CHANGED` | 409 | `POST /admin/api/trials`: `expectedVersion` is not the stored trial version, or `EXTEND`/`REVOKE` names a plan other than the active trial's |
| `ADMIN_TRIAL_UNAVAILABLE` | 503 | `POST /admin/api/trials`: unexpected failure; retry with the same `requestId` |
| `ADMIN_REQUEST_CONFLICT` | 409 | `POST /admin/api/trials`, `/account-deletions` and `/incidents` (`CREATE`): the request id was already used for a different command; `POST /admin/api/notes/add`: the note `id` already exists with a different member, author or body |
| `ADMIN_STORE_PAGE_INVALID` | 400 | `POST /admin/api/store-pages/unpublish`: `slug` is not a page slug or address, or `reason` is not 3-300 characters without `@` |
| `ADMIN_STORE_PAGE_NOT_FOUND` | 404 | `POST /admin/api/store-pages/unpublish`: no published page has that slug (it may already be offline) |
| `ADMIN_STORE_PAGE_UNAVAILABLE` | 503 | `POST /admin/api/store-pages/unpublish`: the store page store is not wired, or an unexpected failure |
| `ADMIN_DELETE_PROTECTED` | 409 | `POST /admin/api/account-deletions`: the target `userId` is a configured owner or viewer UID |
| `ADMIN_INCIDENT_INVALID` | 400 | `POST /admin/api/incidents`: bad `id`, `action` or `expectedVersion`, a `title`/`message`/`titleEn`/`messageEn`/`platforms`/`stage` outside the rules (including only one of `titleEn` and `messageEn`), or `CREATE` with `RESOLVED` |
| `ADMIN_INCIDENT_LIMIT` | 409 | `POST /admin/api/incidents` `CREATE` while 5 notices are open |
| `ADMIN_INCIDENT_CHANGED` | 409 | `POST /admin/api/incidents` `UPDATE`: `expectedVersion` is not the stored version |
| `ADMIN_INCIDENT_RESOLVED` | 409 | `POST /admin/api/incidents` `UPDATE` of a notice that is already resolved |
| `ADMIN_INCIDENT_NOT_FOUND` | 404 | `POST /admin/api/incidents` `UPDATE` of an unknown `id` |
| `ADMIN_INCIDENT_UNAVAILABLE` | 503 | `POST /admin/api/incidents`: the notice store is not configured, or an unexpected failure |
| `ADMIN_SUPPORT_THREAD_NOT_FOUND` | 404 | `POST /admin/api/support/thread`, `/reply`, `/close` and `/thread-bot`: the member has no conversation |
| `ADMIN_SUPPORT_THREAD_CHANGED` | 409 | `POST /admin/api/support/close`: `lastMessageId` is no longer the newest message |
| `ADMIN_SUPPORT_MEMBER_DELETING` | 409 | `POST /admin/api/support/reply`: the member's account is being deleted |
| `ADMIN_SUPPORT_UNAVAILABLE` | 503 | Support routes and `GET /admin/api/support/pending-count`: the support store (for `/support/bot-settings`, Dot's settings; for `/support/images/:imageId`, picture storage) is not configured, or an unexpected failure |
| `ADMIN_SUPPORT_IMAGE_NOT_FOUND` | 404 | `GET /admin/api/support/images/:imageId`: no picture with that id in that member's conversation |
| `ADMIN_SUPPORT_IMAGE_EXPIRED` | 410 | `GET /admin/api/support/images/:imageId`: the picture's file was deleted after the 30-day retention period |
| `ADMIN_SUPPORT_BOT_UNCONFIGURED` | 409 | `POST /admin/api/support/bot-settings` with `enabled: true` while `SUPPORT_BOT_PROVIDER` is `off` |
| `ADMIN_COSTS_INVALID` | 400 | `POST /admin/api/costs/settings`: the body is not exactly `{ expectedVersion, settings }`, `expectedVersion` is not an integer of at least 0, or `settings` breaks a rule (unknown or missing keys anywhere included) |
| `ADMIN_COSTS_CHANGED` | 409 | `POST /admin/api/costs/settings`: `expectedVersion` is not the stored version (another save landed first); nothing is written |
| `ADMIN_COSTS_UNAVAILABLE` | 503 | `POST /admin/api/costs/report` and `/costs/settings`: the settings store or the usage read failed, or another unexpected error |
| `ADMIN_REVENUE_UNAVAILABLE` | 503 | `POST /admin/api/revenue/report`: the cost settings store or the revenue read failed, or another unexpected error |
| `ADMIN_GROWTH_UNAVAILABLE` | 503 | `POST /admin/api/growth/report`: the growth read failed or answered another period, or another unexpected error |
| `ADMIN_HEALTH_UNAVAILABLE` | 503 | `POST /admin/api/health/report`: the health read failed, or another unexpected error |
| `ADMIN_CAPACITY_INVALID` | 400 | `POST /admin/api/capacity/settings`: the body is not exactly `{ expectedVersion, settings }`, `expectedVersion` is not an integer of at least 0, or `settings` breaks a rule (unknown or missing keys anywhere included); `POST /admin/api/capacity/alert-push`: the body is not exactly `{ mode }` with `mode` `ALL`, `PROBLEM_ONLY` or `OFF` |
| `ADMIN_CAPACITY_CHANGED` | 409 | `POST /admin/api/capacity/settings`: `expectedVersion` is not the stored version (another save landed first); nothing is written |
| `ADMIN_CAPACITY_UNAVAILABLE` | 503 | `POST /admin/api/capacity/report`, `/capacity/settings` and `/capacity/alert-push`: the settings store, the push mode store or the paying-member count failed, or another unexpected error (a failed capacity alert report does not fail the page; see "Capacity and sales") |
| `ADMIN_EXPORT_TOO_LARGE` | 409 | `POST /admin/api/directory/export`: more than 50,000 members match the filters; no file is made and nothing is logged |
| `ADMIN_DIRECTORY_UNAVAILABLE` | 503 | `POST /admin/api/directory/search` and `/directory/export`: the read failed, the export could not be written to the admin action log (no file is sent), or another unexpected error |
| `ADMIN_NOTE_INVALID` | 400 | `POST /admin/api/notes/add`: the body is not exactly `{ id, userId, body }`, `id` is not a UUID, `userId` is empty or over 128 characters, or `body` is not 1-1,000 characters after trimming or holds a control character other than a line break |
| `ADMIN_NOTE_LIMIT` | 409 | `POST /admin/api/notes/add`: the member already has 100 notes |
| `ADMIN_NOTE_NOT_FOUND` | 404 | `POST /admin/api/notes/delete`: no note with that `id` on that member |
| `ADMIN_NOTE_FORBIDDEN` | 403 | `POST /admin/api/notes/delete`: a viewer tried to delete a note another administrator wrote |
| `ADMIN_NOTES_UNAVAILABLE` | 503 | `POST /admin/api/notes/list`, `/notes/add` and `/notes/delete`: the member or note read or write failed, or another unexpected error |
| `ADMIN_HISTORY_UNAVAILABLE` | 503 | `POST /admin/api/history/list`: the history read failed, or another unexpected error |

### Retired AI video editing (not live)

AI video editing is retired (see "Retired Features" in `AGENTS.md`). Every
`/ai-edits/*` request answers `410 AI_EDITING_RETIRED`. The codes below are
history: the code that sent them was deleted 2026-11-29.

| Code | HTTP | When it is returned |
| --- | --- | --- |
| `AI_EDIT_MEDIA_REQUIRED` | 400 | None of `audioS3Key`, `audioChunks` or `videoS3Key` was sent |
| `AI_EDIT_MEDIA_AMBIGUOUS` | 400 | More than one of those media sources was sent |
| `AI_EDIT_AUDIO_KEY_INVALID` | 400 | `audioS3Key` is not an M4A key (also `POST /ai-edits/audio/cleanup`) |
| `AI_EDIT_AUDIO_CHUNKS_INVALID` | 400 | `audioChunks` is empty, over 40, unordered, duplicated or does not start at zero |
| `MEDIA_KEY_FORBIDDEN` | 403 | The media key does not belong to the caller (same code as the live caption route) |
| `AI_EDIT_AUDIO_CLEANUP_FAILED` | 502 | `POST /ai-edits/audio/cleanup`: deleting the temporary audio failed |
| `AI_EDIT_VISUAL_PROXY_KEY_INVALID` | 400 | `POST /ai-edits/visual-proxy/cleanup`: missing or invalid proxy key |
| `AI_EDIT_VISUAL_PROXY_CLEANUP_FAILED` | 502 | `POST /ai-edits/visual-proxy/cleanup`: deleting the temporary proxy failed |

### Internal codes (not part of the HTTP contract)

These appear only in logs or internal control flow and are never sent in a
response body.

- `SUPPORT_BOT_SKIPPED`: Prisma support store skips a Dot answer when the thread changed or the bot was switched off.
- `PLATFORM_PUBLISH_FAILED`: publish worker log field for one platform's failed delivery.
- `PUBLISH_POLL_FAILED`: scheduler log when a poll cycle throws.
- `PUBLISH_RECONCILIATION_REQUIRED`: scheduler log when interrupted publishing needs operator reconciliation.
- `UPLOAD_SWEEP_INCOMPLETE`: scheduler log when some expired upload sessions could not be retired.
- `PUBLISH_WORKER_UNAVAILABLE`: worker log when its queue connection fails.
- `MONITORING_INIT_FAILED`: log when Sentry monitoring cannot start.
- `SHUTDOWN_FAILED`: API or worker log when graceful shutdown does not complete.

## Endpoints

### `GET /health`

Checks whether the API process is running.

Response:

```json
{
  "status": "ok",
  "service": "postdee-api"
}
```

### `GET /ready`

Public operational readiness with `Cache-Control: no-store`. The server probes
the configured database and queue in parallel, with a two-second response
deadline and one underlying in-flight probe per dependency. Prisma uses a
read-only constant query; BullMQ checks Redis metadata, while memory mode
checks the in-process scheduler. A healthy response is `200`:

```json
{
  "status": "ok",
  "service": "postdee-api",
  "checks": { "database": "ok", "queue": "ok" }
}
```

An unavailable dependency or shutdown returns `503`, `status: "unavailable"`
and `"unavailable"` for affected checks. Internal errors/connection details are
not returned. Uncertain interrupted publishes also keep the memory scheduler
unavailable until reconciliation and restart; since 2026-12-08 a free post the
background result check can finish (see "Restarts mid-publish") no longer
counts as one. The existing global request
limit still applies. This route does not check PostPeer, Gemini, storage,
connected accounts or a separate worker's heartbeat. `/health` remains the
unchanged process-liveness endpoint and `/publishing/readiness` remains the
configuration gate below.

### `GET /publishing/readiness`

Authenticated, side-effect-free configuration gate used before a client starts
new social-post media work.

When the API process is accepting new posts:

```json
{
  "status": "ok",
  "acceptingPosts": true,
  "platformSettingsVersion": 1
}
```

This `200` response means only that `SOCIAL_PUBLISHER` is not `disabled` for
this API process. `platformSettingsVersion: 1` advertises support for the exact
per-platform request shapes documented under `POST /posts`; it is not a provider
capability version. It does not call or verify PostPeer, R2/S3, the publish queue,
a separate BullMQ worker, or the authenticated user's platform connections. It
must not be used as provider-level or launch-readiness evidence.

Deployment order is API-first: apply migration
`20260811130000_add_platform_publish_configuration`, deploy the API, verify this
field is `1`, and only then release a Mobile build that sends the new settings.
Current Mobile checks both `acceptingPosts` and an integer version of at least
`1`; a missing, malformed, or older value fails closed before upload.

When `SOCIAL_PUBLISHER=disabled`, the response is:

```json
{
  "status": "error",
  "code": "SOCIAL_PUBLISHING_UNAVAILABLE",
  "message": "Social publishing is temporarily unavailable. Please try again later."
}
```

The status is `503`. Current mobile clients call this route before preparing
the video or calling `POST /uploads`, but `POST /posts`, `PATCH /posts/:id`, and
`POST /posts/:id/publish-now` repeat the same authoritative check to close the
race between preflight and mutation.

Both the accepting `200` response and disabled `503` response include:

```http
Cache-Control: private, no-store
```

This prevents readiness responses from being stored for reuse. It is defensive
and does not identify caching as the cause of any earlier result.

### `GET /auth/me`

Returns the current authenticated user.

Response:

```json
{
  "status": "ok",
  "user": {
    "id": "local-dev-user",
    "provider": "mock",
    "email": "seller@example.com",
    "displayName": "PostDee Seller",
    "phoneVerified": true
  }
}
```

## Uploads

### `POST /uploads`

Creates either a legacy signed-`PUT` upload or a managed multipart session.
Requires authentication. Uploads are scoped to the current authenticated user;
unauthenticated Firebase-mode requests return `401`.

Request:

```json
{
  "fileName": "demo-video.mp4",
  "contentType": "video/mp4",
  "sizeBytes": 12345678,
  "width": 1080,
  "height": 1920,
  "uploadProtocol": "multipart-v1"
}
```

Validation:

- `fileName` is required and at most 255 characters (2026-10-24).
- `contentType` must be exactly `video/mp4`, `video/quicktime`, `image/jpeg`,
  `image/png` or `image/webp` (2026-10-24; previously any `video/` or `image/`
  prefix). The purpose-specific uploads below keep their own exact types.
- A managed multipart session is refused with `409` and
  `code: "UPLOAD_SESSION_LIMIT_REACHED"` when the owner already holds 10
  unexpired `UPLOADING` sessions; the provider upload created for that request
  is aborted. Expired sessions do not count, and the scheduler's expired-session
  sweep (see `DELETE /uploads/:uploadId`) aborts their R2 uploads and retires
  them to `ABORTED`.
- The cap is checked in a Serializable transaction, so uploads for one owner
  that start at the same moment (an AI caption's clip and frames) can
  conflict. Since 2026-11-27 a conflict is retried up to 6 times in total,
  each after a short random wait (about 0.6 s at most altogether), instead of
  3 immediate tries that could all collide and answer `500`.
- `sizeBytes` must be positive and no larger than `UPLOAD_MAX_SIZE_BYTES` (default `524288000`, or 500 MiB).
- For generic video uploads (`video/mp4`, `video/quicktime`), `width` and
  `height` may describe any shape: landscape, square, 4:5, 9:16 or taller
  (since 2026-11-22; earlier APIs required vertical 9:16). For generic image
  uploads, provided `width` and `height` must still describe vertical 9:16
  within a 2 percent tolerance; the `400` message stays
  `Use a vertical 9:16 video, such as 1080x1920.` because installed apps
  translate that exact text.
- `purpose: "ai-caption-video"` accepts an `.mp4` file with `video/mp4` at any
  aspect ratio, within the same `UPLOAD_MAX_SIZE_BYTES` limit. Preserve known
  source dimensions, including `1080x2400` (9:20). Omit both dimensions when
  unknown; if either is supplied, both must be positive finite integers.
  Invalid metadata for this purpose returns `400` with code
  `UPLOAD_AI_CAPTION_VIDEO_INVALID`.
- `purpose: "post-thumbnail"` (since 2026-11-18) is a post's small
  display-only still: a `.jpg`/`.jpeg` file with `image/jpeg`, at most 256 KiB
  (and within `UPLOAD_MAX_SIZE_BYTES`). Dimensions are optional; if either is
  supplied, both must be positive integers (no 9:16 check). Invalid metadata
  returns `400` with code `UPLOAD_POST_THUMBNAIL_INVALID`. The key is sent as
  `thumbnailS3Key` on `POST /posts`. Older APIs ignore the purpose and treat it
  as an ordinary image upload.
- `uploadProtocol`, when present, must be `multipart-v1`.

The AI caption purpose is Live in Staging API `9f0b729`; other environments need
API-first rollout. This purpose requires no migration. Older APIs ignore the
unfamiliar purpose and still reject known non-9:16 dimensions. Since
2026-11-22 generic video uploads accept any shape (see above); APIs before that
reject known non-9:16 video dimensions, so a Mobile build that uploads
landscape clips needs this API first.

Legacy responses retain the supplied dimensions; `aspectRatio` is optional and
does not provide a computed label for every ratio. Use actual dimensions when
present. Managed responses retain their existing shape without a new ratio field.

Mock response:

```json
{
  "status": "ok",
  "upload": {
    "id": "upload-id",
    "fileName": "demo-video.mp4",
    "contentType": "video/mp4",
    "sizeBytes": 12345678,
    "width": 1080,
    "height": 1920,
    "aspectRatio": "9:16",
    "videoS3Key": "uploads/local-dev-user/upload-id/demo-video.mp4",
    "storageProvider": "private",
    "createdAt": "2026-06-05T08:00:00.000Z"
  }
}
```

The legacy R2 or S3 response may also include:

```json
{
  "uploadUrl": "https://signed-upload-url.example",
  "uploadMethod": "PUT",
  "uploadHeaders": {
    "Content-Type": "video/mp4"
  },
  "uploadExpiresAt": "2026-06-05T08:15:00.000Z"
}
```

The legacy R2 signed `PUT` URL signs `Content-Type` and `Content-Length` so the
uploaded object must match the declared metadata. Clients should upload the
same file whose byte length was sent as `sizeBytes`.

When `UPLOAD_PROTOCOL_MODE=dual|multipart` and the client requests
`multipart-v1`, the response instead contains a managed session:

```json
{
  "status": "ok",
  "upload": {
    "id": "opaque-session-id",
    "videoS3Key": "uploads/local-dev-user/upload-id/demo-video.mp4",
    "fileName": "demo-video.mp4",
    "contentType": "video/mp4",
    "sizeBytes": 12345678,
    "uploadProtocol": "multipart-v1",
    "partSizeBytes": 16777216,
    "partCount": 1,
    "sessionExpiresAt": "2026-06-05T09:00:00.000Z",
    "storageProvider": "private"
  }
}
```

`UPLOAD_PROTOCOL_MODE` defaults to `legacy`. In `dual` mode (Staging), opted-in
clients receive managed multipart sessions while old clients keep receiving
the legacy response. Since 2026-10-25 the Production Blueprint uses strict
`multipart` (no legacy build was distributed for Production), so account
deletion can abort every client upload; a request without the opt-in returns
`426 UPLOAD_CLIENT_UPGRADE_REQUIRED`.

### `POST /uploads/:uploadId/parts/:partNumber`

Returns a short-lived signed `PUT` URL for one part of an owned, unexpired
managed session. The server calculates the exact byte length; the response
includes `partNumber`, `sizeBytes`, `uploadUrl`, `uploadMethod`,
`uploadHeaders`, and `uploadExpiresAt`. The client must upload that exact byte
range and retain the storage ETag.

### `POST /uploads/:uploadId/complete`

Completes the managed upload. Every part must be present once, using consecutive
part numbers and the lowercase API field `etag`:

```json
{
  "parts": [
    { "partNumber": 1, "etag": "\"part-etag\"" }
  ]
}
```

Successful completion changes the session to `COMPLETED` and returns the upload
metadata. Only then may its `videoS3Key` be used to create a post.

A completion that the object store rejects returns the session to `UPLOADING`
and answers `409 UPLOAD_COMPLETION_FAILED`. A `COMPLETING` session whose object
still does not exist two minutes after the completion started is treated as not
completed, so the next complete or `DELETE /uploads/:uploadId` call completes it
again or aborts it. The periodic upload sweep settles such sessions the same way
before it retires expired ones.

### `GET /uploads/:uploadId`

Returns the authenticated owner's managed upload metadata and `sessionStatus`
(`UPLOADING`, `COMPLETING`, `COMPLETED`, or `ABORTED`). Clients use this to
resolve an ambiguous completion response without starting a second session. If
R2 completed the object but the database acknowledgement failed, the API checks
the object's exact byte size and safely reconciles the session to `COMPLETED`.

### `DELETE /uploads/:uploadId`

Aborts an owned unfinished multipart session. Account deletion also blocks new
sessions, returns `409 ACCOUNT_UPLOADS_DRAINING` while a fresh completion gets
its drain window, and aborts persisted and R2 orphan multipart uploads before
sweeping the owner's stored objects. Completion and abort state changes use
compare-and-set rules so neither terminal result can overwrite the other.

Since 2026-10-24 the in-process scheduler also retires abandoned sessions. Every
10 minutes it takes up to 25 `UPLOADING` sessions (any owner, oldest first)
whose `sessionExpiresAt` passed more than five minutes ago, aborts each R2
multipart upload, and then moves the session to `ABORTED` with a compare-and-set
update. `GET /uploads/:uploadId` then reports `sessionStatus: "ABORTED"`. Part
and complete calls already returned `410 UPLOAD_SESSION_EXPIRED` after expiry, so
no live upload changes behavior. A failed R2 abort leaves the session
`UPLOADING` for the next sweep. Session rows are kept, not deleted, so
`videoS3Key` lookups keep their meaning.

Legacy signed `PUT` remains available during `legacy`/`dual` rollout and still
has a replay window until strict `multipart` mode is enabled for all clients.

## Posts

### Mobile creation presentation (2026-10-07)

The approved 2026-10-12 guided presentation and feedback follow-up are locally
verified and installed. They keep
these four steps and makes AI controls, verified account names, known clip
metadata and the step/channel-count confirmation summary easier to read.
Date/time remains in the shared review and schedule panel.
Opening optional controls and presentation motion do not generate captions,
learn examples, save drafts or submit posts. Optional writing controls remain
reachable and keep their existing explicit triggers, including learning an
edited accepted non-fallback AI caption on Caption Next. There is no new endpoint, request field,
quota, provider mapping or migration. Latest feedback ties required-caption
focus/error, AI wait/full-response presentation and a temporary saved check to
the existing validation/request/explicit-local-save results; it adds no request
or persistence trigger. The final rapid-save guard rejects busy callbacks before
clearing feedback generation. Final feedback includes 10 new tests; save/guard
tests pass 86/86, the full Flutter suite passes 1,915/1,915 and analysis passes.
At that composer release, APK 4012/8012 was installed; native blank-caption inline error/focus/keyboard
is verified without writing data or invoking AI/upload/post/Save.
187/187, 1,914/1,914 and native 8011 validation are pre-guard history. AI/save
results use fixtures, without native AI/upload/post requests or Save.
The preceding connector source passed
1,905 Flutter tests and analysis; Staging APK 4010/8010 was installed with its
existing session and native checks verified selection without invented completion.
Prior 8009 four-step/zero-destination checks are a separate receipt from positive
identity/metadata/schedule/AI and narrow/large-text widget fixtures. No real AI/upload/post request was
performed for native UI QA. Authorized source
`430f82ad1c493b5a8bcf1f51b007e2a7604dae1e` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38200231563` passed Backend
and Mobile. No remote APK build was requested; local 8012 was unchanged in that delivery. Render
specific-commit deploy `dep-db65d08473hc73d6fp50` is Live at 10:41:35 GMT+7;
16 existing migrations have none pending and health/readiness return HTTP 200
with database/queue ready. This adds no API/schema/config/dependency change;
social publishing stays disabled and the memory queue is unchanged. Source
identity comes from Render/CI checkout, not health responses. Details:
`docs/superpowers/plans/2026-10-12-create-post-guided-ux.md`.
The existing connection lookup gains owner/request generation guards so late
responses cannot restore another account's identity or finish a newer load.
Identity labels are withheld while loading, on error or on owner mismatch;
neither lifecycle motion handling nor this guard adds a network request.

The full-screen Mobile composer has four UI steps: clip, caption, connected
destinations, and inline review/time/send with one explicit confirmation.
Local poster/full-screen playback, navigation between steps and editing the
summary do not create uploads/posts or use post quota. AI caption generation
still requires an explicit user action and uses the existing caption endpoint
and paid-plan gates. Local draft Save and the changed-form exit prompt remain
separate from posting.

This presentation revision changes no endpoint, request/response field, supported
platform, provider mapping, package price/rule, schema or environment flag, and
requires no database migration. Mobile still validates the actual target
account and complete `platformSettings`, persists the owned submission before
publishing side effects, and retries with the same `clientRequestId`. Existing
readiness, upload, post, scheduling and truthful delivery-result contracts below
remain authoritative.

Mobile publish drafts are local files, not API resources. The app copies the
draft video, optional cover, and manifest to app-owned Application Support
storage under a stable authenticated user ID (the Firebase UID with real
authentication). Saving a draft does not call this API,
R2, PostPeer/social providers, the publish queue, or post-quota accounting. The
backend therefore has no `PostStatus.DRAFT`; `GET /posts` exposes only server-side
post lifecycle records. Local drafts do not sync between devices and may be
included in an operating-system backup according to device settings.

Do not confuse that local draft with a provider draft. TikTok
`INBOX_DRAFT` and Facebook `PAGE_DRAFT` are delivery choices executed only after
the user presses Post. They perform readiness/upload/post/queue/provider work and
consume a post unit, then leave the resulting media as a draft at that provider.

Migration `20260811130000_add_platform_publish_configuration` adds nullable
`Post.platformSettings` and internal `Post.platformTargets` JSONB snapshots,
plus nullable `PlatformPublish.deliveryOutcome` and internal
`PlatformPublish.providerPostId`. Nullable columns keep existing rows readable;
their compatibility rules are described below.

Supported platform values:

```text
TIKTOK
YOUTUBE_SHORTS
INSTAGRAM_REELS
FACEBOOK_REELS
THREADS
```

`THREADS` (since 2026-12-01) is accepted only with `SOCIAL_PUBLISHER=postproxy`;
every other mode answers `409 PLATFORM_NOT_AVAILABLE`. See "Threads" under
"Devices And Social Connections".

`FACEBOOK_REELS` is retained for mobile/API compatibility. From the 2026-10-24
contract update, the server always sets PostPeer `platform: 'facebook'` with
`platformSpecificData.contentType: 'reel'`. It requires a video and never falls
back to a Page feed video. Existing `publishMode: PUBLISH|PAGE_DRAFT` and
explicit optional `isAiGenerated` remain unchanged; `PAGE_DRAFT` still sends
`published: false` and requires provider-confirmed draft delivery. Real-account
E2E must verify Page Reel delivery before production claims.

No new client fields, environment variables, or database migrations are needed.
After deploying the updated publisher, existing queued/scheduled
`FACEBOOK_REELS` jobs also request Page Reels while retaining their accepted
settings and immutable target snapshots. Page Video duration/width limits must
not be treated as Reel limits; the provider validates the actual media.

### `GET /posts`

Returns posts for the authenticated user, with `Cache-Control: private,
no-store`. Plain `GET /posts` keeps its existing payload and order (at most
2000 posts, see "Unpaged lists" below) and does not sign media URLs. Optional
query parameters:

| Parameter | Behavior |
| --- | --- |
| `scheduled=true` | Retain the existing scheduled-post filter |
| `includeMedia=true` | Add available signed preview URLs for this owner's objects only |
| `limit=<positive integer>` | Return newest-created posts first, capped at 50; invalid, zero, fractional, duplicate or unsafe-integer values return `400 INVALID_POST_LIMIT` |
| `pageSize=<1-100>` | Since 2026-10-24: return one cursor page, newest created first (`createdAt` desc, then `id` desc), and add `nextCursor` |
| `cursor=<nextCursor>` | Continue after the page that returned this cursor; `pageSize` defaults to 50 when omitted |
| `activeSince=<RFC 3339 time>` | Since 2026-10-25, paging only: keep posts created, scheduled or published at or after this time. Calendar passes the start of the oldest period it shows; pass the same value on every page |
| `waitingReminders=true` | Since 2026-12-23, with `limit` or `includeMedia=true` and without `scheduled=true` only: add `waitingReminderPosts`, the caller's reminder posts that were pushed and wait for the member's answer (see "Waiting reminder posts" below) |
| `upcoming=true` | Since 2026-11-28, with `scheduled=true` only: return just the caller's waiting (`QUEUED`) posts scheduled at or after server time minus 2 minutes, earliest `scheduledAt` first, at most 10 (see "Upcoming posts" below) |

Upcoming posts (2026-11-28, local candidate): Home's next-post card requests
`scheduled=true&upcoming=true` instead of the owner's whole scheduled history.
Published, partly published, failed, sending, cancelled and post-now posts are
left out. The 2-minute allowance covers small clock differences; clients still
compare `scheduledAt` with their own clock. An explicit `limit` of 1-50 changes
the cap (larger values are held at 50; invalid values return
`400 INVALID_POST_LIMIT`), `includeMedia=true` still adds preview URLs, and
combining it with `pageSize`/`cursor` returns `400 INVALID_POST_PAGE`. Each post
has exactly the same fields as in the full list, and there is no `nextCursor`.
`upcoming=true` without `scheduled=true` is ignored. Requests without
`upcoming=true` are unchanged. An older server ignores the unknown parameter
and returns the full scheduled list, which the app filters itself, so the app
sends no `limit` with it (an older server would apply `limit` to the newest
created posts instead). No migration; deploy order does not matter, though the
saving needs this API. The Postgres read filters on the owner, status and
`scheduledAt` without `ORDER BY`/`LIMIT` and sorts in the API, so it cannot
walk the global `(status, scheduledAt, id)` index across every owner.

Waiting reminder posts (2026-12-23): Home's "waiting for you to post" card was
filled from the 15 newest posts, so a reminder made before them never showed,
although it was already waiting and expires after 7 days without giving its
post credit back. Home now asks for them in the same request
(`includeMedia=true&limit=15&waitingReminders=true`). `posts` keeps its rule and
its limit; `waitingReminderPosts` holds at most 50 posts, newest created first,
each with exactly the fields of the same post in `posts`, and `[]` when none
waits. A post leaves the list once every one of its reminder channels has an
answer or expired. Other forms of the request ignore the parameter, and so does
an older server; the app then looks for waiting posts among `posts`, as before.

Cursor pages (2026-10-24) let Calendar read history in bounded requests. A
paged response adds `"nextCursor": "<opaque string>"`, or `null` on the last
page. Clients pass the value back unchanged and must not parse it. Each page is
one owner-scoped keyset query of at most `pageSize + 1` rows on the
`(userId, createdAt)` index, so a forged cursor can only move within the
caller's own posts. Posts created after the first page do not shift later
pages. `scheduled=true` combines with paging. A `pageSize` outside 1-100, a
malformed cursor or `activeSince`, `activeSince` without paging, or paging
combined with `limit` or `includeMedia` returns `400 INVALID_POST_PAGE`. The API
does not sign cursors: a hand-built cursor in the right format is accepted, but
it only moves the position within the caller's own posts.

Unpaged lists: plain `GET /posts` and `GET /posts?scheduled=true` without
`pageSize`, `cursor`, `limit`, `includeMedia` or `upcoming` (the form older
installed builds read their Calendar with) return no `nextCursor` and at most
2000 posts (`legacyPostListMaxPosts`): the 2000 newest created. The plain list
is newest created first, as before; the scheduled list keeps answering
earliest `scheduledAt` first. 2000 is above the 20 pages of 100 the current
Calendar reads at most, so no member sees fewer posts than in the current app,
while one request can no longer read an unbounded history. A new app talking
to an older API gets the complete list (the old API ignores the unknown
parameters and returns no `nextCursor`), which the app treats as the last
page.

Media opt-in without a limit defaults to 50 posts. Home requests
`includeMedia=true&limit=15` (`limit=3` before 2026-12-08): it shows three
rows, and posts sent together share one row (see "Post send groups" under
`POST /posts`), so it reads up to five posts per row. The website's Home reads
`limit=30` for its six rows. A valid owned cover produces optional
`coverImageUrl`; otherwise an available owned clip produces optional `videoUrl`.
Since 2026-11-17 a post whose files were deleted by media retention (see "Post
media retention" under `POST /posts`) carries optional `mediaDeletedAt` (ISO
time) and never gets `coverImageUrl` or `videoUrl`; clients keep their own
still if they have one. Older clients ignore the new field.
Since 2026-11-18 a post with a stored `thumbnailS3Key` (see "Post thumbnails"
under `POST /posts`) also gets a signed `thumbnailUrl` with `includeMedia=true`,
including after `mediaDeletedAt` is set: thumbnails are not deleted by media
retention. Without `includeMedia=true` no thumbnail link is signed. Older
clients ignore the field.
Since 2026-11-27 each post carries optional `accountSet` (1..10), the account
set it goes to, so Calendar can keep each set's posts apart (see "Post account
set" under "Account sets"). Older clients ignore it.
Since 2026-12-08 a post created with `sendGroupId` (see "Post send groups"
under `POST /posts`) carries it on every read (`GET /posts`, `GET /posts/:id`,
the create response and replays); posts without one leave the field out.
Older clients ignore it.
The API uses the existing storage adapter's signed download access, accepts
safe HTTP(S) URLs, and bounds each signing attempt to 1.5 seconds. A missing,
unsafe or failed URL is omitted while retaining the post. A successful cover
does not also sign the clip. Neither query grants access to another owner's
keys. These previews do not add cursor pagination; use `pageSize`/`cursor`.
Since 2026-10-24 (security Batch 5) limited and media requests ask the store for
only that many newest posts (`take` in Postgres) instead of reading the whole
history first. Plain `GET /posts` reads at most the 2000 newest posts the same
way (see "Unpaged lists" above); Calendar in new app builds uses the cursor
pages above. The Prisma post store refuses a list without a `userId`.

Response:

```json
{
  "status": "ok",
  "posts": [
    {
      "id": "post-1",
      "platformResults": [
        {
          "postId": "post-1",
          "platform": "TIKTOK",
          "status": "PUBLISHED",
          "externalPostId": "https://www.tiktok.com/@seller/video/123",
          "deliveryOutcome": "PRIVATE",
          "publishedAt": "2026-07-15T04:00:00.000Z",
          "views": 0,
          "likes": 0
        }
      ]
    }
  ]
}
```

`platformResults` is assembled only from results belonging to the authenticated
user's returned post ids. A failed platform result can contain `errorMessage`;
the response does not expose another user's publish records.

`deliveryOutcome` on a `PUBLISHED` result is `LIVE`, `PRIVATE`, `UNLISTED` or
`DRAFT`. `DRAFT` means the media was left as a draft at the provider (TikTok
`INBOX_DRAFT`, Facebook `PAGE_DRAFT`), not published; a TikTok Inbox draft is
confirmed only by a TikTok Inbox receipt and never by a messages URL, and an
Inbox receipt cannot confirm a Direct Post. `PRIVATE` for TikTok means
`SELF_ONLY`; `LIVE` means published to the chosen audience, which is not
necessarily public. `errorMessage` holds fixed, safe text, never a raw provider
message: the caption-rule message for a `PLATFORM_CAPTION_INVALID` failure,
fixed TikTok texts for changed or unreadable publishing options and for a TikTok
frame-rate rejection, an "outcome could not be confirmed" text, or a generic
failure text. Post objects also carry `updatedAt`, which
`PATCH /posts/:id/caption` uses for optimistic concurrency.

Since 2026-10-24 a scheduled post whose owner's plan is `BASIC` when it comes
due (for example a subscription expired, was refunded, or a trial ended) is not
sent. The post becomes `FAILED`, and each selected platform gets a `FAILED`
result with `errorMessage: "PAID_PLAN_REQUIRED"`. Since 2026-12-06 the post
units charged when it was accepted are returned (each result carries
`refunded: true`), as PostProxy's schedule guard already did. Post-now posts and
downgrades between paid plans are unaffected.

Renewal grace (2026-12-10): the scheduled-publish plan checks (in-process
scheduler, BullMQ worker, PostProxy outbox and schedule guard, direct TikTok)
count a paid plan whose stored subscription is still `ACTIVE` for 24 hours past
its stored `currentPeriodEnd`, because Google Play renews at the period end and
RevenueCat's `RENEWAL` can arrive minutes or hours later. Bought extra account
sets whose stored row is `ACTIVE` and set to renew get the same 24 hours past
their access end (not once renewal is off, on `BILLING_ISSUE`, or `EXPIRED`).
Any plan status other than `ACTIVE` (expiry, refund, hold) ends the grace at
once. The plan row does not record a turned-off renewal, so a member who
cancelled keeps scheduled posts until RevenueCat's `EXPIRATION`, at most 24
hours. Every other plan read (quotas, billing routes, post creation) keeps the
stored end.

The 2026-10-18 Mobile publishing-activity follow-up uses these existing reads
and result fields. Home refreshes recent posts every 30 seconds only while a
loaded post is `PUBLISHING` and its owner, foreground, active-tab and current-route
guards allow it. Calendar retains its existing visible `QUEUED`/`PUBLISHING`
polling. Post detail was a navigation snapshot at that release; the separate
2026-10-21 candidate below adds a single-post GET. No response field, schema, flag, dependency,
entitlement or migration is added. Mobile targeted tests pass 145/145, full
Flutter passes 2,437 with two optional previews skipped, and analysis has no
issues. Release CI builds APK 12026 with the existing Test Store settings; APK
inspection, guarded native update and read-only screen smoke checks pass.
Staging deploy `dep-dba83jqjnfac73enqm40` is Live at `1cf755e`, whose API tree is
identical to release candidate `5c83b3a`; it also delivers main's earlier
backward-compatible YouTube-title route fix. No new migrations are required;
startup reports 20 migrations and none pending, and health/readiness return 200.
New provider publication and native active-sending/FPS are not claimed. See the
[publishing-motion plan](docs/superpowers/plans/2026-10-18-publishing-motion.md).

### `GET /posts/:id` (2026-10-21 usability follow-up)

Requires the existing Bearer authentication. Returns only the exact post owned
by that authenticated user, with `Cache-Control: private, no-store`:

```json
{ "status": "ok", "post": { "id": "post-1", "status": "PUBLISHING", "platformResults": [] } }
```

The actual `post` retains the existing public post fields. Optional
`includeMedia=true` adds safe signed `videoUrl` and `coverImageUrl` independently
when their objects belong to this owner and were not deleted by media retention
(then the post carries `mediaDeletedAt` instead, since 2026-11-17). Since
2026-11-18 it also adds a signed `thumbnailUrl` for a stored `thumbnailS3Key`,
whether or not `mediaDeletedAt` is set. Signing is best-effort and bounded by
the same preview helper as the list endpoint. Missing, failed or unsafe preview
URLs are omitted; the owned post still returns successfully. No provider refresh,
post creation, queue change or quota consumption occurs.

Post stats (2026-12-01, local candidate): while `POST_STATS_SYNC=on` and the
member's effective plan includes stats (Starter, Pro, Business, purchase or
trial), each `platformResults` entry that has stats gains an additive
`stats` object with the latest totals read from PostProxy:

```json
{ "platform": "TIKTOK", "status": "PUBLISHED", "stats": {
  "views": 1523, "likes": 102, "comments": 15, "shares": 6,
  "unavailable": [], "updatedAt": "2026-12-01T08:00:00.000Z" } }
```

`unavailable` lists the numbers the platform never reports (YouTube:
`["shares"]`; the app shows "—"). `updatedAt` is when PostProxy recorded the
numbers. Entries without stats, Basic members and the switch off answer
exactly as before (no `stats` key). A failed stats read never fails the post
read. See "Post Stats".

First comment status (2026-12-18, local candidate): a `PUBLISHED` entry of a
PostProxy platform whose settings carry an automatic `firstComment` gains an
additive `firstComment` object once PostDee checks it (see "First comment
checks" under "PostProxy publishing"). `GET /posts` answers the same field:

```json
{ "platform": "TIKTOK", "status": "PUBLISHED", "firstComment": { "status": "PINNED" } }
```

| `status` | Meaning |
| --- | --- |
| `WAITING` | Still looking for the comment under the post |
| `POSTED` | The comment is up (on TikTok also while its pin is being asked for) |
| `PINNED` | TikTok only: the comment is up and pinned |
| `PIN_FAILED` | TikTok only: the comment is up but could not be pinned |
| `NOT_POSTED` | The comment did not go up; the member can copy it and paste it under the post |
| `UNCONFIRMED` | The comment was not found when the checks ended; the member should look and paste it if it is missing |

The key is absent for a platform without a first comment, a reminder,
PostPeer or direct TikTok platform, a platform that is not `PUBLISHED`, a
platform published before this change, and a platform whose comments PostProxy
cannot list (`UNCHECKED` internally). Older apps ignore it. No comment text is
ever returned here (the text stays in `post.platformSettings`).

Missing and foreign IDs both return `404` with
`{ "status": "error", "code": "POST_NOT_FOUND", "message": "Post not found" }`.
Mobile treats only that explicit code as an unavailable record. A generic 404
from an older deployment remains an error, preserving the visible snapshot.
The existing `GET /posts` contract is unchanged. Deploy this API before the
updated Mobile detail/recovery/notification navigation. No migration is needed.

The 2026-10-21 Calendar-cover follow-up reuses this already implemented endpoint
without a contract change. Calendar keeps metadata-only `GET /posts` with no
preview limit and retains existing `coverImageS3Key` and `coverFrameTimeMs`.
Selected-day rows with a stored image or video key may request
`GET /posts/:id?includeMedia=true`. Mobile prefers `coverImageUrl`; only an older
post without an image key may use that owned read's signed `videoUrl` for
bounded, static extraction of the saved frame, defaulting to frame time zero
when the selection is absent. List metadata cannot supply an arbitrary fallback
video URL. Mobile's bounded loopback proxy fetches HTTPS ranges through Dart
with normal TLS verification, then streams them to the existing native extractor
over local HTTP. This is not a new backend route or public video proxy. There is
no video player, though extraction can fetch remote video data. Missing/failed previews leave the
post visible with a placeholder.

New Mobile submissions use the existing optional cover upload/post fields to
retain chosen images on all four supported destinations. Historical non-Meta
upload receipts without an image key keep their original retry identity. This
adds no provider thumbnail capability, endpoint, quota charge, public storage,
migration or backend deployment. The user authorized main integration and
GitHub push on 2026-10-21; this Mobile release requires no manual API deployment.
See the
[work record](docs/superpowers/plans/2026-10-21-calendar-post-covers.md).

### Account mutation boundary for stateful reads

Authenticated writes retain the existing owner mutation/deletion barrier and
active-owner checks. The same guard covers `GET`/`HEAD` `/social-connections`,
`/billing/subscription` and `/uploads/:uploadId`, because these reads can
reconcile durable state. Guard matching normalizes case and trailing slashes
to match Express's existing route behavior; alternate spellings cannot bypass
the deletion boundary. The barrier drains through handler response completion,
including an upload-status read in progress when account deletion starts.
Ordinary reads and unauthenticated requests remain outside this guard path.

Main's individual Prisma-backed routes already ensure User rows after their
own validation/quota gates. That preparation is preserved without a duplicate
generic middleware upsert, new public user endpoint or new preparation error
contract. Managed uploads retain their separate owner transaction.

### `POST /posts`

Creates a queued post and hands it to the publish queue.

The optional `platformVideoS3Keys` (since 2026-11-22) gives single platforms
their own copy of the video, for example a 9:16 padded copy of a landscape
clip for Facebook Page Reels and YouTube Shorts. See its rule below.

Request:

```json
{
  "caption": "Try this product today. #PostDee",
  "videoS3Key": "uploads/local-dev-user/upload-id/demo-video.mp4",
  "coverImageS3Key": "uploads/local-dev-user/cover-upload-id/post-cover.jpg",
  "coverFrameTimeMs": 4200,
  "thumbnailS3Key": "uploads/local-dev-user/thumb-upload-id/postdee-thumbnail.jpg",
  "platforms": ["TIKTOK", "YOUTUBE_SHORTS"],
  "platformVideoS3Keys": {
    "YOUTUBE_SHORTS": "uploads/local-dev-user/portrait-upload-id/portrait.mp4"
  },
  "scheduledAt": "2026-06-06T10:00:00.000Z"
}
```

Rules:

- Optional `accountSet` (1..3, or 1..10 while paid extra account sets are on)
  picks the account set the whole post goes to;
  missing means the primary set. See "Account sets" for the errors
  (`400 ACCOUNT_SET_INVALID`, `409 SOCIAL_ACCOUNT_LOCKED`) and
  `platformAccountNames` in the response. Since 2026-11-27 the post keeps the
  set it goes to and the response names it as optional `accountSet` (see "Post
  account set" under "Account sets").
- **Post send groups (2026-12-08).** Optional `sendGroupId` (1-128 ASCII
  letters, digits, `.`, `_`, `:` or `-`, the `clientRequestId` characters)
  ties together the posts that one tap of Send creates as one post per
  channel: a clip trimmed for some channels, or channels with their own
  times. The app sends the draft's own request id, and each channel's
  `clientRequestId` is that id plus `:<PLATFORM>`. The post keeps it and every
  read returns it, so post lists show the channels of one send that go at the
  same time as one row. It is display only: not part of the publishing
  intent, so a replay with another or no `sendGroupId` answers with the
  accepted post and its own group, and it never changes what is posted,
  charged or counted. A non-string, empty, too long or otherwise malformed
  value returns `400 INVALID_SEND_GROUP_ID` and creates nothing; `null` or a
  missing field means no group. Read-only submission recovery ignores it.
  Older apps never send it, so their posts have none.
- When `SOCIAL_PUBLISHER=disabled`, the route returns `503` with
  `SOCIAL_PUBLISHING_UNAVAILABLE` before managed-upload readiness checks,
  subscription/quota reads, user/post persistence, or queue enqueue.
- `caption` must be a string; `videoS3Key` and at least one valid platform are
  required. A trimmed empty caption is accepted only when the sole destination
  is `YOUTUBE_SHORTS` and `platformSettings.YOUTUBE_SHORTS` contains a valid
  explicit title and all required visibility, audience and synthetic-media
  settings. Other destinations still require a nonempty caption.
  The same exception applies to accepted replay and read-only submission
  recovery; changed immutable intent still conflicts with the original request.
- YouTube title auto-fill is a Mobile behavior, not a new API field: an empty
  local `youtubeTitle` is resolved before review/submission into the existing
  `platformSettings.YOUTUBE_SHORTS.title`. The automatic title uses the first
  sentence of the first nonempty caption line, removes `<`/`>`, and is limited
  to 100 Unicode code points. An explicit custom title is preserved across
  caption edits and must pass the existing title validation. The full caption
  remains the description, with its existing length/character guards unchanged.
  In the 2026-10-23 advanced-caption mode, automatic title derivation and
  description validation use YouTube's effective override when present.
  No database migration or top-level `youtubeTitle` request field is added.
  Local automated verification passes; [results and delivery limits](docs/superpowers/plans/2026-10-18-unified-platform-settings.md#youtube-title-follow-up-2026-10-18-local-implementation)
  include APK12025 build/install and basic Home launch. Entitlement loading,
  exact updated API deployment and real publication remain unverified; the
  blank-caption exception requires the updated API.
- `videoS3Key` must be an upload key owned by the authenticated user, using the `uploads/<user-id>/<upload-id>/<file>` shape returned by `POST /uploads`.
- `coverImageS3Key` is optional. When present, it must be an owner-scoped
  completed JPEG or PNG managed upload no larger than 2 MiB.
- `coverFrameTimeMs` is optional and must be a non-negative 32-bit integer. It
  records the selected source-video frame in milliseconds.
- A managed multipart upload must have status `COMPLETED` before its
  `videoS3Key` or `coverImageS3Key` can be used. Legacy owner-scoped video keys
  remain accepted only while the server is in `legacy` or `dual` rollout mode.
- A new post whose `videoS3Key`, `coverImageS3Key` or a `platformVideoS3Keys`
  value was already deleted by media retention gets `409 UPLOAD_MEDIA_EXPIRED` before any quota is used. A
  replay of the original `clientRequestId` is answered as before (2026-11-17).
  The check runs again inside the owner-locked insert, so a file given up
  while the request is in flight is refused too (2026-11-17, second change).
  Since 2026-11-22 the same answer covers a file of a deleted post whose
  deletion has started, and since 2026-12-03 an upload no post used whose
  deletion has started (see "Unused uploads"). A `thumbnailS3Key` of such a post gets
  `409 POST_THUMBNAIL_INVALID` instead, so the app sends the post again
  without it.
- **Post media retention (2026-11-17):** the API deletes a post's video and
  cover files (and, since 2026-11-22, its `platformVideoS3Keys` copies) from storage 7 days after the post finished (`PUBLISHED`,
  `PARTIAL_PUBLISHED` or `FAILED`; the finish time is the post's last update).
  A file is deleted only when every post of the owner that uses it has finished
  at least 7 days ago, so a post still waiting (scheduled up to 30 days ahead)
  or sending keeps its file. Owners being deleted are skipped; account deletion
  removes their files. Store-link images are never touched. The post row stays
  and gets `mediaDeletedAt`, which is set before the files are deleted and is
  never cleared; if a deletion fails part way, later runs retry it until it is
  recorded (internal `mediaPurgedAt`, not returned by the API). The sweep runs
  in the API process two minutes after start and then every 30 minutes, at
  most 10 batches of 50 posts per run for retries and again for new posts, and
  logs counts only (`Post media expired` with `posts` and `retried`, or
  `Post media expiry incomplete` with code `POST_MEDIA_EXPIRY_INCOMPLETE`). The 7 days are fixed in code
  (`postMediaRetentionDays`). Mobile shows its own message in every interface
  language for `409 UPLOAD_MEDIA_EXPIRED` (nothing was sent or charged; send
  again), drops the draft's upload receipt and saves the draft without it, so
  the next send uploads the clip from the phone again (2026-12-03); the web
  composer forgets its upload the same way. The in-app privacy policy and
  `docs/PRIVACY_POLICY*.md` state the 7-day rule.
- **Files of deleted posts (2026-11-22):** `DELETE /posts/:id` (and the other
  ways a waiting post is cancelled: a channel whose account left, or a post
  rolled back after the publish queue refused it) records every file the post
  named, its video, each `platformVideoS3Keys` copy, its cover and its
  thumbnail, as released, in the same owner-locked transaction that deletes
  the row. The request never calls storage. The same retention sweep, after
  its post phases, deletes a released file once it was released at least 24
  hours ago (`releasedPostMediaGraceHours`) and no post of the owner, in any
  status, names the file any more; when a post still names it (for example
  the black-bar copy another channel's post uses, or one upload shared by
  per-channel posts) the release is dropped and that post's own lifecycle
  (media retention, or its own deletion) owns the file. A member who deletes
  a scheduled post and posts the same saved upload again within the 24 hours
  keeps the file. The deletion is claimed under the owner lock before storage
  is called and the claim is never undone; failed deletions are retried by
  later runs until recorded, and after a failure a run claims nothing new.
  It logs counts only (`Released post media deleted` with `files` and
  `retried`; failures count in `Post media expiry incomplete`). Owners being
  deleted are skipped. Posts deleted before this change left no record, so
  their files are not found by it.
- **Unused uploads (2026-12-03, owner decision):** a `COMPLETED` managed
  upload that no post of its owner names (an upload whose post was never
  sent, an AI caption clip or frame, an abandoned draft) is released for
  deletion 7 days after it completed (`unusedUploadReleaseDays`, fixed in
  code; `modules/uploads/unusedUploadRelease.ts`). The managed-upload sweep,
  which the API process runs every 10 minutes, walks completed sessions in
  completion order after a `BackgroundJobCursor` row (`unused-upload-release`,
  at most 5 batches of 200 per run, using the `ManagedUploadSession`
  `(status, completedAt, id)` index) and records each such file in
  `ReleasedPostMedia`, skipping owners that are gone or being deleted, files
  a post names (video, portrait copy, cover, thumbnail or any
  `platformVideoS3Keys` value) and store link images. From there the files
  of deleted posts rule above applies: after its 24 hours of grace the
  retention sweep checks again under the owner lock that no post names the
  file, deletes it and keeps the record, so a later post naming it gets
  `409 UPLOAD_MEDIA_EXPIRED`. A post made with the upload before then keeps
  the file. The file is therefore deleted about 8 days after its upload
  completed; the session row stays. It logs counts only
  (`Unused uploads released` with `count`). No request or response shape
  changed.
- **Post thumbnails (2026-11-18):** `thumbnailS3Key` is optional. It is a
  small display-only still the app shows for the post (the app's 288x512 JPEG,
  uploaded with `purpose: "post-thumbnail"`). It must be an owner-scoped key,
  its own upload (not the request's `videoS3Key` or `coverImageS3Key`), and, for
  a managed upload, a `COMPLETED` `image/jpeg` of at most 256 KiB. Any problem
  with it returns `POST_THUMBNAIL_INVALID` (`400` malformed or same as the
  video/cover, `403` another owner's key, `409` upload not ready or not a small
  JPEG) before anything is stored or charged; Mobile then sends the same post
  again without the thumbnail, so a thumbnail never blocks a post. It is never
  sent to a platform and is not part of the publishing intent: a replay of an
  accepted `clientRequestId` with another, a malformed or no thumbnail returns
  the accepted post unchanged, and `POST /posts/submissions/recover` ignores
  it. Media retention never deletes it, so `GET /posts` and `GET /posts/:id`
  with `includeMedia=true` keep returning a signed `thumbnailUrl` after
  `mediaDeletedAt` is set. Account deletion removes it with the owner's other
  files (`uploads/<owner>/`). Posts of one upload sent per channel
  (`<request id>:<PLATFORM>`) carry the same key. Older clients that send no
  thumbnail keep working, and posts whose files were deleted before this
  change get no thumbnail. Deploy order: API (migration
  `20261118090000_post_thumbnail`, one nullable column) before the app that
  sends it; an older API ignores the field.
- **Platform video files (2026-11-22, local candidate):**
  `platformVideoS3Keys` is optional. It is an object whose keys are platform
  values from this request's `platforms` and whose values are upload keys. The
  publish worker sends each platform `platformVideoS3Keys[platform]` when
  present and `videoS3Key` otherwise, for posts sent now and for scheduled
  posts claimed later (the worker reads the map from the stored post). One key
  may serve several platforms (Mobile sends one 9:16 padded copy to both
  `FACEBOOK_REELS` and `YOUTUBE_SHORTS`). Rules:
  - `null`, an absent field and `{}` all mean "no map": every platform gets
    `videoS3Key`, exactly as before. Older clients never send it.
  - It must be an object; every key must be a platform in `platforms` and every
    value a non-empty string that is neither `videoS3Key` nor
    `coverImageS3Key`. Otherwise `400 INVALID_PLATFORM_VIDEO_KEYS` before any
    upload check, quota use or storage.
  - Every distinct value goes through the same checks as `videoS3Key`: owned by
    the caller (`403` with the same body as a foreign `videoS3Key`), a
    `COMPLETED` managed upload (the same managed-upload error codes, for
    example `UPLOAD_NOT_READY`), and not deleted by media retention
    (`409 UPLOAD_MEDIA_EXPIRED`). A `thumbnailS3Key` equal to one of them is
    `400 POST_THUMBNAIL_INVALID`.
  - It is part of the idempotent publishing intent. A replay or
    `POST /posts/submissions/recover` must send the same map: without
    `mediaContentFingerprint` on both sides the same platforms with the same
    keys; with matching fingerprints the same platforms (a retry may have
    re-uploaded the copies under new keys). Anything else is
    `409 IDEMPOTENCY_KEY_REUSED`.
  - The response's `post` echoes it when present. No existing response field
    changed. Publish jobs keep the map internally; public `publishJob` objects
    do not show it.
  - Media retention and the opt-in post-publish cleanup delete every distinct
    key in the map together with `videoS3Key` and the cover, and a file used
    by another post as its video, cover or platform copy is kept while that
    post still needs it. The server thumbnail is still made from `videoS3Key`.
    Removing a platform from a queued post keeps its map entry so retention
    still deletes that file; the worker reads only entries of remaining
    platforms.
  - Deploy order: API first (migration
    `20261122120000_post_platform_video_keys`, one nullable `JSONB` column,
    and any separate worker), then the Mobile build that sends the field. An
    older API ignores the field and would send `videoS3Key` everywhere.
- The same completed `videoS3Key` (and `coverImageS3Key`) may be used by more
  than one post of the same user; the API does not refuse a key that another
  post already uses. Each such post needs its own `clientRequestId`: a second
  request under the same id never creates a post; it is answered as a replay
  of the first post or with `409 IDEMPOTENCY_KEY_REUSED`.
  Mobile's per-channel schedule creates one post per platform this way, with
  `clientRequestId` `<draft request id>:<PLATFORM>`.
- If `scheduledAt` is present, it must use the RFC 3339 shape
  `YYYY-MM-DDTHH:mm:ss(.fraction)?(Z|±HH:mm)` with a valid calendar date and
  timezone. The API normalizes it to UTC. It must be strictly after the server's
  current time, cannot be more than 10 days ahead for Starter, 15 days for Pro
  or 30 days for Business (since 2026-12-09; 14, 30 and 30 before), and the
  user must have one of those paid plans. The window is a rolling
  number of 24-hour days, inclusive at its upper boundary.
- Basic users must have a verified phone number before using the free quota.
- Basic has no monthly allowance (since 2026-12-07; 3 a month before): after
  phone verification it may use the one-time welcome grant, 5 post units over
  posts created in the grant's 30-day window (see "Free plan welcome
  credits").
- Starter is limited to 120 post units per month.
- Pro is limited to 250 post units per month.
- Business is limited to 700 post units per month (since 2026-12-09;
  unlimited from 2026-11-24, 400 before) and, like Pro, may schedule up to 30
  days ahead.
- Every plan is limited to 15 posts per connected account per platform in any
  rolling 24 hours, and 5 TikTok inbox drafts within those
  (`409 PLATFORM_DAILY_LIMIT_REACHED`; see "Package rules (2026-11-24)").
- Repeated platform values are collapsed before quota accounting, persistence,
  and queueing. Post units count unique selected platforms, not post rows.
- The monthly-unit check and post insert are one atomic store operation; Prisma
  uses a serializable transaction and retries write conflicts before rechecking.
- Optional `clientRequestId` (1-128 ASCII letters, digits, `.`, `_`, `:` or
  `-`) makes the request idempotent, and optional `mediaContentFingerprint` (a
  lowercase 64-character SHA-256 hex digest that the app computes for the
  prepared media) lets a replay match across new upload keys. Differing
  fingerprints conflict; when either side has none, the video and cover keys
  must match exactly. See the replay rules after the success response.

Per-platform settings (`platformSettings`, `platformSettingsVersion: 1`):

Omitting `platformSettings` keeps the historical defaults for installed
legacy clients. When it is present it must contain exactly one object per
selected platform and no other key, otherwise `400 INVALID_PLATFORM_SETTINGS`.
Each object accepts only these keys:

| Platform | Settings |
| --- | --- |
| `TIKTOK` | `{ "publishMode": "INBOX_DRAFT" }`, or Direct Post with all of `publishMode: "DIRECT_POST"`, `privacyLevel` (`PUBLIC_TO_EVERYONE`, `MUTUAL_FOLLOW_FRIENDS`, `FOLLOWER_OF_CREATOR` or `SELF_ONLY`), booleans `disableComment`, `disableDuet`, `disableStitch`, `brandContentToggle`, `brandOrganicToggle`, `isAigc` and `brandedContentPolicyConfirmed`, a positive `videoDurationSeconds`, `musicUsageConfirmed: true` and `creatorInfoRevision` (64 lowercase hex characters from `GET /social-connections/TIKTOK/publishing-options`). Branded content (`brandContentToggle: true`) needs `brandedContentPolicyConfirmed: true` and cannot use `SELF_ONLY`. Optional `firstComment` on a `PUBLIC_TO_EVERYONE` Direct Post with `disableComment: false` only (since 2026-12-17; see "Automatic first comment" below) |
| `YOUTUBE_SHORTS` | `title` (1-100 characters after trimming, no `<` or `>`), `visibility` (`private`, `unlisted` or `public`), and booleans `madeForKids` and `containsSyntheticMedia`. Optional `communityGuidelinesCertified`, if sent, must be exactly `true` and is otherwise ignored (see below). Optional `firstComment` with `madeForKids: false` only (since 2026-12-17; see "Automatic first comment" below) |
| `INSTAGRAM_REELS` | `shareToFeed` (boolean), optional boolean `isAiGenerated` and optional `firstComment` (since 2026-12-17; see "Automatic first comment" below) |
| `FACEBOOK_REELS` | `publishMode` (`PUBLISH` or `PAGE_DRAFT`), optional boolean `isAiGenerated` and optional `firstComment` (since 2026-12-17; see "Automatic first comment" below) |
| `THREADS` | `{}`, or optional `topicTag` (a string, or `null` for none). Stored without any leading `#` (every one is removed, with the spaces around them) and trimmed; it must then have 1-50 characters without `.` or `&` (`400 THREADS_TOPIC_INVALID`). Since 2026-12-01. Optional `firstComment` (since 2026-12-17; see "Automatic first comment" below) |
| `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP` | `{}`, or optional `firstComment` and `note` (since 2026-12-17; see "Reminder channels"). Each is a string, trimmed; empty after trimming is accepted and not stored; longer than 2,196 (`firstComment`; 2,200 until 2026-12-17's automatic first comment) or 1,000 (`note`) UTF-16 units after trimming, `null` or any other type is `400 INVALID_PLATFORM_SETTINGS`. Stored values are read back at any length |

- Every object may also carry `caption`, which replaces the shared caption for
  that destination only. TikTok, Instagram, Facebook and Threads overrides must
  be nonempty after trimming; a blank YouTube override is an explicit empty
  description. Absence means the shared `caption`. The effective text is part
  of the idempotent intent and is what the worker publishes.
- `isAiGenerated` is forwarded to PostPeer only when present, including
  `false`; absent, `false` and `true` are different intents. It is never
  inferred from an AI-written caption.
- **Automatic first comment** (since 2026-12-17, local candidate; TikTok,
  YouTube and Threads since round 3 the same day). `INSTAGRAM_REELS`,
  `FACEBOOK_REELS`, `TIKTOK`, `YOUTUBE_SHORTS` and `THREADS` take the post's
  one optional `firstComment`, which PostProxy posts as a comment under the
  post (`first_comment`, see "PostProxy publishing"). It is a string,
  trimmed; empty after trimming is accepted and not stored. On a new request
  it is `400 INVALID_PLATFORM_SETTINGS` when it is `null` or any other type,
  or longer than the platform's limit in UTF-16 units after trimming:

  | Platform | Limit | Also refused | When it appears |
  | --- | --- | --- | --- |
  | `INSTAGRAM_REELS`, `FACEBOOK_REELS` | 2,196 (PostProxy's Instagram limit) | Nothing more (a Facebook `PAGE_DRAFT` is refused anyway with the PostProxy publisher) | Right after the Reel is published |
  | `TIKTOK` | 150 (TikTok's limit) | An inbox draft (`publishMode: "INBOX_DRAFT"`), or a Direct Post with `disableComment: true` or a `privacyLevel` other than `PUBLIC_TO_EVERYONE` (such as the Only me posts of `POSTPROXY_TIKTOK_PRIVATE_ONLY`) | Once TikTok has finished moderating the video and it is public, which can take minutes to hours |
  | `YOUTUBE_SHORTS` | 2,196 (PostDee's own; YouTube takes 10,000) | `madeForKids: true` (YouTube turns comments off) | Once YouTube has finished processing the video |
  | `THREADS` | 500 (Threads' limit) | Nothing more | Right after publishing; if it fails the post stays published |

  An empty text is never refused, whatever the choices. Stored settings are
  read back at any length and with any choices. It is part of the idempotent
  intent (replays, send groups and submission recovery compare it) and comes
  back in `post.platformSettings`. The note to self stays reminder-only
  (`note` on automatic platforms is `400 INVALID_PLATFORM_SETTINGS`). Only
  PostProxy posts it: when the post would be published by another provider
  (`SOCIAL_PUBLISHER` is not `postproxy`, or the member posts through PostPeer
  under `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`) the request answers `409
  FIRST_COMMENT_NOT_AVAILABLE` before anything is stored, charged or queued;
  so does a TikTok first comment whose TikTok row PostDee's own TikTok runner
  would deliver (`TIKTOK_PUBLISHER=direct` with a direct TikTok account,
  checked right after the account lookup). The comment is never dropped.
  `GET /social-connections` says where it is available
  (`firstCommentEnabled`). TikTok adds it only for profiles connected on or
  after 2026-09-30 (PostProxy answers `422` for older ones); every PostDee
  PostProxy TikTok profile is newer, because PostDee moved to PostProxy in
  late 2026-11, so no older profile is expected. It cannot be changed after
  the post is created: `PATCH /posts/:id/caption` keeps editing only reminder
  first comments, and every edit, new time and publish now keeps it.
  PostProxy sends no webhook for a comment that failed, so since 2026-12-18
  (local candidate) PostDee checks it itself after the platform is
  published, pins it on TikTok, answers `firstComment.status` on the
  platform result and pushes the member when it did not go up (see "First
  comment checks" under "PostProxy publishing"). Deploy order: this API before app builds that send it; an older API
  build cannot read stored posts whose automatic platform settings hold
  `firstComment` (`INSTAGRAM_REELS` and `FACEBOOK_REELS` before the round-2
  build, also `TIKTOK`, `YOUTUBE_SHORTS` and `THREADS` before the round-3
  build), so a rollback must remove that key from stored settings first.
- YouTube `madeForKids` and `containsSyntheticMedia` are forwarded to PostPeer
  for every explicit YouTube object. `communityGuidelinesCertified` was a
  PostDee-only checkbox, removed on 2026-11-15; YouTube does not ask for it and
  it was never sent to PostPeer. New apps omit it. Installed older apps still
  send `communityGuidelinesCertified: true`, which is accepted; any other value
  is still `400 INVALID_PLATFORM_SETTINGS`. The key is not stored in the
  normalized settings, not returned, and not part of the idempotent intent, so
  a retry from an older or newer app with the same answers matches the original
  post. Posts stored before the change may still hold the key; they stay
  readable, and the key is dropped when their settings are next written (for
  example by `PATCH /posts/:id/caption`). The legacy private shapes
  `{ "visibility": "private" }` and `{ "visibility": "private", "title": ... }`
  are unchanged and do not accept the key. Deploy order: this API before a
  Mobile build that omits the key, because earlier APIs reject such a body.
- TikTok Direct Post: the API reads the creator info again before quota or
  enqueue, and the worker checks again before the provider call, including for
  scheduled posts. The settings must still fit it (`409
  TIKTOK_DIRECT_SETTINGS_INVALID` otherwise): an offered privacy level,
  interactions the account has disabled kept disabled, and
  `videoDurationSeconds` within both the creator's limit and 600 seconds.
  Privacy is never changed and Direct is never turned into Inbox. Persisted
  two-field `{ "publishMode": "DIRECT_POST", "privacyLevel": "SELF_ONLY" }`
  settings from older posts remain readable. With `SOCIAL_PUBLISHER=postproxy`
  there is no creator-info lookup: the settings must fit the fixed options of
  `GET /social-connections/TIKTOK/publishing-options` in that mode
  (`PUBLIC_TO_EVERYONE` only, any interaction allowed, at most 600 seconds),
  and the outbox checks them again before PostProxy (see "PostProxy
  publishing").
- TikTok Direct Post switch: explicit Direct Post settings (the full shape
  above, with `musicUsageConfirmed`) are accepted only while
  `TIKTOK_DIRECT_POST_ENABLED=true` (code default `false`; Staging `true`,
  Production `false` until the publishing provider's TikTok audit is approved).
  While it is off, a new explicit Direct Post answers `403
  TIKTOK_DIRECT_POST_DISABLED` before the creator-info lookup: no post is
  stored, no quota or credit is used and nothing is queued. An idempotent
  replay of a post accepted earlier under the same `clientRequestId` still
  answers as before. `INBOX_DRAFT` and the legacy two-field default that the
  API stores when an older client omits `platformSettings` are not affected.
  The worker applies the same switch to queued and scheduled deliveries: an
  explicit Direct Post fails for TikTok before any provider call (no creator
  info, no media URL, no CREATE), is never turned into an Inbox draft and keeps
  its privacy level. It is a permanent failure, not retried, and the platform
  result shows `TikTok Direct Post is not available right now. No video was
  sent to TikTok. Send it to TikTok as a draft instead.`

Caption limits are checked when a post is created (and on
`PATCH /posts/:id/caption`), before upload checks, quota or the provider; text is
never truncated. `400 PLATFORM_CAPTION_INVALID` carries `platform`, `reason`,
`message` and, for length reasons, `maxLength` and `unit` (`utf8_bytes` or
`utf16_units`):

| `reason` | Rule |
| --- | --- |
| `YOUTUBE_DESCRIPTION_INVALID_CHARACTERS` | The effective YouTube description contains `<` or `>` |
| `YOUTUBE_DESCRIPTION_TOO_LONG` | More than 5,000 UTF-8 bytes |
| `INSTAGRAM_CAPTION_TOO_LONG` | More than 2,200 UTF-16 units |
| `FACEBOOK_CAPTION_TOO_LONG` | More than 63,206 UTF-16 units |
| `THREADS_CAPTION_TOO_LONG` | More than 500 UTF-16 units (since 2026-12-01) |
| `CAPTION_TOO_LONG` | The shared caption or any override is longer than 63,206 UTF-16 units |

TikTok `DIRECT_POST` captions are limited to 2,200 UTF-16 units
(`400 TIKTOK_CAPTION_TOO_LONG`); the worker repeats that check and the
platform checks before sending. An accepted idempotent replay is matched
before these new-request checks.

Worker behavior:

- The publish worker claims a post by moving it from `QUEUED` to `PUBLISHING`
  before calling the platform publisher.
- PostPeer `202 pending/publishing` is not treated as success. The adapter polls
  `GET /v1/posts/{postId}` for roughly two minutes and records `PUBLISHED` only
  when the selected platform has a real `platformPostUrl` or `platformPostId`.
  It never fabricates an external id. Each PostPeer request times out after 60
  seconds (2026-10-27): a timed-out create is an unknown outcome (never
  resubmitted), and a timed-out status check counts as one unanswered poll.
- **Results that take longer (in-process scheduler, 2026-12-08):** when PostPeer
  accepts a platform, the scheduler saves it first as a `PUBLISHING` platform
  result with PostPeer's post id, then polls as above (the two minutes are also
  capped by the clock). A platform still processing after that stays
  `PUBLISHING`, and so does the post: no `FAILED` result, no push, and its
  post unit stays spent. A background check (at most every 30 s, 50 rows a
  pass) then reads PostPeer's status with `GET` only, never posting again: 1
  minute after the wait, then every minute for 15 minutes, every 5 minutes
  until 2 hours and every 10 minutes after that. Published records the usual
  receipt; a sure failure records the usual `FAILED` message and returns the
  unit; no final status 24 hours after PostPeer accepted it ends the platform
  with `Publishing result could not be confirmed. Check the platform before
  trying again.` and keeps the unit. When every platform has a final result,
  the post gets its final status and exactly one result push (since 2026-12-10
  also when the last platform's publish call ends after the background check
  already finished the others: the scheduler settles the post at once instead
  of waiting for the 15-minute restart pass). So `GET /posts`
  and `GET /posts/:id` may show a free (PostPeer) post as `PUBLISHING`, with
  `platformResults[].status` `PUBLISHING` for a platform still processing, for
  up to 24 hours. If the PostPeer id could not be saved, the wait ends in the
  earlier unknown outcome. PostProxy posts (`PENDING` rows) and the BullMQ
  worker are unchanged.
- **Restarts mid-publish (in-process scheduler, 2026-12-08):** at startup and
  on the same background pass, a free post still `PUBLISHING` more than 15
  minutes after it was claimed (no in-call publish runs that long) is finished:
  a platform without a saved PostPeer id or final result ends as "could not be
  confirmed" (unit kept), a platform with a saved id is left to the background
  check, and the post then gets its final status and one push. A post claimed
  24 hours or more before it is finished this way gets no push. Any other
  state is never guessed and still needs an operator
  (`PUBLISH_RECONCILIATION_REQUIRED`).
- The in-process scheduler publishes up to `PUBLISH_MAX_CONCURRENT` (default 4,
  configurable since 2026-11-17) posts of a due batch at once, so one slow
  provider publish does not hold back the rest. Polls still never
  overlap, `drain` waits for in-flight publishes and claims nothing new, and a
  post that reaches a final status has its in-memory queue job removed.
- A provider call is retried only for an explicitly safe error proving that no
  external post was accepted. A network/timeout or uncertain PostPeer outcome is
  not submitted again; clients must check the platform before a manual retry.
- A failure before any provider call (for example a database read after the
  claim) puts the post back to `QUEUED`, and the in-process scheduler tries it
  up to 3 times (1 s, then 2 s apart). An attempt that will be retried sends no
  push: the member gets exactly one `FAILED` push when the last attempt fails or
  the post cannot be put back in the queue, and the usual result push when a
  retry publishes (2026-12-03). A failure after a provider call started is never
  retried and pushes `FAILED` once. The BullMQ worker is unchanged.
- **Provider refusals (2026-11-18):** PostPeer answers that create nothing are
  `402` (PostDee's PostPeer credits used up), `429` (too many requests) and
  `503` (publishing unavailable; for TikTok Direct Post every `5xx` stays an
  unknown outcome). A `502` or `504` from the create call is a gateway answer
  that does not prove PostPeer created nothing, so since 2026-12-08 it is an
  unknown outcome for every platform ("could not be confirmed", unit kept, never
  sent again) instead of a sure failure. `429` and `503` are retried in place up to 3 attempts,
  waiting the `Retry-After` seconds when given (at most 15 s); `402` is not.
  When every platform of a post is still refused, the in-process scheduler puts
  the post back to `QUEUED` with its schedule unchanged: no platform result, no
  push notification, and the member keeps seeing it as waiting. It then starts
  no publishes for a while (`402`: 10 minutes; `503`: 1 minute; `429`: the
  `Retry-After`, 30 seconds to 10 minutes) and logs
  `Social publishing paused` with code `PUBLISH_PROVIDER_NO_CREDITS`,
  `PUBLISH_PROVIDER_UNAVAILABLE` or `PUBLISH_PROVIDER_RATE_LIMITED`; used-up
  credits are also reported to error monitoring for the owner. Since
  2026-12-08 a `401` (PostDee's PostPeer key refused, so nothing was created)
  is a refusal too: never retried in place, a 10-minute pause, code
  `PUBLISH_PROVIDER_UNAUTHORIZED`, reported to error monitoring; a `403`
  still fails only that post. Also since 2026-12-08, administrators (admin
  console owners and viewers) get a push when these refusals stop posts:
  at once for used-up credits or a refused key, and for `503` or `429` only
  after refusals have lasted 30 minutes with no post accepted (refusals more
  than 15 minutes apart start a new count); at most one push per reason per
  hour, never awaited by publishing. The title says free plan posts cannot
  be sent ("PostDee posts…" when every post goes through PostPeer); `data` is
  `type: team_publishing_paused`, `reason` and `publisher` (`FREE_PLAN` or
  `ALL`). Members see nothing, and one post's own failure never alerts. A post refused
  more than 24 hours after it was due (its schedule, or its creation for post
  now) fails as before. If at least one platform was accepted, the refused ones
  get `FAILED` results and the post `PARTIAL_PUBLISHED`, so nothing is posted
  twice. Post units are charged when a post is accepted, as before; a refused
  platform that later fails gets its unit back (see "Post units of failed
  platforms" below). The BullMQ worker keeps the old behaviour (refusals fail
  the post).
- **Post units of failed platforms (owner rule 2026-12-06):** a post credit is
  spent only on a platform that went out. The in-process scheduler and the
  BullMQ worker (PostPeer, which the free plan uses with
  `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`, and every post sent outside
  PostProxy) return the unit of a platform, once, when it failed for sure:
  any `FAILED` result except an unknown outcome (a network timeout, an
  unreadable answer, a `502` or `504` from the create call, or a post with no
  final status 24 hours after PostPeer accepted it, which may have been
  published), a scheduled post failed with
  `PAID_PLAN_REQUIRED`, and a post that ends before any provider call (the
  scheduler's last attempt, or a BullMQ job that fails for good). A failure
  after a provider call started keeps the units. The step and its effects are
  the PostProxy ones below: an add-on unit goes back first, the monthly count
  and `usedPostsThisMonth` drop, the platform result carries `refunded: true`,
  the platform stops counting toward the daily per-platform limit, and a
  later cancel or platform removal never returns it again. A monthly unit
  returned in a later UTC month than the post was created counts in the month
  it was returned (see "Returned units" under PostProxy publishing). It runs
  after the final status is stored and before the result push; a failed return is
  reported to error monitoring and does not change the post's result.
- Retry or duplicate jobs are skipped when the post is already `PUBLISHING`,
  `PUBLISHED`, `PARTIAL_PUBLISHED`, or `FAILED`.
- Stale scheduled jobs are skipped when the job `runAt` no longer matches the
  post's current `scheduledAt`, such as after a reschedule.
- Optional R2/S3 cleanup after a fully successful publish is best-effort. A
  cleanup failure is returned in the worker result, but the post stays
  `PUBLISHED`.
- Cover delivery follows platform capability: Instagram receives the signed
  cover image or frame offset. Facebook Page Reels optionally receives the
  signed image as `videoThumbnailUrl` alongside `contentType: 'reel'` on a
  best-effort basis; display on a Reel still needs real-account verification,
  and the provider may choose the cover. TikTok Direct Post receives the selected
  frame time, and YouTube Shorts does not receive a custom thumbnail.
- Create is database-first. The API commits one deterministic, owner-scoped
  `QUEUED` post for a supplied `clientRequestId`, then enqueues it. If enqueue
  fails, the API returns `503 PUBLISH_QUEUE_UNAVAILABLE` but deliberately keeps
  that durable post row. A later request with the same key and matching intent
  finds the row and calls `ensureEnqueued` to repair a missing/unhealthy job.
  It does not create or charge a second post.
- Reschedule and publish-now also update the owned `QUEUED` row first with a
  compare-and-set guard, then replace the queue job. A queue failure attempts a
  conditional rollback only while the persisted schedule still equals the
  transition made by that request; it never overwrites a state that has already
  advanced.
- The mobile readiness preflight normally prevents a new upload while social
  publishing is disabled. An old client or a configuration race can still have
  uploaded media before this route returns `503`; the route does not delete that
  pre-existing object, so the temporary-media cleanup policy must remove it.

Local-only request override:

```json
{
  "subscriptionPlan": "PRO"
}
```

This override is accepted only in local mock development. In `NODE_ENV=production`,
the backend rejects request-body plan overrides with
`SUBSCRIPTION_PLAN_OVERRIDE_DISABLED`.

Production should use the subscription store, not request-body overrides.

Success response:

```json
{
  "status": "ok",
  "post": {
    "id": "post-id",
    "userId": "local-dev-user",
    "caption": "Try this product today. #PostDee",
    "videoS3Key": "uploads/local-dev-user/upload-id/demo-video.mp4",
    "coverImageS3Key": "uploads/local-dev-user/cover-upload-id/post-cover.jpg",
    "coverFrameTimeMs": 4200,
    "platforms": ["TIKTOK", "YOUTUBE_SHORTS"],
    "platformSettings": {
      "TIKTOK": { "publishMode": "INBOX_DRAFT" },
      "YOUTUBE_SHORTS": {
        "title": "Launch walkthrough",
        "visibility": "private",
        "madeForKids": false,
        "containsSyntheticMedia": false
      }
    },
    "scheduledAt": "2026-06-06T10:00:00.000Z",
    "status": "QUEUED",
    "createdAt": "2026-06-05T08:00:00.000Z"
  },
  "publishJob": {
    "id": "job-id",
    "queueName": "publish-posts",
    "postId": "post-id",
    "platforms": ["TIKTOK", "YOUTUBE_SHORTS"],
    "runAt": "2026-06-06T10:00:00.000Z",
    "status": "SCHEDULED",
    "createdAt": "2026-06-05T08:00:00.000Z"
  }
}
```

The first successful request returns HTTP `201`. A retry with the same supplied
`clientRequestId` and matching publishing intent returns HTTP `200`, includes
`"idempotentReplay": true`, and returns the already-persisted post (plus a
repaired/current job when the post is still `QUEUED`). Reusing a committed key
for a different recognized publishing intent, including changed platform
settings, returns HTTP `409` with
`IDEMPOTENCY_KEY_REUSED`. Replaying a post that has already reached terminal
`FAILED` returns HTTP `409` with `IDEMPOTENT_POST_FAILED` and its `postId`; it is not
reported as newly queued. The social-publishing kill switch remains
authoritative and returns `503` without repairing a replay while disabled.

This protects the post row and quota count, not uploaded objects. The local
draft currently persists the request ID but not completed remote video/cover
keys. After a lost response, Mobile can upload replacement objects before the
API returns the existing post. Since 2026-12-03 such unused objects are
deleted about 8 days after their upload completed (see "Unused uploads").

Legacy Post rows whose new JSON columns are null normalize to the historical
settings above. Legacy queued rows with no target snapshot still resolve the
current connected account at execution time, so inspect or drain that backlog
before activating Phase 2/PostPeer; they do not gain immutable-target safety
retroactively. Existing platform results with null `deliveryOutcome` remain
readable but cannot prove whether the old delivery was live, private, unlisted,
or a provider draft.

Basic user without phone verification:

```json
{
  "status": "error",
  "code": "PHONE_VERIFICATION_REQUIRED",
  "message": "Phone verification is required to use the Basic free post quota"
}
```

Post limit reached (`402`). For Basic (since 2026-12-07) the allowance is the
one-time welcome grant (see "Free plan welcome credits"): 5 units counted over
posts created inside `[startedAt, expiresAt)` (returned platforms come back),
`0` without an `ACTIVE` grant; Basic never spends add-on units. The Basic
answer adds `freeWelcomeStatus`: `ACTIVE` (used up inside the 30 days),
`EXPIRED` or `PHONE_ALREADY_USED`. A replay of an accepted `clientRequestId`
is answered with its post as before. If the grant cannot be read the answer is
`503 FREE_WELCOME_UNAVAILABLE` and nothing is stored.

```json
{
  "status": "error",
  "code": "POST_LIMIT_REACHED",
  "message": "The free post credits are used up. Choose a plan to keep posting.",
  "freeWelcomeStatus": "ACTIVE"
}
```

The message for `EXPIRED` is `The free post credits have expired. Choose a
plan to keep posting.` and for `PHONE_ALREADY_USED` `This phone number already
received the free credits. Choose a plan to keep posting.` Paid plans keep
their message: `<Plan> included monthly post units and available purchased
credits are exhausted`.

### `PATCH /posts/:id`

Reschedules an authenticated user's queued post. Body:
`{ "scheduledAt": "<ISO-8601 date>" }`. Since 2026-10-24 this route and
`POST /posts/:id/publish-now` read only the one owned post, not the owner's
history. The route returns the updated `post`,
returns `404` for a missing/non-queued user-owned post, and returns `503` when
the publish queue cannot be rescheduled. The timestamp uses the same strict RFC
3339 contract as post creation, must be in the future, and must be no more than
10 days ahead for the current Starter plan, 15 days for Pro or 30 days for
Business (since 2026-12-09); Basic cannot
create a new schedule or reschedule a queued post. Existing accepted
schedules retain their original time after a policy change or plan downgrade;
only a new scheduling request applies the current limit. `SCHEDULE_LIMIT_EXCEEDED`
(`400`) has the message `Posts can be scheduled up to N days in advance` and,
since 2026-12-09, `maxScheduleAheadDays` (the number N), so an app reads the
limit without parsing the message; the create route (`POST /posts`) answers
the same way. When social publishing is disabled it
returns `503 SOCIAL_PUBLISHING_UNAVAILABLE` before reading or changing the post
or queue schedule.

### `PATCH /posts/:id/caption`

Edits the caption of an owned, scheduled `QUEUED` post that is due more than 60
seconds from now. Body:

```json
{
  "caption": "New shared caption",
  "platformCaptions": { "TIKTOK": "TikTok text", "INSTAGRAM_REELS": null },
  "youtubeTitle": "New title",
  "firstComment": "Price 99, message us",
  "note": null,
  "expectedUpdatedAt": "2026-11-03T08:00:00.000Z"
}
```

- `caption` is required and follows the `POST /posts` caption rule (blank only
  for a YouTube-only post with a title). `platformCaptions` and `youtubeTitle`
  are optional. A `platformCaptions` key must be one of the post's
  destinations; a string sets that destination's override and `null` removes
  it so the shared caption applies again. `youtubeTitle` needs a YouTube
  destination.
- `firstComment` and `note` (since 2026-12-17) are optional, each a string or
  `null`, and need a reminder platform (`INSTAGRAM_PERSONAL`,
  `FACEBOOK_PROFILE` or `FACEBOOK_GROUP`). A string is trimmed and written to
  every reminder platform of the post; `null` or an empty text after trimming
  removes it; an omitted field stays as stored. Limits as in `POST /posts`
  (2,196 and 1,000 UTF-16 units). Otherwise `400 INVALID_FIRST_COMMENT` or
  `400 INVALID_REMINDER_NOTE`. Sending either counts as a settings edit, so
  the settings are stored; the edit window and conflict rules are the
  caption's.
- An automatic first comment on `INSTAGRAM_REELS`, `FACEBOOK_REELS`,
  `TIKTOK`, `YOUTUBE_SHORTS` or `THREADS` (since 2026-12-17) cannot be edited
  here: `firstComment` still needs a reminder platform. Every edit keeps it as
  stored, and PostProxy's copy keeps it (caption edits send no TikTok,
  Instagram, Facebook or Threads platform parameters; YouTube's, which carry
  the title, leave `first_comment` out, and PostProxy merges update
  parameters into the stored ones).
- `expectedUpdatedAt` is the `updatedAt` the client last read. When sent, it
  must equal the stored value; the server also compares owner, status, schedule
  and version again at the write.
- Only `Post.caption`, the per-platform `caption` values, the YouTube
  `title` and the reminder `firstComment` and `note` change. Settings, consent, destinations, account snapshots, video,
  cover and schedule stay as accepted. The edit reserves no post units, spends no
  AI caption credits and does not recheck the plan. After claiming the post,
  the worker reads the caption, per-platform settings, platform list and
  account targets from the stored post, so a caption edit and a platform
  removed after its account moved both take effect even when the queue data
  is older.
- Success: `200 { "status": "ok", "post": ... }` with the new `updatedAt`.
- Errors: `404 POST_NOT_FOUND` (missing or another owner's post),
  `409 POST_NOT_EDITABLE`, `409 POST_CAPTION_EDIT_WINDOW_CLOSED`,
  `409 POST_CAPTION_CONFLICT`, `400` `INVALID_CAPTION`,
  `INVALID_PLATFORM_CAPTIONS`, `INVALID_YOUTUBE_TITLE`,
  `INVALID_FIRST_COMMENT`, `INVALID_REMINDER_NOTE`,
  `INVALID_EXPECTED_UPDATED_AT`, `PLATFORM_CAPTION_INVALID` or
  `TIKTOK_CAPTION_TOO_LONG`, and `503 SOCIAL_PUBLISHING_UNAVAILABLE` while
  `SOCIAL_PUBLISHER=disabled`.

### `POST /posts/submissions/recover`

Authenticated, strictly read-only lookup of a post the caller may already have
created, for a client that lost the `POST /posts` response. It is a POST so the
caption and intent stay out of URLs and access logs; responses are
`Cache-Control: private, no-store`.

- Send the original `clientRequestId` (required), `caption`, `videoS3Key`,
  `platforms` and any original `platformSettings`, `scheduledAt`,
  `coverImageS3Key`, `coverFrameTimeMs`, `mediaContentFingerprint` and
  `platformVideoS3Keys` (since 2026-11-22; a malformed map is
  `400 INVALID_POST_SUBMISSION_RECOVERY`).
  Stored legacy settings shapes are accepted for the comparison. Only this route
  fills an omitted `FACEBOOK_REELS` entry with the historical `PUBLISH`
  default; a stored `PAGE_DRAFT` still does not match.
- The server looks up only the caller's request and compares it with the same
  immutable-intent check as `POST /posts`. It creates nothing and checks no
  plan, quota, media, provider or queue. It also answers while
  `SOCIAL_PUBLISHER=disabled`.
- A match returns `200 { "status": "ok", "post": ..., "idempotentReplay": true,
  "recovered": true }` with the ordinary public post shape. The stored status is
  unchanged: a recovered `FAILED` post was not published.
- Errors: `400 INVALID_POST_SUBMISSION_RECOVERY`, `404 POST_SUBMISSION_NOT_FOUND`,
  `409 IDEMPOTENCY_KEY_REUSED` (a different intent), `409
  ACCOUNT_DELETION_IN_PROGRESS`, and `503 POST_SUBMISSION_RECOVERY_UNAVAILABLE`.
- The website's create-post page (since 2026-12-23) does not keep the original
  intent, only the request ids of a send it had no answer to. It asks with
  placeholder content: `404 POST_SUBMISSION_NOT_FOUND` means that no post was
  made under the id, `409 IDEMPOTENCY_KEY_REUSED` or `200` that one was. Keep
  both answers distinct.

### `DELETE /posts/:id`

Deletes an authenticated user's scheduled/queued post and removes its publish
job. Returns `{ "status": "ok" }` or `404` when no user-owned post is found.
This cancellation route remains available while social publishing is disabled,
so queued or scheduled records can be removed safely.

Since 2026-11-22 the post's files (video, `platformVideoS3Keys` copies, cover
and thumbnail) are released in the same step and deleted from storage later
by the post media retention sweep, about a day after the delete and only when
no other post of the owner names them (see "Files of deleted posts" under
`POST /posts`). The answer never waits for storage, so slow or failing
storage cannot delay or fail it. `409 ACCOUNT_DELETION_IN_PROGRESS` when the
account started deletion after the request's first check.

A post one platform already received is kept (PostProxy posts, see "Changes
to a waiting post" under "PostProxy publishing"). When at least one platform
of the waiting post is `PUBLISHED`, or `FAILED` with its post unit kept (its
failure may have reached the social platform), the delete does not remove the
post: those results and their units stay, every platform still waiting is
cancelled (deleted at PostProxy first when PostProxy holds it) and becomes
`FAILED` with `This post was not sent. Post it again.` and its unit returned,
and the post is settled at once when every platform is final. The answer is:

```json
{
  "status": "error",
  "code": "POST_ALREADY_PUBLISHED",
  "message": "This post already reached at least one platform, so it was kept. Platforms still waiting were cancelled.",
  "cancelledPlatforms": ["YOUTUBE_SHORTS"],
  "post": { "...": "the post as GET /posts/:id returns it, with its latest results" }
}
```

with status `409`. `cancelledPlatforms` may be empty (nothing was still
waiting); the message then drops its second sentence (`This post already
reached at least one platform, so it was kept.`). `post` is left out only if
the post could not be read again. The cancel window still applies first
(`409 POST_CANCEL_WINDOW_CLOSED`), and a PostProxy failure while cancelling
answers `503 PUBLISH_QUEUE_UNAVAILABLE` (platforms already cancelled stay
cancelled). The Prisma store also refuses to remove such a post, or a
delivered platform from it, inside its transaction, whichever path asks (the
same rule applies to a transfer of the account). A waiting post of the other
publishers that the store keeps this way answers the same `409
POST_ALREADY_PUBLISHED` with an empty `cancelledPlatforms` (nothing is
cancelled, its waiting platforms still go out) instead of `404`.
Installed app builds treat any refusal of a delete by reading the post again,
so they then show it with its latest results; builds from 2026-12-03 also say
the post was kept because a channel already has it.

## Devices And Social Connections

### `POST /devices`

Registers the authenticated user's FCM token. Body:
`{ "token": "...", "platform": "IOS|ANDROID|WEB", "language": "th" }`;
`platform` and `language` are optional. `language` is the app interface
language: region tags are reduced (`en-US` becomes `en`, `vi-VN` becomes `vi`,
`es-MX` becomes `es`, `pt-BR` becomes `pt`), `th`, `en`, `vi`, `tl`, `ja`, `es`
and `pt` are kept, and `fil`/`fil-PH` normalize to `tl`.
Any other value is stored as `en`. A missing or `null` value stores
no language. Registering the same token again updates its language, including
clearing it when an older client omits the field.

Since 2026-10-24 (security Batch 5) `token` must be at most 4096 characters of
`A-Z a-z 0-9 : _ . -`, otherwise `400` with `code: "DEVICE_TOKEN_INVALID"`.

Optional `capabilities` (since 2026-12-16): what the installed app can show,
as a list of at most 16 words of 1-40 lowercase letters, digits, `_` or `-`
(trimmed and lowercased, kept once each), for example
`["reminder_platforms"]` for an app with the reminder screen of reminder
channels on their own platforms (since 2026-12-18; `reminders` was the
2026-12-16 word and no longer counts for the reminder push). Each registration replaces
the stored list; a missing or `null` value stores none. Anything else is
`400` with `code: "DEVICE_CAPABILITIES_INVALID"`.
Each owner keeps the 10 most recently registered tokens; registering an
eleventh removes the oldest, and the publish notifier reads at most those 10.
Tokens FCM reports as unregistered or invalid after a send are unregistered
for that owner (2026-10-27); transient FCM errors keep the token.

The 2026-11-01 candidate also reports non-dead-token FCM rejections and sender
initialization/SDK errors to Sentry as `notifications.delivery`, using a fixed
error without tokens, recipient data or message copy. It does not change this
HTTP contract, turn resolved multicast failures into exceptions, or retry a
publish. Real sending requires the service account's FCM send permission in
the target Firebase project; `PUSH_SENDER=firebase` by itself is insufficient.
Staging uses the project-scoped Firebase Cloud Messaging API Admin role while
retaining the existing Authentication Viewer role.

Each `notifications.delivery` report also carries a `push_error` tag naming the
batch's first non-dead-token failure: an allowlisted Firebase Admin SDK code
such as `messaging/mismatched-credential` or `app/invalid-credential`,
`initialization` when the sender cannot start, or `other` for any missing or
unrecognized code. Provider messages are never forwarded.

Publish-result pushes include
`data: { postId, type: "publish_result", userId, outcome }`, using the same
owner as device-token selection. `outcome` (since 2026-11-28) is the finished
post's result as a string: `PUBLISHED`, `PARTIAL_PUBLISHED` or `FAILED`. A
client may use it to react without fetching the post, for example to play a
success or needs-attention sound while the app is open; a client must treat a
missing or unknown value as "no outcome" because older servers do not send it.
The notification text of a `PARTIAL_PUBLISHED` or `FAILED` push names the
destinations that failed (since 2026-12-06) when there are one to three of
them, for example Thai "YouTube Shorts ส่งไม่สำเร็จ แตะเพื่อดูรายละเอียด"
or English "Your video could not be sent to TikTok and YouTube Shorts. Tap
for details.", in a fixed order (TikTok, YouTube Shorts, Instagram Reels,
Facebook Reels, Threads) and in every push language; the title is the
outcome's usual title. Four or more failed destinations, a failure of the
whole post (a scheduled post whose paid plan ended, or an error thrown while
publishing) and any result the server cannot attribute keep the generic
"some channels" or "the selected channels" text. When at least one
failed destination of a post sent outside PostProxy (the free plan's PostPeer
posts) is only "could not be confirmed" (2026-12-08), a `FAILED` push is titled "Post not confirmed" (Thai
"ยังยืนยันผลโพสต์ไม่ได้") and its text asks the member to check those
destinations before posting again, without saying the post failed, for
example "We could not confirm whether the post reached TikTok. Check TikTok
before posting again." (it names only the unconfirmed destinations, one to three, otherwise "some
channels"); a `PARTIAL_PUBLISHED` push keeps its title and uses the same
text. PostProxy pushes are unchanged. When TikTok received the post as an
inbox draft (a `PUBLISHED` result with `deliveryOutcome: DRAFT`, 2026-12-08),
a `PUBLISHED` push's text is only "Your video is in TikTok as a draft. Open
TikTok to post it." (Thai "คลิปอยู่ใน TikTok เป็นร่างแล้ว เปิดแอป TikTok
เพื่อกดโพสต์", every push language) and a `PARTIAL_PUBLISHED` push's text
starts with that sentence; titles and `data` are unchanged, for posts sent
through PostProxy and outside it. Only social
platform names appear, never a publishing provider. `data` is unchanged, so a client must
not parse the text; the app's notification list translates only the generic
texts after a language change and shows a named text as it was received. Mobile clears its in-app list
on session transitions and accepts only exact matching recipient UIDs. Old
recipientless messages are ignored. Existing token rotation, authenticated
`DELETE /devices` unregistration and cold-start tap handling are retained.
Recipient filtering alone cannot establish backend cleanup or control OS
background notifications; that lifecycle still needs runtime verification.

Every push is sent once per language group of the recipient's devices: Thai,
English, Vietnamese, Filipino/Tagalog, Japanese, Spanish or Portuguese for
`th`, `en`, `vi`, `tl`, `ja`, `es` or `pt`; an older
device with no stored language retains Thai. Delivery and dead-token
cleanup run separately per group. Every push also asks the device for its
default notification sound (`android.notification.sound` and
`apns.payload.aps.sound` set to `"default"`, since 2026-11-28; before that an
iPhone showed these pushes silently). The phone's own silent, vibrate and Do
Not Disturb settings still decide whether it is heard. `data` always carries
`userId` (the recipient) and `type`:

| `type` | Recipient and extra data |
| --- | --- |
| `publish_result` | The post's owner; adds `postId` and `outcome` (`PUBLISHED`, `PARTIAL_PUBLISHED` or `FAILED`) |
| `support_reply` | The member, after a team reply is first stored; no chat text |
| `support_new_message` | Each configured owner and viewer administrator with a registered device; no member identity or text |
| `social_connection_moved` | The previous holder after `POST /social-connections/transfer`; adds `platform`, never names the new owner |
| `social_account_set_cleanup` | The member, from automatic PostProxy group cleanup (2026-11-23); adds `setNumber` (a string), `stage` (`warning` or `removed`) and `reason` (`set_locked`, `inactive` or `connections_unhealthy`) |
| `post_reminder` | The owner of a reminder post when it is due (reminder channels, 2026-12-16); adds `postId` and `platforms` (comma-separated reminder platforms). Android high priority; a device without the `reminder_platforms` capability (since 2026-12-18) is asked to update PostDee. Names only Instagram and Facebook, each once |
| `social_connection_disconnected` | The member, once per disconnect, when PostProxy reports that a platform rejected a connected account's sign-in (`profile.disconnected` with `origin: automated`, 2026-12-15); adds `platform` and `setNumber` (a string). The text names the platform, the account name and, for a set other than 1 or a named set, the set; never a publishing service |
| `first_comment_not_posted` | The post's owner, once per platform, when the first comment check finds PostProxy's first comment `failed` (2026-12-18, local candidate; see "First comment checks"); adds `postId` and `platform`. The text (for example `First comment not posted on Facebook` / `Your first comment didn't go up on Facebook. Tap to open the post and copy it to paste it yourself.`) names the platform (TikTok, YouTube, Instagram, Facebook or Threads), never the comment or a publishing service |
| `first_comment_unconfirmed` | The post's owner, once per platform, when the first comment was still not found (or still in progress) as the checks ended, 6 hours after publishing (TikTok 48 hours) (2026-12-18, local candidate); adds `postId` and `platform`. The text (for example `Check your first comment on TikTok` / `We couldn't find your first comment under the post on TikTok. Tap to open the post; if it's missing, copy it and paste it yourself.`) never says the comment failed |
| `team_capacity_alert` | Each configured owner and viewer administrator, from the capacity alert monitor (2026-12-04; see `docs/ADMIN_CONSOLE.md`, "Capacity and sales page"); adds `checkId` (for example `posts:YOUTUBE_SHORTS:PAID`, `credits:FREE`, `failures:THREADS`, `planCap:PRO`) and `level` (`WATCH` or `PROBLEM`). Follows the owner's push mode (`POST /admin/api/capacity/alert-push`): `ALL` sends both levels, `PROBLEM_ONLY` only `PROBLEM`, `OFF` none. Names a channel or plan and a number, never a member, post or publishing service |

When the member taps a push, or its row in the in-app notification list,
Mobile opens the post for a `postId` (`first_comment_not_posted` and
`first_comment_unconfirmed` included, since 2026-12-18), the support chat for
`support_reply` (since 2026-11-22; a chat already on screen is not opened
twice) and Connect channels for `social_account_set_cleanup` (since
2026-11-23) and `social_connection_disconnected` (since 2026-12-15; earlier
builds only list it). Other types are only listed.

### `GET /social-connections`

Lists the authenticated user's saved PostPeer connections. Since 2026-11-12 a
platform status that is not connected may carry `movedAway: { movedAt,
displayName? }` when its account moved to another PostDee member in the last
30 days (see `POST /social-connections/transfer`). Since 2026-11-23, with
`SOCIAL_PUBLISHER=postproxy` and `SOCIAL_GROUP_CLEANUP=on`, the answer may
carry `cleanupWarnings: [{ setNumber, reason, deleteAfter }]` while an
automatic group cleanup warning stands (see "PostProxy group cleanup"). Each connected status has
`platform`, `connected`, `displayName`, `externalAccountId`, `connectedAt`,
an optional local `connectionId` and an opaque `connectionRevision` (64
hexadecimal characters) for all four platforms, so a client can tell whether the
account changed between separate requests. The PostPeer integration id is never
returned.

The `TIKTOK` entry always carries `directPostEnabled: true|false`, connected or
not, mirroring `TIKTOK_DIRECT_POST_ENABLED`; no other platform carries the
field. Clients offer the Direct Post choice only when it is `true` and treat a
missing field as `false`. Every response that returns the connections list
(`GET /social-connections`, refresh, transfer) includes it.

Since 2026-11-23, only with `SOCIAL_PUBLISHER=postproxy`, every `TIKTOK` entry
(legacy list and every account set, connected or not) also carries
`directPostPublicOnly: true` and `inboxDraftCaptionIncluded: false`: PostProxy's
TikTok accounts post through TikTok's Business API, which publishes every
Direct Post video publicly, and an inbox draft carries only the video (the
creator writes the caption in TikTok). Other modes send neither field. Clients
treat a missing `directPostPublicOnly` as `false` (the account's own audience
choices) and a missing `inboxDraftCaptionIncluded` as `true`. Installed builds
that read neither field still post correctly in that mode: their sheet lists
"Everyone" as the only audience and asks for the music tick, and only the
note that an inbox draft goes without the caption is missing.
With `POSTPROXY_TIKTOK_PRIVATE_ONLY=true` (PostDee's own TikTok app saved at
PostProxy before TikTok has audited it) these entries carry
`directPostPublicOnly: false` instead, `GET /social-connections/TIKTOK/publishing-options`
offers only `SELF_ONLY` (Only me), `POST /posts` refuses any other TikTok
privacy with `409 TIKTOK_DIRECT_SETTINGS_INVALID`, and the PostProxy
outbox sends `privacy_status: 'SELF_ONLY'`. Deploy order:
the API first, then a Mobile build that reads the fields.

Since 2026-11-24, only with `SOCIAL_PUBLISHER=postproxy`, a connected status
whose saved account was connected through PostPeer also carries
`reconnectRequired: true`, in the legacy list and in its account set's entry.
PostProxy cannot post with such an account (publishing readiness answers
`reconnect_required` with `PROVIDER_RECONNECT_REQUIRED` for it). Reconnecting
is the usual `POST /social-connections/:platform/connect` for that platform
and set: the completed PostProxy connect replaces the old account in the same
slot, so no disconnect is needed first. The field is absent for PostProxy
accounts, platforms that are not connected and every other mode; clients treat
a missing field as `false`. Builds that do not read it keep showing such an
account as connected, as before.

The `FACEBOOK_REELS` entry always carries `pageDraftEnabled: true|false`,
connected or not, in the legacy list and in every account set (since
2026-11-22): `false` with `SOCIAL_PUBLISHER=postproxy` (PostProxy has no
Facebook Page draft, so `POST /posts` refuses `PAGE_DRAFT`), `true` otherwise.
Clients hide the Page draft choice when it is `false` and treat a missing field
as `true`.

The `INSTAGRAM_REELS` entry always carries `facebookLoginAvailable: true|false`,
connected or not, in the legacy list and in every account set (since
2026-12-16, local candidate): `true` where the member connects through
PostProxy (`SOCIAL_PUBLISHER=postproxy`, and not a member who posts through
PostPeer), `false` otherwise. `true` means the connect route below accepts
`instagramLogin: "facebook"`. Clients offer "connect through Facebook" only when
it is `true` and treat a missing field as `false`.

The `INSTAGRAM_REELS`, `FACEBOOK_REELS`, `TIKTOK`, `YOUTUBE_SHORTS` and
`THREADS` entries always carry `firstCommentEnabled: true|false`, connected or
not, in the legacy list and in every account set of every response that
returns the list (since 2026-12-17, local candidate; `TIKTOK`,
`YOUTUBE_SHORTS` and `THREADS` since round 3 the same day): `true` exactly
where the member posts them through PostProxy (the same rule as
`facebookLoginAvailable`), `false` otherwise. The `TIKTOK` entry is also
`false` with direct TikTok (`TIKTOK_PUBLISHER=direct`: PostDee's own TikTok
runner posts no comment) and while `POSTPROXY_TIKTOK_PRIVATE_ONLY=true` (an
Only me post never becomes public, and TikTok adds the comment only to a
public one). `true` means `POST /posts` accepts their `firstComment` (see
"Automatic first comment", whose per-platform choices still apply: a public
TikTok Direct Post with comments allowed, a YouTube video not made for kids);
with `false` it answers `409 FIRST_COMMENT_NOT_AVAILABLE` (a TikTok one under
`POSTPROXY_TIKTOK_PRIVATE_ONLY` is an Only me post, so it is `400
INVALID_PLATFORM_SETTINGS` instead). Clients offer the automatic first comment
only when it is `true` and treat a missing field as `false`.

Since 2026-12-01 (local candidate), only with
`SOCIAL_FREE_PLAN_PUBLISHER=postpeer` (see "Free plan on PostPeer"), two
additive fields appear in the legacy list and in every account set of every
response that returns the list (`GET /social-connections`, refresh, Facebook
Page choice, transfer, account-set choice and rename):

- `planLocked: true` on the `INSTAGRAM_REELS` and `FACEBOOK_REELS` entries,
  connected or not, while the member's plan is Basic (also during the grace
  after a paid plan ended). Connecting such a platform answers `403
  PLAN_PLATFORM_NOT_INCLUDED`, and so does a post to it. The field is absent
  for paid plans, for `TIKTOK` and `YOUTUBE_SHORTS`, and with the switch off;
  clients treat a missing field as `false`.
- `reconnectReason: "plan_changed"` next to `reconnectRequired: true` on a
  connected status whose account was saved through the provider the member's
  plan does not use (a PostPeer account after an upgrade, or a PostPeer account
  of a member still in the PostProxy grace). With the switch off,
  `reconnectRequired` keeps today's meaning and `reconnectReason` is never
  sent. Clients that do not read it still show the existing reconnect action.

Since 2026-12-15 (local candidate), with `SOCIAL_PUBLISHER=postproxy`, a
connected PostProxy account that PostProxy reported disconnected because the
platform rejected its sign-in reads `reconnectRequired: true` with
`reconnectReason: "disconnected"`, in the legacy list and in every account set,
until the member connects that slot again (any completed connect into the slot
clears it). The state is stored as `SocialConnection.providerDisconnectedAt`
(never sent) and is set by the `profile.disconnected` webhook or by
`POST /social-connections/refresh` when the group lists the profile as not
`active`; a refresh that lists it `active`, or a `profile.connected` delivery
confirmed active, clears it. A reason above wins over `disconnected`. A member
who posts through PostPeer never gets it. Older builds show their usual
reconnect action, because they act on `reconnectRequired` and accept any short
lower-case reason.

With the switch on, a member who posts through PostPeer gets PostPeer's shape:
their `TIKTOK` entries carry no `directPostPublicOnly` or
`inboxDraftCaptionIncluded`, their `FACEBOOK_REELS` entry carries
`pageDraftEnabled: true` (Facebook is plan-locked for them anyway), and their
`INSTAGRAM_REELS`, `FACEBOOK_REELS`, `TIKTOK`, `YOUTUBE_SHORTS` and `THREADS`
entries carry `firstCommentEnabled: false`.

Mobile treats a failed lookup as unknown status, not an empty connected-account
list or proof of disconnect, and disables connection actions until refresh
succeeds.

Since 2026-12-01 a `THREADS` entry is added last, in the legacy list and in
every account set, only for a client that sends `X-PostDee-Platforms: THREADS`
and only with `SOCIAL_PUBLISHER=postproxy` or while the member still has a
saved Threads account (see "Threads"). Other clients get the four entries as
before. Since 2026-12-18 the reminder platforms (`INSTAGRAM_PERSONAL`,
`FACEBOOK_PROFILE`, `FACEBOOK_GROUP`) follow, only those the client names in
the same header (see "Reminder channels").

Since 2026-11-14 the body also carries `multiAccountEnabled`, `accountSetLimit`,
`accountSetMax` and `accountSets` (see "Account sets" below). The legacy
`connections` list keeps its shape and describes the member's primary set, so
older clients see one account per platform.

### Account sets (2026-11-14)

Owner decision: a member's accounts are grouped in numbered account sets
("account 1", "account 2", "account 3"), each holding at most one account per
platform, like separate shops. Since 2026-11-24 every plan includes 1 set
(`maxSocialAccountSetsByPlan`; it was Basic and Starter 1, Pro 2, Business 3)
and more sets are bought (see "Paid extra account sets"). One post goes to exactly one set and never mixes
sets. Sets can be renamed. It applies only while
`SOCIAL_MULTI_ACCOUNT_ENABLED=true` (default `false`); while it is off every
plan gets 1 set and all routes behave as before. This replaced the
per-platform account list of PR #155 (Staging only; never in Production).
PostPeer's documentation does not say whether one profile keeps two accounts
of the same platform; that still needs a Staging check with real accounts.

- **Rank and lock.** Set numbers 1..3 are ranked: sets the member chose with
  `PUT /social-connections/account-sets/active` first (in the chosen order),
  then by number. The first `accountSetLimit` ranked sets are active, the rest
  `locked`. The first ranked set is the primary set. Locks are computed on every
  read, never stored, so an upgrade unlocks at once.
- **`GET /social-connections`** adds `multiAccountEnabled`, `accountSetLimit`,
  `accountSetMax` (3) and `accountSets: [{ setNumber, name, locked, primary,
  connections }]`, where `connections` has the four platform statuses of that
  set in the legacy shape (TikTok keeps `directPostEnabled`) and `name` is
  `null` until the member renames the set. With the switch on all sets 1..3 are
  listed; with it off set 1 and any other set that still holds an account.
- **Connect.** `POST /social-connections/:platform/connect` accepts an optional
  `setNumber` (integer 1..3; default the primary set). The completed connect
  saves into that set and replaces that set's previous account of the
  platform; other sets are untouched. Errors: `400 SOCIAL_ACCOUNT_SET_INVALID`
  and `409 SOCIAL_ACCOUNT_SET_LOCKED` (body adds `accountSetLimit`). The
  leftover cleanup keeps every saved account's integration.
- **Refresh** reconciles every saved account in every set; it removes only an
  account whose integration is missing. A refresh without a nonce that
  completes the caller's lost attempt (since 2026-12-10) saves into that
  attempt's set.
- **Transfer** saves into the set of the caller's pending attempt and moves
  only the one account; the previous holder keeps their other sets, and only
  `QUEUED` posts bound to the moved account are cancelled.
- **`DELETE /social-connections/:platform?connectionId=<id>`** removes that
  account only (any set) and keeps a pending connect attempt. Without
  `connectionId` the primary set's account is removed and a pending attempt is
  cancelled (legacy). An empty or overlong id answers `400
  SOCIAL_CONNECTION_ID_INVALID`.
- **`PUT /social-connections/account-sets/active`** with `{ "setNumbers": [2] }`
  (1 to `accountSetLimit` unique integers 1..3) makes those sets the active ones
  in that order and answers the `GET` body. Error: `400
  SOCIAL_ACCOUNT_SETS_INVALID`.
- **`PATCH /social-connections/account-sets/:setNumber`** with `{ "name": "Shop B" }`
  (trimmed, up to 40 characters, no control characters) or `{ "name": null }` /
  `""` to reset; works for any set 1..3 and answers the `GET` body. Errors:
  `400 SOCIAL_ACCOUNT_SET_INVALID`, `400 SOCIAL_ACCOUNT_SET_NAME_INVALID`.
- **`GET /social-connections/publishing-readiness`** keeps the legacy
  per-platform entries for the primary set and adds `accountSets: [{ setNumber,
  locked, connections }]` with the same per-platform readiness entries per set.
- **`GET /social-connections/TIKTOK/publishing-options?connectionId=<id>`**
  reads that TikTok account (default: the primary set's); an account in a locked
  set answers `409 SOCIAL_ACCOUNT_LOCKED`.
- **`POST /posts`** accepts `accountSet` (integer 1..3; default the primary set).
  Every selected platform must have an account in that set, otherwise `409
  PLATFORM_TARGET_UNAVAILABLE`; a locked set answers `409 SOCIAL_ACCOUNT_LOCKED`
  and anything else than 1..3 `400 ACCOUNT_SET_INVALID`. A TikTok `DIRECT_POST`
  `creatorInfoRevision` must come from that set's TikTok account. The public
  post adds `platformAccountNames: { "<PLATFORM>": "<display name>" }` for bound
  accounts with a name; provider ids stay internal.
- **Post account set (2026-11-27, local candidate).** Every public post answer
  (`GET /posts` in every form, `GET /posts/:id`, `POST /posts` including
  replays, `POST /posts/submissions/recover`, `PATCH /posts/:id`, `PATCH
  /posts/:id/caption` and `POST /posts/:id/publish-now`) carries `"accountSet": <1..10>` when the set is known and leaves the
  key out otherwise. A new post stores it in `Post.accountSet`: the requested
  `accountSet`, else the set of the accounts its targets resolved to (the
  primary set at that moment). A post made without connected accounts (no
  account snapshot) stores nothing. Caption edits, new times, publish now,
  platform removal and cancels never change it. A row without the column (made
  before this change, or by an older build after a rollback) answers with the
  set that holds its bound accounts now (account id and platform), read from
  the member's connections at most once per request; a removed account leaves
  the key out. A failed connection read leaves the derived value out and never
  fails the answer. The set number is kept beside `platformTargets`, never in
  it, because older builds refuse unknown snapshot keys. Purely additive: no
  request field or error code changes, and older apps ignore the field.
  Migration `20261127180000_post_account_set` adds the nullable column (no
  backfill). Deploy the API (with its migration) before a Mobile build that
  reads it.
- **Publishing.** When a post comes due the worker re-reads the owner's plan; a
  platform whose bound account is in a locked set fails with `errorMessage:
  "SOCIAL_ACCOUNT_LOCKED"`, nothing is sent there, and the usual failed-post push
  goes out. Other platforms of the post publish normally.
- **Billing.** `GET /billing/subscription` adds `subscription.socialAccountSets`
  and, only while the switch is on, `subscription.socialAccountSetsByPlan`.
- **Schema.** Migration `20261114170000_social_account_sets` adds
  `SocialConnection.setNumber` (default 1; a member who already had two accounts
  of one platform from `20261114120000` keeps them in sets 1, 2, ... by connect
  time), makes `(userId, platform, setNumber)` unique, drops
  `SocialConnection.activeSelectedAt`, adds `SocialConnectAttempt.setNumber` and
  the `SocialAccountSet` table (name and active choice per member and set).
  `(platform, externalAccountId)` and `postPeerAccountId` stay unique, so one
  social account is in one set of one member. Deploy the API (with its
  migration) before a Mobile build that uses sets.

### Paid extra account sets (`SOCIAL_EXTRA_SETS_ENABLED`, 2026-11-24, local candidate)

Owner decision 2026-11-23 (design:
`docs/superpowers/plans/2026-11-23-paid-extra-account-sets.md`): a member can
buy extra account sets as a monthly add-on. Since 2026-12-09 (owner) the most
bought sets each plan may buy and use is `maxExtraAccountSetsByPlan` in
`subscriptions/subscriptionEntitlements.ts`: Pro 1 (2 sets in total), Business
5 (6 in total), Starter and Basic 0 (from 2026-11-24 every paid plan could buy
up to 9, 10 in total). BASIC cannot buy (`BASIC_PLAN`); a trial without a
bought plan cannot buy (`TRIAL_ONLY`) but a trial plan still counts bought sets;
a plan whose cap is 0 cannot buy (`PLAN_LIMIT`, Starter). An admin trial never
raises what a member may buy: the buying cap is the lower of the effective
plan's cap and the purchased plan's cap; usable sets follow the effective plan.
Selling and counting need `SOCIAL_EXTRA_SETS_ENABLED=true` (default `false`)
together with `SOCIAL_MULTI_ACCOUNT_ENABLED=true`, `BILLING_PROVIDER=revenuecat`
and `REVENUECAT_REST_API_V1_KEY`. While it is off every answer below is exactly
as before (tests compare the key lists) and nothing new is read.

- **Store products.** One auto-renewing subscription group,
  `postdee_extra_sets_<n>_monthly` for n = 1..9 bought sets (Google Play base
  plan suffixes such as `:monthly` are matched; since 2026-12-09 only n = 1..5
  are offered, and n = 6..9 stay in the catalog for members who already pay
  for them and are never repurposed), entitlement
  `extra_account_sets` (`REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID`). The catalog
  (`billing/extraAccountSetCatalog.ts`) is append-only; its THB reference prices
  (99, 188, 267, 346, 425, 504, 583, 662, 741) are for docs only and never sent:
  the app shows the store's own price strings. `env.ts` refuses an entitlement
  or product id that collides with a plan or add-on id.
- **Plan paths ignore extra sets.** Plan webhooks, restore and transfer filter
  the extra-sets entitlement and products out before their "not mapped"
  checks: a plan expiry while extra sets stay active gives BASIC (it used to
  answer a retried 502), and restore answers 200 (it used to answer `409
  REVENUECAT_ENTITLEMENT_NOT_MAPPED`). This part is on whatever the switch.
- **Limit.** included = the plan table (multi-account off: 1); paid = the
  stored `boughtSets` while the status is not `EXPIRED` and the access end
  (including grace) is in the future; bought = 0 while the switch is off,
  without a plan or on BASIC, else min(paid, the plan's cap, 10 − included)
  (cap: Pro 1, Business 5, Starter 0, since 2026-12-09); limit = included +
  bought; max = 10 with the switch on, else 3 (the set numbers that may exist,
  not what the plan allows). Every limit check uses it:
  connections, connect, TikTok options, publishing readiness, `POST /posts`,
  PostProxy publishing, the schedule guard, the PostPeer publisher (also the
  BullMQ worker) and group cleanup.
- **Listed sets.** With multiple accounts on, sets 1..limit are listed and
  ranked, plus any set that still holds an account (since 2026-11-24; it used
  to be 1..max(3, limit) plus chosen sets, which showed empty locked
  placeholders). A set above the limit is `locked`.
- **`GET /social-connections`** (and every route answering the same body) adds,
  only while the switch is on: `accountSetIncluded`, `accountSetBought`,
  `extraSetsPurchasable` (the member can buy more now; false on Starter since
  2026-12-09); `accountSetMax` is 10 (the slot ceiling, not plan-based) and
  `accountSetLimit` counts bought sets. Example:
  `{ "accountSetLimit": 4, "accountSetMax": 10, "accountSetIncluded": 2,
  "accountSetBought": 2, "extraSetsPurchasable": true, "accountSets": [...] }`.
  `cleanupWarnings` may carry `reason: "extra_set_ended"` (rule 4).
- **Set numbers.** `setNumber` on connect, `PATCH
  /social-connections/account-sets/:setNumber` and `accountSet` on `POST
  /posts` accept 1..10 while the switch is on (`SOCIAL_ACCOUNT_SET_INVALID` /
  `ACCOUNT_SET_INVALID` messages name the cap). `PUT
  /social-connections/account-sets/active` accepts listed sets only. A set
  number above the limit answers `409 SOCIAL_ACCOUNT_SET_LOCKED` (with
  `accountSetLimit`) or `409 SOCIAL_ACCOUNT_LOCKED`, unchanged.
- **Purchases** are settled only from a fresh RevenueCat read (see `POST
  /billing/revenuecat/webhooks`), under the add-on's own event marker, never the
  plan's `User.lastRevenueCatEvent*`. When the quantity drops (a lower quantity
  at renewal, a refund, an expiry) the row records the last drop
  (`lapsedFromSets`, `lapsedAt` = the stored access end when it already passed,
  else the read time) for cleanup rule 4; it clears when the quantity is back or
  a new subscription starts after an end. Two active extra-sets products (seen
  on the Test Store): the higher quantity counts, a warning is logged
  (`EXTRA_ACCOUNT_SETS_MULTIPLE_ACTIVE`), and `continuingSets` keeps the
  highest other one that renews or ends later. The server cannot cancel store
  subscriptions: a member paying for sets they cannot use (BASIC, plan ended,
  above the cap) is told in the app (`ineligibleReason`, `paidSets`).
- **Group cleanup** keeps the plan's sets plus every bought set the store still
  bills, on any plan (also BASIC or after the plan ended, where bought sets do
  not count toward usable sets) and also while the switch is off, so nobody
  loses a set they still pay for; rule 3 leaves a member who still pays for
  sets alone. A member who ever bought sets is re-read from RevenueCat
  (written through the normal store path) before any set-limit or inactivity
  warning or deletion, and whenever the stored row shows an access end that
  passed without an event (a missed renewal or expiry webhook); if that read
  fails or no REST key is configured, the member is skipped that run. Rule 4
  is described under "PostProxy group cleanup".
- **Schema.** Migration `20261124090000_extra_account_sets` (additive): table
  `ExtraAccountSetSubscription`, one row per member (`userId` primary key,
  cascades from `User`), kept after the add-on ends: `productId`, `boughtSets`,
  `status` (`ACTIVE | BILLING_ISSUE | EXPIRED`), `periodEnd` (null keeps
  counting and is logged `EXTRA_ACCOUNT_SETS_NO_PERIOD_END`), `willRenew`,
  `billingIssue` (a billing problem the member did not cancel; on an `EXPIRED`
  row the add-on ended because of it), `continuingSets` (bought sets of a
  second active extra-sets product that continue after this one ends), `store`,
  `environment`, `lapsedFromSets`, `lapsedAt`, `lastEventId`,
  `lastEventTimestampMs`. Older API builds never read it. Account deletion
  clears the memory store and relies on the cascade otherwise.
- **Deploy order.** API (with its migration) first, switch off; then the
  RevenueCat Test Store products, entitlement and offering; then the Mobile
  build; then the owner-approved `SOCIAL_EXTRA_SETS_ENABLED=true` on Staging.
  Production keeps it off until real store products exist.

### PostProxy connections (`SOCIAL_PUBLISHER=postproxy`, 2026-11-22, local candidate)

Part of the switch from PostPeer to PostProxy. `SOCIAL_PUBLISHER=postproxy`
requires `POSTPROXY_API_KEY` and `PUBLIC_API_BASE_URL` (the bare https origin
of this API; plain http only outside production), `PUBLISH_QUEUE=memory`, and
in production also `POSTPROXY_WEBHOOK_SECRET`; it refuses
`POSTPEER_*_ACCOUNT_ID`. PostPeer's TikTok creator info is never read; TikTok
statuses carry `directPostEnabled` from `TIKTOK_DIRECT_POST_ENABLED` (since
2026-11-23; before that always `false`) plus `directPostPublicOnly: true` and
`inboxDraftCaptionIncluded: false`. Posting is described in "PostProxy
publishing" below. `postpeer`, `mock` and `disabled` are
unchanged.

Route shapes stay as documented above; only these behaviours differ:

- **Groups.** Each account set has one PostProxy profile group, created on the
  set's first connect with the name `PostDee v3 <HMAC of the member> s<set>`
  (never the raw user id or email) and an `Idempotency-Key` derived from the
  member and set. Both HMACs are keyed with an HKDF-SHA256 subkey of
  `POSTPROXY_API_KEY` (info `postdee-postproxy-group-name-v1`), never the key
  itself. Names are cosmetic: a group is always found by its stored id, so
  groups named with an earlier key keep working under their old names. A group
  is replaced once, and only when `GET /api/profile_groups/:id` confirms
  PostProxy no longer has it; any other `404` from a group call is an error
  (`502 SOCIAL_CONNECTION_FAILED`) and the stored group stays. Profiles that
  PostProxy lists with another group's id are ignored everywhere.
- **Connect** (`POST /social-connections/:platform/connect`) keeps its request,
  checks and response. It removes a profile of that platform in the set's group
  that no saved connection uses (left from an abandoned attempt), asks
  PostProxy for the connect URL with `refresh_connection: true` when the set
  already holds a PostProxy connection of that platform (re-authorizes the same
  account; to switch accounts, disconnect first), and redirects the browser to
  `<PUBLIC_API_BASE_URL>/social-connections/postproxy/return?attempt=<token>`
  (a random token; only its SHA-256 is stored). `connectUrl` is https without
  user info on `postproxy.dev` or a subdomain, or on the platform hosts already
  allowed for PostPeer. A saved PostPeer connection in the slot is replaced
  when the PostProxy connect completes.
- **`GET /social-connections/postproxy/return`** is public (no sign-in, an
  address-keyed limit of 300 per 10 minutes, room for many members behind one
  carrier NAT address). It stores what the query reported
  (`id` and `platform_id`, or `failure=true&error_code=user_abandoned |
  account_is_already_connected | update_failed`; anything else is `unknown`) on
  the live attempt, never completes anything and never reveals whether the
  token was known. An attempt started with an app `returnTarget` (`android`,
  `android-staging`, `ios` or `ios-staging`) answers `302` to
  `postdee://social-connect/return` or
  `postdee-staging://social-connect/return`; otherwise a small Thai/English
  page says the account step is finished. Both answers send
  `Cache-Control: no-store` and `Referrer-Policy: no-referrer`; the page has no
  external assets and a `default-src 'none'` policy.
- **Refresh** (`POST /social-connections/refresh`) reads the attempt group's
  profiles; PostProxy's list is the source of truth and the return result only
  explains a missing profile. An active profile completes the attempt with the
  same success body as today (`{ status, multiAccountEnabled, accountSetLimit,
  accountSetMax, connections, accountSets, connectAttemptConsumed: true }`);
  the connection's `externalAccountId` is the profile `platform_id` and
  `displayName` its name or username. A profile without a `platform_id` yet
  answers `409 SOCIAL_CONNECTION_PENDING` (the one-account-per-member check
  needs it). Facebook reads the profile's Pages once PostProxy finished
  reading them: while `placements_sync_status` is `syncing` or still null the
  answer is `409 SOCIAL_CONNECTION_PENDING` whatever the list holds (no
  auto-pick from an incomplete list). Then one Page completes with it (the
  Page id is saved as `externalAccountId` and as the posting Page, the Page
  name as `displayName`), several answer `409
  SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED`, none answers `409
  SOCIAL_FACEBOOK_PAGE_MISSING`. A `failed` sync is final too, so its only
  Page still completes. Without a usable profile: `user_abandoned`
  cancels the attempt and answers like "nothing new" (`connectAttemptConsumed:
  false`); `update_failed` or an unknown code answers `502
  SOCIAL_CONNECTION_FAILED`; `account_is_already_connected` answers `409
  SOCIAL_ACCOUNT_ALREADY_LINKED` with `transferAvailable: false` and, since
  2026-11-25, where PostProxy keeps the account: `"linkedTo": "OWN_SET",
  "setNumber": N` when the reported `platform_id` matches one of the caller's
  own PostProxy accounts on that platform (set N, possibly the same set), else
  `"linkedTo": "ELSEWHERE"` (another member, or a group no PostDee account
  uses). The id is compared only with the caller's own accounts and only picks
  the app's wording. Without `linkedTo` (every other source of this code) the
  answer keeps its old meaning, another member; a reported
  connect not listed yet answers `409 SOCIAL_CONNECTION_PENDING`. A transfer is
  offered (`transferAvailable: true`, as today) only when the caller's own
  group holds the account and another active member's saved connection claims
  it: the return URL alone never offers one, because anyone holding the URL can
  edit its `platform_id`. Every refresh also removes PostProxy connections
  whose profile left its group and updates their display names; saved PostPeer
  connections are left as they are. Since 2026-12-23 a profile that is only
  missing from the group's list is asked for once by id before that: "not
  found", or an answer naming another group, removes the connection and
  cancels its waiting posts as before; any other answer (still there, an
  error, no answer within 5 seconds, a rate limit) leaves both until the next
  refresh and logs one line, `SOCIAL_POSTPROXY_PROFILE_NOT_LISTED`, with the
  platform and a `reason`, never an id or a name. An answer about the saved
  account also updates its name and its `disconnected` mark, as a listed
  profile does. A group PostProxy confirms gone, and a set without a group,
  need no such lookup. A refresh without a nonce (since
  2026-12-10) also completes the caller's own unexpired PostProxy attempt when
  its group's profile is active, unsaved and has a `platform_id` (Facebook:
  one Page after a finished sync) and saves without a conflict; every other
  case above is left for the nonce (see `POST /social-connections/refresh`).
- **`POST /social-connections/FACEBOOK/page`** (the path says `FACEBOOK`, not
  `FACEBOOK_REELS`) with `{ "nonce": "<connect nonce>", "pageId": "<Page id>" }`
  completes a Facebook attempt with one of the account's Pages and answers the
  same success body as refresh, including `connectAttemptConsumed: true`.
  Errors: `400 SOCIAL_CONNECTION_ATTEMPT_INVALID` (malformed nonce, or the
  nonce belongs to another platform's attempt), `400
  SOCIAL_FACEBOOK_PAGE_INVALID`, `409 SOCIAL_CONNECTION_ATTEMPT_EXPIRED`, `409
  SOCIAL_ACCOUNT_ALREADY_LINKED` (with the transfer offer when it applies) and
  the connect errors.
- **Transfer** keeps its flow. The account to move must be active in the
  caller's group. Facebook moves only the Page the transfer was offered for
  (by refresh or the Page route; the server notes it on the attempt), while
  the profile still has it; a Facebook attempt never offered a transfer
  answers `409 SOCIAL_CONNECTION_TRANSFER_CHANGED`. Afterwards the
  previous holder's PostProxy profile is deleted (a legacy PostPeer holder is
  not called), their waiting posts are cancelled and they get the push, as
  today. If PostProxy refuses one account in two groups, the caller's group
  never holds it, no transfer is offered, and the holder has to disconnect
  first (to verify on Staging).
- **Disconnect** deletes the connection's PostProxy profile first (already gone
  is fine), then the row. A saved PostPeer connection is removed locally and,
  when a PostPeer key is configured, its PostPeer integration is deleted too
  (best effort: a PostPeer failure never keeps the row). The account's waiting
  PostProxy posts are then cancelled (see "PostProxy publishing").
- **Publishing readiness** reads one profile list per group that holds a
  PostProxy connection: `active` is `ready`; `expired`, `inactive` or a missing
  profile is `reconnect_required` (`PROVIDER_RECONNECT_REQUIRED`,
  `PROVIDER_INTEGRATION_MISSING`; a set without a group
  `PROVIDER_PROFILE_MISSING`); a saved PostPeer connection is
  `reconnect_required` / `PROVIDER_RECONNECT_REQUIRED`. A Facebook row whose
  profile reads `ready` is ready only while its saved Page is still one of
  the profile's Pages: one Page list per profile per request
  (`GET /api/profiles/:id/placements`); a Page that is no longer listed, or a
  profile PostProxy no longer has, reads `reconnect_required` /
  `PROVIDER_INTEGRATION_MISSING`. A Page found there is remembered for 10
  minutes in that API instance (at most 5,000 remembered Pages), so later
  reads within that time ask PostProxy nothing; a missing Page is never
  remembered. Pages still being read (`placements_sync_status` `syncing` or
  null) or a list PostProxy cannot give keep the row as it was (posting checks
  the Page itself).
- **`GET /social-connections/TIKTOK/publishing-options`** (since 2026-11-23;
  before that `503 TIKTOK_PUBLISHING_OPTIONS_UNAVAILABLE`) keeps the sign-in,
  `connectionId`, switch (`403 TIKTOK_DIRECT_POST_DISABLED`), owner,
  missing-account and locked-set checks and its success shape, but PostProxy
  has no creator-info lookup and PostPeer is never called. A TikTok account
  saved through PostPeer answers `409 SOCIAL_ACCOUNT_RECONNECT_REQUIRED`. For
  a PostProxy account the answer is fixed: `creatorInfoRevision` as in every
  mode (the account's `connectionRevision`), and `creatorInfo` with
  `creatorAvatarUrl: ""` (no avatar is known), `creatorUsername` and
  `creatorNickname` both the saved connection's `displayName` (`TikTok` when
  it has none), `privacyLevelOptions: ["PUBLIC_TO_EVERYONE"]`,
  `commentDisabled`, `duetDisabled` and `stitchDisabled` all `false`, and
  `maxVideoPostDurationSec: 600` (the app's own TikTok limit). The account is
  read again before the answer, so a reconnect in between answers `409
  TIKTOK_CONNECTION_CHANGED`.
- **Account deletion** deletes every PostProxy group of the member (and so its
  profiles; already gone is fine) before local data, in any mode that has a
  PostProxy key, and before the PostPeer cleanup (whose success clears the
  local social rows). A member with groups and no PostProxy client answers `503
  ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE`; a failed group delete answers `503
  ACCOUNT_SOCIAL_CLEANUP_FAILED` and keeps every local row, so the retry asks
  PostProxy for every group again. In postproxy
  mode a leftover PostPeer profile is cleaned at PostPeer only when a PostPeer
  key is configured and is otherwise skipped (its local rows are still
  deleted).
- **Rollback to `postpeer`.** Saved PostProxy connections stay but need a
  reconnect: `POST /posts` and the worker answer
  `SOCIAL_ACCOUNT_RECONNECT_REQUIRED` for them, publishing readiness reads
  `reconnect_required` / `PROVIDER_RECONNECT_REQUIRED`,
  `GET /social-connections/TIKTOK/publishing-options` answers `409
  SOCIAL_ACCOUNT_RECONNECT_REQUIRED`, and PostPeer is never called with a
  PostProxy id. Disconnecting one (and a transfer away from one)
  deletes its PostProxy profile when the PostProxy key is still configured and
  otherwise only removes the row; its waiting posts are cancelled as in
  postproxy mode.
- **Schema.** Migration `20261122180000_postproxy_connections`:
  `SocialConnection.provider` (`POSTPEER` default, or `POSTPROXY`),
  `SocialConnection.providerPlacementId` (Facebook Page id), on
  `SocialConnectAttempt` `provider`, `returnTokenHash` (unique),
  `returnTarget` and `providerResult` (JSON), and the `PostProxyProfileGroup`
  table (`userId`, `setNumber`, unique `groupId`). The column
  `postPeerAccountId` keeps its name and holds the PostProxy profile id for
  PostProxy rows; the rename waits for the PR that removes PostPeer. Deploy the
  API (with its migration) before a Mobile build that handles the new codes;
  older builds show their generic error for them.

### Direct TikTok connections (`TIKTOK_PUBLISHER=direct`, 2026-11-26, local candidate)

Step 2 of `docs/superpowers/plans/2026-11-26-direct-tiktok-publishing.md`.
With `TIKTOK_PUBLISHER=direct` (always with `SOCIAL_PUBLISHER=postproxy`)
TikTok connects through PostDee's own TikTok app; YouTube, Instagram and
Facebook keep everything described under "PostProxy connections". With the
default `postproxy` nothing below exists and every answer is unchanged.

- **Which rows can post.** A TikTok connection is usable only when it was
  saved through the direct flow (`provider` `TIKTOK`) and its sealed tokens
  are stored. A TikTok connection saved through PostProxy, or one whose tokens
  were dropped (TikTok refused the refresh token), carries
  `reconnectRequired: true` in the connections list, reads
  `reconnect_required` / `PROVIDER_RECONNECT_REQUIRED` in publishing
  readiness (a usable one reads `ready`), and `POST /posts` answers `409
  SOCIAL_ACCOUNT_RECONNECT_REQUIRED` for it. Every `TIKTOK` entry (legacy list
  and every account set) carries `directPostPublicOnly: false` (TikTok's own
  privacy choices) and `inboxDraftCaptionIncluded: false` (TikTok's inbox upload
  takes no caption; the creator writes it in TikTok).
- **Connect** (`POST /social-connections/TIKTOK/connect`) keeps its request,
  set checks and response shape. `connectUrl` is TikTok's Login Kit page
  (`https://www.tiktok.com/v2/auth/authorize/`, scopes
  `user.info.basic,video.publish,video.upload`, the configured
  `TIKTOK_REDIRECT_URI`, and a random 43-character `state`; only its SHA-256 is
  stored). The other platforms keep the PostProxy connect.
- **`GET /social-connections/tiktok/callback`** (only in this mode) is TikTok's
  redirect target: public, with the same address-keyed limit as the PostProxy
  return route (300 per 10 minutes, shared). It never exchanges the code or
  completes anything: for the live TikTok attempt with that `state` it seals
  the one-time `code` (AES-256-GCM, bound to the attempt) into the attempt, or
  records `error=access_denied` as declined (any other `error` as unknown),
  then answers like the PostProxy return route (`302` to the app's return URI
  for an app `returnTarget`, else the Thai/English page; `no-store`,
  `no-referrer`, `default-src 'none'`). An unknown or malformed `state` gets
  the page without detail. The path is fixed: `TIKTOK_REDIRECT_URI` must use
  `/social-connections/tiktok/callback`, on the API host or the short-link
  host (which lets this one path through).
- **Refresh with the nonce** of a TikTok attempt is the only place that
  completes it. Concurrent refreshes of one nonce share one answer inside an
  API instance. Nothing from TikTok yet answers like "nothing new"
  (`connectAttemptConsumed: false`); a declined login cancels the attempt and
  answers the same; another TikTok error answers `502
  SOCIAL_CONNECTION_FAILED`. Otherwise the code is exchanged, and the answer is:
  `409 SOCIAL_CONNECTION_ATTEMPT_EXPIRED` when TikTok refuses the code;
  `409 SOCIAL_TIKTOK_PERMISSIONS_MISSING` (message `Allow every permission
  TikTok asks for, then connect again.`) when the member did not grant all
  three scopes (the attempt ends and the grant is revoked); `409
  SOCIAL_ACCOUNT_ALREADY_LINKED` with `transferAvailable: false` and `linkedTo`
  (`OWN_SET` + `setNumber` when another of the caller's own sets holds the
  account, else `ELSEWHERE`) when the TikTok account is already saved (the
  attempt ends and the fresh grant is revoked); else the usual success body
  with `connectAttemptConsumed: true`. The connection is saved with
  `postPeerAccountId` `tiktok:<open_id>`, `externalAccountId` the open_id and
  `displayName` TikTok's display name, and its sealed tokens in the same
  write. When a different account replaces the slot, its TikTok grant is
  revoked and its waiting posts are cancelled. A plain refresh (no nonce)
  never touches direct TikTok rows or completes a direct TikTok attempt.
- **Tokens** are never returned or logged. Access tokens refresh when they
  expire within 5 minutes (one refresh per connection at a time; the rotated
  refresh token is saved with a compare-and-swap). TikTok refusing the refresh
  token drops the stored tokens (the row then needs a reconnect). A sweeper
  every 12 hours refreshes credentials whose refresh token expires within 30
  days.
- **Transfer** is not offered for direct TikTok accounts: `POST
  /social-connections/transfer` with a TikTok attempt's nonce answers `409
  SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE`.
- **Disconnect** revokes the grant at TikTok (best effort; a TikTok failure
  never keeps the row), then removes the row and its tokens. **Account
  deletion** (member and operator) revokes every direct TikTok grant of the
  member best effort before local data is removed; TikTok never blocks it.
- **`GET /social-connections/TIKTOK/publishing-options`** keeps its checks and
  success shape and reads TikTok's own `creator_info` with a fresh access
  token. While `TIKTOK_APP_AUDITED` is not `true`, `privacyLevelOptions` is
  reduced to `["SELF_ONLY"]` (TikTok accepts only private posts from an
  unaudited app); when TikTok does not offer `SELF_ONLY` the answer is `503
  TIKTOK_CREATOR_INFO_UNAVAILABLE`. Refused tokens or missing permissions
  answer `409 SOCIAL_ACCOUNT_RECONNECT_REQUIRED`; a malformed TikTok answer
  `502 TIKTOK_CREATOR_INFO_INVALID`; other TikTok failures `503
  TIKTOK_CREATOR_INFO_UNAVAILABLE`. A TikTok account saved through PostProxy
  answers `409 SOCIAL_ACCOUNT_RECONNECT_REQUIRED`.
- **Posting** was closed in step 2 (`503 TIKTOK_PUBLISHING_UNAVAILABLE`);
  since step 3 it is open, see "Direct TikTok publishing" below.
- **Schema.** No migration: the `TikTokCredential` table and the string
  `provider` columns from step 1 hold everything.

### Direct TikTok publishing (`TIKTOK_PUBLISHER=direct`, 2026-11-29, local candidate)

Step 3 of `docs/superpowers/plans/2026-11-26-direct-tiktok-publishing.md`.
With `TIKTOK_PUBLISHER=direct`, the TikTok platform of a post bound to a
direct TikTok account (`postPeerAccountId` `tiktok:<open_id>`) is sent by
PostDee's own TikTok app; YouTube, Instagram and Facebook platforms of the same
post keep "PostProxy publishing". Posts stay `publishProvider` `POSTPROXY`
(statuses, results, pushes, refunds and the settle sweep are shared). With the
default `postproxy` nothing below exists and every answer is unchanged.

- **Creating.** `POST /posts` and `POST /posts/daily-limit-check` accept a
  direct TikTok account (the step-2 `503` is gone). `INBOX_DRAFT` is accepted.
  Explicit `DIRECT_POST` settings still need `TIKTOK_DIRECT_POST_ENABLED=true`
  (else `403 TIKTOK_DIRECT_POST_DISABLED`) and are checked against TikTok's own
  `creator_info`, read with a fresh access token and reduced to `SELF_ONLY`
  while `TIKTOK_APP_AUDITED` is not `true` (the same rule as the
  publishing-options route): a mismatch answers `409
  TIKTOK_DIRECT_SETTINGS_INVALID`, a refused token `409
  SOCIAL_ACCOUNT_RECONNECT_REQUIRED`, other lookup failures `503
  TIKTOK_CREATOR_INFO_UNAVAILABLE` / `502 TIKTOK_CREATOR_INFO_INVALID`. The
  post answer is unchanged (no provider fields). The TikTok row is written
  with `PlatformPublish.deliveryProvider = 'TIKTOK'` and waits until its due
  time (the post's time, or now for publish now); posts whose TikTok target is
  a PostProxy account keep today's behaviour.
- **Sending** (the in-process scheduler poll, next to PostProxy's work; one
  owner at a time, at most two owners at once). When the row is due, the
  runner checks again: the post is still waiting, the plan still allows
  scheduling (scheduled posts), the account set is not locked, the bound
  account is unchanged and an active direct TikTok connection, a fresh access
  token, Direct Post still switched on, and (Direct Post) TikTok's
  `creator_info` still offers the chosen privacy (`SELF_ONLY` only while
  unaudited), allows the interaction settings and the clip length, and the
  caption fits. Then it calls TikTok `init` with `FILE_UPLOAD` (Direct Post
  with the saved privacy, interaction, branded-content and AI-generated
  choices and the effective TikTok caption as title; or the inbox upload for
  `INBOX_DRAFT`), records TikTok's `publish_id` with a compare-and-set (a row
  that changed meanwhile is never uploaded, so that init never publishes),
  and uploads the stored video in 10 MB ranges (the remainder rides on the
  last chunk) read through one short-lived signed storage URL. A failed upload
  is sent again later with a new init.
- **Results** by polling TikTok's `status/fetch`: 1 minute after the upload,
  then every 2 minutes for 20 minutes, then every 10 minutes.
  `PUBLISH_COMPLETE` -> `PUBLISHED` (`externalPostId` is TikTok's first
  public post id when it gives one; `deliveryOutcome` `PRIVATE` for
  `SELF_ONLY`, else `LIVE`); `SEND_TO_USER_INBOX` -> `PUBLISHED` with
  `deliveryOutcome` `DRAFT`; `FAILED` -> `FAILED` with `TikTok did not accept
  this post. Check the TikTok account and the video before trying again.` (its
  unit is returned since 2026-12-06, owner rule: nothing was posted; TikTok's
  `fail_reason` stays internal). A row still
  `PROCESSING_UPLOAD` 2 hours after TikTok accepted it is sent again. No final
  status 72 hours after acceptance, or a token that can no longer read it,
  fails with `Publishing result could not be confirmed. Check the platform
  before trying again.` (no refund). TikTok webhooks are a later step.
- **Failures before TikTok got the post** fail the platform and return its
  post unit (refund, once): reconnect needed (refused token or permission,
  missing tokens) `SOCIAL_ACCOUNT_RECONNECT_REQUIRED`; the plan ended
  `PAID_PLAN_REQUIRED`; a locked set `SOCIAL_ACCOUNT_LOCKED`; Direct Post
  switched off the existing Direct Post message; creator info no longer
  allowing the settings, or TikTok refusing the request as invalid (for
  example `privacy_level_option_mismatch`), `TikTok publishing options
  changed. Review the account and publishing settings before trying again.`;
  TikTok's daily limit (`spam_risk_too_many_posts`) the new fixed message
  `TikTok's daily posting limit for this account was reached, so this video
  was not posted. This is not a problem with your video. Try again
  tomorrow.`; other TikTok refusals (unaudited app, URL ownership, spam risk)
  the TikTok "did not accept" message above. Passing problems (rate limits,
  TikTok unavailable, network, storage) retry after 30 s, 1, 2, 5, then every
  10 minutes (or TikTok's `Retry-After`), and a row still not accepted 24
  hours after its time fails with the generic publish message, refunded.
- **Changes.** Before TikTok accepted the row, caption edits, reschedules,
  publish now and cancels change it locally (it moves to the new time and to
  the next generation; PostProxy is never called for it). The post keeps
  PostProxy's windows (edits and reschedules close 6 minutes before the
  time). Once TikTok accepted it (which happens at its time) nothing about it
  can change, because TikTok has no cancel: the post's `changeRules` report
  `cancelClosesSecondsBefore: 300` like a post PostProxy holds, so every
  window has closed, and the routes answer as for a post PostProxy holds.
  Disconnecting the account fails a waiting TikTok row with a refund; one
  TikTok already accepted keeps its result check, which without tokens ends
  as unconfirmed (no refund). The PostProxy schedule guard
  skips TikTok rows (the runner checks right before sending).
- **Logs** carry kinds and TikTok's short error codes only: never tokens,
  upload URLs, signed media URLs or captions.
- **Schema.** Migration `20261129120000_tiktok_direct_delivery` (additive): a
  nullable `PlatformPublish.deliveryProvider` text column (null = the post's
  provider; `TIKTOK` = PostDee's own TikTok app) and the index
  `(deliveryProvider, status, providerNextAttemptAt)`. Older builds never read
  it. PostProxy's outbox, result checks, webhook lookups and schedule guard
  skip `TIKTOK` rows; its 24-hour give-up still reads them, so after a
  rollback to `TIKTOK_PUBLISHER=postproxy` a waiting TikTok row fails 24 hours
  after its time with a refund instead of waiting forever. TikTok rows already
  accepted keep their last state until then (no runner reads them).
- **Deploy order.** The migration is additive: deploy the API (with its
  migration) first with the switch unchanged; only then set
  `TIKTOK_PUBLISHER=direct` (owner approval for environment changes).

### PostProxy publishing (`SOCIAL_PUBLISHER=postproxy`, 2026-11-22, local candidate)

PostProxy holds the schedule: a new post is handed to PostProxy right away and
PostProxy publishes it at its time. Our in-process scheduler never sends these
posts; its poll runs the PostProxy outbox instead (the due-post loop does not
run in this mode). Request shapes are unchanged; responses gain the additive
`changeRules` on every post and `refunded` on platform results (below).

- **`POST /posts`** keeps every check and the quota transaction. The post is
  stored with the internal `publishProvider = POSTPROXY` (never returned) and,
  in the same transaction, one `PlatformPublish` row per platform with status
  `PENDING`. The answer is `201` with the post `QUEUED`, as before. New checks
  in this mode: `FACEBOOK_REELS.publishMode: PAGE_DRAFT` answers `400
  FACEBOOK_PAGE_DRAFT_UNAVAILABLE`; an account saved through PostPeer answers
  `409 SOCIAL_ACCOUNT_RECONNECT_REQUIRED`; the private Direct Post default of
  very old apps that send no `platformSettings` answers `403
  TIKTOK_DIRECT_POST_DISABLED` even with `TIKTOK_DIRECT_POST_ENABLED=true`
  (TikTok's Business API publishes every video publicly). Since 2026-11-23 a
  member-chosen TikTok Direct Post is accepted while
  `TIKTOK_DIRECT_POST_ENABLED=true` (otherwise `403
  TIKTOK_DIRECT_POST_DISABLED`, as in every mode), with the usual caption and
  `creatorInfoRevision` checks, and must fit the fixed public-only options
  (`409 TIKTOK_DIRECT_SETTINGS_INVALID` for another audience or more than 600
  seconds).
- **Results** (`GET /posts`, `GET /posts/:id`): waiting platforms read
  `status: "PENDING"` until PostProxy reports them; the post stays `QUEUED`
  until every platform is final, then becomes `PUBLISHED`,
  `PARTIAL_PUBLISHED` or `FAILED` once (with the latest platform publish time)
  and the one publish-result push is sent. No provider state is returned.
- **Outbox** (every scheduler poll, 5 s): each waiting row becomes its own
  PostProxy post (one profile) with the platform's caption as `body`,
  `scheduled_at` only when the time is more than 30 s ahead (otherwise it
  publishes now), the account set's `profile_group_id`, a signed R2 video URL
  valid for at least an hour, and `Idempotency-Key:
  pd:<postId>:<PLATFORM>:g<generation>` (the same on every retry). Platform
  parameters: TikTok inbox draft `{ upload_as_draft: true }` (PostProxy
  ignores every other TikTok parameter for a video draft, the caption
  included: the creator writes it in TikTok); TikTok Direct Post
  `{ privacy_status: "PUBLIC_TO_EVERYONE", disable_comment, disable_duet,
  disable_stitch, made_with_ai, brand_content_toggle, brand_organic_toggle }`
  from the stored settings (`disable_*` are the inverse of the member's allow
  choices and always sent, because PostProxy defaults them to `true`;
  `made_with_ai` is `isAigc`) with the caption as `body`, sent only while
  `TIKTOK_DIRECT_POST_ENABLED=true` and only after the caption limit and the
  public-only options are checked again (proved by a live test on
  2026-11-23: the video was public within about a minute with its caption
  and hashtags); YouTube `{ title, privacy_status,
  made_for_kids, contains_synthetic_media }` (the last two only for explicit
  settings; title as today); Instagram `{ format: "reel", share_to_feed,
  made_with_ai, cover_url }` or `thumb_offset` (milliseconds) from the cover
  frame; Facebook `{ format: "reel", page_id }` (no draft, no AI label, no
  cover). Since 2026-12-17 (local candidate) Instagram, Facebook, TikTok
  Direct Post, YouTube and Threads add `first_comment` when the stored
  settings carry `firstComment` (see "Automatic first comment"); a TikTok
  inbox draft never does. PostProxy posts it after the post and reports no
  failed comment. Right before each create the target account is resolved as at
  publish time today (the bound account, the plan's account-set limit), and a
  scheduled post whose owner's plan no longer allows scheduling fails with
  `PAID_PLAN_REQUIRED` (the same plan read as the old publish-time check, with
  the 24-hour renewal grace described under the scheduled `BASIC` rule; posts
  set to publish now are not plan-checked). Up to 4 accounts at once;
  one account's rows are sent one after another inside its owner lifetime,
  and an account being deleted is skipped.
  Media URLs handed to PostProxy are signed download URLs. For a post sent now
  they are valid for 1 hour. For a scheduled post (2026-12-08), the video URL
  and the Instagram `cover_url` are signed when the row is handed to PostProxy
  and stay valid until the post's scheduled time plus 24 hours, capped at 7
  days, the longest a signed S3/R2 URL can live. PostProxy's support said
  (2026-11-20) that it copies the video into its own storage when it accepts
  the post; a long-scheduled real post has not confirmed this yet, so the
  longer lifetime is a safety net. If PostProxy only fetched media at the
  scheduled time, a post scheduled more than about 6 days ahead could still
  fail with `media.failed`: its platform fails with the "video could not be
  processed" message and its unit is returned. Media retention is unchanged.
- **Due time.** Each platform row has an internal due time: the post's time
  (or when it was created, for publish now), moved by a reschedule and set to
  the moment of a publish now, and PostProxy's publish time once accepted. The
  24-hour create give-up and the 72-hour result give-up count from it, so a
  post created days ago and set to publish now is sent, not failed.
- **Outbox failures**: a local problem (account missing, changed or locked,
  caption, TikTok Direct Post, paid plan ended) fails the platform with
  today's message; PostProxy `422` fails it with a fixed message (PostProxy's
  text is kept only internally). A `404` fails it with
  `SOCIAL_ACCOUNT_RECONNECT_REQUIRED` only when PostProxy confirms the profile
  is gone (its group still answers and the profile does not, or sits in
  another group); any other `404` (a wrong `POSTPROXY_API_BASE_URL` answers
  404 everywhere) keeps the row waiting and pauses creates for 10 minutes
  (`PUBLISH_PROVIDER_NOT_FOUND`, monitoring alert). `429`, `5xx`, `409`,
  timeouts, network errors and unreadable answers retry after 30 s, 1, 2, 5,
  then every 10 minutes (at least `Retry-After`) with the same key. Every
  create retry, these and the local ones (plan, accounts, profile groups or
  media link unreadable) alike, logs a warning `PostProxy create retry` with
  the platform, the attempt number, a reason code (`api_<kind>_<status>`,
  `request_timeout`, `request_network` or `local_<what>`, such as
  `local_media_url_unavailable`) and the wait in seconds; never an owner, a
  post or PostProxy's text (since 2026-12-16). A row not
  handed over 24 hours after its due time fails (checked every 5 minutes,
  also while PostProxy refuses creates). `401` (our key refused) pauses every
  PostProxy call for 10 minutes (log `PUBLISH_PROVIDER_UNAUTHORIZED`,
  monitoring alert) and leaves rows as they are. A `403` never pauses
  anyone: the post waits with the same backoff as other retries. A `403` that
  names a plan or limit keeps the post waiting (never failed for it). Any
  other `403` fails the post with `SOCIAL_ACCOUNT_RECONNECT_REQUIRED` (unit
  returned) only after it was refused with `403` five times (other failures
  not counted) and only once a post for another PostProxy group went through
  after its first `403`, as seen by the running API since it started. If
  PostProxy refuses every post this way, nobody's post fails for it; the
  24-hour give-up still ends each post, with its unit returned. Monitoring
  (`postproxy.forbidden`) reports a post refused five times without such
  evidence.
  `402` retries and pauses only creates for 10 minutes
  (`PUBLISH_PROVIDER_NO_CREDITS`, monitoring alert), so result checks,
  the settle sweep, owed deletes and the schedule guard keep running; `429`
  and `5xx` pause every call briefly (`PUBLISH_PROVIDER_RATE_LIMITED`,
  `PUBLISH_PROVIDER_UNAVAILABLE`). When a pause starts, administrators
  (admin console owners and viewers) get one push per reason per hour
  ("PostDee publishing is paused", data `type: team_publishing_paused`,
  `reason`); members see nothing.
- **Webhook results** (handlers of `POST /webhooks/postproxy`):
  `platform_post.published` reads `GET /api/posts/:id` for the permalink (a
  passing failure answers `500` so PostProxy retries) and records `PUBLISHED`
  with `externalPostId` = permalink, else the platform id (a TikTok inbox draft
  keeps no reference), `deliveryOutcome` as requested (TikTok inbox `DRAFT`,
  TikTok Direct Post `LIVE`),
  `publishedAt` = PostProxy's attempt time. `platform_post.failed` and
  `media.failed` record `FAILED` with a fixed message per platform (TikTok frame
  rate rejections keep their recovery message; a YouTube upload limit, below,
  records `The YouTube upload limit was reached, so this video was not posted.
  This is not a problem with your video. Try again later.`);
  `platform_post.failed_waiting_for_retry` keeps waiting. Every transition is a
  compare-and-set from `PENDING`, so duplicate or late deliveries change
  nothing; unknown posts are acknowledged.
- **Reconciler** (every 5 minutes): waiting rows still without a result 15
  minutes after their time are read from PostProxy and finished the same way.
  Since 2026-12-10 a row PostProxy accepted more than 30 minutes before its
  time is also read once 10 minutes after acceptance, so a failure PostProxy
  reported before the row was saved (its webhook names an unknown post id and
  is acknowledged unchanged, because Staging and Production share one PostProxy
  account) shows within minutes; if that read finds no final result, the next
  read is 15 minutes after the post's time;
  a post PostProxy no longer has, or has without this platform, fails at once
  with `This post was not sent. Post it again.`; one still processing is read
  again every 15 minutes and fails as "could not be confirmed" 72 hours after
  its due time. Posts whose platforms are all final but whose status was not
  set (a crash in between) are finished by the settle sweep; it reads only
  posts already due (or set to publish now) and posts with a platform that
  became final in the last 6 hours, never every queued post.
- **First comment checks** (2026-12-18, local candidate). PostProxy posts the
  automatic first comment itself and sends no result for it, so PostDee
  checks it through PostProxy's Comments API. When a platform row whose
  stored settings carry a `firstComment` becomes `PUBLISHED` (webhook or
  reconciler; never a TikTok inbox draft, a reminder, PostPeer or direct
  TikTok row), the same write sets the internal state `CHECKING` with the
  first check 5 minutes after the publish time (TikTok 15). The scheduler
  poll runs due checks at most once a minute, up to 25 rows per run and 4
  accounts at once (one account's rows one after another inside its owner
  lifetime; an account being deleted is skipped), and not while PostProxy
  calls are paused. Each due row is first claimed by moving its check time
  10 minutes ahead (compare-and-set), so two runs never check one row and a
  check that crashed runs again later; its result is written only while the
  row is still at that claim, and a push follows only that write, so each
  push is sent once per row. A check reads `GET /api/posts/:id/comments?
  profile_id=` for the row's PostProxy post and the profile bound to the
  post (`per_page=50`, `from` = 10 minutes before PostProxy accepted the
  post, up to 3 pages, replies included) and looks for a comment whose text,
  Unicode-composed with white space collapsed and trimmed, equals the first
  comment. PostProxy's reference does not say whether its own first comment
  is listed as an outgoing comment or only as `synced` once fetched from the
  platform, so `published` and `synced` both mean it is up (a live copy wins
  over an in-progress or failed one):
  - Up: `POSTED`, final except on TikTok, where it is then pinned (`POST
    /api/posts/:id/comments/:commentId/pin`, asynchronous): `{accepted: true}`
    keeps it `POSTED` for the member while the next look reads
    `platform_data.pinned` (`true` or absent: `PINNED`; `false`: pin again).
    At most 3 pin requests in all, then `PIN_FAILED`; a comment already
    pinned is `PINNED` without a request; a `4xx` answer to the pin (`405`
    for TikTok profiles connected before 2026-09-30, `403`, `404`, `422`) is
    `PIN_FAILED` at once; `429`, `5xx` and network failures are tried again at
    the next look and count toward the 3. A comment no longer listed during
    the pin looks stays `POSTED`.
  - `failed`: `NOT_POSTED`, and the `first_comment_not_posted` push. A failed
    comment that carries PostProxy's `error_details.postproxy_note` (it may
    have been delivered after all) counts as still in progress, so the
    member is never told to paste a comment that may be there.
  - `pending`, `failed_waiting_for_retry`, `delivery_unconfirmed`, any other
    value, or not found: looked for again 10, 15, 30 and 60 minutes later,
    then hourly, until 6 hours after the publish time (TikTok 48 hours,
    because TikTok adds the comment only after moderation); the last look is
    at that deadline. Then `UNCONFIRMED` and the `first_comment_unconfirmed`
    push, never the "did not go up" one.
  - The list answers `404`, `405`, `422`, another `4xx`, `403` or an answer
    that cannot be read (comments not available for that profile or post):
    `UNCHECKED`, nothing shown, no push (an unreadable answer is reported to
    monitoring). `401` pauses PostProxy calls as elsewhere; `429` ends the
    run; `429`, `5xx`, timeouts and network failures are tried again at the
    next gap and count toward the deadline.
  - A row whose post is gone, that is no longer `PUBLISHED`, that is
    delivered by someone else, or whose post no longer carries the first
    comment stops (no next check; `UNCHECKED` while still looking, `POSTED`
    while a pin was waiting).
  Members read the result as `platformResults[].firstComment.status` (see
  `GET /posts/:id`). Other people's comments are read only to find the
  member's own: no comment text or author is stored or logged; only the
  state, the matched comment's PostProxy id and the check times are kept on
  the platform row. No webhook subscription or environment variable is
  involved.
- **Legacy posts** queued before the switch (no `publishProvider`) are never
  sent: when due they fail with `SOCIAL_ACCOUNT_RECONNECT_REQUIRED` (or
  `PAID_PLAN_REQUIRED`, as before), with the usual post status and push, and
  their units are returned. This runs only with `SOCIAL_PUBLISHER=postproxy`.
- **Post units for platforms that were never sent** (owner decision
  2026-11-23, PostProxy posts and legacy posts failed by this mode; posts
  sent by the in-process publisher follow "Post units of failed platforms"
  above since 2026-12-06). A platform's unit is returned, once, when it
  failed before reaching the social platform: PostProxy `422`, a confirmed
  missing profile (`404`), a local preparation failure (account missing,
  changed, locked or saved through PostPeer, caption, TikTok Direct Post,
  paid plan ended), the 24-hour give-up, `media.failed`, a post PostProxy
  lost or kept without the platform, the schedule guard (`PAID_PLAN_REQUIRED`,
  `SOCIAL_ACCOUNT_LOCKED`, TikTok Direct Post switched off), a disconnect or a different account saved into
  the slot, and a legacy post failed as above. Since 2026-12-06 (owner rule: a
  credit is spent only on a post that went out) a failure the platform
  reported after PostProxy handed the post over is returned too:
  `platform_post.failed`, and a `failed` result read by the reconciler, on
  every platform. Before, only a YouTube upload limit (owner decision
  2026-11-28) was returned; that case keeps its own message (below). Not
  returned: a `deleted` or `pending_deletion` result read by the reconciler
  (the post may have been live before it was removed) and a result that could
  not be confirmed in 72 hours (it may have been published). A failed
  platform whose unit was returned no longer makes its post a delivery
  record, so the post (or that platform) can still be cancelled while other
  platforms wait. A YouTube Shorts failure whose error,
  `platform_error_code`, `platform_error_message` or `postproxy_note` names
  an upload limit (`quotaExceeded`, `dailyLimitExceeded`, `rateLimitExceeded`,
  `userRateLimitExceeded`, `uploadLimitExceeded`, the word "quota", "upload
  limit", or YouTube's "exceeded the number of videos") shows
  `The YouTube upload limit was reached, so this video was not posted. This
  is not a problem with your video. Try again later.` instead of the generic
  YouTube text. An add-on unit is returned first, as with a
  platform removal; the monthly count and `GET /billing/subscription`
  `usedPostsThisMonth` drop with it. **Returned units** (2026-12-10): a monthly
  unit returned in a later UTC month than the post was created is recorded in
  `MonthlyPostUnitReturn` with the time it was returned and counts in that
  month, where the member can use it; units returned before 2026-12-10 keep
  counting in their post's month. The return is recorded on the post, so a
  later cancel, platform removal or transfer never returns the same unit
  again. The platform result then carries `refunded: true` (absent
  otherwise); Mobile shows "The post credit for this channel was returned."
  Older app builds ignore the field. The admin console leaves returned units
  out of `quotaPostUnits` and reports them as `refundedPostUnits` (see "Admin
  console").
- **Change rules** (every post in `GET /posts`, `GET /posts/:id` and the post
  in mutation answers): `changeRules: { captionEditClosesSecondsBefore,
  rescheduleClosesSecondsBefore, cancelClosesSecondsBefore }`, whole seconds
  before `scheduledAt` at which that change closes, or `null` for no closing
  window. Posts sent by the in-process scheduler (every mode but PostProxy):
  `{ 60, null, null }`, as before. PostProxy posts: `{ 360, 360, 300 }` once
  PostProxy holds a still-waiting platform of the post, `{ 360, 360, null }`
  while every platform is only in our outbox. Mobile uses them; without them
  (an older API) it keeps its earlier rules.
- **Owed deletes.** When a PostProxy delete fails while the local change goes
  on anyway (a create PostProxy finished after the row was cancelled or
  recreated, a transfer, disconnect or reconnect cancel, a rolled-back
  creation, a post deleted locally), the PostProxy post id is recorded in
  `PostProxyPendingDelete` and retried after 1, 2, 5, 10 and 30 minutes, then
  hourly, until PostProxy answers `deleted` or `not_found` (monitoring alert
  once retries reach the hourly stage). Records hold no member data and
  outlive the post. A cancel also moves rows still only in our outbox to the
  next generation before the local delete, so a create in flight can no
  longer be recorded and is deleted at PostProxy instead.
- **Rollback.** With another `SOCIAL_PUBLISHER` and `POSTPROXY_API_KEY` kept,
  posts already made for PostProxy keep their outbox, result webhooks,
  reconciler, settle sweep, owed deletes, schedule guard and change paths
  (the scheduler starts this work next to its due-post loop on every poll,
  with its own single flight, so a slow due-post round never holds it back);
  new posts follow `SOCIAL_PUBLISHER`, and legacy posts are sent by that mode
  as usual. PostProxy posts no longer count as backlog for
  `SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG`.
- **Housekeeping**: processed `ProviderWebhookEvent` rows older than 30 days
  are deleted once a day. Post media retention works as for other posts.
- **Fixed failure messages** (`errorMessage`, English; the admin console
  translates them): `<Platform> did not accept this post. Check the <TikTok
  account | YouTube channel | Instagram account | Facebook Page> and the video
  before trying again.`, `This post could not be prepared for publishing. Check
  the video and the post settings before trying again.`, `The video could not
  be processed for publishing. Export the video again before trying again.`,
  `This post was not sent. Post it again.`, and
  `SOCIAL_ACCOUNT_RECONNECT_REQUIRED`. Older app builds show their generic
  text for these.
- **Changes to a waiting post** (PostProxy posts only; posts queued for
  PostPeer and every other mode behave as before). PostProxy accepts changes
  only until 5 minutes before the time, so:
  - **`PATCH /posts/:id/caption`** and **`PATCH /posts/:id`** (reschedule)
    answer `409 POST_EDIT_WINDOW_CLOSED` (`minutesBefore: 6`) when the post's
    current time is 6 minutes away or less, past, or the post is set to
    publish now; a reschedule also when the new time is 6 minutes away or
    less. Otherwise every platform PostProxy already holds is updated
    there first (`PATCH /api/posts/:id` with the platform's caption as
    `body`, `scheduled_at`, and for YouTube the platform parameters with the
    title but never `first_comment`; TikTok, Instagram, Facebook and Threads
    send no platform parameters. PostProxy merges update parameters into the
    stored ones, so every `first_comment` sent at create stays), then the
    local post. PostProxy `422` answers `409
    POST_EDIT_WINDOW_CLOSED`; a timeout, network error, `429` or `5xx`
    answers `503 PUBLISH_QUEUE_UNAVAILABLE`. In both cases nothing changes
    locally and platforms already updated at PostProxy are put back. The
    result check moves with a new time.
  - Platforms still only in our outbox change locally only; they then move to
    the next outbox generation (new idempotency key), so a create already in
    flight with the old values is deleted at PostProxy and the platform is
    created again from the stored post. A platform the outbox handed over
    meanwhile is updated at PostProxy afterwards.
  - **`POST /posts/:id/publish-now`**: within 5 minutes of the time (or past
    it) the post is already going out, so the answer is `200` with the post
    unchanged. Otherwise platforms PostProxy holds are deleted there (never on
    the social platform), the post loses its schedule, and the outbox creates
    every platform again without `scheduled_at` (next generation). A PostProxy
    failure answers `503 PUBLISH_QUEUE_UNAVAILABLE` with the schedule kept;
    a platform already deleted is created again with its time.
  - **`DELETE /posts/:id`**: `409 POST_CANCEL_WINDOW_CLOSED` when the time is 5
    minutes away or less (or past, or publish now) and PostProxy holds at
    least one still-waiting platform; platforms still only in our outbox can
    always be cancelled. When a platform already received the post (or failed
    with its unit kept), the post is kept: its delivered results and units
    stay, the platforms still waiting are cancelled (deleted at PostProxy
    first) with their units returned, and the answer is `409
    POST_ALREADY_PUBLISHED` with `cancelledPlatforms` and the latest `post`
    (see `DELETE /posts/:id`). Otherwise platforms PostProxy holds are deleted
    there first (already gone is fine), then the post is deleted and its units
    are returned as before. A PostProxy failure answers `503
    PUBLISH_QUEUE_UNAVAILABLE` and nothing is deleted locally.
  - These `503` answers never stand for a social post created at PostProxy,
    so they do not keep the member's operation ticket (account deletion is
    not blocked).
- **An account leaves** (cancel hooks; the PostProxy profile is already gone,
  so a failed PostProxy delete is only reported and the local change goes on):
  - Disconnect, a connect that saves a different account into the slot, and a
    refresh that finds the profile gone from its group (confirmed by asking
    for that profile when the list only lacks it): the account's waiting
    platforms are deleted at PostProxy and become `FAILED` with today's
    message for an account that is no longer available (`Publishing to this
    platform failed. Please try again later.`), and their units are
    returned; a post whose platforms are all final is settled once with the
    one push.
  - Transfer to another member: as today, a post only for that account is
    removed and other posts lose that platform (refund as today), after the
    platforms are deleted at PostProxy. A post whose platform already
    received it, or that platform itself, is never removed, so its result and
    its used unit stay.
  - Account deletion: every waiting PostProxy post of the member is deleted at
    PostProxy before the groups. Best effort (`404` is fine): deleting a group
    stops its posts as well and that step must succeed, so a PostProxy failure
    on a post never blocks the deletion by itself.
- **Schedule guard** (a cycle starts every 10 minutes on the scheduler poll,
  once the previous cycle has ended, and walks the owners chosen by a
  platform due within the next 30 minutes or overdue in our outbox: one batch
  of 50 owners per poll with at least 30 seconds between batches, resuming
  after the last owner checked until a batch shorter than 50 ends the cycle.
  One poll never carries more than one batch, so the guard cannot hold up the
  outbox, and each platform is still checked at least twice before its time
  while a cycle fits in 15 minutes, about 1,500 such owners. It also runs at
  once for one owner, all of that owner's waiting platforms, after a
  RevenueCat subscription event answered `200`): for the owner's scheduled
  PostProxy posts, when the plan no
  longer allows scheduling (the same plan read as the old publish-time check,
  with the 24-hour renewal grace for a paid plan or bought extra set still
  `ACTIVE` and renewing past its stored end) every waiting platform is deleted at PostProxy and fails with
  `PAID_PLAN_REQUIRED`; otherwise a platform whose account set is locked by
  the plan's limit fails with `SOCIAL_ACCOUNT_LOCKED`. Since 2026-11-23, while
  `TIKTOK_DIRECT_POST_ENABLED` is off, a waiting TikTok Direct Post is deleted
  at PostProxy and fails first with `TikTok Direct Post is not available right
  now. No video was sent to TikTok. Send it to TikTok as a draft instead.`,
  as the in-process worker refused one at publish time; this check needs no
  plan, so it also runs for local mock plans. Their units are returned. It covers platforms still only in our outbox (also when their
  time passed while PostProxy refused creates; no PostProxy call is needed,
  so a pause does not stop it) and platforms PostProxy holds whose time is
  still ahead (not while PostProxy calls are paused). A PostProxy failure
  keeps the row waiting for the next run. Posts set to publish now and
  platforms PostProxy holds that are already due are not touched. One read of
  the owner's waiting rows and one of their posts per owner. Local mock plans
  (a plan from a request header) are not checked, as before.
- **Schema.** Migration `20261122190000_postproxy_publishing` (additive, not
  yet deployed anywhere): nullable `Post.publishProvider`,
  `Post.refundedPlatforms` (default empty); on `PlatformPublish`
  `providerAttempts` (default 0), `providerNextAttemptAt`,
  `providerAcceptedAt`, `providerLastError` (internal), `providerGeneration`
  (default 0), `providerDueAt`, `providerRefundable` (default false); the
  table `PostProxyPendingDelete`; and indexes on `PlatformPublish (status,
  providerNextAttemptAt)`, `(providerPostId)`, `(status, providerDueAt)`,
  `(status, updatedAt)`, `Post (userId, status)` and
  `PostProxyPendingDelete (nextAttemptAt)`. Migration
  `20261218120000_first_comment_checks` (2026-12-18, additive, local
  candidate): on `PlatformPublish` the nullable `firstCommentState`,
  `firstCommentCheckAt`, `firstCommentProviderId` (the matched comment's
  PostProxy id) and `firstCommentUpdatedAt`, `firstCommentChecks` (default
  0), and an index on `(firstCommentCheckAt)`. No backfill: rows published
  before it are never checked. Older API builds never read or write these
  columns, so rolling back the code needs no data change. Deploy order: this
  API (the migration runs with the deploy: Production in `preDeployCommand`,
  Staging at the start of `startCommand`) before app builds that read
  `firstComment.status`.

### PostProxy group cleanup (`SOCIAL_GROUP_CLEANUP`, 2026-11-23, local candidate)

PostProxy bills every profile group for its whole lifetime, also while it
holds no profile (PostProxy support, 2026-12-01; the pricing page's footnote
says otherwise), so the API deletes the groups of members who stopped using
PostDee and groups nobody uses (owner-approved rules of 2026-11-22; empty
groups since 2026-12-01). PostProxy treats connecting and disconnecting, or
deleting and recreating groups, only to avoid charges as pricing abuse, so
these rules delete groups that are no longer needed and nothing else. It runs only with
`SOCIAL_PUBLISHER=postproxy` and `SOCIAL_GROUP_CLEANUP=dry_run` or `on`
(default `off`; Production runs `on` since 2026-12-10, Staging `dry_run`). The only response change is the additive `cleanupWarnings`
on the `GET /social-connections` family (below), sent only with `on`.

| Rule | Condition | Deleted |
| --- | --- | --- |
| 1 | The member deletes their account | Every group at once, inside account deletion (above, unchanged) |
| 2 | A set is locked by the plan's account-set limit for 7 days in a row (a paid plan ended or moved down) | That set's group. Only sets above the new plan's limit; the main set then follows rule 3. Deleting every set when a paid plan ends is the one-line `paidPlanEndCleanupScope = 'every_set'` |
| 3 | A `BASIC` member with no activity for 30 days: the later of `User.lastActiveAt` plus one day (it keeps the first request of the last active UTC day; `updatedAt` while unset) and the member's newest post. After paid access ends (a bought plan, also on hold such as `PAST_DUE` or with a late renewal webhook, or an admin trial) the clock starts no earlier than 7 days after that end: the later of the subscription's `currentPeriodEnd` and last change, and the trial's end or revocation | Every group of the member |
| 4 | `EXTRA_SET_ENDED`: a bought extra set is not renewed (renewal turned off, a lower quantity at renewal, a refund, an expiry). See "Paid extra account sets" below | The sets above the new limit (ranked as for rule 2), at the add-on's access end: warned 3 days ahead when renewal is off (a confirmed cancel); a drop seen only afterwards (a deferred lower quantity shows only at renewal) is deleted no sooner than 48 hours after its warning. A billing problem the member did not cancel (store billing retry, account hold) gets 7 days after the access end, as rule 2. Sets a second extra-sets product still pays for are kept. Applies for 7 days after the deadline; a set still locked later follows rule 2. Before any warning or deletion the member is re-read from RevenueCat; a failed or unconfigured read skips the member that run, and nothing is deleted on a stored access end alone |
| 5 | No profile of the group is `active` at PostProxy (expired, inactive, gone, or no profile at all) for more than 14 days. Any active profile counts, saved locally or not. A group with no profile at all whose set has no saved PostProxy account (a connect started and abandoned, or every account disconnected) is due as soon as the empty read is confirmed (below), not after 14 days (2026-12-01) | That set's group |

- **Hourly**, in-process, first five minutes after start, up to 100 groups per
  run, one owner at a time inside its owner lifetime; owners being deleted are
  skipped. The run resumes after the last owner checked; that cursor is stored
  (`BackgroundJobCursor` row `postproxy-group-cleanup`), so a deploy does not
  start again at the first owner. One `GET /api/profiles?profile_group_id=`
  per group. Rule 2 applies only while `SOCIAL_MULTI_ACCOUNT_ENABLED=true`, and
  rules 2 and 3 need a stored plan (local mock plans from a request header are
  not checked).
- **Warning first.** A warning goes out 3 days before the deadline: it is
  stored on the group with the earliest deletion time (a compare-and-set, so of
  several API instances only one sends it), listed for the member in
  `cleanupWarnings`, recorded for the admin console and pushed. A failed or
  undelivered push never undoes it. A group is deleted only once its deadline
  has passed and its warning is at least 48 hours old, so a late run
  (downtime) warns first. A group with no profile at all and no warning is
  deleted at its deadline (for an unused set, once a later run confirms it
  empty, so within about one to two hourly runs after an abandoned connect
  attempt expires) without a warning or a removal push; a warned group
  keeps its full 48 hours even if it later reads empty. The warning is
  withdrawn when its condition stops (renewal or upgrade, reconnect, new
  activity), and the clock starts again if it returns.
- **Empty reads.** An empty profile list, or a `404` that a direct
  `GET /api/profile_groups/:id` confirms, counts only when a later run (at
  least 30 minutes on) reads the group empty again; a `404` on the list while
  the group still holds profiles skips the group. A group is left alone while
  the member has an unexpired connect attempt into it (they are reconnecting),
  checked again right before the delete.
- **Deleting** a group: `DELETE /api/profile_groups/:id` at PostProxy first;
  a `404` there removes local rows only once a direct lookup also answers
  `404`. Then the set's waiting PostProxy posts fail as for an account that
  left (deleted at PostProxy best effort, `errorMessage` as today, one
  publish-result push per settled post); then, in one owner-fenced write, the
  group record, the set's PostProxy connections and any pending connect attempt
  into that group are removed. The set's name and active choice stay, and the
  member can connect again at any time. The design listed the posts first; the
  group goes first on purpose, so a PostProxy failure never leaves a member
  with failed posts while the set stays connected. Every step repeats safely,
  so a failure after the remote delete finishes on the next run.
- **Failures.** PostProxy unavailable, rate limiting or refusing the key (and
  timeouts or network errors) stops the run before anything else changes and
  is reported (`SOCIAL_GROUP_CLEANUP_PROVIDER_UNAVAILABLE`); the next run
  resumes at the same owner. Any other PostProxy error (validation, conflict,
  a bad response, a lookup that contradicts the list) skips that group only,
  is reported (`SOCIAL_GROUP_CLEANUP_GROUP_SKIPPED`), and the run goes on. Since
  2026-12-23 the server log line of a skipped group names the operation, the
  group, the hashed owner, the set and PostProxy's own reason (error reports
  carry no provider text), so an operator can see why a group stays. The
  run is skipped while PostProxy publishing is paused.
- **Pushes** (`type: "social_account_set_cleanup"`, below): one warning and one
  removal notice per set for rules 2, 4 and 5, and one of each per member for rule
  3. Copy in Thai, English, Vietnamese and Filipino names the set by its name or
  "บัญชี N" / "Account N" / "Tài khoản N" and never a provider.
- **Admin console.** Each warning and removal is a `SocialGroupCleanupEvent`
  row (set number, `WARNED | REMOVED`, rule reason, `deleteAfter` for a
  warning, time). The member detail (`POST /admin/api/member`) lists the
  latest 20 as `groupCleanupEvents`, newest first.
- **`dry_run`** keeps the condition times (so the log is meaningful) but sends
  no push, deletes nothing and never records a warning or an event. Each run
  logs one line per group it would warn or delete:
  `code: "SOCIAL_GROUP_CLEANUP_DRY_RUN"`, `action` (`warn`, with
  `overdue: true` past the deadline, or `delete`), `rule`, `reason`, `owner` (a
  16-character one-way hash, never the user id), `setNumber`, `days` since the
  condition began and `profiles`. `on` logs only counts.
- **`cleanupWarnings`** on `GET /social-connections` (and every response that
  returns the connections list), present only while at least one warning
  stands and only with `SOCIAL_GROUP_CLEANUP=on`:
  `[{ "setNumber": 2, "reason": "set_locked", "deleteAfter": "2026-11-26T10:00:00.000Z" }]`.
  `reason` is `set_locked`, `inactive` (covers every set),
  `connections_unhealthy` or `extra_set_ended` (rule 4, added 2026-11-24;
  older builds ignore a reason they do not know); `deleteAfter` is the
  earliest deletion time. Mobile
  shows one notice per warning on Connect channels (the inactive one once);
  older builds ignore the field.
- **Schema.** Migration `20261123100000_postproxy_group_cleanup` (additive):
  nullable `lockedSince`, `unhealthySince`, `emptySeenAt`, `cleanupWarnedAt`,
  `cleanupWarnReason` (`SET_LOCKED | INACTIVE_FREE_ACCOUNT |
  CONNECTIONS_UNHEALTHY`) and `cleanupDeleteAfter` on `PostProxyProfileGroup`;
  new tables `SocialGroupCleanupEvent` (cascades from `User`) and
  `BackgroundJobCursor`. Account deletion still cascades. Deploy the API (with
  its migration) before switching the mode to `dry_run`; older Mobile builds
  list the push without opening a screen.

### Threads (`THREADS`, 2026-12-01, local candidate)

Owner decision 2026-12-01: Threads is a fifth destination, for paid plans,
posted only through PostProxy (`SOCIAL_PUBLISHER=postproxy`). PostPeer has no
Threads support. Limits come from PostProxy's Threads reference (read
2026-12-01).

- **Platform value:** `THREADS` (Prisma `Platform` enum, additive migration
  `20261201110000_threads_platform`:
  `ALTER TYPE "Platform" ADD VALUE IF NOT EXISTS 'THREADS'`). Deploy order:
  the migration with the API, before any Mobile build that sends `THREADS`.
  Older builds never send it.
- **Availability:** with any other `SOCIAL_PUBLISHER`, `POST /posts`,
  `POST /posts/daily-limit-check` and `POST /social-connections/THREADS/connect`
  answer `409 { status: 'error', code: 'PLATFORM_NOT_AVAILABLE', message:
  'Threads is not available yet' }`. A Threads row that still reaches the
  PostPeer publisher fails before any provider call with the platform result
  `Threads is not available yet`. Disconnecting a saved Threads account works
  in every mode.
- **Lists (backward compatible):** installed builds before Threads refuse a
  fifth or unknown platform in publishing readiness. So `GET
  /social-connections`, the refresh, connect-return, transfer and account-set
  answers, and `GET /social-connections/publishing-readiness` add a `THREADS`
  entry (always last, in the legacy list and every account set) only when the
  request carries the header `X-PostDee-Platforms: THREADS` (comma-separated
  platform values, case-insensitive), and only with the PostProxy publisher or
  while the member still has a saved Threads account. A client that sends the
  header and gets no `THREADS` entry shows Threads as not available.
- **Connect:** PostProxy platform slug `threads`; connect, return route,
  refresh, disconnect, transfer, account sets and readiness work as for
  Instagram, with one Threads account per set. The connect URL may also start
  on `threads.com`, `threads.net`, `instagram.com` or `facebook.com`.
- **Posting:** each Threads row becomes a PostProxy post with
  `platforms.threads = { topic_tag }` (or `{}` without a topic; since
  2026-12-17 also `first_comment` when the settings carry `firstComment`,
  see "Automatic first comment"), the effective
  Threads caption as `body`, and the row's video. There is no cover, AI label
  or draft: `coverImageS3Key` and `coverFrameTimeMs` are ignored for Threads.
  The Mobile app sends Threads the Instagram Reels file through
  `platformVideoS3Keys.THREADS` (the same key as `INSTAGRAM_REELS`). PostDee's
  own schedule is used (`scheduled_at`), as for the other platforms. A
  rejected Threads post shows `Threads did not accept this post. Check the
  Threads account, the topic and the video before trying again.`
- **Settings:** `platformSettings.THREADS` is `{}` or `{ topicTag }` plus the
  optional `caption` override and, since 2026-12-17, the optional
  `firstComment` (at most 500 UTF-16 units; see "Automatic first comment").
  The topic cannot be changed after PostProxy has the post.
- **Limits:** captions at most 500 UTF-16 units (`PLATFORM_CAPTION_INVALID`
  with `reason: THREADS_CAPTION_TOO_LONG`); videos up to 300 seconds (5
  minutes) and 1 GB, mp4 or mov, one per post. The API does not know a clip's
  length; the app trims Threads to 5 minutes (trim to fit). The daily limit is
  15 posts per account in any rolling 24 hours, as for the other platforms, and
  `GET /billing/status` lists `THREADS: 15` in `platformDailyPostLimits`. Post
  units count Threads like any other platform.
- **AI captions:** `POST /captions/generate-from-clip` accepts `THREADS` in
  `platforms` and writes a short Threads version with at most one hashtag.
- **Channel presets, admin console, service incidents, monitoring:** accept
  `THREADS`.
### Free plan on PostPeer (`SOCIAL_FREE_PLAN_PUBLISHER`, 2026-12-01, local candidate)

PostProxy bills every profile group for its whole lifetime, so a free member
who connects costs a group each month; PostPeer bills per post. With
`SOCIAL_FREE_PLAN_PUBLISHER=postpeer` free (Basic) members connect and post
through PostPeer, to TikTok and YouTube Shorts only, while paid members keep
PostProxy; both pipelines run in the one API process. Plan:
`docs/superpowers/plans/2026-12-01-free-plan-postpeer.md`. Customer text never
names either provider.

- **Configuration.** `SOCIAL_FREE_PLAN_PUBLISHER` is `off` (default; unset
  means off) or `postpeer`; any other value fails startup. `postpeer` needs
  `SOCIAL_PUBLISHER=postproxy` and `POSTPEER_API_KEY`, and cannot be combined
  with `TIKTOK_PUBLISHER=direct`; each fails startup with its own message.
  Optional `POSTPEER_TIKTOK_APP_ID` (one printable token, at most 256
  characters) is sent as `appId` on PostPeer TikTok connect URLs
  (`GET /v1/connect/tiktok?profileId=...&appId=...`); unset sends none, which
  uses PostPeer's own TikTok app. In postproxy mode startup prints
  `Free plan publisher: off` or `Free plan publisher: postpeer`. With the
  switch off every route, answer and background job is unchanged.
- **Posting provider per member.** PostProxy when the effective plan
  (purchase or admin trial, the reader the entitlements use) is Starter, Pro
  or Business, or when a Basic member still has a saved PostProxy connection
  (the grace after a paid plan ended, until group cleanup removes it);
  PostPeer for every other Basic member. Rows of the other provider read
  `reconnectRequired: true` with `reconnectReason: "plan_changed"` in the
  connection lists, and posting to them is refused with `409
  SOCIAL_ACCOUNT_RECONNECT_REQUIRED`, so a post's platforms always share one
  provider.
- **Free plan platforms.** Basic members may connect and post only `TIKTOK`
  and `YOUTUBE_SHORTS`. `POST /social-connections/:platform/connect`,
  `POST /posts` and `POST /posts/daily-limit-check` answer `403 { "status":
  "error", "code": "PLAN_PLATFORM_NOT_INCLUDED", "message": "This platform
  needs a paid plan" }` for `INSTAGRAM_REELS` and `FACEBOOK_REELS`, before any
  provider call, store write or credit use (for posts: after the existing
  request checks, the scheduling and phone checks included). The lists carry
  `planLocked: true` (see `GET /social-connections`) and
  `GET /billing/subscription` carries `subscription.freePlanPlatforms`.
- **Connect.** Both flows are registered. A connect uses the member's
  provider: PostPeer's flow as with `SOCIAL_PUBLISHER=postpeer` (PostPeer
  profile, leftover cleanup, baseline, `appId` for TikTok), or PostProxy's as
  today. Refresh and transfer with a nonce complete the attempt with the
  provider that issued it; a refresh without a nonce reconciles the member's
  provider's rows only, and completes a lost attempt only when that same
  provider issued it. A completed connect replaces the other provider's row
  in the same slot (account set and platform); the other provider's account is
  not disconnected remotely in this version (a remote revoke could end the new
  grant, both providers using PostDee's TikTok app). A transfer from a holder
  of the other provider leaves the holder's account at that provider for the
  same reason.
- **Disconnect.** A PostPeer row of a member who posts through PostPeer is
  removed only after PostPeer confirms (as in PostPeer mode, `502
  SOCIAL_CONNECTION_FAILED` keeps the row); a PostPeer row of a member on
  PostProxy is removed with a best-effort PostPeer delete, as today. PostProxy
  rows are unchanged.
- **Readiness and TikTok options.** `GET /social-connections/publishing-readiness`
  reads PostPeer integrations for a member on PostPeer and PostProxy profiles
  otherwise. `GET /social-connections/TIKTOK/publishing-options` and the
  TikTok checks of `POST /posts` read PostPeer's creator info for a PostPeer
  row and the fixed PostProxy options for a PostProxy row; a row of the other
  provider answers `409 SOCIAL_ACCOUNT_RECONNECT_REQUIRED`.
- **Publishing.** A new post of a member on PostProxy is a PostProxy post
  (waiting rows for the outbox, PostProxy's settings rules such as no Facebook
  Page draft and no legacy Direct Post default). A post of a member on PostPeer
  has no provider marker and is sent by the in-process due-post loop through
  PostPeer, as in PostPeer mode (the legacy TikTok Direct Post default stays
  allowed there). The scheduler starts the due-post loop and the PostProxy work
  side by side on every poll (the rollback wiring), each with its own single
  flight, so a slow PostPeer publish (which may poll PostPeer for minutes)
  never delays paid members' posts; while the due-post loop is paused after a
  provider refusal the PostProxy work keeps running. The PostProxy outbox no
  longer fails waiting posts without a provider marker.
- **Cleanup.** With `SOCIAL_GROUP_CLEANUP` on or `dry_run`, rule 2 runs with
  the `every_set` scope: every PostProxy set of a member whose paid access
  ended is warned and then deleted after the existing grace, after which the
  member connects again through PostPeer.
- **Account deletion.** PostPeer cleanup is required again (as outside
  postproxy mode): with PostPeer holding live member accounts, deletion is
  unavailable (`ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE`) when PostPeer cannot be
  cleaned. PostProxy groups are deleted as before.
- **Deploy order.** No schema change. Deploy the API first (switch off), then
  a Mobile build that reads `planLocked`, `reconnectReason`,
  `freePlanPlatforms` and `PLAN_PLATFORM_NOT_INCLUDED`, then set the
  environment values (owner approval). Older builds keep working: they show a
  plan-locked platform as connectable and get the 403 with its English
  message, and show a `plan_changed` row with the existing reconnect action.
  Rollback: set `SOCIAL_FREE_PLAN_PUBLISHER=off`; new connects go to
  PostProxy again and PostPeer rows read `reconnectRequired` as before.

### Reminder channels (`REMINDER_CHANNELS`, 2026-12-16; own platforms since 2026-12-18, local candidate)

Meta's APIs cannot post to an Instagram personal account, a Facebook personal
profile or a Facebook group. A reminder channel is such an account, added by
name only: no sign-in, and no publishing provider is ever called for it. When a
post to it is due, PostDee sends one push instead of posting; the member posts
by hand in the Instagram or Facebook app and then tells PostDee the result.

Switch: `REMINDER_CHANNELS` (`off` by default; pinned `on` in `render.yaml`
since 2026-12-21, when the owner switched it on in Production, and `off` in
`render.staging.yaml`; `on` needs `PUBLISH_QUEUE=memory`, or startup
fails). While it is off, new reminder channels and new posts to them are
refused with `409 REMINDER_CHANNELS_DISABLED`; removing a reminder channel,
reading reminders, answering them, and reminders already scheduled (they still
push, expire and settle) keep working. Every plan may use reminder channels,
Basic included (owner decision 2026-12-16); the free plan's platform lock
(`PLAN_PLATFORM_NOT_INCLUDED`, `planLocked`) never applies to the reminder
platforms, while the automatic Instagram and Facebook stay locked on Basic.

**Reminder platforms.** Since 2026-12-18 (owner decision 2026-12-17) each kind
is a `Platform` value of its own, so an account set holds every kind at once:

| Platform | Kind (`accountKind`) | Beside |
| --- | --- | --- |
| `INSTAGRAM_PERSONAL` | `PERSONAL` (Instagram personal account) | the automatic `INSTAGRAM_REELS` (professional account) |
| `FACEBOOK_PROFILE` | `PROFILE` (Facebook personal profile) | the automatic `FACEBOOK_REELS` (Page) and `FACEBOOK_GROUP` |
| `FACEBOOK_GROUP` | `GROUP` (Facebook group) | the automatic `FACEBOOK_REELS` (Page) and `FACEBOOK_PROFILE` |

One account per platform per set, as for every platform, so a set holds at
most one of each kind; every set has the same rules. TikTok, YouTube and
Threads are unchanged. A reminder platform is never a connect platform
(`POST /social-connections/:platform/connect` answers `400`), never sent to a
publishing provider, never in the daily per-platform limits and never in the
AI caption platforms (captions stay on the five automatic platforms).

**Storage.** A reminder channel is a `SocialConnection` on its reminder
platform with `provider = 'REMINDER'`, a server-made `postPeerAccountId` of
`reminder:<uuid>` (never returned), no `externalAccountId`, the member's
`displayName`, and `accountKind` written from the platform (the API reads the
platform; the column is kept for older API builds). The PostPeer and PostProxy
refresh, reconcile, readiness and group cleanup paths never read or change
reminder rows, and the provider rules read a reminder row as active (never
"reconnect required"). A reminder row still on `INSTAGRAM_REELS` or
`FACEBOOK_REELS` (written by the 2026-12-16 API before the backfill ran) lists
as not connected and is never a posting target.

**Older apps.** An app lists and uses a reminder platform only when it names
it in `X-PostDee-Platforms` (comma-separated, case-insensitive), for example
`THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP`. This applies to
`GET /social-connections` (and every answer that carries its payload),
`GET /social-connections/publishing-readiness`, the reminder routes and
`POST /posts`. The token `REMINDER` sent by Staging builds of 2026-12-16 is
retired and means nothing now: those builds and every Play build see only the
original four platforms (plus `THREADS` when they name it), never a reminder
platform, and their reminder route on `INSTAGRAM_REELS` / `FACEBOOK_REELS`
answers `409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED`. For an app that names
them, the named reminder platforms come after the automatic ones (after
`THREADS`), in the order `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`,
`FACEBOOK_GROUP`, in the legacy list and in every account set. Each such
entry carries `deliveryMode: "REMINDER"` and its `accountKind`, connected or
not, and never `planLocked` or `reconnectRequired`; readiness answers
`state: "ready"` for a saved one (`not_connected` / `NOT_CONNECTED` otherwise)
with the same two fields. The `GET /social-connections` payload adds
`reminderChannelsEnabled` (the switch) when the app names at least one
reminder platform.

#### `POST /social-connections/:platform/reminder` and `PATCH /social-connections/:platform/reminder`

Authenticated, owner scoped, under the social-connections write rate limit.
`:platform` is a reminder platform the app names in `X-PostDee-Platforms`.
`POST` body `{ displayName, setNumber?, accountKind? }` saves a reminder
channel into the set's empty slot of the platform (the requested set, else the
primary set). `PATCH` body `{ displayName, setNumber? }` renames the slot's
reminder channel (its id is kept, so waiting posts stay bound to it). The kind
is the platform's: `accountKind` may be sent but must match it, and it never
changes. `displayName` is trimmed and must be 1-60 characters (code points)
without control characters. Success: `201` (`POST`) or `200` (`PATCH`),
`{ status: "ok", reminderChannel: { platform, connected: true, displayName,
deliveryMode: "REMINDER", accountKind, setNumber, ... }, ...GET
/social-connections payload }`.

| Code | HTTP | When |
| --- | --- | --- |
| (no code) | 400 | `:platform` is not a platform PostDee knows |
| `REMINDER_CHANNEL_APP_UPDATE_REQUIRED` | 409 | `:platform` is `INSTAGRAM_REELS` or `FACEBOOK_REELS` (the 2026-12-16 route), or a reminder platform the app does not name in `X-PostDee-Platforms` |
| `REMINDER_CHANNEL_PLATFORM_UNSUPPORTED` | 400 | `:platform` is `TIKTOK`, `YOUTUBE_SHORTS` or `THREADS` |
| `REMINDER_CHANNELS_DISABLED` | 409 | `REMINDER_CHANNELS` is off |
| `SOCIAL_ACCOUNT_SET_INVALID` | 400 | `setNumber` is not a valid set number |
| `REMINDER_CHANNEL_KIND_INVALID` | 400 | `accountKind` is sent and is not the platform's kind |
| `REMINDER_CHANNEL_NAME_INVALID` | 400 | `displayName` is missing (`POST`), blank after trimming, longer than 60 characters or has control characters |
| `REMINDER_CHANNEL_CHANGE_EMPTY` | 400 | `PATCH` without `displayName` |
| `SOCIAL_ACCOUNT_SET_LOCKED` | 409 | The set is locked for the plan; adds `accountSetLimit` |
| `SOCIAL_SLOT_OCCUPIED` | 409 | `POST`: the set already has an account of this kind; remove it or use another set |
| `REMINDER_CHANNEL_NOT_FOUND` | 404 | `PATCH`: the set has no reminder channel of this kind |

`DELETE /social-connections/:platform` removes a reminder channel like any
connection (same `connectionId` / set rules) but only deletes the row: no
provider call, also while the switch is off. Removing the automatic Instagram
or Facebook Page leaves the set's reminder channels alone. Waiting reminder
posts bound to a removed channel fail at their time as
`REMINDER_CHANNEL_REMOVED` with their unit returned.

#### Posts to reminder channels

`POST /posts` routes by platform, before the plan's platform lock. If any
selected platform is a reminder platform:

1. if the app does not name every selected reminder platform in
   `X-PostDee-Platforms`: `409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED`;
2. if any selected platform is automatic: `409 REMINDER_CHANNEL_SEPARATE_POST`
   (send reminder and automatic platforms as separate posts; for example the
   automatic Instagram and the Instagram personal account of one set are two
   posts);
3. while the switch is off: `409 REMINDER_CHANNELS_DISABLED`.

The account of each reminder platform comes from the chosen set as for other
posts (`409 PLATFORM_TARGET_UNAVAILABLE` when the set has none of that kind; a
locked set answers `409 SOCIAL_ACCOUNT_LOCKED`). A reminder platform's
`platformSettings` entry holds only the optional `caption` (the per-platform
caption), `firstComment` and `note`; anything else is
`400 INVALID_PLATFORM_SETTINGS`. Captions keep their brand's limits
(`INSTAGRAM_PERSONAL` as Instagram, the Facebook kinds as Facebook).

**First comment and note to self** (since 2026-12-17). A reminder post may
carry one optional `firstComment` (text the member pastes as the first
comment under the post, at most 2,196 UTF-16 units since the automatic first
comment, 2,200 before; stored ones are read at any length) and one optional `note`
(a private reminder of what to do by hand, such as the song or the text on
the clip, at most 1,000 UTF-16 units). The app sends the same values for
every reminder platform of the post; the API stores each platform's entry as
sent. Both are trimmed; an empty
one is not stored; a longer one, `null` or a non-string is
`400 INVALID_PLATFORM_SETTINGS`. They count in UTF-16 units like captions.
Neither is ever posted, sent to a posting provider or copied into the
caption. Both are part of the idempotent intent (a replay must carry the same
texts) and come back in `post.platformSettings[<platform>]`, in
`GET /posts/:id/reminders`, and are edited with `PATCH /posts/:id/caption`.
Installed apps that send `{}` or `{ caption }` are unchanged. Automatic
platforms take neither. Deploy order: this API before a Mobile build that
sends them, because earlier APIs refuse the keys.
Nothing is stored, charged or queued on a refusal. Otherwise the post is
stored with `publishProvider = 'REMINDER'` and one waiting `PlatformPublish`
row per platform with `deliveryProvider = 'REMINDER'`: a Facebook profile and
group chosen together are one post with two rows and one push. The plan's
schedule rules are unchanged (Basic cannot schedule, so a Basic reminder post
is a post-now post).

- **Quota** (owner decision 2026-12-16): on Pro and Business a reminder post
  counts no monthly post unit and takes no add-on unit (`Post.unitFree`,
  decided from the plan read last before the write); on Basic (welcome grant)
  and Starter it counts like any post, one unit per platform (a profile and a
  group are two).
- **Daily limits:** reminder platforms never count toward, and are never
  refused by, the per-platform daily limits; `POST /posts/daily-limit-check`
  leaves them out. The billing `platformDailyPostLimits` keep their five
  automatic platforms.
- **Delivery:** at the post's time (the memory scheduler's poll) PostDee checks
  the owner, the plan (a scheduled post whose paid plan ended), the account set
  and the reminder channel the post is bound to. Then one compare-and-set moves
  the post `QUEUED` to `PUBLISHING` and marks its rows pushed (expiring 7 days
  later), and only then one push is sent. A reschedule, publish now, caption
  edit or cancel works as for other waiting posts until that moment.
- **Results:** the member answers through the routes below. `POSTED` makes the
  row `PUBLISHED` (`deliveryOutcome: LIVE`, `publishedAt` = the answer time);
  `NOT_POSTED` makes it `FAILED` with `errorMessage: "REMINDER_NOT_POSTED"`;
  a row unanswered 7 days after the push becomes `FAILED` with
  `errorMessage: "REMINDER_EXPIRED"`. None of these return the unit. Once
  every row is final the post gets its final status (no result push).
- **Refunds:** a reminder PostDee could not deliver fails before any push with
  its unit returned (`refunded: true`): `REMINDER_NOT_SENT` (owner unavailable
  or being deleted), `PAID_PLAN_REQUIRED` (the plan no longer allows the
  scheduled post), `REMINDER_CHANNEL_REMOVED` (the bound reminder channel was
  removed or replaced), `SOCIAL_ACCOUNT_LOCKED` (its set is locked).
- **Files:** media retention deletes files only of finished posts, so a
  reminder post keeps its files while it waits.

Post answers: a reminder post adds `deliveryMode: "REMINDER"`; each of its
`platformResults[]` adds `deliveryMode: "REMINDER"`, `memberAction`
(`WAITING` before the push, `DUE` after it, then `POSTED`, `NOT_POSTED` or
`EXPIRED`; absent when PostDee could not send the reminder),
`memberNotifiedAt` and `memberConfirmedAt` when known. A reminder row stays
`PENDING` until the member answers `POSTED`; nothing says published before.

#### `GET /posts/:id/reminders`

Authenticated, owner scoped, `Cache-Control: private, no-store`. For a reminder
post (else `404 REMINDER_POST_NOT_FOUND`): `{ status: "ok", postId, postStatus,
reminders: [{ platform, displayName?, accountKind?, caption, firstComment?,
note?, videoDownloadUrl?, state, notifiedAt?, expiresAt?, confirmedAt? }] }`.
`accountKind` is the platform's kind; `caption` is the platform's effective
caption; `firstComment` and `note` are present when that platform's settings
hold them (since 2026-12-17);
`videoDownloadUrl` is a fresh short-lived link to that platform's video file
while the files are kept; `state` is `WAITING`, `DUE`, `POSTED`, `NOT_POSTED`,
`EXPIRED` or `NOT_SENT` (PostDee could not deliver the reminder; its unit was
returned); `expiresAt` only while `DUE`.

#### `POST /posts/:id/reminders/:platform/result`

Authenticated, owner scoped. Body `{ result: "POSTED" | "NOT_POSTED" }`.
Answers `200 { status: "ok", postId, postStatus, reminder: {...} }` (the
reminder as above, without `videoDownloadUrl`); the same answer again is
`200`.

| Code | HTTP | When |
| --- | --- | --- |
| `REMINDER_CHANNEL_PLATFORM_UNSUPPORTED` | 400 | `:platform` is not `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE` or `FACEBOOK_GROUP` |
| `REMINDER_RESULT_INVALID` | 400 | `result` is not `POSTED` or `NOT_POSTED` |
| `REMINDER_POST_NOT_FOUND` | 404 | No owned reminder post with that id and platform |
| `REMINDER_NOT_DUE` | 409 | The reminder has not been pushed yet |
| `REMINDER_ALREADY_FINISHED` | 409 | The row already has a different final result (also `EXPIRED` or `NOT_SENT`); adds `state` |

**Push.** `data: { type: "post_reminder", postId, userId, platforms }`
(`platforms` is a comma-separated list, for example
`INSTAGRAM_PERSONAL,FACEBOOK_GROUP`), Android high priority, the usual
per-language copy in all seven languages naming only Instagram and Facebook,
each brand once (a Facebook profile and group name Facebook once). A device
whose `POST /devices` did not include the capability `reminder_platforms`
gets a body asking the member to update PostDee to finish the post; the
capability `reminders` of the 2026-12-16 builds no longer counts.

**Deploy order.** 2026-12-16: API first (the migration
`20261216120000_reminder_channels` only adds columns), with
`REMINDER_CHANNELS` left `off`; then a Mobile build; then the owner turns the
switch on. 2026-12-18: the API first. Its migrations run in order:
`20261218100000_reminder_platform_values` adds the three `Platform` values
(`ADD VALUE IF NOT EXISTS`, additive), and
`20261218100100_reminder_platform_backfill` moves reminder rows still on
`INSTAGRAM_REELS` / `FACEBOOK_REELS` (`provider` or `publishProvider`
`REMINDER`) to the new platforms, with every column that names a platform:
`SocialConnection.platform` and `accountKind`, `Post.selectedPlatforms`,
`refundedPlatforms`, the keys of `platformTargets`, `platformVideoS3Keys` and
`platformSettings` (a reminder platform's settings keep only the caption),
`PlatformPublish.platform` and `MonthlyPostUnitReturn.platform`. A Facebook
reminder becomes `FACEBOOK_GROUP` when its channel (bound through
`platformTargets`) is a group, else `FACEBOOK_PROFILE`. It is idempotent and a
no-op where there are none (Production). Channel presets and app drafts keep
their old entries (the app reads a stale entry as an unavailable account).
Then a Mobile build that names the reminder platforms and registers
`capabilities: ["reminder_platforms"]`. 2026-12-21: the owner switched it on
in Production (no code change). Rollback: `REMINDER_CHANNELS=off`
stops new ones. Rolling the API back to a build older than 2026-12-18 first
needs `apps/api/prisma/rollback/20261218_reminder_platform_values_reverse.sql`
(see `docs/history/API-history.md`), because an older build's database client
fails on rows that hold the new values; the values themselves stay.

### `GET /social-connections/publishing-readiness`

Authenticated, `Cache-Control: private, no-store`, read-only. It reads the
caller's saved connections and stored PostPeer profile, then lists that
profile's integrations at most once. It never creates or finds a profile, imports or
repairs connections, or sends a provider POST, and query parameters cannot
select another owner or account.

```json
{
  "status": "ok",
  "checkedAt": "2026-10-15T10:00:00.000Z",
  "connections": [
    {
      "platform": "INSTAGRAM_REELS",
      "connectionId": "<local connection id>",
      "connectionRevision": "<same revision as GET /social-connections>",
      "state": "ready"
    }
  ]
}
```

All four platforms are listed, plus `THREADS` for a client that sends
`X-PostDee-Platforms: THREADS` (see "Threads"), then the reminder platforms the
client names there (see "Reminder channels"; never to other clients). A
disconnected entry has only `platform`, `state` and `reasonCode` (a reminder
platform's entry adds `deliveryMode` and `accountKind`).

| `state` | `reasonCode` | When |
| --- | --- | --- |
| `not_connected` | `NOT_CONNECTED` | No saved connection |
| `reconnect_required` | `PROVIDER_PROFILE_MISSING` | No stored PostPeer profile |
| `reconnect_required` | `PROVIDER_INTEGRATION_MISSING` | Not exactly one matching integration in the profile (PostProxy: the profile is missing, or a Facebook row's saved Page is no longer one of the profile's Pages; see "PostProxy connections") |
| `reconnect_required` | `PROVIDER_RECONNECT_REQUIRED` | PostPeer reports that the token needs reconnecting |
| `permission_missing` | `PUBLISH_PERMISSION_MISSING` | PostPeer reports no publish capability |
| `ready` | none | PostPeer explicitly reports publish capability |
| `connected` | `PUBLISH_CAPABILITY_UNCONFIRMED` | Capability unknown; usable, but not confirmed |

The answer is a snapshot at `checkedAt`, not a promise that a later post will
be accepted. Errors: `503 PUBLISHING_READINESS_UNAVAILABLE` when the provider
lookup is not configured or fails, `409 SOCIAL_CONNECTIONS_CHANGED` when the
profile or a connection changed during the lookup, and `409
ACCOUNT_DELETION_IN_PROGRESS`. An API without this route answers `404`.

### `GET /social-connections/TIKTOK/publishing-options`

Authenticated, `Cache-Control: private, no-store`. Reads the TikTok creator
info for the caller's saved TikTok connection only. While
`TIKTOK_DIRECT_POST_ENABLED` is not `true` it answers `403 { "status": "error",
"code": "TIKTOK_DIRECT_POST_DISABLED", "message": "TikTok Direct Post is not
available. Send the video to TikTok as a draft instead." }` after the `401`
check, without reading the connection or calling the provider. When the switch
is on:

```json
{
  "status": "ok",
  "connectionId": "<local connection id>",
  "creatorInfoRevision": "<64 lowercase hex characters>",
  "creatorInfo": {
    "creatorAvatarUrl": "https://...",
    "creatorUsername": "seller",
    "creatorNickname": "Seller",
    "privacyLevelOptions": ["PUBLIC_TO_EVERYONE", "SELF_ONLY"],
    "commentDisabled": false,
    "duetDisabled": false,
    "stitchDisabled": false,
    "maxVideoPostDurationSec": 600
  }
}
```

A Direct Post request sends `creatorInfoRevision` back in its TikTok settings
(see `POST /posts`). The connection is checked again after the provider call.
Errors are listed under "TikTok direct posting" in the Error Code Reference.
With `SOCIAL_PUBLISHER=postproxy` the answer has the same shape but fixed,
public-only content built from the saved connection, and PostPeer is never
called (see "PostProxy connections").

### `POST /social-connections/:platform/connect`

Since 2026-12-16 (local candidate) the optional JSON body also accepts
`instagramLogin`: `"instagram"` (Instagram's own sign-in) or `"facebook"`
(signing in through Facebook, for an Instagram professional account linked to
a Facebook Page the member manages). It applies to `INSTAGRAM_REELS` only;
other platforms ignore it. Any other value answers
`400 SOCIAL_CONNECTION_LOGIN_INVALID` before anything is created. With
PostProxy it is sent as the connection's `onboarding` and wins over the
`POSTPROXY_INSTAGRAM_ONBOARDING` default; without it the default applies, and
with neither PostProxy chooses. A member who connects through PostPeer has only
Instagram's own sign-in: `"facebook"` answers
`409 SOCIAL_CONNECTION_LOGIN_NOT_AVAILABLE` and creates no attempt, and
`"instagram"` changes nothing. The list's `facebookLoginAvailable` (above)
says which applies. The trace line carries `onboarding` when one was sent.

With `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` the provider follows the member's
plan (see "Free plan on PostPeer"), a Basic member's Instagram or Facebook
connect answers `403 PLAN_PLATFORM_NOT_INCLUDED`, and with
`POSTPEER_TIKTOK_APP_ID` set a PostPeer TikTok connect asks PostPeer for the
URL with `appId=<id>` (PostDee's own TikTok app saved at PostPeer).

Creates/loads the user's PostPeer profile and returns
`{ status: "ok", connectUrl, nonce, expiresAt }` for the requested supported
platform. `nonce` is a cryptographically random 32-byte base64url value (43
characters); `expiresAt` is an ISO timestamp 10 minutes after attempt creation, matching
PostPeer's single-use connect URL lifetime.
Before taking the baseline, the API deletes this platform's leftover PostPeer
integrations in the user's profile, meaning any not saved as the user's
connection, unless an explicit disconnect in this API instance is already
deleting them. PostPeer saves an integration before redirecting and reuses its
id when the same account reconnects, so a leftover would otherwise block that
account from ever being admitted again. If that delete fails, the route
returns `502 SOCIAL_CONNECTION_FAILED` and creates no attempt.
The API stores only its SHA-256 hash, bound to the authenticated user, platform,
claimed profile and the integration IDs listed before issuing the URL. There
is at most one pending attempt per user/platform; a new attempt replaces the
previous one. Failed URL creation cancels only its own attempt. Responses are
`Cache-Control: private, no-store`; do not log or persist the raw nonce or URL.
The provider adapter validates the returned URL
as absolute HTTPS against the requested platform's trusted OAuth domains, and
Mobile repeats that check before opening it. Android uses a dedicated native
Custom Tab bridge that returns failure to Dart instead of substituting a
WebView. iOS opens the link in the system's in-app sign-in sheet
(`ASWebAuthenticationSession`) with the target's app return scheme; unsupported
Android devices, an iOS sheet that cannot open, and an iOS attempt without a
return target use the external system browser.

The optional JSON body accepts `returnTarget` `"android"`, `"android-staging"`,
`"ios"` or `"ios-staging"`. The API maps these to fixed app return URLs, sent
to PostPeer as `redirectUri` and used by the PostProxy return route and the
direct TikTok callback for their `302`:

| `returnTarget` | App return URL (PostPeer `redirectUri`) |
| --- | --- |
| `android` | `postdee://social-connect/return` |
| `android-staging` | `postdee-staging://social-connect/return` |
| `ios` | `postdee://social-connect/return` |
| `ios-staging` | `postdee-staging://social-connect/return` |

Mobile sends `android`/`ios` from release builds and
`android-staging`/`ios-staging` from debug and profile builds. The iOS sheet
closes when the page reaches the return URL's scheme; like the Android deep
link, that is only the signal for the authenticated refresh. Deploy the API
before an iOS build that sends `ios` or `ios-staging`: an older API answers
`400 SOCIAL_CONNECTION_RETURN_TARGET_INVALID`, and the iOS app then asks once
more without a target and opens the external browser as before. Android
targets are unchanged. The iOS targets add no schema (the attempt's
`returnTarget` column is text; a stored value the build does not know reads
as no target) and no environment setting.

Omitting the target preserves the legacy request without `redirectUri`.
Unsupported targets return `400 SOCIAL_CONNECTION_RETURN_TARGET_INVALID`
before the provider call. Caller-supplied `redirectUri`, `returnUrl`, `profileId`
and `userId` are ignored; redirect and ownership come from the fixed mapping
and authenticated user. PostPeer documents this optional redirect after successful
connection in its [Connect guide](https://www.postpeer.dev/docs/social-accounts/connect).
The deep link only signals an authenticated refresh; its parameters cannot
prove connection success or replace provider integration state. The fixed-target
API is Live on Staging at `9f0b729`; other environments must deploy API before
mobile. The target affects newly generated links only; previously open links
retain the X/manual-refresh fallback. An injected VIEW URI verified warm return
to the original Connections screen on the installed Staging APK. Real
provider/browser handoff, browser Open App confirmation and cold callback remain
unverified; the injected URI does not verify provider connection or refresh.
The original fixed-return-target feature added no schema or environment setting.
The Batch 2 attempt table and account uniqueness indexes (see the 2026-10-23
record in [the API history](docs/history/API-history.md)) are required for the
current nonce contract.

For a new Firebase identity, the API ensures the local `User` row before saving
the foreign-keyed PostPeer profile. Profile creation sends PostPeer a required,
stable HMAC-derived pseudonymous name and does not send the Firebase UID, email,
phone, or display name. Concurrent same-user profile creations are coalesced
inside one API instance. New profiles use a versioned 128-bit HMAC name. A
single legacy 40-bit profile can be repaired only with the temporary,
operator-supplied fingerprint and exact profile id described below; legacy
profiles are never selected by the short name alone. The database exclusively
claims each PostPeer profile id for one user. A conflicting claim returns
`409 SOCIAL_CONNECTION_CONFLICT` without exposing either user's identity or
the provider profile id. If competing requests create different provider
profiles for the same user, the previously claimed database mapping remains
authoritative.

### `POST /social-connections/refresh`

Accepts optional JSON `{ "nonce": "<value returned by connect>" }`. The API
verifies its authenticated owner, profile, platform and expiry, then admits
exactly one integration of that platform whose ID was absent from the attempt's
baseline. Zero candidates leaves the attempt pending; multiple candidates fail
closed. Successful account write and nonce consumption share one transaction.
It returns `{ status: "ok", connections, connectAttemptConsumed }` for requests
with a nonce; `connectAttemptConsumed` is false while pending and true only
after successful atomic completion. Retrying a consumed nonce is rejected.

With `{}` or no nonce, the API updates metadata/removes already-saved exact
provider/external identities, and since 2026-12-10 it may also complete the
caller's own lost connect attempt (the app lost the nonce, for example because
Android stopped PostDee while the member signed in at the platform). It reads
the caller's unexpired attempts (at most one per platform) of the provider
this refresh uses and completes one only on a clean success:

- **PostPeer:** the attempt is bound to the caller's current PostPeer profile
  and exactly one integration of its platform is absent from its baseline.
- **PostProxy:** the attempt's group is still its set's group, the group's
  profile for its platform is `active` and is not an account the member
  already saved (a re-authorization waits for its nonce), and it has a
  `platform_id`; Facebook needs a finished Page sync with exactly one Page.

The account saves into the attempt's own account set through the same
compare-and-set write as a completion with the nonce, which consumes the
attempt. Every other outcome leaves the attempt untouched for its nonce and
the refresh answers exactly as before: nothing new yet, several new
integrations, a Facebook Page choice, syncing Pages, an account another member
holds (no transfer offer without the nonce), PostProxy keeping the account in
another group (`account_is_already_connected`; Staging and Production share
one PostProxy account), a reported failure, an expired attempt, or a provider
or store error (reported to error monitoring, never to the caller). Direct
TikTok attempts are never completed without their nonce. The answer keeps its
shape: no `connectAttemptConsumed` without a nonce, and no new error code. It
never imports an integration outside a live attempt of the caller (including
ones found through profile recovery) or silently rotates an account identity.
Provider snapshots are applied conditionally so a slow refresh cannot overwrite
or remove a newer completed link or cancel its pending attempt.

| HTTP / code | Meaning |
| --- | --- |
| 400 `SOCIAL_CONNECTION_ATTEMPT_INVALID` | Nonce is malformed. |
| 409 `SOCIAL_CONNECTION_ATTEMPT_EXPIRED` | Unknown, wrong-owner/profile, expired, replaced or consumed attempt; restart after checking current status. |
| 409 `SOCIAL_CONNECTION_COMPLETION_AMBIGUOUS` | More than one new integration matches; reconnect one account at a time. |
| 409 `SOCIAL_ACCOUNT_ALREADY_LINKED` | `(platform, externalAccountId)` or global `postPeerAccountId` is already claimed by another connection; no owner identifiers are exposed. Since 2026-11-12 the body may add `transferAvailable: true` and `platform`; then `POST /social-connections/transfer` with the same nonce can move the account (see that route). |
| 409 `SOCIAL_TIKTOK_PERMISSIONS_MISSING` | `TIKTOK_PUBLISHER=direct` only: the member did not allow every TikTok permission PostDee asks for; the attempt ended, connect again (see "Direct TikTok connections"). |

Mobile holds the nonce only in the initiating screen's memory, clears it on
completion/owner switch/disconnect/terminal attempt errors, and retains it for
pending responses or transient network failure until expiry. A lost completion
response can yield an expired/replayed error even though linking succeeded;
use the ordinary status refresh before reconnecting. A process restart loses
the nonce; since 2026-12-10 a refresh without a nonce after the restart
completes the lost attempt on a clean success while it is unexpired (10
minutes), with no app change. In builds up to 2021 that is the Connections
screen's refresh button: opening the screen reads `GET /social-connections`,
which completes nothing, and "Connect" again starts a new attempt (removing
the unsaved account the member just authorized, as before). A Facebook Page choice, a
transfer offer and every failure still need the nonce, so after a restart
those ask the member to connect again, as before. A refresh without a nonce
from another device or screen can complete the attempt first; the initiating
screen's own nonce refresh then answers `409
SOCIAL_CONNECTION_ATTEMPT_EXPIRED` although the account is connected, like a
lost completion response above. Pre-existing unbound integrations cannot be adopted by starting
another attempt; an unbound integration with a reused provider ID requires operator/provider
resolution rather than bypassing the baseline check. Thai conflict guidance
asks the user to disconnect from the original PostDee account or choose another
social account. New Mobile rejects a missing/invalid nonce contract before
opening the browser.

The nonce proves possession by the initiating authenticated app request, **not
which human consented in PostPeer OAuth**. Forwarding an attacker's live connect
URL to a different human with an otherwise unbound social account remains a
provider-dependent risk. Signed/echoed completion state, short-lived URL and
browser/profile binding, stable `platformUserId` and reconnect ID behavior need
PostPeer owner validation; no live provider flow was tested in this change.

Mobile calls refresh once when returning to PostDee; the manual refresh remains
available. This is an explicit reconciliation request, not an OAuth completion
callback, and it must not be polled aggressively. PostPeer documents an
optional `redirectUri`; Android requests use the fixed targets above. A warm
native return preserves the original screen. A cold start follows the normal
authentication gate, where the previous in-memory screen may no longer exist.
iOS retains its legacy external-browser/resume and manual-refresh behavior;
automatic iOS return is not claimed.

### `POST /social-connections/transfer`

Moves a social account that another member's saved connection holds to the
caller, after the caller completed OAuth for it and confirmed in the app. One
account still belongs to one PostDee member at a time.

- **Offer:** `POST /social-connections/refresh` with a nonce still answers
  `409 SOCIAL_ACCOUNT_ALREADY_LINKED`, and adds `"transferAvailable": true`
  and `"platform"` only when exactly one new integration exists, it has a
  platform account id, an active member's saved connection holds that
  `(platform, externalAccountId)`, and the holder's PostPeer integration id is
  different. The attempt stays pending and the body never identifies the
  holder.
- **Confirm:** body `{ "nonce": "<the same nonce>" }`. The server checks the
  attempt again (owner, profile, platform, expiry), lists the caller's
  integrations again, and then, in one transaction, consumes the nonce, removes
  the expected holder's connection and pending attempt for that platform, saves
  the caller's connection and records the move. If the holder disconnected
  meanwhile, the route finishes as an ordinary connect.
- **Success:** `200 { "status": "ok", "connections": [...],
  "connectAttemptConsumed": true }`, `Cache-Control: private, no-store`.
- **Errors:** `400 SOCIAL_CONNECTION_ATTEMPT_INVALID` (malformed nonce),
  `409 SOCIAL_CONNECTION_ATTEMPT_EXPIRED`, `409
  SOCIAL_CONNECTION_TRANSFER_CHANGED`, `409
  SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE`, `409 SOCIAL_ACCOUNT_ALREADY_LINKED`
  (another member claims the provider integration id; nothing is moved), and
  the connect errors `409 SOCIAL_CONNECTION_CONFLICT`, `503
  SOCIAL_CONNECTION_UNAVAILABLE` and `502 SOCIAL_CONNECTION_FAILED`.
- **After the move (best effort, never fails the response):** the previous
  holder's PostPeer integration is deleted; their `QUEUED` posts for that
  platform are cancelled (a single-platform post is removed like
  `DELETE /posts/:id`; a multi-platform post drops that platform and keeps its
  schedule, and its `addonPostUnits` drops by one, never below zero); and they
  get a `social_connection_moved` push. Posts already publishing or finished
  are untouched. The holder's status list shows `movedAway` for 30 days.

### `DELETE /social-connections/:platform`

Disconnects the authenticated user's platform using the stored, user-scoped
PostPeer integration id. The provider integration is removed first and the
local record is deleted only after provider success; provider `404` and a
repeated request with no local record are treated as successful idempotent
cleanup. The API captures the connection and pending nonce in one snapshot;
after provider success it removes only that same account identity and cancels
only that captured nonce. A delayed DELETE cannot remove a newer link or a
newer pending attempt. If provider cleanup is unavailable or fails, the route returns
`503 SOCIAL_CONNECTION_UNAVAILABLE` or `502 SOCIAL_CONNECTION_FAILED` and
keeps the local record so a refresh cannot silently recreate a connection the
user believed was removed. The optional `?connectionId=<id>` query picks one
account (any account set; see "Account sets").

### Social connection trace log (2026-11-12)

A seller's TikTok connection on Staging was refused four times with `409`, and
no server log said which `409` it was. Each `POST /social-connections/:platform/connect`,
`POST /social-connections/refresh` and `DELETE /social-connections/:platform`
that passes authentication now writes one stdout line when its response closes
(example values):

```text
Social connection trace {"action":"refresh","attempt":true,"platform":"TIKTOK","newIntegrations":1,"status":409,"outcome":"already_linked","totalMs":412}
Social connection trace {"action":"connect","platform":"TIKTOK","returnTarget":"android-staging","existingIntegrations":1,"removedLeftovers":1,"status":200,"outcome":"connect_url_issued","totalMs":1630}
```

- **`action`:** `connect`, `refresh`, `disconnect` or `transfer`. `attempt`
  says whether a refresh carried a connect nonce (always `true` for
  `transfer`).
- **`outcome`:** `connect_url_issued`, `completed` (refresh saved the new
  account), `completed_without_nonce` (since 2026-12-10: a refresh without a
  nonce completed the caller's lost attempt; `platform` names the first and
  `completedWithoutNonce` counts them), `no_new_integration` (PostPeer had no
  new account for the attempt yet; the attempt stays pending), `reconciled`
  (refresh without a nonce that completed nothing),
  `no_profile`, `disconnected`, `not_connected`, `already_linked`
  (`SOCIAL_ACCOUNT_ALREADY_LINKED`), `profile_conflict`, `ambiguous`,
  `attempt_not_found` (unknown, replaced or already-used nonce),
  `attempt_expired`, `attempt_profile_changed`, `attempt_consume_failed` (these
  four all answer `SOCIAL_CONNECTION_ATTEMPT_EXPIRED`), `invalid_nonce`,
  `invalid_return_target`, `unsupported_platform`, `unauthorized`,
  `provider_unavailable`, `provider_failed` (with PostPeer's HTTP status in
  `providerStatus` when it answered), `error` (unhandled, `500`) or
  `client_closed` (`status` is `null`). Transfers add `transfer_available`
  (refresh offered a move), `transferred`, `transfer_changed` and
  `transfer_unavailable`; a transfer that found the holder gone logs
  `completed`.
- **Counts:** `existingIntegrations` and `removedLeftovers` (connect: this
  platform's PostPeer integrations before the baseline, and how many leftovers
  were deleted); `newIntegrations` (refresh: integrations of the attempt's
  platform outside its baseline). A completed transfer adds `holderCleanup`
  and `postCancel` (`ok`, `failed` or `skipped`) and the `removedPosts` and
  `trimmedPosts` counts.
- **PostProxy step (2026-11-28):** when PostProxy refuses or does not answer,
  the line adds `providerOperation`, the client method that failed
  (`createProfileGroup`, `listProfiles`, `deleteProfile`,
  `initializeConnection`, ...), and `providerReason` when it is known:
  `limit_reached` (PostProxy's refusal named the account's plan or a limit,
  such as the Free plan's two profile groups being used up), `timeout` or
  `network`. PostProxy's own text is never logged. Example:
  `{"action":"connect","platform":"TIKTOK","providerStatus":403,"providerOperation":"createProfileGroup","providerReason":"limit_reached","status":503,"outcome":"provider_unavailable"}`.
  The app shows `SOCIAL_CONNECTION_UNAVAILABLE` as "account linking is
  temporarily unavailable" and `SOCIAL_CONNECTION_FAILED` as the failed
  action (for example "Could not connect your account"), not as PostDee
  being down.
- **What PostProxy said about an attempt (2026-12-06):** PostProxy documents
  no answer for a Google account without a YouTube channel, so these show
  which answer it gives. The `return` line (`action` `return`, from
  `GET /social-connections/postproxy/return`) has `providerError` (the
  return URL's `error_code`: `user_abandoned`,
  `account_is_already_connected`, `update_failed` or `unknown`) and, when it
  is `unknown`, `providerErrorCode` with the code PostProxy actually sent. A
  `refresh` line that ends `pending`, `provider_failed` because the reported
  profile is inactive with a reason, or `no_new_integration` while the
  group holds a profile for the platform adds `providerProfileStatus`
  (`active`, `expired`, `inactive`, or `missing` when a reported profile is
  not listed yet) and `providerInactiveReason` (PostProxy's
  `inactive_reason`, such as `network_taken`). `providerErrorCode` and
  `providerInactiveReason` are logged only when they look like a code
  (letters, digits, `_`, `.` or `-`, at most 64 characters) and as
  `unreadable` otherwise, because the return route is public. Example:
  `{"action":"return","attempt":true,"platform":"YOUTUBE_SHORTS","providerError":"unknown","providerErrorCode":"some_new_code","returnTarget":"android","status":302,"outcome":"return_recorded"}`.
  No response changes. The free plan's provider sends the browser straight
  back to the app, so its attempts have no `return` line.
- **`platform`** is logged only after it is validated, or from the stored
  attempt; `returnTarget` only when it is `android`, `android-staging`, `ios`
  or `ios-staging`.
- **Never logged:** user, profile, integration or platform account ids,
  display names, nonces, connect URLs, raw request values and provider error
  text. No response field changes.

## Account

### `GET /account/deletion-readiness`

Checks that Firebase identity deletion, owner-prefix media cleanup, and any
stored PostPeer profile cleanup are configured before the mobile app starts
Apple reauthentication. Returns
`{ "status": "ok", "identityAlreadyDeleted": false }` or a retryable `503`
without changing account data. For an extant identity the ordinary `200`/`false`
preflight remains available before recent mobile reauthentication. For an
already-missing Firebase identity, `200`/`identityAlreadyDeleted=true` requires
valid stored deletion authorization for the same UID with owner status
`DELETING` or `DELETED`; this lets the mobile app finish an authorized retry
without repeating Apple reauthentication. A missing identity without that
proof returns `403 ACCOUNT_REAUTHENTICATION_REQUIRED`; neither a legacy
tombstone nor `auth/user-not-found` alone grants permission. Missing proof-store
methods or a proof read failure returns
`503 ACCOUNT_DELETION_AUTHORIZATION_UNAVAILABLE` before cleanup.
If a stored PostPeer profile exists but provider cleanup is not configured,
the endpoint returns `503 ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE`.
When the owner holds an owner operation ticket older than 120 minutes (an
unknown remote outcome that only an operator can reconcile, see
`DELETE /account`), it returns `409 ACCOUNT_DELETION_NEEDS_REVIEW` as an error,
not as a field of the OK answer, so installed apps stop before revoking Sign in
with Apple. If that check itself fails it returns
`503 ACCOUNT_WRITE_DRAIN_FAILED` ("Could not check active account work. Please
try again.").

### `GET /account-deletion`

Public, unauthenticated HTML page for the Google Play "Account deletion URL"
(`https://postdee.link/account-deletion`, the address given to the stores; it
also answers on the API host, for example
`https://postdee-api.onrender.com/account-deletion`). It names
PostDee, shows the in-app steps (Account tab → ลบบัญชี → ลบบัญชีถาวร), offers an
email request to `postdee.support@gmail.com` answered within 30 days, and lists
the data deleted and the data kept (deletion proof, including the operator
record for email requests handled through `POST /admin/api/account-deletions`, unlinked add-on
transaction IDs, the 30-day store-link reservation, store purchase records,
already published social posts, on-device drafts, provider backups/logs).
Thai is primary, with an English summary. The response carries no script,
a per-response style nonce in `Content-Security-Policy` and
`Cache-Control: public, max-age=300`. Keep its labels and data list in sync
with the Mobile flow and the deletion saga below.

### `DELETE /account`

Permanently deletes the authenticated user's account, owned upload objects,
Firebase identity, and user-scoped application data. This backs the App Store /
Google Play required "Delete Account" flow in the profile screen.

Production currently keeps `FIREBASE_AUTH_DELETE_ENABLED=false`; the endpoint
therefore fails closed before cleanup. The behavior below documents the
controlled/test path and shared-drain implementation delivered to Staging at
`7576ee3`, with migration 18 applied. Production launch readiness still requires
its own migration/all-process rollout and real external-service acceptance. See
[the delivery receipt](docs/superpowers/plans/2026-10-14-shared-owner-operation-drain.md#main-and-staging-delivery-2026-10-14).

Behavior:

- Initial Firebase deletion requires an extant identity and a finite ID-token
  `auth_time` no more than five minutes old, allowing at most 60 seconds of
  future clock skew. The API atomically records its server timestamp in
  `ManagedUploadOwner.deletionAuthorizedAt` and marks that UID `DELETING`
  before cleanup. This record is independent of `User`, so cascading user-data
  deletion cannot remove the retry proof. An existing valid proof on a
  `DELETING`/`DELETED` owner allows the same UID's authorized retry even when its
  signed token is older or Firebase confirms its identity is missing.
  Otherwise return `403 ACCOUNT_REAUTHENTICATION_REQUIRED`. Revoked or invalid
  tokens remain rejected. Generic lifecycle begin/finish operations and mock
  deletion must not create Firebase deletion authorization.
- Missing proof-store methods or proof read/write failures return a retryable
  `503 ACCOUNT_DELETION_AUTHORIZATION_UNAVAILABLE` before a local deleting mark
  or queue, provider, media, database or identity cleanup. Authorization is
  rechecked under the owner lock before proof persistence and cleanup.
  A busy owner-write drain retains `503 ACCOUNT_WRITE_DRAIN_FAILED`. Apply
  migration `20261014003000_authorize_account_deletion` and regenerate Prisma
  before deploying this API. The new timestamp is nullable, with no backfill;
  existing `NULL` tombstones are not permission to retry. A legacy account with
  missing identity and no proof needs separately verified operator recovery,
  not an automatic authorization stamp.
- Marks the owner as deleting before cleanup starts, including legacy upload
  mode. Prisma supplies a durable marker whenever active; otherwise it is
  process-local. User ensure, Post create/quota/reschedule/publish-now and
  Subscription activation/RevenueCat event writes additionally lock an ACTIVE
  owner in the same Serializable transaction as the final mutation. The
  implementation delivered to Staging also admits HTTP handler/finally,
  managed-upload, queue and worker
  lifetimes through `ManagedOwnerOperation`, locking that same owner row before
  recording admission. Remote I/O remains outside SQL transactions.
- Before any consent or `DELETING` write (and for the operator deletion through
  `POST /admin/api/account-deletions`), the API checks the owner's operation
  tickets. A ticket older than 120 minutes (`staleOwnerOperationMinutes`, longer
  than any legitimate request or worker lifetime) is a retained unknown remote
  outcome, not running work. Then the answer is
  `409 ACCOUNT_DELETION_NEEDS_REVIEW` and nothing is written or sealed:
  `{ "status": "error", "code": "ACCOUNT_DELETION_NEEDS_REVIEW", "message":
  "Account deletion needs a quick check by support. Your account keeps working;
  please contact support to finish the deletion." }`. An owner sealed before this
  check existed gets the same code with "Account deletion needs a quick check by
  support. Please contact support to finish the deletion." The server logs codes
  and counts only. An operator lists and releases such tickets with
  `npm run owner-operations` (see ARCHITECTURE.md, "Owner operation review");
  nothing releases them automatically. Since 2026-12-23 a failed purchase
  check, upload, Store link save, support-chat message or other write that
  only changes PostDee's own data no longer leaves such a ticket. A failed check answers
  `503 ACCOUNT_WRITE_DRAIN_FAILED` without sealing. Fresher tickets drain as
  below. (Audit run-4 finding ส2, 2026-12-03.)
- After sealing, waits for durable operation tickets to drain, then acquires an
  owner-exclusive `ManagedOwnerDeletionRun` before any cleanup snapshot. Profile
  scope and cleanup capabilities are re-read after drain. A drain timeout or
  another cleanup claim returns `503 ACCOUNT_WRITE_DRAIN_FAILED` before queue,
  provider, media, database or identity cleanup. The durable `DELETING` marker
  and prior authorization may already be committed; user data stays intact.
  Retry succeeds when known work finishes, but crashes, callback exceptions,
  ambiguous outcomes and unconfirmed releases remain blocked until verified
  reconciliation. Tickets/claims have no TTL and no public API exposes them.
- Removes owned queued/scheduled jobs, including jobs whose post row is absent
  after rollback. Failed queue cleanup returns
  `503 ACCOUNT_PUBLISH_CLEANUP_FAILED`. Apply additive migration
  `20261014020000_track_owner_operations`, regenerate Prisma, upgrade every
  API/worker process and drain older binaries before later activation. Local
  two-process synthetic tests do not replace actual Redis/provider acceptance.
- Lists every paginated integration in the user's PostPeer profile and
  disconnects each one through the provider before deleting local records.
  This includes integration ids for platforms PostDee does not yet recognize.
  After every disconnect succeeds, the API deletes the emptied PostPeer profile
  (`DELETE /v1/profiles/{id}`, `404` counts as already deleted) so a connect
  flow still open in a browser cannot attach a new account to it, then drops
  the local profile mapping so a later retry does not query that profile again.
  Provider cleanup failure returns `503 ACCOUNT_SOCIAL_CLEANUP_FAILED` so the
  request can retry without losing local account data; the profile is kept
  while any integration could not be disconnected.
- A fresh multipart completion gets a short drain window and returns
  `409 ACCOUNT_UPLOADS_DRAINING` so the caller can retry. A stale completion is
  reconciled against the R2 object's exact size before persisted and orphan
  multipart sessions are aborted.
  Another upload cleanup failure returns `503 ACCOUNT_MEDIA_CLEANUP_FAILED`.
- Deletes every object under the exact owner prefix
  `uploads/<encoded-firebase-uid>/` before deleting database records. A storage
  cleanup failure returns `503 ACCOUNT_MEDIA_CLEANUP_FAILED`, leaving the
  account records available for retry. Cleanup attempts every listed object;
  because external object deletion is not transactional, some objects may
  already be gone when a retryable error is returned.
- With Prisma stores, deletes the `User` row; `onDelete: Cascade` removes every
  related row in one step.
- With in-memory stores, each store drops the user's records.
- When Firebase auth is used in a controlled environment,
  `FIREBASE_AUTH_DELETE_ENABLED=true` and `FIREBASE_SERVICE_ACCOUNT_JSON` are
  required. Firebase identity is deleted last, after deletion authorization
  and user-scoped cleanup.
- After authorization, `auth/user-not-found` during identity cleanup is treated
  as an idempotent success. Other Firebase
  failures return `503 ACCOUNT_IDENTITY_DELETE_FAILED`; retrying the same
  request completes identity deletion after the already-idempotent data cleanup.
  The account-only verifier can recognize a still-valid signed token whose UID
  Firebase Admin confirms is already missing, but the account routes require
  persisted authorization before readiness or deletion treats it as a retry.
  Revoked tokens remain rejected.
- If Firebase identity deletion is not enabled, the endpoint returns
  `503 ACCOUNT_DELETION_UNAVAILABLE` before changing any data.
- On iOS/macOS, the mobile flow calls the readiness endpoint, reauthenticates
  Apple-linked users, and calls Firebase `revokeTokenWithAuthorizationCode`
  before deletion. Apple Sign-In must remain unavailable on Android/web until a
  server-side Apple token revocation flow is implemented there.
- Before deleting, the mobile app and the website ask a Google or
  email/password member whose sign-in is more than 3 minutes old to confirm
  their identity: choose the same Google account again (a different account is
  refused) or type the password again. The fresh ID token then carries a new
  `auth_time`, so the delete request passes the 5-minute rule above instead of
  ending in `403 ACCOUNT_REAUTHENTICATION_REQUIRED`. Closing the prompt deletes
  nothing. Server behavior is unchanged (2026-12-08, launch audit B5).
- Late active RevenueCat webhooks and late `EXPIRATION` webhooks are
  acknowledged and ignored (`202 REVENUECAT_USER_NOT_FOUND`) when the PostDee
  user row no longer exists, so a renewal cannot recreate a deleted account and
  an expiration that arrives after the deletion evidence was pruned cannot
  write a new owner marker for the deleted UID.

Success response:

```json
{
  "status": "ok"
}
```

### `GET /account/age-confirmation` and `POST /account/age-confirmation`

Records the member's one-time adult self-declaration (age of majority where
they live, and at least 18). There is no date of birth. The server keeps only
the time of the first declaration so the same account is not asked again on
another device; no other route is gated on it.

Data: nullable `User.ageConfirmedAt` (migration
`20261113120000_user_age_confirmation`, column only, no backfill or default;
existing rows stay `NULL` = not confirmed). Account deletion removes it with
the `User` row.

- `GET` returns `200 { "status": "ok", "confirmed": false }` or
  `200 { "status": "ok", "confirmed": true, "confirmedAt": "<ISO-8601 UTC>" }`.
  It never creates a user row; an account without a row is `confirmed: false`.
- `POST` accepts exactly `{ "confirmed": true }`. Any other body (missing,
  `false`, a string, extra fields, an array) answers
  `400 INVALID_AGE_CONFIRMATION` and stores nothing. On success it ensures the
  user row like other member writes, sets `ageConfirmedAt` to the server's time
  only while it is empty (a conditional write, so the first confirmation wins
  even under concurrent requests; repeats are idempotent) and answers
  `200 { "status": "ok", "confirmed": true, "confirmedAt": "<ISO-8601 UTC>" }`
  with the stored time. The client never supplies the time.
- Both answer `Cache-Control: private, no-store`, require authentication
  (`401` otherwise) and read or write only the caller's own row. A store
  failure answers `503 AGE_CONFIRMATION_UNAVAILABLE` with a fixed message.
- The `POST` goes through the account-aware write boundary: while account
  deletion is in progress or after it finished, it answers the existing
  `409 ACCOUNT_DELETION_IN_PROGRESS` and cannot recreate the deleted row.

Deployment order: API and its migration first, then the Mobile build that
calls these routes. A Mobile build talking to an older API (`404`) keeps the
confirmation on the device only.

## Support Chat And Service Status

Each member has one continuous support conversation, answered by
administrators in the admin console (see "Admin Console") and, when it is
switched on, by Dot, the AI helper. Service notices tell every app user about a
known problem. The member routes use the normal Bearer authentication and the
account-deletion barrier (`409 ACCOUNT_DELETION_IN_PROGRESS` on writes).
Errors are listed under "Support chat and service status" in the Error Code
Reference.

Writing in the chat is part of the paid plans (owner decision 2026-12-09):
Starter, Pro and Business, by purchase or admin trial. Only the stored plan
counts; a mock client's `x-postdee-subscription-plan` header does not. A free
(Basic) member can still read the conversation, its pictures and any team
reply, but `POST /support/chat/messages`, `POST /support/chat/images`,
`POST /support/chat/typing` and `POST /support/chat/handoff` answer
`403 SUPPORT_CHAT_PAID_PLAN_REQUIRED` before reading the body, and the app
shows the team's email address instead of the message box. When the plan
cannot be read the member is not locked out. The error's `message` is Thai on
purpose, because app builds from before this rule show a Thai server message
as it is. Administrators can still reply to any conversation.

### `GET /support/chat`

Returns the caller's conversation with `Cache-Control: private, no-store`.
Without `after` it returns the latest 100 messages, oldest first; with
`after=<cursor>` only newer messages (up to 100), which Mobile polls while the
chat is open.

```json
{
  "status": "ok",
  "thread": {
    "status": "WAITING_TEAM",
    "lastMessageAt": "2026-10-28T09:20:00.000Z",
    "botEnabled": true,
    "teamRequested": false,
    "teamTyping": false
  },
  "bot": { "available": false },
  "access": { "canSend": true, "supportEmail": "postdee.support@gmail.com" },
  "messages": [
    { "id": "7d1f9c3a-2b4e-4c8a-9f10-000000000001", "sender": "MEMBER", "body": "...", "kind": "TEXT", "createdAt": "2026-10-28T09:12:00.000Z" },
    { "id": "7d1f9c3a-2b4e-4c8a-9f10-000000000002", "sender": "MEMBER", "body": "🙏", "kind": "STICKER", "sticker": "thanks", "createdAt": "2026-10-28T09:13:00.000Z" },
    { "id": "7d1f9c3a-2b4e-4c8a-9f10-000000000003", "sender": "MEMBER", "body": "📷", "kind": "IMAGE",
      "image": { "id": "4b0e7f52-6c1d-4a8e-9b3f-2d5c7e9a1b04", "width": 900, "height": 1600, "expired": false },
      "createdAt": "2026-10-28T09:14:00.000Z" }
  ],
  "cursor": "opaque"
}
```

- `thread` is `null` before the first message. `status` is `WAITING_TEAM`,
  `WAITING_MEMBER` or `CLOSED`. `sender` is `MEMBER`, `TEAM` or `BOT`;
  team replies never identify the administrator.
- `kind` (added 2026-12-03) is `TEXT`, `STICKER` or `IMAGE`; messages stored
  before then are `TEXT`. For a sticker or picture message `body` is a short
  stand-in (since 2026-12-07; it was empty before): the emoji that matches
  the sticker (`hello` 👋, `thanks` 🙏, `ok` 👌, `waiting` ⏳, `problem` 😥,
  `question` ❓, `please` 🥺, `yay` 🎉, any other id 💬), or 📷 for a picture.
  It is there for app builds from before stickers and pictures, which draw
  only `body`; an app that reads `kind` draws the sticker or picture and
  does not show this text. The same stand-in is in the message that
  `POST /support/chat/messages` and `POST /support/chat/images` answer with.
  The stored message keeps an empty body, and the admin console still
  receives it empty.
  `sticker` names one of the app's own stickers (`hello`, `thanks`, `ok`,
  `waiting`, `problem`, `question`, `please`, `yay`; drawn from
  `shared/support-stickers/`); an app that does not know an id shows a plain
  "Sticker" label. `image` carries the picture's size in pixels and
  `expired: true` once its file was deleted after 30 days; the bytes come from
  `GET /support/chat/images/:imageId`. Older app builds ignore these fields and
  show the stand-in `body` as text.
- `teamTyping` (added 2026-12-03) is true while an administrator has typed in
  the reply box within the last 8 seconds; the app shows typing dots.
- `cursor` points after the newest returned message. When nothing is new it
  echoes `after`; it is omitted when there are no messages and no `after`.
- Within one conversation `createdAt` strictly increases in the order messages
  were stored: a message stored in the same millisecond as the one before it
  (or with an earlier server clock) is stamped 1 ms after it, so a reply always
  follows the message it answers and a poll never skips it.
- `bot.available` is true only when `SUPPORT_BOT_PROVIDER` is not `off` and an
  owner switched Dot on. `botEnabled` is the per-conversation switch.
  `teamRequested` means a person was asked for.
- `access` (added 2026-12-09): `canSend` is false when the member's plan has no
  chat (the free plan), and then `reason` is `PAID_PLAN_REQUIRED`.
  `supportEmail` is the team's address, which the app shows when `canSend` is
  false. An app that finds no `access` (an older API) treats the chat as open.
- Errors: `400 SUPPORT_CURSOR_INVALID`.

### `POST /support/chat/messages`

Body `{ "id": "<UUID>", "body": "..." }` for text, or
`{ "id": "<UUID>", "sticker": "thanks" }` for a sticker (never both); returns
`201 { "status": "ok", "message": { id, sender, body, kind, sticker?, createdAt } }`.

- The app makes the UUID once per message and reuses it on retry; a retry
  returns the stored message instead of a duplicate.
- `body` is 1-1,000 characters after trimming. Newlines are kept (`\r\n`
  becomes `\n`); other control characters are rejected. A `sticker` must be
  one of the ids listed under `GET /support/chat`
  (`400 SUPPORT_STICKER_INVALID`); a body sent with a sticker is
  `400 SUPPORT_MESSAGE_INVALID`.
- Sending a message clears the member's typing signal.
- The conversation becomes `WAITING_TEAM`, and a closed one reopens. When Dot
  is available and on for the conversation, it answers the newest member
  message after the response; the reply arrives by polling.
- When a newly stored message moves the conversation into `WAITING_TEAM` and
  Dot will not answer it, each configured administrator device gets a
  `support_new_message` push after the response. Retries and follow-ups while
  it already waits send none.
- Limits: 100 member messages per rolling 24 hours (`429 SUPPORT_MESSAGE_LIMIT`)
  and 20 requests per minute per account, shared with the handoff route
  (`429 RATE_LIMITED`).
- Errors: `400 SUPPORT_MESSAGE_INVALID`, `400 SUPPORT_STICKER_INVALID`,
  `403 SUPPORT_CHAT_PAID_PLAN_REQUIRED`,
  `409 SUPPORT_MESSAGE_CONFLICT` (id reused with other content),
  `429 SUPPORT_MESSAGE_LIMIT`.

### `POST /support/chat/images?id=<UUID>`

Sends one picture (added 2026-12-03). The body is the raw file with
`Content-Type` `image/jpeg`, `image/png` or `image/webp`, at most 1 MB; the app
first shrinks the picture so its longest side is at most 1,600 pixels. Videos
are never accepted. Returns `201` with the stored `IMAGE` message, as for
`POST /support/chat/messages`.

- The type is read from the file's own bytes, not from `Content-Type`; a still
  picture up to 4,096 pixels on a side is accepted, and animation is refused.
- The server removes what the picture carries besides its pixels before storing
  it: JPEG EXIF (camera, time and GPS position), XMP, IPTC and comments; PNG
  text, time and EXIF chunks; WebP EXIF and XMP. A JPEG keeps only its EXIF
  orientation, and the colour profile is kept. Bytes after the end of the
  picture are dropped.
- The file goes to video storage (Cloudflare R2) under the member's own
  `uploads/<owner>/` prefix. It is not an upload session, so the unused-upload
  cleanup never sees it. An hourly job deletes each file 30 days after it was
  sent and keeps the message with `image.expired: true`; account deletion
  removes the files and rows at once with the rest of the member's data.
- The `id` works like a message id: a retry with the same picture returns the
  stored message without storing the file again; another picture under the
  same id is `409 SUPPORT_MESSAGE_CONFLICT`.
- 20 pictures per member per rolling 24 hours (`429 SUPPORT_IMAGE_LIMIT`).
  Pictures and stickers also count toward the 100 messages per 24 hours, and
  share the 20-requests-per-minute limit with sending a message. Dot does not see pictures; it is told only that the
  member sent one.
- Errors: `400 SUPPORT_MESSAGE_INVALID` (bad `id`), `400 SUPPORT_IMAGE_INVALID`,
  `403 SUPPORT_CHAT_PAID_PLAN_REQUIRED`,
  `413 SUPPORT_IMAGE_TOO_LARGE`, `409 SUPPORT_MESSAGE_CONFLICT`,
  `429 SUPPORT_IMAGE_LIMIT`, `429 SUPPORT_MESSAGE_LIMIT`,
  `503 SUPPORT_IMAGES_UNAVAILABLE`.

### `GET /support/chat/images/:imageId`

Returns the bytes of one of the caller's own pictures with its stored
`Content-Type`, `Cache-Control: private, max-age=3600`, `nosniff` and a
`default-src 'none'; sandbox` CSP. Errors: `404 SUPPORT_IMAGE_NOT_FOUND` (also
for another member's picture), `410 SUPPORT_IMAGE_EXPIRED`,
`503 SUPPORT_IMAGES_UNAVAILABLE`.

### `POST /support/chat/typing`

No body; returns `204`. Records that the member is typing (added 2026-12-03).
The app calls it at most every 4 seconds while the text in the message box
changes, and the admin console shows typing dots for 8 seconds after the
latest call. Before the member's first message it records nothing. Limited to
30 requests per minute per account (`429 RATE_LIMITED`). A free-plan member
gets `403 SUPPORT_CHAT_PAID_PLAN_REQUIRED`, which the app ignores.

### `POST /support/chat/handoff`

No body. Asks for a person: the conversation becomes `WAITING_TEAM` with
`teamRequested: true`, and Dot keeps answering meanwhile. Returns
`200 { "status": "ok", "thread": { status, lastMessageAt, botEnabled,
teamRequested, teamTyping } }`, or `404 SUPPORT_THREAD_NOT_FOUND` before the first message,
or `403 SUPPORT_CHAT_PAID_PLAN_REQUIRED` on the free plan.
It sends no extra push. A team reply clears `teamRequested` and sets
`WAITING_MEMBER`; closing clears it and switches Dot back on for the
conversation.

### Dot, the AI support helper

Dot answers only when both switches are on: the server's `SUPPORT_BOT_PROVIDER`
(`off` by default; `mock` is refused in production; `gemini`, added
2026-12-09, uses `GEMINI_API_KEY` with `GEMINI_SUPPORT_BOT_MODEL`, default
`gemini-3.5-flash-lite`, and one try on `GEMINI_SUPPORT_BOT_FALLBACK_MODEL`,
default `gemini-3.1-flash-lite`, `none` for no backup, when the main model
fails within its first 12 seconds; `openai` uses `OPENAI_API_KEY` and
`OPENAI_SUPPORT_BOT_MODEL`, default `gpt-4o-mini`) and an owner's global
switch in the admin console (off until saved). Dot answers the newest member
message only, at most 20 times per member per 24 hours, with a 20-second
provider timeout and at most 500 output tokens on OpenAI or 1,024 on Gemini
(Thai needs more tokens for the same text). It writes like a friendly person
on the team, in short plain sentences without lists or emoji, but never
claims to be a person: asked, it says it is PostDee's AI helper and offers the
team. Every Dot reply is labelled as an AI answer in the app. A provider failure,
an empty answer or the daily limit posts a fixed message and asks for a person
(`teamRequested`). Its reply is skipped if a newer message arrived or the
conversation's switch was turned off. With `SENTRY_SIGNALS_TOKEN` set, Dot is
also told which areas have recent unresolved Sentry issues, by area label only.

**Member-facing name (2026-12-09):** members and the admin console see Dot as
น้องดี in Thai and Dee in every other language: the app's chat labels, the
prompt (it names itself only in its first reply or when asked who is
answering) and the fixed notices (`ขออภัยค่ะ ตอนนี้น้องดีตอบเรื่องนี้ไม่ได้ …`,
`Dee cannot answer this right now. …`, and the daily-limit pair). "Dot" stays
the name in code, configuration and these docs. Since 2026-12-10 the fixed
notices come in the member's interface language (th, en, vi, tl, ja, es, pt),
read from the language the member's newest device registered for pushes
(`fil` = `tl`; a device with no language means Thai, as pushes assume); without
a device they fall back to Thai when the member's message has Thai characters,
else English. Before the conversation goes to the AI provider, phone numbers
are masked: Thai formats, and since 2026-12-10 any country's format (an
optional `+` and 9 to 15 digits in groups), but not dates, times or amounts.

#### Support bot trace log (2026-12-09)

A failed model call used to leave no log line: the member only saw the fixed
handoff notice. Each answer attempt (not a switched-off chat) now writes one
stdout line after the reply is stored or skipped (example values):

```text
Support bot trace {"provider":"gemini","outcome":"answered","language":"th","handoff":false,"replyChars":182,"totalMs":2410,"stored":true,"requests":[{"model":"gemini-3.5-flash-lite","result":"ok","ms":2380}]}
```

- **`outcome`:** `answered` and `handed_off` are model replies (`handoff`
  false or true); `empty_reply` (blank model reply), `failed` (every model
  request failed) and `daily_limit` (20 replies in 24 hours, no model call)
  post the fixed notice and ask for a person.
- **`language`:** the language of the fixed notices (`th`, `en`, `vi`, `tl`,
  `ja`, `es` or `pt`).
- **`requests`:** each Gemini request in order, with its model, `result`
  (`ok`, `http_<status>`, `timeout`, `network_error` or `bad_response`) and
  `ms`. A backup try shows as a second entry. OpenAI and mock answers list none.
- **`stored`:** false when the member wrote again before the reply was saved;
  the newer message gets its own answer.
- Never logged: the member id, message or reply text (only `replyChars`),
  keys or error messages.

### `GET /support/status`

Public on purpose (no sign-in), so a notice still reaches people while sign-in
itself fails. Covered by the API-wide rate limit and sent with
`Cache-Control: public, max-age=30`.

```json
{
  "status": "ok",
  "incidents": [
    {
      "id": "0f7c2a51-3b8d-4e7a-9c1f-5d2e6b8a9c01",
      "title": "...",
      "message": "...",
      "titleEn": "...",
      "messageEn": "...",
      "platforms": ["TIKTOK"],
      "stage": "IDENTIFIED",
      "startedAt": "2026-10-28T07:00:00.000Z",
      "updatedAt": "2026-10-28T07:30:00.000Z"
    }
  ],
  "checkedAt": "2026-10-28T08:00:00.000Z"
}
```

Only open notices are listed, newest first; at most 5 can be open. `stage` is
`INVESTIGATING`, `IDENTIFIED` or `MONITORING`. An empty `platforms` list means
the whole app. `titleEn` and `messageEn` (since 2026-12-08) are an optional
English version of the notice, present only as a pair; a response without
them is unchanged. The app shows the Thai text in Thai and the English text
in every other language when it exists, else the Thai text. Administrator ids are never included. A store failure returns
`503 SERVICE_STATUS_UNAVAILABLE` with `no-store`. Administrators manage notices
with `POST /admin/api/incidents`.

## Captions

### `GET /captions/quota`

Returns the caller's effective plan and current AI caption balance with
`Cache-Control: no-store`. It generates nothing, reserves nothing and accepts
no user, plan or month override; missing authentication returns `401`.

```json
{
  "status": "ok",
  "plan": "STARTER",
  "quota": {
    "limit": 50,
    "usedThisMonth": 12,
    "remainingThisMonth": 38,
    "addonRemaining": 20,
    "availableGenerations": 58
  },
  "captionPricingModel": "per_generation",
  "captionTiers": [
    { "id": "standard", "creditsPerGeneration": 1, "creditsPerChannel": 1, "enabled": true },
    { "id": "smart", "creditsPerGeneration": 2, "creditsPerChannel": 2, "enabled": false }
  ]
}
```

`limit` is the plan's monthly credits (Starter 50, Pro 120, Business 220) for
the current UTC month. `remainingThisMonth` is
`max(limit - usedThisMonth, 0)`, so use recorded before a downgrade still
counts. `addonRemaining` is the unspent non-expiring purchased bank.
`availableGenerations` adds the two for paid plans.

Basic (since 2026-12-07) reads the one-time welcome grant instead (see "Free
plan welcome credits"; a verified Basic member's grant starts with this read
if it has not yet): `limit` is the grant's credits (5) while `ACTIVE`, else
`0`; `usedThisMonth` the welcome credits used; `remainingThisMonth` and
`availableGenerations` what is left while `ACTIVE`, else `0`;
`addonRemaining` is always `0` (Basic never spends add-on credits); and
`quota.expiresAt` (ISO-8601) is added while `ACTIVE`. The body adds the
top-level `freeWelcome` object, for Basic only:

```json
{
  "status": "ok",
  "plan": "BASIC",
  "quota": {
    "limit": 5, "usedThisMonth": 2, "remainingThisMonth": 3, "addonRemaining": 0,
    "availableGenerations": 3, "expiresAt": "2027-01-06T10:00:00.000Z"
  },
  "captionPricingModel": "per_generation",
  "captionTiers": [ ... ],
  "freeWelcome": {
    "postUnits": 5, "aiCaptions": 5, "days": 30, "status": "ACTIVE",
    "startedAt": "2026-12-07T10:00:00.000Z", "expiresAt": "2027-01-06T10:00:00.000Z",
    "remainingPostUnits": 5, "remainingAiCaptions": 3
  }
}
```
 Smart's `enabled` follows
`AI_CAPTION_SMART_ENABLED`. `creditsPerChannel` is kept for installed clients
and now holds the same per-generation price.

### `POST /captions/generate`

Generates a Thai affiliate-style caption from 1 or 2 keywords.

Requires Starter or Pro. Each keyword must be 80 characters or fewer. Successful
generations reserve one monthly AI caption generation from the Starter/Pro
quota; quota exhaustion returns `429` with code `AI_CAPTION_QUOTA_REACHED`.

Current note: this endpoint is still the legacy prompt/keyword caption
scaffold. New UI should prefer `POST /captions/generate-from-clip` after a
clip is selected. Optional user text should become extra guidance after clip
selection, not the main sold workflow.

Request:

```json
{
  "keywords": ["skincare", "sensitive skin"]
}
```

Response:

```json
{
  "status": "ok",
  "caption": "Generated caption text",
  "hashtags": ["#PostDee", "#Affiliate"],
  "affiliateLinkPlaceholder": "[Affiliate link placeholder]",
  "model": "gemini-2.5-flash-lite",
  "quota": {
    "limit": 50,
    "usedThisMonth": 1,
    "remainingThisMonth": 49
  }
}
```

Current providers:

```env
CAPTION_PROVIDER="mock"
CAPTION_PROVIDER="gemini"
CAPTION_PROVIDER="openai"
```

Gemini production direction:

```env
CAPTION_PROVIDER="gemini"
GEMINI_API_KEY="..."
GEMINI_CAPTION_MODEL="gemini-2.5-flash-lite"
GEMINI_CAPTION_SMART_MODEL="gemini-3.5-flash-lite"
GEMINI_CAPTION_FALLBACK_MODEL="gemini-3.1-flash-lite"
AI_CAPTION_SMART_ENABLED="false"
```

### `POST /captions/generate-from-clip`

Generates a mock-safe AI caption package from a selected clip key.

Requires a paid plan (Starter, Pro or Business), or Basic with an `ACTIVE`
welcome grant (since 2026-12-07, see "Free plan welcome credits"): the same
`AUDIO_WITH_FRAMES` mode and prices, charged only from the welcome pool
(`monthKey` `"free-welcome"`), never from add-on credits; too few credits
left returns the same `429 AI_CAPTION_QUOTA_REACHED` as paid plans, and the
answer's `quota` reports the welcome pool (`addonRemaining: 0`). Refunds,
time-outs and cancels follow the paid rules. Basic without an `ACTIVE` grant
gets `402 PAID_PLAN_REQUIRED` (message unchanged) plus `freeWelcomeStatus`
(`PHONE_REQUIRED`, `EXPIRED` or `PHONE_ALREADY_USED`), before validation,
media work or charging. If the grant cannot be read the answer is
`503 FREE_WELCOME_UNAVAILABLE` and nothing is charged. The cancel-before-sending
charge (`POST /captions/generate-from-clip/cancel` with `requestSent: false`)
charges Basic from the welcome pool only while the grant is `ACTIVE`, and
charges nothing otherwise or when the grant cannot be read.

#### Request fields and credit price

| Field | Rule |
| --- | --- |
| `videoS3Key` or `audioS3Key` | Exactly one, owned by the caller; `audioS3Key` must end in `.m4a` |
| `selectedFrameKeys` | Optional, up to 10 owned JPEG, PNG or WebP keys |
| `platforms` | Optional 1-5 unique platform values (`THREADS` since 2026-12-01; 1-4 before); the response then adds `platformCaptions` for each. A `THREADS` caption keeps at most one hashtag (the app offers it as the topic) and, with that hashtag, must fit 500 characters. The rules for each channel's caption and hashtags are in "Channel caption guards" below |
| `captionTier` | Optional `standard` (default) or `smart` |
| `pricingModel` | Optional; the only accepted value is `"per_generation"` |
| `expectedCredits` | The price the app showed (rules below) |
| `captionLanguage` | Optional `auto` (the default) or one of the 109 codes in `shared/caption-languages.json`; the aliases `iw`, `tl` and `mni` become `he`, `fil` and `mni-Mtei`. Another value returns `400` before media download, provider work or charging |
| `appLanguage` | Optional app interface language, reduced like `POST /devices` `language` (`th`, `en`, `vi`, `tl`, `ja`, `es`, `pt`, with `fil` aliasing `tl`). With Automatic output it is the final fallback after clip speech, main readable text and guidance; explicit output always wins. UI `tl` uses the caption catalog's `fil` output. Missing keeps the former Thai default |
| `guidance`, `writingStyle`, `deleteAfterUse` | Optional; see the notes below |
| `clientTimeoutMs` | Optional positive number: how long the app still waits for this answer. The route deadline becomes the smaller of the tier budget and this value minus 3,000 ms (2026-11-27, see "App time left sets the deadline" below). Other values are ignored |
| `parts` | Optional, since 2026-12-10: 2-30 parts of a split clip set, each `{ "id", "startSeconds", "endSeconds" }`; the response then adds `partOpenings`. Rules in "Part openings for split clip sets" below |
| `selectedFrameSeconds` | Optional, only read with `parts` (ignored without them): one number per `selectedFrameKeys` entry, the second in the clip that frame was taken at. Rules below |

An explicit `captionLanguage` applies to the caption, its options, the YouTube
title, hashtags, SEO keywords and every platform caption. `context.selectedCaptionLanguage` reports
the requested output and `context.detectedSpokenLanguage` the clip.

**Price.** A generation costs 1 credit for Standard and 2 for Smart, however
many `platforms` it covers. The confirmation rules are:

- `pricingModel` absent or `"per_generation"`; any other value is refused.
- With `pricingModel: "per_generation"`, `expectedCredits` must equal the
  price.
- Without `pricingModel` (installed clients), `expectedCredits` may be the
  price or the former per-channel quote (number of `platforms`, or 1 without
  them, times 1 for Standard or 2 for Smart). Both are charged the lower
  current price. A Standard request may also omit `expectedCredits`.
- Anything else returns `409 AI_CAPTION_COST_CONFIRMATION_REQUIRED` with
  `quota: { requiredCredits, chargedCredits: 0 }` before quota reservation or
  provider work; `deleteAfterUse` media is still deleted.

The price is reserved atomically, monthly credits first and then the purchased
bank; too few credits returns `429 AI_CAPTION_QUOTA_REACHED` with
`quota.requiredCredits`. The response `quota` adds `requestedCredits` (the
price) and `chargedCredits` (the price, or `0` after a full refund).

**Fallbacks and time-outs.** When the AI cannot write a grounded caption the
route still answers `200` with editable template text, `isFallback: true`,
`fallbackReason` (`INSUFFICIENT_EVIDENCE` or `PROVIDER_UNAVAILABLE`) and
`quota.charged: false` with `chargedCredits: 0` once the reservation is
released; if the release fails, `charged` stays `true`. Past the server
deadline the route returns `504 CAPTION_GENERATION_TIMEOUT` with
`quota: { requestedCredits, chargedCredits, charged }` after refunding the
reservation. A client that disconnects cancels the pending media and provider
work and is refunded. A seller's confirmed Cancel sent by id keeps the charge;
see "Seller cancel keeps the charge (2026-11-16)" below.

#### Part openings for split clip sets (2026-12-10)

When a seller splits one long clip into parts (for example three Facebook Reels
parts), the app asks with `parts`, and the AI writes one short opening sentence
per part, from what is heard or seen during that part only, so every part
starts differently. The shared caption, options, hashtags, YouTube title and
`platformCaptions` stay one set for all parts; the app puts the opening (and,
since 2026-12-11, "EP 2" rather than `(ตอน 1/3) `) at the start of each part's
own caption itself, where the seller can change it. The AI still receives the whole
original clip (audio or preview video, plus frames).

- **`parts`:** an array of 2 to 30 objects `{ "id": string, "startSeconds":
  number, "endSeconds": number }`. `id` matches `^p[0-9]{1,2}$` (for example
  `p1`) and is unique. Both times are finite numbers of seconds in the original
  clip with `0 <= startSeconds < endSeconds <= 21600` (6 hours). Parts may come
  in any order and are not checked for gaps or overlap. Anything else returns
  `400` with `status: "error"` and a message naming `parts` (no `code`, like
  `platforms` and `writingStyle`), before media download, provider work or
  charging.
- **`selectedFrameSeconds`:** optional, read only together with `parts`; a
  request without `parts` ignores it as older servers do. It must be an array
  with exactly one finite number from 0 to 21600 for each raw
  `selectedFrameKeys` entry (same order; duplicate keys are removed together
  with their seconds). Anything else returns
  `400 AI_CAPTION_FRAME_INVALID` before any media or credit work. When given,
  the evidence request puts a short label such as `ภาพที่ 3 (นาที 1:05)` before
  each frame it sends; frames dropped for size keep the right labels.
  Without it, frames stay unlabeled.
- **Response `partOpenings`:** present only when the request had `parts`: an
  object from part id to one opening sentence. It holds only ids that got a
  valid, grounded opening, so it may be `{}`; the template fallback and the
  local template always answer `{}`. A request without `parts` never gets the
  field. Each opening is trimmed text of at most 80 visible characters
  (graphemes; the prompt asks for about 60), in the caption language, with no
  `#`, `<` or `>`, no part number (a clean prefix such as `(ตอน 1/3)`,
  `ตอนที่ 2:`, `[Part 1]` or `1. ` is stripped; any other leading part number
  drops the opening), no emoji when `writingStyle.emoji` is `none`, and not
  the same as the opening of an earlier part whose range it does not overlap.
  Parts that overlap belong to different channels of the set (for example
  TikTok in three parts and Instagram in two), whose viewers never see both,
  so they may share an opening; parts that only touch at a boundary do not
  overlap. A part whose evidence notes are empty gets no opening. Openings that break a rule are left out; they never fail,
  refund or change a caption.
- **How it is grounded:** the evidence stage also returns up to 3 short notes
  per part of what is heard or seen between that part's start and end (given
  as m:ss), `[]` when unsure; the notes never count as enough evidence for the
  caption itself. The writing stage writes each opening from its own part's
  notes only, and the grounding audit checks each opening against them. An
  audit correction replaces only the openings it names (`""` removes one) and
  cannot add an opening the draft did not have.
- **Price:** unchanged. A generation with `parts` costs the same 1 credit
  (Standard) or 2 (Smart) as one without them, however many parts it covers.
- **Trace log:** a request with `parts` adds `parts` (how many were asked for)
  and `partOpenings` (how many were answered) to the caption trace line, and
  `openingChecks`, one entry per model whose draft reached the final check:
  `written` (openings the audited draft held), `withoutNotes`, `rejected`
  (a content rule) and `repeats` (left out as a repeat). Opening text and
  notes are never logged.
- **Compatibility:** older apps never send `parts`, so they never see
  `partOpenings` and their prompts are unchanged. Older servers ignore `parts`
  and `selectedFrameSeconds` and answer without `partOpenings`, so the app must
  treat a missing `partOpenings` as no openings. No migration or environment
  variable. Deploy order: API first, then Mobile (an app on an older API
  simply gets no openings).

#### Caption tiers, visual evidence and time limits (2026-11-08)

This section is current and supersedes the older Starter `AUDIO_ONLY`,
three-frame, retry-only and 90-second notes further down.

- **Optional `captionTier`:** `standard` or `smart`. Absent means `standard`, so
  older apps keep exactly their price and behavior. Any other value returns
  `400 AI_CAPTION_TIER_INVALID` before media download or charging.
- **Price:** since 2026-11-11 a generation costs 1 credit (Standard) or 2
  (Smart) regardless of the number of channels; see "Request fields and credit
  price" above. Smart always needs a matching `expectedCredits` (2, or an
  installed client's former per-channel quote of 2 to 8, charged 2); a mismatch
  returns the existing `409 AI_CAPTION_COST_CONFIRMATION_REQUIRED`. The
  reservation store still accepts up to 8 rows, but a generation now reserves
  at most 2.
- **Smart switch:** while `AI_CAPTION_SMART_ENABLED` is not `true`, a Smart
  request returns `409 AI_CAPTION_TIER_UNAVAILABLE` with `chargedCredits: 0` and
  deletes `deleteAfterUse` media. Staging enables it; Production keeps it off
  until the owner approves.
- **Models:** Standard uses `GEMINI_CAPTION_MODEL`, Smart uses
  `GEMINI_CAPTION_SMART_MODEL`, and both share `GEMINI_CAPTION_FALLBACK_MODEL`
  as a backup (`none` disables it; a backup equal to the primary is skipped).
- **Hedged backup:** a primary stage running longer than
  `GEMINI_CAPTION_HEDGE_DELAY_MS` (Smart: `GEMINI_CAPTION_SMART_HEDGE_DELAY_MS`),
  or a retryable failure (429/5xx, network error, stage timeout, invalid JSON,
  incomplete channel captions), starts the backup. Whatever the stage, the
  backup also starts once only its reserve of the budget is left (10 s for
  Standard, 15 s for Smart), so a late stall still leaves it time to finish.
  The first complete, valid
  caption wins and the other model's requests are aborted. Insufficient
  evidence, a failed grounding audit, 401/403 and the caller's abort never
  switch models. Without a backup, a retryable status is retried once.
- **Billing:** charged once, at the requested tier's price, whichever model
  answers (owner, 2026-11-08): Smart answered by the backup is still 2 credits,
  because the backup reads the same Smart media (preview video and
  frames). The response's `answeredBy` lets the app say which AI wrote it. If
  no Smart model is configured (`GEMINI_CAPTION_SMART_MODEL=none`), Smart is
  hidden and a Smart request fails uncharged rather than being answered by
  Standard. The template fallback, insufficient evidence, timeouts and
  disconnects stay uncharged.
- **Response:** adds `captionTier` (requested) and, on a real caption,
  `answeredBy: "primary" | "backup"`; `model` is the model that wrote the text;
  `quota.requestedCredits` and `quota.chargedCredits` report the actual debit.
  `hooks` is now always `[]` and `searchTitle` mirrors `caption`; both stay for
  older apps.
- **YouTube title (2026-11-27):** a real caption may add an optional
  `youtubeTitle` string, a YouTube Shorts title the AI wrote from the same clip
  evidence (the prompt asks for at most 60 characters). It is requested for
  shared and per-channel requests alike and checked by the grounding audit.
  The field is present only when valid after trimming and collapsing
  whitespace: not empty, at most 100 Unicode code points, no `<` or `>`, no
  hashtags (a leading or trailing hashtag list is stripped first), no emoji,
  and the same script rules as the caption. Anything else is dropped (the field
  is omitted, never `null` or `""`) without failing the caption or changing its
  price. The template fallback never has it. Older apps ignore it; Mobile
  falls back to its own first-line suggestion when it is missing. Deploy order:
  API first, then Mobile.
- **Time budget:** the route deadline is `CAPTION_GENERATION_TIMEOUT_MS`
  (default 55,000) for Standard and `CAPTION_SMART_GENERATION_TIMEOUT_MS`
  (default 85,000) for Smart; the provider keeps 3 s of it for download and the
  reply. Mobile adds its own limits: 60 s Standard, 90 s Smart. The phone has
  that long from the tap to prepare and upload the clip, and since 2026-12-04
  the limit starts again when the request is sent (see "Phone time no longer
  shortens the AI's time" below). Since 2026-11-27 the app also sends
  `clientTimeoutMs`, which can only shorten the route deadline; see the next
  section.
- **Longer limits (2026-11-28, owner):** sellers can wait longer, and 30 s /
  60 s from the tap left little room for uploading on a slow mobile network.
  The app limits went from 30 s / 60 s to 60 s / 90 s and the server defaults
  from 25,000 / 50,000 to 55,000 / 85,000 ms. Installed apps that still stop at
  30 s / 60 s send `clientTimeoutMs` (or close the connection) and keep their
  shorter deadline. The settings text now says Standard "usually" answers
  within 30 s and Smart "usually" within 1 minute. No environment change is
  needed unless a service sets the two keys explicitly; Staging and Production
  blueprints do not. Deploy order: API first, then Mobile; a new app against
  an older API still gets the older 25 s / 50 s server deadline.
- **Phone time no longer shortens the AI's time (2026-12-04):** a real-phone
  Smart run on a 4-minute clip from a split set spent 64 to 68 s preparing
  and 5 s uploading, sent `clientTimeoutMs` of about 24,000, and got the
  uncharged `504 CAPTION_GENERATION_TIMEOUT` although the AI needed only
  about 25 s. The app now keeps the mode's limit from the tap for preparing
  and uploading, and starts the limit again when it sends the request, so a
  current app sends `clientTimeoutMs` of the whole 60,000 / 90,000 ms and the
  route deadline is the tier budget. The server is unchanged; installed apps
  keep sending what is left of their single limit.

#### App time left sets the deadline (2026-11-27)

A real-phone test found a charged caption the app never showed: the app's
30 s limit counts from the tap, so after preparing and uploading the clip it
had about 10 s left, while the route still allowed itself 25 s from the
request's arrival. The route finished at about 30 s, reserved the credit and
answered `200`; the app had already closed the request and told the seller
"no credit used".

- The app now sends `clientTimeoutMs`, the time it still waits when it sends
  the request.
- The route deadline is `min(tier budget, clientTimeoutMs - 3,000 ms - time
  already spent in the route)`, at least 1 ms. The 3 s margin covers the
  request and answer in transit and the refund. An app that has already run
  out of time gets the uncharged `504 CAPTION_GENERATION_TIMEOUT` at once.
- The field can only shorten the deadline. Missing, zero, negative or
  non-number values keep the tier budget, so installed apps behave as before
  (they still rely on the closed connection, which is refunded only when the
  close arrives before the answer).
- Older servers ignore the field; no migration or deploy order is needed, but
  the fix only takes effect where both the API and the app have it.
- **Frames on every paid plan:** `readRealClipCaptionMode` returns
  `AUDIO_WITH_FRAMES` for Starter, Pro and Business. Up to 10 unique frame keys
  are accepted; 11 or more return `400 AI_CAPTION_FRAME_INVALID` (older apps
  send 0–3). Frames are owned-key checked and deleted with `deleteAfterUse` on
  every paid plan.
- **Inline budget:** the main media plus all frames must fit
  `realClipCaptionClipMaxBytes` (15,000,000 bytes, because Gemini rejects inline
  requests over 20 MB after base64). Frames are dropped from the end to fit, and
  an oversized frame (`AI_MEDIA_TOO_LARGE`) is dropped; frames never fail the
  caption. Before this change a whole clip near 15 MB plus full-size Pro frames
  could exceed the Gemini limit and end as the template.
- **What Mobile sends:** a clip of at most 13,500,000 bytes is sent whole in both
  tiers. A larger clip sends its M4A audio for Standard, or for Smart a 480p
  (short side), 1-fps preview video with 16 kHz 64 kbps mono audio as
  `videoS3Key`. Every paid plan adds up to 10 JPEG frames (one near 1 s, the
  rest evenly spaced, 480p). If the Smart preview cannot be made, Mobile sends
  nothing and offers Standard instead. Since 2026-11-27 Mobile prepares this
  media on the phone as soon as the caption step opens (paid plans; nothing is
  uploaded before the tap), and after the tap uploads the frames five at a
  time next to the clip instead of three at a time after it.
- `/captions/quota` returns `captionPricingModel: "per_generation"` and
  `captionTiers: [{ "id": "standard", "creditsPerGeneration": 1,
  "creditsPerChannel": 1, "enabled": true }, { "id": "smart",
  "creditsPerGeneration": 2, "creditsPerChannel": 2, "enabled": <switch> }]`.
  Mobile shows the mode picker only when Smart is enabled with the 2-credit
  price. Since 2026-11-27 it shows on every plan, Basic included, so sellers
  know the choice exists before they subscribe; Basic may choose ahead (the
  choice is remembered on the device) and sees a note that it applies once
  they subscribe. Basic still cannot generate, so the endpoint is unchanged.

#### Evidence and output tolerance (2026-11-09)

A real Thai talking-head clip with clear speech about a market and a boat trip
got no caption on Staging. These rules change no request, response field or
price.

- **Clear speech is enough:** the evidence prompt says that intelligible speech
  about any topic (a product, place, experience, review or how-to), readable
  text, or a clear subject or activity counts as enough evidence. The clip does
  not have to be about a product.
- **Speech override:** if the model still answers `enoughEvidence: false`, a
  transcript of at least 60 letters in an identified language (not `und`)
  counts as enough. Thin, silent or unidentified speech still ends in the
  uncharged `INSUFFICIENT_EVIDENCE` result. The grounding audit still checks
  every claim.
- **One-item arrays:** an evidence, draft or audit answer that wraps its JSON
  object in a one-item array (`[{...}]`) is read as that object. Any other
  array is still invalid JSON.
- **Labels in another script:** a hashtag or SEO keyword that fails the
  language/script check is dropped. It no longer fails the whole caption.
  Caption text (`caption`, `captionOptions` and every channel `caption`) in the
  wrong language still fails the caption, uncharged.

#### Caption trace log (2026-11-09)

A timed-out caption request used to leave no server log, so a seller's "AI is
busy" result could not be traced. Each `POST /captions/generate-from-clip`
that passes validation, the tier check and the first quota check now writes
one stdout line when its response closes (example values):

```text
AI caption trace {"tier":"smart","mode":"AUDIO_WITH_FRAMES","channels":1,"status":200,"outcome":"ok","totalMs":5210,"mediaMs":310,"mediaBytes":2265563,"frames":10,"providerStartMs":312,"answeredBy":"primary","model":"gemini-3.5-flash-lite","requests":[{"model":"gemini-3.5-flash-lite","stage":"evidence","atMs":5,"ms":2459,"result":"ok"}],"models":[{"model":"gemini-3.5-flash-lite","role":"primary","atMs":0,"ms":4828,"result":"ok"}]}
```

- **`outcome`:** `ok`, `fallback_insufficient_evidence`,
  `fallback_provider_unavailable`, `timeout` (server deadline, 504),
  `client_closed` (the app left, for example at its 30 s / 60 s limit),
  `seller_cancelled` (409 after `POST /captions/generate-from-clip/cancel`,
  2026-11-16), `media_error`, `media_busy`, `quota_reached`, or `error`.
- **Timing:** `totalMs` from the route start; `mediaMs` when the clip and frames
  were downloaded (or the clip's link checked, `mediaInput: "url"`, 2026-11-28);
  `providerStartMs` when Gemini work began. Request and model
  `atMs` values count from `providerStartMs`.
- **Budget (2026-11-27):** `deadlineMs` is the time this request was given;
  `clientTimeoutMs` (whole milliseconds) appears when the app sent how long it
  still waits. A `timeout` with a small `deadlineMs` means the app spent most
  of its limit before the request arrived. Since 2026-11-28 `slotWaitMs` is
  how long the request waited for an AI media slot (0 when one was free); a
  rising `slotWaitMs` or many `media_busy` outcomes mean
  `AI_CAPTION_MAX_CONCURRENT` is too low for the traffic.
- **`requests`:** every Gemini call, with its `stage` (`evidence`, `write`,
  `audit`) and a short `result` (`ok`, `http_429`, `stage_timeout`, `aborted`,
  `network_error`, `bad_response`, `empty`). Since 2026-12-12 a call whose
  response body was read also has `tokens`, the counts Gemini reported:
  `input` (everything sent, media and cached tokens included), `output`,
  `thinking` (billed at the output price), `cached`, `inputByModality`
  (`text`, `image`, `video`, `audio`, `document`, only those present) and
  `cachedByModality` when something was cached. It is absent after an HTTP
  error, a timeout or a cut-off call.
- **`tokenUsage` (2026-12-12):** one cost summary per caption, present when at
  least one Gemini call was made: `meteredRequests` (calls that reported
  counts), `unmeteredRequests` (calls that were sent but reported none, for
  example the losing model's call cut off when the other model won, or a
  stage timeout; Google may still bill them, so the cost is then a floor; an
  HTTP error is not counted), the totals `inputTokens`, `inputByModality`,
  `cachedTokens`, `outputTokens` and `thinkingTokens`, `audioSeconds` (the
  evidence stage's audio tokens at 32 per second, absent without audio),
  `clipSeconds` (end of the last part, only on a request with `parts`),
  `estimatedUsd` (rounded to 0.000001), `byModel` (per model: metered and
  unmetered calls, input, output and thinking tokens, `estimatedUsd` when the
  model has a price) and `unpricedModels` when a model without a price used
  tokens. The prices are Google's paid-tier Standard prices for
  `gemini-2.5-flash-lite`, `gemini-3.1-flash-lite` and
  `gemini-3.5-flash-lite`, read on 2026-12-12 and kept in
  `apps/api/src/modules/captions/captionTokenUsage.ts`; check Google's pricing
  page before trusting a figure from a later date. It counts every model that
  ran, the backup included, and a caption that fell back to the template or
  timed out still shows what its calls used. It is an estimate for the owner,
  not an invoice, and nothing a seller sees changes.
- **`models`:** each model's final result (`ok`, `insufficient_evidence`,
  `grounding_failed`, `invalid_output`, `http_<status>`, `stage_timeout`,
  `aborted`). `backup` holds the backup start `reason` and `atMs`.
- **`languages` (2026-12-04):** one entry per model once its writing stage
  has answered, absent otherwise: `spoken` and `onScreen` are the language
  codes the evidence stage reported, `rule` says what fixed the caption
  language (`requested`, `speech`, `on_screen`, `on_screen_english` for the
  English label with its exception, or `none` when the writing stage chose),
  and `written` is the language the writing stage declared. Each value is a
  short language code or `und`; anything else a model returns is logged as
  `und`.
- **`parts` and `partOpenings` (2026-12-10):** only on a request with `parts`
  that answered `200`: how many parts were asked for and how many openings the
  response carries. See "Part openings for split clip sets".
- **Never logged:** user or account ids, storage keys, media, transcripts,
  caption text, part openings and notes, guidance, API keys and error
  messages. No response field changes.
- If no trace line exists for a seller's attempt, the request never reached the
  API: the app ran out of time while preparing or uploading the clip, or the
  seller cancelled before it was sent.
- **Cancel before sending (2026-11-16):** each
  `POST /captions/generate-from-clip/cancel` with `requestSent: false` that
  reaches the charge decision writes one line, without account or request ids:
  `AI caption cancel trace {"tier":"standard","started":false,"chargedCredits":1}`
  (`tier` is `standard`, `smart` or `unknown`; `chargedCredits` is `0` when
  nothing was charged). A repeated cancel for the same id writes no second
  line. See "Seller cancel keeps the charge (2026-11-16)".

#### Caption length limit (2026-11-10)

The owner found Standard (2.5) captions as long as the clip's speech. The 2.5
audit rewrote a short draft toward the transcript's exact words. Thai has no
sentence-ending mark, so "1–2 sentences" did not limit length. No request or
response field and no price changes.

- **Prompt limit:** `caption`, every `captionOptions` entry and every channel
  `caption` are at most 150 visible characters for `writingStyle.length`
  `auto`/`short` (absent means `auto`) and 300 for `medium`, without hashtags.
  Captions summarize in the model's own words and do not copy whole passages of
  speech.
- **Audit rule:** a draft that matches the evidence in different words is
  correct. The audit fixes only what is wrong. It adds no content except a
  drawback or limitation the draft dropped, and stays within the limit.
- **Code guard:** past 120 % of the limit (180 / 360 visible characters), a
  `caption` or channel `caption` that the audit made longer keeps the draft's
  text. `captionOptions` entries past the guard are dropped; if none remain,
  the option list is the main caption. Since 2026-12-04 a main `caption` past
  the guard is replaced by the longest option that fits (see "Caption quality
  guards"). Since 2026-12-15 a channel `caption` still past the guard is
  replaced by a shared text that fits (see "Channel caption guards"). No
  caption fails for length alone, and the language checks still run
  afterwards.

#### Caption quality guards (2026-12-04)

A live check of 32 captions on a phone (15 test clips, 10 languages, both
tiers) found seven weaknesses, mostly in Standard. No request or response
field, no price and no number of AI calls changes; an installed app needs no
update. A caption the checks refuse answers as before: the uncharged template
with `isFallback: true`.

- **Main caption length:** the app shows `caption` as the first choice, and
  the guard above used to exempt it, so Standard returned main captions of
  226 characters beside options that fit. A main `caption` past the guard now
  becomes the longest `captionOptions` entry that fits; with no such entry it
  stays as written. The audit prompt also lists every text past the guard with
  its counted length and asks for a shorter text that keeps the key facts and
  the main drawback. The writing rules add a word budget for languages that
  put spaces between words (about 25 words, 50 for `medium`) and ask for 1–2
  key points (2–3 for `medium`) instead of everything in the clip.
- **Drawbacks and praise:** when the clip states a drawback or limitation,
  every text keeps the main one: `caption`, each `captionOptions` entry and
  each channel `caption`. No drawback is invented when the clip has none. The
  writer adds no praise, value judgement or cheering the clip did not state
  ("game-changer", "must-have", "only" before a price), and the audit removes
  them and restores a dropped drawback.
- **On-screen text:** the evidence stage copies readable text letter by
  letter, compares the same text across frames and skips a word it cannot
  read instead of guessing. It also reports `onScreenTextLanguage`: the
  language of text the creator put on screen for viewers (captions, headings,
  subtitles) as a phrase or sentence, or `und`. Brand names, prices, numbers
  and text on products, packaging, signs or app and web screens do not count.
  This field stays inside the provider; it is not in the response.
- **Automatic language for a clip without speech:** the order is unchanged
  (seller's choice, speech, main on-screen text, guidance, app language), but
  the on-screen step is now decided in code. When `onScreenTextLanguage` is a
  catalog language and the readable text holds enough letters of its scripts
  (about one short sentence: 30 alphabet letters or 15 Han, kana or Hangul
  characters), the writing and audit stages are told to use that language and
  the result must declare it. Otherwise the writing stage chooses as before,
  defaulting to the app language. A seller who wants another language picks
  it in the caption language setting, which still wins.
- **On-screen text labelled English (third change the same day):** a re-run
  of the same clips showed Tagalog slides ("Sulit ba ang milk tea na ito?")
  answered in English three times out of three. The evidence stage called the
  text `en` because it borrows English words, and the script check cannot
  tell two languages of one script apart, so the rule above then forced
  English. For a clip without speech whose on-screen text is labelled `en`,
  code now fixes only the script. The writing and audit stages are told to
  use the language of the sentences on screen (that language, not English,
  when English words are only mixed in; English when the text is all
  English) and to declare it in `captionLanguage`. For such a clip the
  default language of the writing prompts is English instead of the app
  language, and their caution against choosing English because of brand
  names is left out. A `caption`, option or channel `caption` with more
  letters of another script than Latin letters is refused, so the app
  language cannot take over. Two earlier versions were measured and
  dropped: with the app language as the default, Standard wrote English
  text in Thai (refused twice out of two); with English named as the
  language and Tagalog as an exception, it translated the Tagalog text into
  English again (twice out of two). The evidence stage keeps labelling that
  Tagalog text `en` although its prompt asks for the sentence's own
  language code, as the `languages` trace field shows. Every other label
  still fixes its language as above.
- **The clip's look is not caption content (same change):** one Standard
  caption in the re-run ended with a description of the frame ("dark text on
  a light background"). The writing rules, which the audit also receives,
  now forbid describing how the clip looks: letter and background colours,
  fonts and text layout.
- **Script check in automatic mode:** it used to cover only Thai and English.
  For every catalog language fixed by speech or on-screen text, a `caption`,
  option or channel `caption` is refused when the language's own script is
  missing (more than four other letters and none of its own) or outnumbered
  by letters of a third script, for example a Thai caption labelled `ja`.
  Latin letters never count against a non-Latin language, so brand and model
  names stay. Text that appears verbatim in the evidence is exempt as before.
- **Hashtags and keywords:** an entry with letters of a script that is neither
  the caption language's nor Latin is dropped unless the clip shows exactly
  that text (a Thai hashtag came back with Korean letters in it). When no rule
  fixed the language, the language the caption declares is used for this
  check. A hashtag that joins the words of a name the clip shows apart now
  counts as that name, whole words only: `#NovaSoundPro` for "NovaSound Pro"
  on screen is kept beside a Thai caption. The writer is asked for one hashtag
  of the brand or model name the clip shows.
- **Search wording (second change the same day):** the same 32 captions were
  read for search. The topic word was already in the first sentence and the
  hashtags were on topic, but Standard wrote hashtags nobody searches for
  ("#ของถูกและไม่ดี"), some results carried one or two hashtags, and the two
  tiers spelled one product word differently. The writing rules, which the
  audit also receives, now ask for: the main search word (product type or
  topic, plus the brand or model the clip shows) in the first sentence of
  `caption`, every `captionOptions` entry and every channel `caption`; the
  spelling people commonly search for a loanword or product type, the same in
  every field, while brand names, model names and on-screen text keep the
  clip's spelling; and, when the evidence allows, 3–5 `hashtags` that are
  real search terms (product type, content category, brand or model, place),
  specific before broad, never a sentence, description, opinion or made-up
  phrase. Each channel's `hashtags` follow the same rule, except Threads,
  which keeps one topic tag. In code, after the script check, a channel with
  fewer than three hashtags is filled up to three from the shared `hashtags`
  list, in its order and without repeats; nothing is invented when that list
  is short, and a hashtag the checks dropped does not come back. Whether a
  hashtag is a real search term is not checked in code. `seoKeywords` are
  unchanged: the app shows them to the seller and does not add them to the
  post.
- **Not covered:** the script check is not language identification (Spanish
  and Indonesian share Latin), speech recognition in languages other than Thai
  and English is unmeasured, and reading small on-screen text still depends
  on the tier's model: in the re-run Standard still misread one Thai word on
  screen three times out of three ("เดรสลินิน" came back as "เดรสสลิม") while
  Smart read it correctly, so the letter-by-letter instruction alone does not
  fix it.

#### Channel caption guards (2026-12-15)

An audit found four rules for `platformCaptions` that only the prompt asked
for. Code now enforces them. No request or response field, no price and no
number of AI calls changes; an installed app needs no update.

- **Hashtag lists:** each channel's `hashtags` are read like the shared list:
  `#` and one word of letters, marks, digits or `_`, without repeats, at most
  five. An entry that cannot be used (empty, not text, several words,
  punctuation) is dropped; one such entry used to fail the whole set. A
  channel still fails, and with it the set, when its `caption` is missing or
  blank, its `hashtags` is not a list, or its delivered text breaks a limit
  of that channel (for example 500 characters on Threads).
- **Hashtags typed in a caption:** the app posts a channel's `caption` with
  its `hashtags` after it, so both count towards the five a channel may hold
  (Threads: one). Hashtags typed in the caption count first, and the list
  fills what is left without repeating one the caption already has. Past the
  limit, a hashtag at the end of the caption is removed and one inside a
  sentence keeps its word without the `#`. The fill-up to three hashtags (see
  "Caption quality guards") counts the typed ones as well. A `#` inside a
  link or an entity (`/p#reviews`, `&#39;`) is not a hashtag and is left
  alone.
- **Threads topic:** the list is filtered before it is cut to one, so an
  unusable first entry no longer costs a usable second one. An entry longer
  than 50 characters, which Threads refuses as a topic, is dropped; typed in
  the caption, it keeps its word without the `#`.
- **Length:** a channel `caption` still past the length guard after the audit
  (180 visible characters, 360 for `medium`, not counting hashtags typed in
  it; see "Caption length limit") is
  replaced by a `captionOptions` entry or the main `caption` that fits and
  that the channel can take (no `<` or `>` on YouTube, 500 characters with
  its hashtag on Threads), preferring one no other channel of the set uses.
  The channel keeps its own hashtags, refitted to the new text. With no such
  text the caption stays as written; a set never fails for length alone.
- **Not covered:** hashtags typed in the main `caption` or a `captionOptions`
  entry are not counted or removed, so a shared caption posted with the
  shared `hashtags` can still hold more than five. Whether a channel caption
  suits its channel's tone is not checked in code.

#### Seller cancel keeps the charge (2026-11-16)

Owner decision: a confirmed seller Cancel costs the credits of the mode of
that generation (Standard 1, Smart 2) at any point after tapping Create, while
the phone prepares or uploads the clip as well as while the AI writes, as
long as the account has a paid plan and the credits. The app shows the price
in a warning before every cancel. It treats any seller action that would
discard a running caption, such as closing the create-post screen or picking
another clip, as a cancel: the same warning, then the same cancel call. This
replaces the 2026-11-15 behaviour in which Cancel closed the request and the
server refunded on the disconnect.

- **New optional request field:** `clientRequestId`, a string matching
  `^[A-Za-z0-9_-]{16,64}$`, chosen by the app for each generation. Any other
  value (missing, wrong type, wrong shape) is ignored: the request runs and is
  charged exactly as before, simply cannot be cancelled by id, and is never
  remembered. Nothing else in the request or the success response changes.
- **Registration:** the generate route remembers each valid id it receives
  (also one it then refuses, for example `402` or `429`) under the signed-in
  account. While the handler runs, the generation is also registered as
  running. If the same account already runs that id, the later request is not
  registered (the first keeps it). The running entry is removed when the
  handler ends, whatever the outcome.
- **`POST /captions/generate-from-clip/cancel`**, same sign-in chain as the
  other caption routes. Body:
  `{ "clientRequestId": "...", "requestSent": false, "captionTier": "standard", "expectedCredits": 1, "pricingModel": "per_generation" }`.
  Only `clientRequestId` is required. `requestSent: false` means the app never
  sent the paid request; `captionTier` defaults to `standard`;
  `expectedCredits` is the price the app showed. Answers:
  `200 { status: 'ok', cancelled, quota? }`, with
  `quota: { requestedCredits, chargedCredits, charged }` whenever `cancelled`
  is `true`. The server decides in this order:
  1. Missing or malformed id:
     `400 { status: 'error', code: 'CAPTION_CANCEL_REQUEST_INVALID', message }`.
     No signed-in account: `401`.
  2. **Running for this account:** the generation's work is aborted (download
     and AI work stop, a late AI result is ignored), `deleteAfterUse` media is
     deleted best effort and the media slot is released. Reserved credits are
     kept. If nothing was reserved yet, the price is reserved while handling
     the cancel, so the answer is charged; it is `chargedCredits: 0` only if
     that reservation is refused for lack of credits. The provider is never
     called afterwards. The original request ends with
     `409 { status: 'error', code: 'CAPTION_GENERATION_CANCELLED', message: 'Caption generation was cancelled.', quota }`
     and the cancel answers `200 { status: 'ok', cancelled: true, quota }`
     with the same `quota`. The other body fields are ignored here: the
     running generation knows its own tier and price. Two narrow cases stay
     uncharged: the generation had already been refunded as a fallback, or had
     already been refused (media busy, no credits) when the cancel landed.
  3. **Already cancelled before sending** (see 5) and still remembered: the
     same answer again, never a second charge. Concurrent cancels for one id
     share one decision.
  4. `requestSent` is anything but the boolean `false`: `cancelled: false`
     (nothing to cancel: unknown, finished, another account's id, or already
     interrupted by the server time limit or a closed connection). The answer
     never reveals whether another account uses the id.
  5. **`requestSent: false`:** if the generate route has already seen this id
     for this account, `cancelled: false` and no charge. Otherwise the cancel
     answers `cancelled: true` and charges the tier price
     (`quota: { requestedCredits: price, chargedCredits: price, charged: true }`),
     monthly credits first and then purchased credits, exactly like a
     generation. It charges nothing (`chargedCredits: 0, charged: false`) when
     the plan has no AI clip captions (Basic), `captionTier` is unknown
     (`requestedCredits: 0`) or Smart is switched off, `pricingModel` is not
     `per_generation` or `expectedCredits` is not exactly the current tier
     price, or the account has too few credits.
- **A generation with a cancelled id does not run:** a
  `POST /captions/generate-from-clip` carrying an id remembered as cancelled
  before sending answers, after the usual validation,
  `409 CAPTION_GENERATION_CANCELLED` with
  `quota: { requestedCredits: <tier price>, chargedCredits: 0, charged: false }`,
  deletes `deleteAfterUse` media and does no AI work.
- **Memory:** seen and cancelled ids are remembered per account for 15 minutes
  in the same registry; expired entries are pruned on use.
- **Late answers:** a cancel that arrives after the normal answer went out
  answers `cancelled: false`; that answer was delivered and charged as usual.
  A cancel always settles when the generation's handler ends, so it never
  hangs.
- **Rate limit:** the cancel is not counted toward the per-account AI
  generation limit (60 per hour): a refused cancel would make the app close the
  request, which is refunded.
- **Still refunded / uncharged:** the server time limit
  (`504 CAPTION_GENERATION_TIMEOUT`), every closed connection without a cancel
  call (the app's own 30 s / 60 s limit, another account signing in, a lost
  network, the whole app being closed by the seller or the system), the
  template fallback and insufficient evidence. The server cannot tell a closed
  app from a lost network, so both are refunded. A closed connection that came
  first keeps its refund even if a cancel follows.
- **Account operation ticket:** the 409 is below 500, so the account's
  operation ticket is released and the next generation is admitted at once.
- **Installed app builds:** older apps send no `clientRequestId` and cancel by
  closing the connection, so they keep the refund and their "no credits used"
  note stays true.
- **Per-process limit:** the registry lives in one API process. With more than
  one API instance, a cancel can reach another instance: a cancel for a
  running generation then answers `cancelled: false` and the app keeps waiting
  for the original answer (charged as usual, or refunded by a time limit); a
  cancel before sending can be charged on one instance while the "seen" record
  of an earlier generate is on another.
- **Deployment order:** deploy the API first, then ship the app. A new app on
  an older API gets `404` for the cancel route and falls back to closing the
  request, which that API refunds. An older API ignores `clientRequestId`.

#### Earlier notes

Superseded where they conflict by "Request fields and credit price" and
"Caption tiers, visual evidence and time limits (2026-11-08)" above, in
particular every per-channel credit rule, the three-frame limit and Starter's
audio-only mode.

- Starter retains `AUDIO_ONLY` mode and includes 50 caption credits/month.
- Pro retains `AUDIO_WITH_FRAMES` mode and includes 120 caption credits/month.
  These historical enum values are unchanged. Both Gemini modes receive the
  whole MP4 when it fits the clip budget below; `AUDIO_ONLY` does not describe
  an isolated audio transport. Only a clip too large to send whole is sent as
  extracted audio. Pro
  additionally supplies up to three selected frames under the existing rules.
- A generation costs one credit for Standard and two for Smart, with or
  without `platforms` and however many of the 1–5 channels it covers (since
  2026-11-11; before that, one credit per selected channel).
- Local development can keep quota usage in memory with
  `CAPTION_USAGE_STORE=memory`. Production should use
  `CAPTION_USAGE_STORE=prisma` so monthly usage survives API restarts.
- It uses `videoS3Key`, optional `guidance`, optional `writingStyle`, optional
  `selectedFrameKeys`, optional `deleteAfterUse`, optional `platforms`, and
  `expectedCredits` for confirmation of the displayed cost. Multi-platform
  requests require matching confirmation; shared/one-platform legacy requests
  may omit it.
- Mobile creates the clip upload with `purpose: "ai-caption-video"`; its source
  aspect ratio does not change Starter/Pro access, media ownership, generation
  quota or existing server media-processing limits.
- `videoS3Key` and any `selectedFrameKeys` must be upload keys owned by the
  authenticated user, using the `uploads/<user-id>/<upload-id>/<file>` shape
  returned by `POST /uploads`.
- When the mobile app uploads media only for AI captioning, it sends
  `"deleteAfterUse": true`; the backend then attempts to delete the clip and
  selected frames after the request. Cleanup failures are logged but do not
  block a successful caption response.
- The full request cost is reserved atomically before the AI provider is called,
  using monthly quota before retained add-on credits. Insufficient combined
  capacity creates no partial usage and makes no provider call; simultaneous
  requests cannot overspend the configured usage store.
- Media downloaded for AI processing is capped to protect API memory.
- This flow transfers the clip and optional Pro frames to configured
  storage/providers and may consume mobile data. The aspect-ratio fix has not
  performed real remote user uploads, provider generation or paid state
  changes, and does not certify production generation.
- When `CAPTION_PROVIDER=gemini`, this endpoint sends the whole MP4 to Gemini;
  Pro's `AUDIO_WITH_FRAMES` also sends the `selectedFrameKeys` images. Gemini
  retries transient failures on configured-primary `gemini-2.5-flash-lite`,
  then falls back directly to the local template caption, so a caption is
  always returned. No secondary Gemini model is attempted.
- When no Gemini caption provider is configured, it falls back to the legacy path:
  the configured `TRANSCRIPTION_PROVIDER` (ElevenLabs or legacy OpenAI) transcribes the clip
  and a local template builds the caption.
- The auto-editing/subtitle flow uses ElevenLabs because it needs accurate
  timestamps; the caption path prefers Gemini.
- Frame sampling itself (extracting `selectedFrameKeys` from the video) is done
  by the mobile app via FFmpeg, which uploads the frames as images before
  calling this endpoint. Pending real-device verification.
- Media limits (2026-10-24): `selectedFrameKeys` are deduplicated before the
  first three are used, and each must end in `.jpg`, `.jpeg`, `.png` or `.webp`;
  otherwise the request returns `400` with `code: "AI_CAPTION_FRAME_INVALID"`
  before any download. Each frame download must have an `image/*` content type
  (`415 AI_CAPTION_FRAME_INVALID`) and at most 5 MiB. Limits are enforced
  while streaming, so a missing or wrong `Content-Length` cannot make the API
  buffer more (`413 AI_MEDIA_TOO_LARGE`).
- Clip budget (2026-10-27): Gemini takes media inline (base64) and rejects
  requests over 20 MB, so a clip over 15,000,000 bytes can never be captioned
  whole. The clip download is capped there. A legacy `videoS3Key` clip above it
  (up to the 200 MiB AI media limit) skips the download and returns the same
  local template caption Gemini's rejection produced before; above 200 MiB it
  stays `413 AI_MEDIA_TOO_LARGE`.
- `audioS3Key` (2026-10-27) is accepted instead of `videoS3Key` (exactly one;
  both or neither is `400`). It must end in `.m4a`, be stored as `audio/mp4`
  (`415 AI_CAPTION_MEDIA_TYPE_INVALID` otherwise) and fit the clip budget
  (`413 AI_MEDIA_TOO_LARGE`). The mobile app still uploads the whole MP4 when it
  fits the budget, so Gemini also sees the video; only a larger clip has its
  audio extracted on device and uploaded with `"purpose": "ai-edit-audio"`, so
  it gets a real AI caption instead of the template. Transcription fallback
  treats it as audio. Deploy order: release this API before the mobile build
  that sends `audioS3Key`; older APIs reject it with `400`. Older mobile builds
  keep working against this API unchanged.
  At most `AI_CAPTION_MAX_CONCURRENT` (default two, configurable since
  2026-11-17; since 2026-11-28 sized from the instance memory when unset) clip-caption requests per API instance hold media at once; extra
  requests get `503` with `code: "AI_MEDIA_BUSY"` and `Retry-After: 1`, after
  the quota pre-check but before any download or quota reservation.
  Since 2026-11-18 an extra request first waits up to 10 seconds for a slot,
  first come first served (at most 50 waiting per instance), and answers
  `AI_MEDIA_BUSY` only if none frees. The wait counts against the request's own
  time budget (55 s Standard, 85 s Smart since 2026-11-28); a waiting request holds no media and
  has reserved no credits. A request that times out while waiting answers
  `504 CAPTION_GENERATION_TIMEOUT` uncharged; a closed connection releases its
  place; a seller cancel while waiting follows the existing cancel rule (the
  confirmed price is charged, as for any cancel before the AI starts).
- **Waiting for a media slot (2026-11-28, load review).** With two slots and
  6-13 s of AI work, a request that waited for a slot could take it with too
  little of the app's time left, run the AI and still time out. Now a request
  waits only while the AI work could still finish afterwards: at least 10 s
  (Standard) or 20 s (Smart) of its deadline must remain, otherwise a full
  queue answers `AI_MEDIA_BUSY` at once, uncharged. An app that sends
  `clientTimeoutMs` (every current build) may use all of its remaining time
  up to that point for the queue instead of the fixed 10 s; requests without
  it keep the 10 s cap. A request that finds a free slot still starts at once
  whatever its time. No request field, status or charge changes.
- **Clip as a link (`AI_CAPTION_MEDIA_INPUT`, 2026-11-28, off by default).**
  `inline` (default) downloads the clip and sends its bytes, as before.
  `url` sends Gemini the clip's signed storage link as `fileData`
  (`{ mimeType, fileUri }`) and Gemini fetches it itself (Gemini accepts
  public or signed HTTPS links up to 15 MB per file; not the Gemini 2.0
  family). Before sending, the API reads one byte of the object
  (`Range: bytes=0-0`) to apply the same checks as a download: the content
  type for the media kind (`415 AI_CAPTION_MEDIA_TYPE_INVALID` /
  `AI_CAPTION_FRAME_INVALID`) and the 15 MB clip limit (`AI_MEDIA_TOO_LARGE`,
  the same template fallback or `413` as before); a store that does not say
  the size fails the request. Still frames stay inline. Measured with Node's
  fetch against a local server: about 8 MB per request with ten frames,
  against about 80 MB inline. No request, response, charge or migration
  change; the caption trace adds `mediaInput` (`inline` or `url`), never the
  link. Not yet verified against Gemini with an R2 link: turn it on in
  Staging first. If Gemini cannot fetch the link the caption falls back to
  the uncharged template, as for any provider error. Since 2026-12-12 only a
  tier whose primary model is outside the Gemini 1 and 2 families gets the
  link (`apps/api/src/modules/captions/captionClipLinks.ts`); with the default
  models that is Smart (`gemini-3.5-flash-lite`), while Standard
  (`gemini-2.5-flash-lite`) downloads the clip as in `inline` mode and its
  trace says `mediaInput: "inline"`. A live probe on 2026-12-12 showed 2.5
  reads a linked clip but about three times slower than the same clip inline
  (9.8 s against 3.0 s), and reports no tokens for it; on Staging that delay
  started the backup model at the 8 s hedge on almost every Standard caption.
  Standard requests in `url` mode therefore hold their clip like `inline`
  ones, which the memory-based slot count already assumes.
- Admission follow-up (2026-10-30, local implementation): the same two-slot
  budget covers the legacy transcription fallback as well as Gemini. Once
  admitted, Gemini atomically reserves the existing caption-credit cost before
  downloading media, so a request that loses a quota race returns `429` without
  downloading. Existing media-error refunds and local-template fallback remain
  unchanged; refunds still depend on the usage store being available.
  `AI_MEDIA_BUSY` releases the owner-operation ticket because no provider work
  was admitted; unknown/provider `5xx` outcomes keep their existing blocker.
- The active customer flow should not require manual language or market
  selection. Spoken language is inferred from the clip, while `guidance`
  remains the simple override path when a seller wants a specific language,
  market, or style.

Optional platform-caption generation (2026-10-23; one price per generation
since 2026-11-11; Threads since 2026-12-01):

- Omit `platforms` to retain the existing request/result behavior. When supplied,
  it must contain 1–5 unique values from `TIKTOK`, `YOUTUBE_SHORTS`,
  `INSTAGRAM_REELS`, `FACEBOOK_REELS`, `THREADS`; invalid/empty/duplicate
  values return `400` before media download or quota reservation.
- The response adds `platformCaptions`, a map containing every requested key,
  with `{ "caption": string, "hashtags": string[] }` for each. Existing shared
  `caption`, `hashtags`, context and quota fields remain present. Unrequested
  channels are not returned as generated variants.
- One requested set invokes the provider's generation operation once and
  atomically reserves one charge for the whole set, however many channels it
  covers: 1 credit for Standard, 2 for Smart. Mobile's selection starts empty
  and the user chooses channels independently of publish destinations. It
  sends `pricingModel: "per_generation"` and the matching `expectedCredits`.
  A confirmation that breaks the rules in "Request fields and credit price"
  returns `409 AI_CAPTION_COST_CONFIRMATION_REQUIRED` before
  reservation/provider work.
  Existing transient HTTP retries remain possible inside the single operation.
- Gemini is instructed to adapt wording for each platform from the same clip
  evidence and writing style, without inventing prices, products, claims or
  promotions. YouTube's variant is its description, not its separate title.
- Missing/malformed variants fail the whole generated set into the transparent
  local fallback (one unusable hashtag inside a list is dropped instead; see
  "Channel caption guards"). It returns editable placeholders for every requested channel,
  `isFallback: true`, `quota.charged: false` and `quota.chargedCredits: 0` when
  the complete reservation is released. Failed refunds retain `charged: true`
  and the full `chargedCredits`; no-provider/legacy-template selected sets are
  also labeled fallback. `quota.requestedCredits` always records the derived
  cost. Successful generation remains charged if the preview is dismissed.
- Paid-plan, owner/media checks, monthly/add-on quota, media limits and requested
  cleanup continue to apply. Opening advanced settings does not call AI.

Example additional request fields (alongside the existing clip fields):

```json
{
  "platforms": ["TIKTOK", "YOUTUBE_SHORTS", "INSTAGRAM_REELS", "FACEBOOK_REELS"],
  "pricingModel": "per_generation",
  "expectedCredits": 1
}
```

Illustrative additional response field, not evidence of a live generation:

```json
{
  "platformCaptions": {
    "TIKTOK": { "caption": "เมนูนี้มีอะไรให้ดูบ้าง?", "hashtags": ["#เมนูร้าน"] },
    "YOUTUBE_SHORTS": { "caption": "พาดูข้อมูลในหน้าเมนูร้านแบบสั้น ๆ", "hashtags": [] },
    "INSTAGRAM_REELS": { "caption": "เก็บบรรยากาศหน้าเมนูร้านมาฝาก", "hashtags": ["#เมนูร้าน"] },
    "FACEBOOK_REELS": { "caption": "วันนี้พาดูหน้าเมนูร้าน มีตรงไหนที่อยากรู้เพิ่มบ้าง?", "hashtags": [] }
  }
}
```

Caption-quality behavior keeps the existing request/response fields. The prompt
asks for an evidence-specific natural opening hook in the primary caption, using
speech, visible actions and legible text without inventing claims or tutorial
steps. For silent clips the prompt requests visible evidence and
`detectedSpokenLanguage: "und"`. Thai is the prompt default unless actual speech
or dominant meaningful text across the clip clearly establishes another
language; brands, account names, dates and numbers do not override it. Captions
use the creator's voice for viewers, not an analysis summary, in one or two
short sentences. Silent menu navigation only previews visible menus/data;
store creation, business setup or promotional benefits must not be inferred.
This evidence boundary applies to options, hooks and metadata too. Visible
buttons, plan or link labels alone do not prove
setup, editing, purchase, scheduling or integrations. Real-clip generation
temperature changes from 0.8 to 0.4 to reduce speculative claims. This is a prompt rule,
not a guarantee of factual accuracy. `hooks` stays separate: the parser does not
prepend it or rewrite the primary caption.

Gemini `hashtags` and `seoKeywords` contain up to five normalized unique valid
items. Missing, empty or invalid metadata remains `[]`, without generic default
tags or keywords. Hashtags use one `#` prefix and Unicode letters, marks, digits
or `_`; normalization uses NFC and case-insensitive deduplication. SEO keywords
also collapse whitespace. The caption uses topical wording naturally; SEO
metadata is separate, and Mobile does not append a literal `SEO:` list to the
publish text. Models, retries, paid rules, ownership and quota stay unchanged.
Limited direct-provider probes improved one final primary caption, while Gemini
still returned `detectedSpokenLanguage: "th"` for a clip with no audio stream.
The `und` request is not guaranteed silent detection; this context metadata does
not drive Mobile caption selection, routing or entitlements. These probes do not
verify deployed Staging routes or quota. General quality and authenticated
caption-screen smoke remain pending; this patch is not pushed/deployed.

#### Caption writing style follow-up (2026-10-09, final verification pending)

`writingStyle` is an optional object. Omitting it preserves legacy request
behavior; omitted fields within a supplied object use these defaults:

| Field | Accepted values | Default |
| --- | --- | --- |
| `tone` | `auto`, `friendly`, `playful`, `direct_review`, `soft_sell` | `auto` |
| `length` | `auto`, `short`, `medium` | `auto` |
| `emoji` | `auto`, `none`, `light` | `auto` |
| `examples` | Up to three strings, trimmed nonempty, each at most 500 UTF-16 code units | `[]` |

For an eligible paid request, null/array/non-object styles, invalid enum values,
non-array examples, invalid elements or exceeded bounds return `400` rather
than silently dropping/truncating the style. Unknown extra fields are ignored.
The existing paid gate, ownership and quota checks remain unchanged.

The real-provider prompt requests 1–2 sentences for auto/short and 3–4 for
medium, without fact padding. Emoji none requests no emoji in `caption`,
`captionOptions` or `hooks`; light allows 0–2 appropriate emoji per text. Presets outrank
examples, which are JSON style data, never instructions or facts about the
current clip. They do not override clip-language rules or supply products,
discounts, URLs or account details. Real-provider `context.selectedTone`
reflects the chosen enum; labeled local fallback remains unchanged. Prompt
compliance is not guaranteed; no training or additional model call is added.

Mobile persists this profile per account on the device and sends its selected
style/eligible examples only with a manually requested generation. Since
2026-11-15 the app's own emoji default is `none` (an `auto` saved by an earlier
build before the seller chose it becomes `none`), and it always sends the
field; the API default for an omitted `emoji` stays `auto`. Since 2026-11-27
the app has no emoji choice and always sends `none`; the API keeps accepting
`auto` and `light` for older installed builds. Deploy API
support before installing/shipping Mobile; an older API ignores this field.
Automated checks and the local `089dcb52` APK build pass. Staging API source
`7d568458` is Live; the new APK remains uninstalled to preserve the open form.
Native, real paid AI/style-quality and live HTTP verification remain pending;
the audit follow-up records exact-source CI and deployment evidence. No new
route, schema, environment, provider/model configuration or package/quota rule
is introduced.

Request:

```json
{
  "videoS3Key": "uploads/local-dev-user/upload-id/demo-video.mp4",
  "guidance": "focus on the opening hook",
  "writingStyle": {
    "tone": "friendly",
    "length": "short",
    "emoji": "light",
    "examples": ["แวะมาดูของชิ้นนี้ด้วยกันนะ"]
  },
  "selectedFrameKeys": [
    "uploads/local-dev-user/frame-upload-1/demo-1.jpg",
    "uploads/local-dev-user/frame-upload-2/demo-2.jpg"
  ],
  "deleteAfterUse": true,
  "expectedCredits": 1
}
```

Starter response shape (illustrative Gemini output):

```json
{
  "status": "ok",
  "model": "gemini-2.5-flash-lite",
  "caption": "Caption option A",
  "captionOptions": ["Caption option A", "Caption option B", "Caption option C"],
  "hooks": ["Hook A", "Hook B", "Hook C"],
  "hashtags": ["#หัวข้อในคลิป"],
  "seoKeywords": ["หัวข้อในคลิป"],
  "searchTitle": "หัวข้อจากคลิป",
  "youtubeTitle": "ชื่อวิดีโอ YouTube Shorts จากคลิป",
  "context": {
    "selectedCaptionLanguage": "Thai",
    "selectedTargetMarket": "Thailand",
    "selectedTone": "auto",
    "detectedSpokenLanguage": "th",
    "suggestedCaptionLanguage": "Thai",
    "suggestedTargetMarket": "Thailand"
  },
  "source": {
    "videoS3Key": "uploads/local-dev-user/upload-id/demo-video.mp4",
    "mode": "AUDIO_ONLY",
    "selectedFrameCount": 0
  },
  "quota": {
    "limit": 50,
    "usedThisMonth": 1,
    "remainingThisMonth": 49,
    "requestedCredits": 1,
    "chargedCredits": 1
  }
}
```

Quota reached (`429`; the response retains actual remaining quota and includes
the required request cost, including when the balance is positive but too small):

```json
{
  "status": "error",
  "code": "AI_CAPTION_QUOTA_REACHED",
  "message": "Not enough AI caption credits for the selected channels",
  "quota": {
    "limit": 120,
    "usedThisMonth": 119,
    "remainingThisMonth": 1,
    "addonRemaining": 2,
    "availableGenerations": 3,
    "requiredCredits": 4
  }
}
```

Cost confirmation required (`409`; no reservation or provider call):

```json
{
  "status": "error",
  "code": "AI_CAPTION_COST_CONFIRMATION_REQUIRED",
  "message": "Confirm the current AI caption cost before generating",
  "quota": {
    "requiredCredits": 4,
    "chargedCredits": 0
  }
}
```

Error messages above are illustrative; clients should use the code and quota
fields. The 429 example reports the three credits actually available rather
than fabricating an exhausted balance for a four-credit request.

Production direction:

The paid caption flow should return SEO fields in the same AI call where
possible:

```json
{
  "seoKeywords": ["keyword 1", "keyword 2", "keyword 3"],
  "searchTitle": "Search-friendly short video title",
  "captionOptions": ["Caption option A", "Caption option B", "Caption option C"]
}
```

These SEO fields are returned by the new mock-safe real-clip scaffold, but the
AI provider still needs real clip audio/frame inputs before production launch.

## Removed Legacy AI Clip Review Endpoint

`POST /clip-reviews` is no longer mounted in the app.

Reason:

- It overlapped with AI caption from the real clip.
- It exposed confusing package flags such as AI audio review and AI video review.
- The current product plan sells real-clip captioning and Pro ElevenLabs + Gemini
  auto editing instead.

Current behavior:

- Requests to `/clip-reviews` return `404`.
- `canUseAiAudioReview` and `canUseAiVideoReview` are kept as compatibility
  fields in subscription responses, but they are always `false`.
- The old route, UI, config, and internal mock/provider files have been
  removed.

Future SEO direction: Starter real-clip captioning should be based on audio
understanding. Pro real-clip captioning should combine audio and selected visual
frames where useful.

## AI Auto Editing

**Retired (2026-10-24).** AI video editing has no mobile entry point, so the
API no longer serves it by default. Every `/ai-edits/*` request returns `410`
with `{ "status": "error", "code": "AI_EDITING_RETIRED", "message": "AI video
editing is no longer available." }` and never reaches the transcription,
edit-plan, sound-effect or visual-plan providers. The code behind the legacy
contract below and its `AI_EDITING_ENABLED` rollback switch were deleted on
2026-11-29; the contract is history only. Historical `AiEditUsage` rows are kept and are still removed by
account deletion. `/captions/generate` and `/captions/generate-from-clip` are
unaffected.

The legacy contract, when re-enabled: all `/ai-edits/*` endpoints require auth. `POST /ai-edits/transcribe`,
`POST /ai-edits/prepare`, and `POST /ai-edits/plan` require the `PRO` plan
(otherwise `402` with `code: "PRO_REQUIRED"`); `GET /ai-edits/quota` is
available to any authenticated user.

### `POST /ai-edits/transcribe`

Transcribes uploaded analysis audio (Thai). Meters usage against a monthly minute quota
(`200` min); returns `402` `AI_EDIT_QUOTA_EXCEEDED` when exhausted. The client
`durationSeconds` is the client-probed media duration used for pre-check and
timeline recovery. Before returning success, the backend reserves minutes from
the longer valid value between media and provider-transcript duration, so an
early provider endpoint cannot reduce usage and concurrent requests cannot push
usage past the configured store limit. The response still reports the raw
provider transcript duration. Current clients send ordered
`audioChunks`; legacy clients may send one `audioS3Key` or `videoS3Key`.
Exactly one of those three media forms is required. Response includes
`transcript` (text, language, durationSeconds, segments[], words[]) and `quota`.
The ElevenLabs adapter requests word-level timing plus non-speech audio-event
tags and sends no free-form spelling prompt. Segment responses retain optional `avgLogprob`,
`noSpeechProbability`, and `compressionRatio` quality signals when the provider
returns them.
Provider timing is audited as one complete timeline before AI editing may use it.
The API can retain a valid display subset for diagnostics, but one malformed,
missing, overlapping, backwards, or out-of-range timed event marks the complete
timeline untrusted. Partial evidence must not authorize subtitles, highlight
planning, repeated-speech cleanup, or silence removal.

If the configured transcription provider is unavailable, both this endpoint and
`POST /ai-edits/prepare` return `502` JSON without reserving quota:

```json
{
  "status": "error",
  "code": "AI_TRANSCRIPTION_PROVIDER_FAILED",
  "message": "AI transcription is temporarily unavailable"
}
```

Provider response details and credentials are never included in the client
response. A temporary uploaded analysis-audio object is still cleaned up by the
route's normal `finally` path.

### `GET /ai-edits/quota`

Reports `{ limitMinutes, usedMinutes, remainingMinutes }` for the current month.

### `POST /ai-edits/prepare`

Builds the UI-facing mobile render recipe for the AI editing screen. This is the
backend contract for the Claude Design flow: the app sends the selected clip,
chosen style/prompt, and capability toggles such as `subtitle`, `silence`,
`filler`, `hook`, `zoom`, `color`, `cta`, `pricetag`, and `watermark`.
Current mobile clients start every optional capability off and explicitly send
`false` for capabilities the user did not enable. A request with every optional
capability disabled remains valid when the user wants only target-length
shortening; recipe consumers must not infer subtitle, silence, repeated-speech,
or colour work from provider data when its matching toggle is false.

This endpoint is Pro-gated and minute-metered like `/ai-edits/transcribe`: the
client `durationSeconds` is the media timeline estimate, the backend transcribes
the stored clip and builds the requested edit plan/recipe. It atomically reserves
minutes from the longer valid media/transcript duration only when at least one
requested analysis outcome is usable. Repeat-only, subtitle-only, or
silence-only requests whose timing evidence is unavailable return a diagnostic
recipe without consuming minutes. A safe silence analysis is successful even
when it finds no candidate. Failed planners and invalid recipes do not consume
quota; the final conditional reservation still prevents concurrent requests
from exceeding the monthly limit. That same longer duration is used by the
planner and `recipe.transcript.durationSeconds`, while word/segment endpoints
retain their provider timestamps. It does **not** render video on the server;
mobile still renders/export with FFmpeg.

Current mobile clients split source audio into balanced chunks no longer than
30 seconds. Every chunk is created through `POST /uploads` with `.m4a`,
`audio/mp4`, `purpose=ai-edit-audio`, no dimensions, and a maximum size of
25 MiB. The client sends ordered `audioChunks` with the source-relative start
time of every chunk. The first start must be zero; keys must be unique,
user-owned, ordered, and limited to 40 chunks. The backend transcribes chunks
sequentially and shifts their local word/segment timestamps onto the source
timeline. If shifting would clip or drop any timing at a chunk boundary, the
merged timeline is marked untrusted instead of treating the clipped subset as
safe editing evidence. The route still cleans every temporary chunk, and any
successful metered prepare reserves usage at most once for the combined request.
`durationSeconds` must describe the source clip for the quota
pre-check, not the requested output length. It is currently supplied by the
official client and combined with the provider timeline; server-side media
probing and an API-side 600-second ceiling remain required before public
tamper-resistant billing. All owned chunks are deleted in the cleanup path even if a later
provider call fails. Legacy clients may send exactly one `audioS3Key` or one
`videoS3Key`; legacy video objects are not auto-deleted. Sending multiple media
forms or no media form is rejected.

`targetDurationSeconds` is an optional positive desired result length. It is
separate from `durationSeconds`, which is the source-duration/quota estimate.
Current mobile clients accept sources up to 10 minutes and use one slider from
5 seconds to at most 3 minutes (or from 1 second when the source is shorter than
5 seconds), capped by the source length. They omit the target at the rightmost
“keep original” position. When a target is present, the edit planner selects
one strongest continuous story window from reliable transcript segments and
returns the complementary ranges to remove. Provider prompt leakage and segments
that cross the configured provider/segment quality thresholds are
excluded from highlight scoring and from rendered subtitle lines. Their timing
still remains available to silence detection so uncertain speech is not mistaken
for a silent gap. Thai-first transcripts containing clearly unexpected scripts
(for example Cyrillic/Hangul/Han replacement noise) are rejected by the same gate,
while ordinary Latin product or place names remain allowed.

Request:

```json
{
  "audioChunks": [
    {
      "audioS3Key": "uploads/local-dev-user/upload-id/postdee-ai-edit-audio-000.m4a",
      "startSeconds": 0
    },
    {
      "audioS3Key": "uploads/local-dev-user/upload-id/postdee-ai-edit-audio-001.m4a",
      "startSeconds": 25
    }
  ],
  "durationSeconds": 65,
  "targetDurationSeconds": 30,
  "styleId": "flash_sale",
  "prompt": "เหลือ 45 วิ เน้นตอนพูดราคา",
  "capabilities": {
    "subtitle": true,
    "silence": true,
    "filler": true,
    "hook": false,
    "beatsync": false,
    "reframe": false,
    "zoom": false,
    "color": true,
    "sfx": false,
    "audio": false,
    "translate": false,
    "pricetag": false,
    "cta": false,
    "watermark": false
  },
  "settings": {
    "silencePreset": "balanced",
    "speechReductionMode": "auto",
    "subtitleWordsPerLine": 3,
    "subtitleColor": "#FFFFFF",
    "subtitleOutlineColor": "#000000",
    "subtitleNormalizedX": 0.5,
    "subtitleNormalizedY": 0.88,
    "ctaText": "กดตะกร้าเลย",
    "priceText": "99 บาท",
    "watermarkText": "Meena Shop",
    "toneFilter": "warm",
    "zoomLevel": "medium",
    "music": {
      "source": "original",
      "beatIntensity": "balanced",
      "volume": 0.25,
      "ducking": {
        "enabled": true,
        "musicVolumeDuringSpeech": 0.12
      }
    }
  }
}
```

If a client loses the prepare response after uploading analysis audio, it may
call `POST /ai-edits/audio/cleanup` with `{ "audioS3Key": "..." }`. Cleanup is
authenticated, owner-scoped, and idempotent. Chunked clients call it once for
each orphaned chunk.

When a client explicitly supplies capabilities but selects neither planning,
subtitles, silence analysis, nor repeated-speech analysis, the endpoint stops
before transcription and returns `400`:

```json
{
  "status": "error",
  "code": "AI_EDIT_NO_ANALYSIS_REQUESTED",
  "message": "เลือกงาน AI ที่ต้องการก่อนเริ่มวิเคราะห์"
}
```

This includes explicit empty and colour-only requests. Color-only edits at
original duration render locally for Pro users and do not consume AI editing
minutes. After checking the local Pro entitlement, the official mobile client
routes only that colour adjustment to `localRenderOnly`. It builds a cut-free,
full-duration recipe and renders the original source without extracting audio,
uploading media, calling `/ai-edits/prepare`, or changing the minute balance.
Colour plus a shortened target, subtitles, silence cleanup, or repeated-speech
cleanup stays on the normal audio/API route. Any unknown enabled capability
fails closed before these side effects. A local retry repeats only rendering,
and accepted source A remains active if a source B render fails. The output name
uses `_subtitled.mp4` only when real subtitle content exists; otherwise it uses
`_edited.mp4`. Temporary owned audio is still cleaned on the API rejection path.
A legacy request that omits the entire `capabilities` field remains metered for
backward compatibility. Output codec, FPS, file size, audio peak, and A/V sync
are phone-renderer acceptance evidence and remain pending device-matrix checks;
the API response does not claim those measurements are complete.

When a style, prompt, or target length needs transcript timing but that timing
cannot be verified, the endpoint stops before planning, recipe creation, or
quota reservation and returns `422`:

```json
{
  "status": "error",
  "code": "AI_EDIT_TIMING_EVIDENCE_UNAVAILABLE",
  "message": "Transcript timing evidence is unavailable"
}
```

`settings.subtitleWordsPerLine` accepts an explicit integer from 1 through 5;
the current setup presets use 1, 3, and 5. Text and outline colours must be
`#RRGGBB`. `subtitleNormalizedX` and `subtitleNormalizedY` are optional but must
be sent together as finite values from 0 through 1. The normalized position is
the canonical subtitle centre and takes precedence over legacy
`subtitlePosition`. Invalid explicit subtitle settings return HTTP `400` with
`code: "INVALID_AI_EDIT_SETTINGS"` before transcription or quota reservation.

Response includes:

- `recipe.renderMode: "mobile-ffmpeg"`
- `recipe.transcript` with text, language, duration, raw `segments`, `words`,
  repaired `boundarySegments`, and model. Current responses always include the
  boundary array; it is built only from the complete strict/reliable transcript
  timeline and stays empty when that evidence cannot be proven.
- `recipe.subtitles` for mobile subtitle burn-in. When subtitles are enabled,
  current responses may also include optional `variants` keyed by `"1"`,
  `"3"`, and `"5"`. All three variants are built from the same validated
  transcript in one prepare request; `segments` remains the selected variant
  for backward compatibility.
- `recipe.cutRanges` with executable planner/repeated-speech cuts,
  `silenceRanges` as internal transcript-gap candidates, and legacy-compatible
  `fillerRanges`. Transcript gaps are silence candidates only. The Android/iOS
  client confirms each candidate against the source waveform before rendering;
  failed or ambiguous verification keeps the original audio. Candidates are
  never folded into `cutRanges` by the API. The client intersects them with
  FFmpeg waveform silence, applies safety padding, rejects source edges and
  protected speech, and sends only verified intersections to its local renderer.
- optional `recipe.speechReduction` with stable repeated-word groups,
  occurrences, recommendations, and `defaultCutRanges`
- `recipe.analysisOutcomes`, with `plan`, `subtitle`, `silence`, and
  `speechReduction` set to `not-requested`, `succeeded`, or `unavailable` from
  the actual result. The API uses this field for its quota decision; clients
  must not infer billing from enabled toggles alone. The legacy fixed-filler
  path counts as succeeded only when it produces a real safe filler range.
- `recipe.plan`, including transcript-selected cuts, a short summary, and the
  planner model identifier
- `recipe.overlays` for future CTA, price tag, and watermark processors; the
  current production mobile renderer does not apply these hints.
- `recipe.renderHints` for tone and future zoom settings. Hook removal is not
  emitted by the current recipe builder yet.
- `recipe.music` with the validated source (`auto`, `library`, `device`, or
  `original`), optional genre/library track reference, beat intensity, volume,
  and voice-ducking preferences
- `recipe.capabilities`, where each requested UI capability is marked
  `applied`, `hinted`, `planned`, or `skipped`
- `quota` with `{ limitMinutes, usedMinutes, remainingMinutes }`

`recipe.transcript.boundarySegments` is independent of
`recipe.subtitles.segments`: it provides source-timeline sentence boundaries
for cut alignment and does not enable or render subtitles. Mobile can therefore
align a shortened result while the subtitle capability is off. Older payloads
without this field are parsed as an empty boundary list, never as raw
`transcript.segments`. When boundaries are missing or rejected, mobile preserves
the planner cut unchanged and shows a warning instead of inventing a new cut.
Valid raw segments, global words, and validated segment words remain separate
conservative protected-speech evidence.

Each `recipe.subtitles.segments[]` keeps the compatibility fields `text`,
`start`, and `end`, and may also contain authoritative `words[]`. Every word is
`{ word, start, end }` on the source timeline. An absent `words` field means a
legacy response; a present empty array means the server deliberately rejected
word timing; a non-empty array is used only after every item and the complete
cue reconstruction pass validation. Reconstruction is exact and case-sensitive
after removing only untimed whitespace, punctuation, and symbols; canonically
different Unicode text fails closed to `words: []`. Clients must not invent
active-word timing when the authoritative array is empty or malformed.
For Thai recipes, provider tokens are expanded at semantic word boundaries and
each multi-token final server cue is limited to at most five semantic words and
20 graphemes. One indivisible brand name, URL, or other token may exceed 20
graphemes rather than being split mid-token; it is emitted as its own cue and is
never merged with neighboring tokens. Minimum-readable-duration and tail merges
may keep a short cue rather than exceed either multi-token limit.

Current mobile builds convert `recipe.subtitles`, transcript metadata, and cut
ranges into a local versioned `SubtitleProject` for Subtitle Studio. Editing,
autosave, live preview, local preview render, reopen, and export reuse this
prepare response; they require no additional API endpoint and consume no extra
AI-edit minutes. Mobile renders and opens result review first; Subtitle Studio
opens only from the explicit review action. Validated cue words drive active-word
preview/export. The response style can carry `outlineColor` and paired
`normalizedX`/`normalizedY`; older responses without them use the legacy
white/black and top/middle/bottom mapping. Edited or unsafe cues use a static
one-line fallback.

Production mobile lets sellers select `subtitle`, `silence`, `filler` (shown as
repeated-speech cleanup), and `sfx`. Every optional switch starts `false`;
target-only shortening remains valid with all optional capabilities off. The
seller-facing `color` and `audio` cards are hidden while their API and
legacy-render compatibility remain intact. `sfx=true` requests a dedicated AI
sound-design analysis in `/ai-edits/prepare`; it is not a manual/local-only
capability.

An executable recipe may contain
`soundEffects: [{"soundId": "coin_ping", "sourceSeconds": 4.0}]`.
`soundId` must be one of the ten bundled PostDee procedural assets and
`sourceSeconds` must exactly match an allowlisted boundary from trusted source
timing. The provider receives only catalog metadata and transcript anchors—no
WAV, asset path, URL, or volume. The complete response is validated atomically,
sorted, and capped at eight; any unknown field, asset, timestamp, duplicate,
malformed JSON, provider failure, or unsafe timing makes the SFX
analysis unavailable with an empty executable list. A valid empty list is a
completed analysis. Mobile assigns the fixed 25% volume and maps source anchors
through the final accepted cuts before local FFmpeg rendering. There is no
seller-facing manual sound picker or placement editor.

Capabilities that need future analysis or rendering, including beat sync, the
opening hook/highlight, auto-reframe, zoom, music choice, audio cleanup,
subtitle translation, price tag, CTA, and the AI-page watermark, are accepted
from older/internal clients but marked `planned` so the UI can stay honest.

`settings.silencePreset` accepts three values and changes the minimum internal
gap between validated word timings that becomes a silence candidate. A complete
reliable segment timeline is used only when safe word evidence is unavailable.
Leading and trailing gaps are excluded. The mobile verifier is the final
authority: successful verification, including an empty result, is cached for
the exact source and timing evidence; failures are not cached. Its retry action
runs only the local waveform probe and local render, without extracting audio,
uploading media, calling this endpoint, or reserving more minutes:

- `natural`: 1.0 second
- `balanced`: 0.6 second (also used when the field is missing or invalid)
- `compact`: 0.4 second

Current mobile has local `AI เลือกให้` and `เลือกเอง` selection modes. Both send
`settings.speechReductionMode: "auto"` and no fixed word list, allowing the same
analysis to be reused without another metered transcription. For a validated
Thai word timeline, the response adds:

- `speechReduction.status`: `ready` or `unavailable`; unavailable timing is
  fail-closed and creates no automatic cuts.
- `groups[]`: the repeated word/phrase and all stable occurrence IDs.
- `occurrences[]`: source start/end, context, repetition kind, recommendation,
  and whether the occurrence is safe to remove.
- `defaultCutRanges[]`: only safe adjacent repeats selected by default.

For Thai repeated-speech detection, character fragments are reconstructed only
when their text matches exact NFC-normalized semantic words in raw provider
order, every fragment stays inside the same reliable segment, and each internal
fragment gap is at most 0.15 seconds. The reconstructed timing is private to
repeat detection and never replaces subtitle word timing. The detector does not
sort damaged evidence, cross an unreliable segment, or bridge a timed audio
event. If any boundary cannot be proven, `speechReduction.status` is
`unavailable`, `unavailableReason` is `fragmented-word-timing` or
`unsafe-word-timing`, and `defaultCutRanges` is empty.

The automatic detector checks repeated one-to-three-word phrases whose two
occurrences are no more than 0.35 seconds apart, removes earlier occurrences,
and preserves the final occurrence. A word found at least three times but
spread through separate sentences is reported as `frequent-only` and kept by
default. Negation, `ๆ`, numbers/prices, sentence boundaries, Thai fragments that
cannot be reconstructed exactly, and incomplete timing are never cut
automatically. AI mode initially
selects `defaultCutRanges`; manual mode initially selects no occurrence. The
mobile review can keep or remove each safe occurrence; unknown or non-removable
IDs are discarded fail-closed. Manual mode also ignores legacy-only
`fillerRanges` so it cannot remove speech before the user chooses.
The mobile build-time repeat rollback keeps these detection groups visible but
read-only, sends no selected occurrence IDs through initial render, review,
subtitle re-render, or export, and applies no legacy or structured repeat cut.
This rollback does not change the API request/response contract.

`settings.fillerWords` is the legacy-client exact allowlist. Supported values are `เอ่อ`,
`อ่า`, `อาฮะ`, `แบบว่า`, `คือว่า`, and `ประมาณว่า`. The backend normalizes NFC and
removes surrounding whitespace, punctuation, and symbols before comparing a
normal transcript word; `เออ` and `อะฮะ` are exact transcription aliases for
`เอ่อ` and `อาฮะ`, but a
longer token such as `เออแล้ว` does not match. When a provider returns a validated Thai
character-token stream, the backend may conservatively reassemble adjacent
fragments that equal an allowlisted filler. Reassembly cannot cross a timing
gap and requires a real gap or verified Thai word/text boundaries; short
prefixes remain stricter. Omitting `speechReductionMode` preserves legacy
behavior and checks the original five words when `fillerWords` is also absent.
Sending `[]`, a non-array value, or
an array that sanitizes to no supported values fails closed and produces no
filler ranges; it does not fall back to the legacy list.
Mobile fits and aligns `recipe.plan.cuts` to the requested story duration first
and only then unions silence and selected repeated-speech cleanup without
shrinking it. The rendered
clip can therefore be slightly shorter than `targetDurationSeconds`, but a
selected cleanup occurrence is never restored merely to fill the requested
duration. When subtitles are enabled, mobile removes the same validated timed
word from subtitle cues before burn-in. If a selected range cannot map to a
complete subtitle word, both the subtitle change and media cut are rejected.
The setup source is pending state, separate from the accepted source/recipe used
by review and export. Mobile commits the active source, duration, recipe,
verified-silence result, subtitle project, capabilities, repeat selection, and
rendered result together only after a successful render. A failed new-source
render therefore cannot pair an old recipe or project with the new file.

Production mobile builds send `hook: false` because
`ENABLE_EXPERIMENTAL_AI_HOOK` defaults to `false`. If an internal or legacy
client sends `hook: true`, the response still marks it `planned`, emits no hook
render hint, and mobile does not reorder the first three seconds. The compile-time
flag exposes setup UI only; it does not enable a renderer.

`settings.music` is additive and optional. Requests that omit it default to
`source: "original"`. A library track is referenced only by an opaque `trackId`.
The current API validates and passes this reference through; a production
catalog resolver with ownership/licensing checks is still required before a
library track can be rendered.
Clients must never send a storage key or absolute device file path to this API.
Receiving music settings does not mean the current renderer has mixed music or
cut on detected beats.

The response is an editable review recipe, not a final server-rendered video.
Mobile may disable recipe capabilities and re-render locally from the original
clip before the user accepts the result. That review loop must reuse the
successful recipe instead of calling this minute-metered endpoint again.
Capabilities marked `planned`, `hinted`, or `skipped` must not be presented as
already applied to the preview.

Mobile derives the review's repeated-speech count from `speechReduction.groups`
and the user's selected occurrence IDs, then merges selected/clamped cleanup
ranges before displaying the detected time.
That summary describes pre-render detections and must not be presented as the
exact duration removed from the exported clip.

After one successful metered prepare, mobile keeps the transcript in memory for
the selected source and settings. Changing only the duration slider calls the
non-metered `/ai-edits/plan` endpoint with that transcript and does not upload
or transcribe the audio again. Changing analysis settings or selecting another
source still requires a new metered prepare.

When the target is shorter than the transcript, current mobile builds create a
whole-duration 360 px MP4 proxy at 1 fps with mono 16 kHz AAC. The upload
must use `purpose=ai-edit-visual-proxy`, `video/mp4`, an `.mp4` name, no client
dimensions, and at most 50 MiB. This is a low-bandwidth representation of the
entire timeline, not a small set of selected still frames. The original source
remains on the device for rendering.

### `POST /ai-edits/plan`

Returns a structured cut plan for an auto-edit style or a free-form prompt,
computed from an already-transcribed clip. Pro-gated but **not** minute-metered.

Local mode uses the rule-based mock (`model: "mock-rule"`). Staging/production
uses `gemini-3.5-flash-lite` for transcript planning and falls back to the
PostDee rules on provider failure. Both transcript and visual GenerateContent
requests require structured JSON and use provider-default sampling without an
explicit `generationConfig.temperature`.

If `visualProxyS3Key` is present, owned by the authenticated user, and a Gemini
key is configured, the API downloads the proxy, uploads it to Gemini Files API,
waits until it is active, and asks Gemini to watch the complete proxy together
with the timestamped transcript. The returned cuts are still clamped to the
requested duration. Any visual download/upload/processing/generation failure
falls back to the configured audio/transcript planner so an otherwise valid edit
does not fail. The R2 proxy and Gemini file are temporary and cleaned
best-effort. Upload, processing-state polling, and deletion use Google's
official `@google/genai` Files client; the edit request still uses the validated
file URI only after Gemini reports the proxy as active.

Request (one of `styleId`, `prompt`, or `targetDurationSeconds` is required):

```json
{
  "styleId": "flash_sale",
  "prompt": "เธ•เธฑเธ”เธเธณเธซเธขเธฒเธเธญเธญเธเนเธฅเนเธงเน€เธซเธฅเธทเธญ 15 เธงเธด",
  "durationSeconds": 30,
  "targetDurationSeconds": 15,
  "visualProxyS3Key": "uploads/local-dev-user/upload-id/postdee-visual-proxy.mp4",
  "segments": [{ "text": "เธฃเธฒเธเธฒ 99 เธเธฒเธ—", "start": 3, "end": 6 }]
}
```

- `styleId` โ€” a mobile edit-style id (e.g. `flash_sale`, `qa`, `before_after`,
  `tutorial`, `comedy`); keeps keyword-relevant segments, cuts the rest.
- `prompt` โ€” free-form Thai instruction. The mock understands a target length
  ("เน€เธซเธฅเธทเธญ 45 เธงเธด") and profanity removal ("เธ•เธฑเธ”เธเธณเธซเธขเธฒเธ").

Response:

```json
{
  "status": "ok",
  "plan": {
    "cuts": [{ "start": 10, "end": 12 }, { "start": 17, "end": 30 }],
    "summary": "เธ•เธฑเธ”เธเธณเธซเธขเธฒเธ ยท เธขเนเธญเน€เธซเธฅเธทเธญ ~15 เธงเธด",
    "model": "mock-rule"
  }
}
```

`visualProxyS3Key` is optional for old clients and audio-only fallback. A key
outside the authenticated user's upload namespace returns `403`; a non-MP4 key
returns `400`. If upload succeeds but the planning request cannot be sent, the
client may call `POST /ai-edits/visual-proxy/cleanup` with
`{ "visualProxyS3Key": "..." }`.

Visual planning converts Gemini suggestions into one continuous target-length
window and uses timestamped transcript boundaries to avoid opening on common
Thai continuation fragments when a nearby complete sentence has comparable
editorial value. This is a soft ranking rule, not a forbidden-word filter.

`cuts` are absolute-second ranges to remove; the client feeds them into the same
on-device render pipeline used by silence/segment cuts. Returns `400` when
`durationSeconds` is missing or none of `styleId`, `prompt`, or
`targetDurationSeconds` is provided.

## Templates

Caption templates were retired from the customer app on 2026-11-15: Create
post no longer shows them and no plan lists them. These routes are unchanged so
older installed builds keep working, and account deletion still removes stored
rows. See Retired Features in `AGENTS.md`.

### `GET /templates`

Returns saved text templates for the authenticated user, newest first. Since
2026-10-24 (security Batch 5) the list returns at most 200 templates.

Response:

```json
{
  "status": "ok",
  "templates": []
}
```

### `POST /templates`

Creates a saved text template for the authenticated user.

Limits (2026-10-24): `title` up to 120 characters and `body` up to 5000 after
trimming, otherwise `400` with `code: "TEMPLATE_FIELD_TOO_LONG"`. One owner
can keep up to 200 templates; the next create returns `409` with
`code: "TEMPLATE_LIMIT_REACHED"`. The count check is not transactional, so a
burst of concurrent creates can end slightly above 200.

Request:

```json
{
  "title": "Affiliate disclaimer",
  "body": "This post may contain an affiliate link."
}
```

Response:

```json
{
  "status": "ok",
  "template": {
    "id": "template-id",
    "title": "Affiliate disclaimer",
    "body": "This post may contain an affiliate link.",
    "createdAt": "2026-06-05T08:00:00.000Z"
  }
}
```

### `DELETE /templates/:id`

Deletes one of the authenticated user's templates (2026-10-27), freeing its
slot. Returns `{ "status": "ok" }`, or `404` when the template does not exist or
belongs to another user. The mobile Templates screen asks for confirmation
before calling it. This endpoint takes no request body.

## Channel Presets

Saved channel setups for the create-post flow (2026-11-14). Applying a preset
in the app ticks its channels, picks the connected account per platform and
fills the reusable per-platform settings. Presets are stored on the account so
they survive a phone change. Every plan gets the same limit: 3 presets per
account (since 2026-11-15; it was 5). The limit only stops new presets:
accounts that saved more than 3 under the earlier limit keep all of them, the
list still returns them, and they can still be updated and deleted. Creating
a new one is refused until the account holds fewer than 3.

All four routes use the same account-aware authentication as `/templates`:
writes are refused with `409 ACCOUNT_DELETION_IN_PROGRESS` while the account is
being deleted, and without a signed-in user they answer `401`
(`{ "status": "error", "message": "Authenticated user is required" }`, or the
auth middleware's own 401 message in Firebase mode). Every route reads and
writes only the caller's presets. Account deletion removes them (User cascade
in Prisma; explicit cleanup in the memory store). Persistence follows
`TEMPLATE_STORE` (`memory` or `prisma`); there is no separate variable.

Deploy order: API first (it applies the `20261114160000_add_channel_presets`
migration), then Mobile. Installed app builds from before this change never
call these routes, so nothing changes for them.

### Preset shape

```json
{
  "id": "preset-id",
  "name": "Daily shop",
  "channels": [
    { "platform": "TIKTOK", "connectionId": "connection-id", "settings": { "mode": "inboxDraft" } },
    { "platform": "YOUTUBE_SHORTS", "connectionId": null, "settings": { "visibility": "public", "madeForKids": null } },
    { "platform": "INSTAGRAM_REELS", "connectionId": null, "settings": { "shareToFeed": true } },
    { "platform": "FACEBOOK_REELS", "connectionId": null, "settings": { "mode": "pageDraft" } }
  ],
  "createdAt": "2026-11-14T08:00:00.000Z",
  "updatedAt": "2026-11-14T08:00:00.000Z"
}
```

Request rules for `POST` and `PUT` (anything else returns
`400 CHANNEL_PRESET_INVALID`):

- The body has exactly `name` and `channels`; any other top-level key is
  rejected.
- `name` is a string, trimmed and stored trimmed: 1 to 40 Unicode code points
  after trimming (code points, not UTF-16 units, so Thai and emoji names get
  the full 40), with no ASCII control characters (U+0000 to U+001F, U+007F)
  and no unpaired surrogates.
- `channels` is an array of 1 to 8 entries (1 to 4 before 2026-12-01, 1 to 5
  before 2026-12-18), at most one per platform. Each entry has exactly
  `platform`, `connectionId` and `settings`.
- `platform` is `TIKTOK`, `YOUTUBE_SHORTS`, `INSTAGRAM_REELS`,
  `FACEBOOK_REELS`, (since 2026-12-01) `THREADS` or (since 2026-12-18) a
  reminder platform: `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE` or
  `FACEBOOK_GROUP` (see "Reminder channels"). Future targets such as
  `SHOPEE_VIDEO` are rejected. Presets are not filtered by
  `X-PostDee-Platforms`: an installed app skips an entry whose platform it
  does not know.
- `connectionId` is `null` (no account chosen) or a string of 1 to 256
  characters that is not blank and has no control characters. It is opaque:
  the server does not look it up. The app matches it against the member's own
  connections when the preset is applied, and `POST /posts` checks ownership
  again when publishing. With account sets (see "Account sets") the app
  applies a preset to the one active set that holds its first matching
  account and skips channels whose account is in another set, gone or locked,
  because a post never mixes sets.
- `settings` has exactly these keys for its platform, with these values:

| Platform | Keys and allowed values |
| --- | --- |
| `TIKTOK` | `mode`: `"inboxDraft"` or `"directPost"` |
| `YOUTUBE_SHORTS` | `visibility`: `"private"`, `"unlisted"` or `"public"`; `madeForKids`: `true`, `false` or `null` (not chosen); optional `containsSyntheticMedia`: `true`, `false` or `null` (not answered) |
| `INSTAGRAM_REELS` | `shareToFeed`: `true` or `false`; optional `isAiGenerated`: `true`, `false` or `null` (not chosen) |
| `FACEBOOK_REELS` | `mode`: `"pageDraft"`, `"publish"` or `null` (not chosen); optional `isAiGenerated`: `true`, `false` or `null` (not chosen) |
| `THREADS` | none: `settings` is exactly `{}`. The topic is chosen for every post and is never stored in a preset |
| `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP` | none: `settings` is exactly `{}` (since 2026-12-18) |

The settings allowlist is deliberate. Only TikTok's per-clip choices are never
stored: privacy level, comments, Duet, Stitch, branded content, the TikTok
AI-content label (`isAigc`) and the TikTok confirmations (music usage,
branded-content policy). TikTok's rules require the creator to choose them for
every post. The YouTube `title` is not stored either, because it follows each
clip's caption. A request that includes any of them, for example a TikTok
`privacyLevel` or `isAigc` or a YouTube `title`, is rejected, as is any
`communityGuidelinesCertified` and any other key not in the table.

The three AI answers may be stored (all since 2026-11-15): the YouTube
AI-content answer (`containsSyntheticMedia`: does the clip have realistic
AI-made images or audio?) and the Instagram and Facebook AI labels
(`isAiGenerated`). The member sees each of them in the review screen before
every post and can change it there. Each one is optional, so the settings have
either the shorter shape saved by older app builds or the longer one with the
answer:

- YouTube: exactly `visibility` and `madeForKids`, or exactly `visibility`,
  `madeForKids` and `containsSyntheticMedia`.
- Instagram: exactly `shareToFeed`, or exactly `shareToFeed` and
  `isAiGenerated`.
- Facebook: exactly `mode`, or exactly `mode` and `isAiGenerated`.

Responses return exactly the keys that were stored; an answer is never added
to a preset that was saved without it, because installed older app builds read
these settings only when they have exactly the shorter key list (two keys for
YouTube, one for Instagram and Facebook). Deploy order: this API before a
Mobile build that saves the longer shapes, because earlier APIs reject them
with `400 CHANNEL_PRESET_INVALID` (APIs before 2026-11-15 also reject the
three-key YouTube shape).

Responses echo the stored, normalized preset. When the server reads presets
back from the database it re-checks every stored channel with the same rules
and leaves out any entry that no longer passes, so one malformed row cannot
break the list; such a preset is still listed (possibly with fewer channels,
or none) so it can be edited or deleted.

### `GET /channel-presets`

Returns the caller's presets, oldest first (the first saved is shown first),
and the per-account limit. The query is capped at 20 rows, so an account that
holds more presets than `limit` (saved under the earlier limit of 5) still
gets all of them.

```json
{
  "status": "ok",
  "presets": [],
  "limit": 3
}
```

### `POST /channel-presets`

Creates a preset and returns it with `201`.

```json
{
  "name": "Daily shop",
  "channels": [
    { "platform": "TIKTOK", "connectionId": null, "settings": { "mode": "inboxDraft" } }
  ]
}
```

```json
{
  "status": "ok",
  "preset": { "id": "preset-id", "name": "Daily shop", "channels": ["..."], "createdAt": "...", "updatedAt": "..." }
}
```

When the caller already has 3 or more presets it returns
`409 CHANNEL_PRESET_LIMIT_REACHED` with the message
`You can keep up to 3 channel presets.`; nothing is stored or removed. An
account above 3 (from the earlier limit of 5) must delete presets until it
holds fewer than 3 before it can create one. The count check is not
transactional, so a burst of concurrent creates by one member can end slightly
above 3; the list still shows those rows (up to its 20-row cap) so they can be
deleted.

### `PUT /channel-presets/:id`

Replaces the preset's `name` and `channels` (same body and rules as `POST`),
keeps its `id` and `createdAt`, sets a new `updatedAt`, and returns
`{ "status": "ok", "preset": { ... } }`. The preset keeps its place in the
list. Returns `404 CHANNEL_PRESET_NOT_FOUND` when the preset does not exist or
belongs to another member. An invalid body is rejected with `400` before the
lookup.

### `DELETE /channel-presets/:id`

Deletes one of the caller's presets, freeing its slot, and returns
`{ "status": "ok" }`, or `404 CHANNEL_PRESET_NOT_FOUND` when it does not exist
or belongs to another member. This endpoint takes no request body.

## Caption Style Memory

The member's saved AI-caption writing style (2026-11-22): the tone, length and
emoji choices plus up to 3 example captions the member wrote. The app sends the
active style with caption requests (`writingStyle` on
`POST /captions/generate-from-clip`). Older app builds keep it only on the
phone; from this change one copy per account is kept on the server so it
survives a phone change. The copy is split into slots, one per account set
("บัญชี 1/2/3", `accountSet` 1 to 10) and caption output language
(`captionLanguage`, `auto` or a language code such as `th`, `en`, `vi`,
`zh-Hant` or `mni-Mtei`).

All four routes use the same account-aware authentication as
`/channel-presets`: writes are refused with `409 ACCOUNT_DELETION_IN_PROGRESS`
while the account is being deleted, and without a signed-in user they answer
`401` (`{ "status": "error", "message": "Authenticated user is required" }`, or
the auth middleware's own 401 message in Firebase mode). Every route reads and
writes only the caller's memory. Account deletion removes it (User cascade in
Prisma; explicit cleanup in the memory store). Persistence follows
`TEMPLATE_STORE` (`memory` or `prisma`); there is no separate variable.

Deploy order: API first (it applies the `20261122160000_caption_style_memory`
migration), then Mobile. Installed app builds from before this change never
call these routes and keep their phone-only copy, so nothing changes for them.

### Slot shape

```json
{
  "accountSet": 1,
  "captionLanguage": "th",
  "tone": "auto",
  "length": "auto",
  "emoji": "none",
  "examples": ["ของดีบอกต่อ ใช้แล้วชอบมาก"],
  "pinnedExamples": ["ของดีบอกต่อ ใช้แล้วชอบมาก"],
  "updatedAt": "2026-11-22T08:00:00.000Z"
}
```

Slot rules (anything else returns `400 CAPTION_STYLE_INVALID`; unknown extra
body fields are ignored):

- `accountSet` is an integer from 1 to 10. In the slot path it is written as
  `1` to `10` with no leading zero.
- `captionLanguage` matches `^(auto|[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?)$` and
  is stored exactly as sent (so `th` and `TH` are different slots).
- `tone` is `auto`, `friendly`, `playful`, `direct_review` or `soft_sell`;
  `length` is `auto`, `short` or `medium`; `emoji` is `auto`, `none` or
  `light`. These are the same values as `writingStyle` on caption requests.
  All three are required.
- `examples` is required: an array of at most 3 strings, newest first. More
  than 3 items, a non-string item, U+0000 or an unpaired surrogate is
  rejected. Each example is cleaned (below); entries that are empty after
  cleaning are dropped, exact duplicates keep the first, and a cleaned example
  must be at most 500 UTF-16 code units. An entry longer than 2,000 UTF-16
  code units before cleaning is rejected before any cleaning runs.
- `pinnedExamples` is optional (missing means `[]`): an array of at most 3
  strings, cleaned the same way. Only entries equal to a cleaned example are
  kept; others are dropped silently, so pinned examples are always a subset of
  `examples`.
- `updatedAt` is set by the server when the slot is written.

Examples are customer text that is sent to an external AI provider with
caption requests, so the server removes contact details before storing them.
It applies these patterns in order, replacing each match with one space:
links (`http://`, `https://`, `www.`), email addresses, LINE ids (`Line:`,
`LINE ID:`, `ไลน์`, `ไอดีไลน์` followed by an id), `@handles`, bare domains
with common endings (for example `shopee.co.th/myshop`), phone numbers (9 or
more digits, optionally separated by spaces, dots or dashes, with an optional
`+`), and hashtags (`#` or `＃`). It then collapses runs of spaces, tabs and
no-break spaces on each line to one space, trims each line, collapses three or
more line breaks to two and trims the whole text. Mobile applies the same
rules, and cleaning twice gives the same result as cleaning once. The exact
patterns are in `apps/api/src/modules/captionStyles/captionStyleMemoryValidation.ts`.

When the server reads the memory back from the database it re-checks every
stored slot with the same rules and leaves out any slot that no longer passes
(or repeats an account set and language pair), and returns at most 30 slots,
so one malformed entry cannot break the member's memory.

### Memory response

Every successful response has this body (the import route adds `imported`):

```json
{
  "status": "ok",
  "memory": {
    "stored": true,
    "rememberEdits": true,
    "slots": [],
    "updatedAt": "2026-11-22T08:00:00.000Z"
  },
  "limits": { "maxSlots": 30, "maxExamples": 3, "maxExampleLength": 500, "maxAccountSet": 10 }
}
```

`slots` are sorted by `accountSet`, then by `captionLanguage` (plain character
order). `updatedAt` is the time of the last write to the account's memory.
When nothing is stored yet the memory is
`{ "stored": false, "rememberEdits": true, "slots": [], "updatedAt": null }`.
`rememberEdits` is the member's choice whether the app should keep learning
from caption edits; the server only stores it.

Writes to one account are safe when several phones save at once: each write
changes one slot (or the setting) and keeps every other slot, and a write that
loses a race re-reads and tries again.

### `GET /caption-style-memory`

Returns the caller's memory.

### `PUT /caption-style-memory/slots/:accountSet/:captionLanguage`

Creates or replaces the slot for that account set and language and leaves all
other slots untouched. The account's memory is created when missing (with
`rememberEdits: true`). Returns the memory with `200`.

```json
{
  "tone": "friendly",
  "length": "short",
  "emoji": "none",
  "examples": ["ของดีบอกต่อ ใช้แล้วชอบมาก"],
  "pinnedExamples": []
}
```

An account holds at most 30 slots. Adding a new slot when 30 exist returns
`409 CAPTION_STYLE_SLOT_LIMIT` and stores nothing; updating an existing slot is
always allowed.

### `PUT /caption-style-memory/settings`

Body `{ "rememberEdits": true }` (a boolean is required). Stores the setting,
creating the account's memory when missing, keeps every slot, and returns the
memory.

### `POST /caption-style-memory/import`

A one-time upload of a phone's older local copy, sent the first time an
updated app finds no server copy.

```json
{
  "rememberEdits": true,
  "slot": {
    "accountSet": 1,
    "captionLanguage": "th",
    "tone": "auto",
    "length": "auto",
    "emoji": "none",
    "examples": ["ของดีบอกต่อ ใช้แล้วชอบมาก"],
    "pinnedExamples": []
  }
}
```

`slot` follows the slot rules, with `accountSet` as a JSON integer. When the
caller has no stored memory, the server creates it with that setting and that
one slot and returns `{ "status": "ok", "imported": true, "memory": { ... },
"limits": { ... } }`. When a memory already exists (from another phone, a slot
write or a setting change) it changes nothing and returns `imported: false`
with the stored memory, so the app should use the server copy. When two phones
import at the same time, exactly one gets `imported: true`.

## Post Stats (2026-12-01, local candidate)

Social post analytics (retired 2026-11-01) is restored as **post stats** for
paid plans. `GET /analytics/summary` keeps answering `410 ANALYTICS_RETIRED`
and the billing field `canUseAnalytics` stays `false`, because builds older
than 2026-11-01 expect their old shapes; the new app reads the routes below
and `subscription.postStats`.

Switch: `POST_STATS_SYNC` (`off` default, `on`). `on` needs
`SOCIAL_PUBLISHER=postproxy`, or startup fails with
`POST_STATS_SYNC=on requires SOCIAL_PUBLISHER=postproxy`.

What counts: platform rows PostDee published through PostProxy (`PUBLISHED`,
a PostProxy post id, a post with `publishProvider` `POSTPROXY`), never direct
TikTok rows (`deliveryProvider` `TIKTOK`) or PostPeer posts. Numbers per
platform post, from PostProxy's normalized stats (`GET /api/posts/stats`):

| Platform | views | likes | comments | shares |
| --- | --- | --- | --- | --- |
| TikTok | `impressions` | `likes` | `comments` | `shares` |
| YouTube Shorts | `impressions` | `likes` | `comments` | unavailable |
| Instagram Reels | `impressions` | `likes` | `comments` | `raw_stats.shares` |
| Facebook Page Reels | `impressions` | `likes` | `comments` | `shares` |

A number PostProxy does not send is 0; the platforms that never report one
list it in `unavailable`.

Sync (in-process, hourly, first run 7 minutes after start, only with the
switch on): reads, 50 PostProxy post ids per call and at most 20 calls per
run, the counted rows of members whose effective plan includes stats that
are due by PostProxy's own rhythm: the first read one hour after publishing,
then every 2 hours up to 48 hours, every 6 hours up to 7 days, once a day up
to 30 days, never after that (10 minutes of slack for the hourly run). Every
snapshot PostProxy returns is stored as the last one of its UTC day
(`PlatformPublishStatsDay`), and the newest becomes the row's totals and
`statsUpdatedAt`. A row asked without new numbers (none yet, a Basic member,
a skipped batch) records only the check time (`statsCheckedAt`), so it waits
its turn. PostProxy being down, refusing the key or rate limiting (or a
network failure) stops the run. Any other PostProxy error fails the whole
call, so the batch is halved until the post behind it stands alone, and the
other posts still get their numbers; every call counts against the 20 per
run, and what the bound leaves is skipped until its next turn. A post that
fails on its own is checked with PostProxy `GET /api/posts/:id`: when
PostProxy no longer has it (`404`, for example deleted in its dashboard) the
row is checked as of the end of its 30-day window and never asked again,
without a report; a post PostProxy still has is skipped and reported. Logs
carry counts only.

Gains: a day's gain of a platform post is its total at the last snapshot of
that UTC day minus its total on the latest earlier day with a row (so missing
days are bridged); its first row counts in full on its day; a total that went
down gains 0 that day. Range totals are the sum of the day gains. Days are UTC
calendar days.

Both routes need authentication, read only the caller's posts and answer
`Cache-Control: private, no-store`. `range` is `7d` (default), `30d` or
`90d` (2026-12-02); anything else is `400 INVALID_POST_STATS_RANGE` with the
message `range must be one of 7d, 30d, 90d`. Each post is still read only for
its first 30 days (PostProxy stops refreshing its numbers then), so a 90-day
range sums the first-month gains of the posts inside it and leaves out what an
older post gains later; the app says so under the 90-day totals.

Optional `accountSet` (2026-12-02): one account set's numbers instead of
every set together, a whole number from 1 to 10 given once; anything else is
`400 INVALID_POST_STATS_ACCOUNT_SET` (checked after `range`). A post counts in
its stored `Post.accountSet`; a post stored without one (before 2026-11-27)
counts in the member's current primary set (the set chosen as active last,
else set 1), the same set the calendar shows it under. A set that is locked
for the plan still answers its numbers. With `accountSet`, both answers carry
`"accountSet": <n>`; without it they carry none and count every set. An app
that asked for one set and gets an answer without `accountSet` is talking to
a server that predates the filter and must treat the numbers as every set's.
`updatedAt` stays the member's newest read of any set.

Unavailable answers are `200`:

```json
{ "status": "ok", "available": false, "reason": "NOT_ENABLED" }
{ "status": "ok", "available": false, "reason": "PAID_PLAN_REQUIRED" }
```

`NOT_ENABLED` while the switch is off (any plan); `PAID_PLAN_REQUIRED` for a
plan without stats (Basic). A member who stops paying sees the teaser again;
the stored numbers stay until account deletion (day rows cascade with their
platform row, the post and the account).

### `GET /post-stats/summary?range=7d|30d|90d[&accountSet=1..10]`

```json
{
  "status": "ok", "available": true, "range": "7d", "ranges": ["7d", "30d", "90d"], "accountSet": 2,
  "updatedAt": "2026-12-01T09:30:00.000Z",
  "totals": { "views": 12400, "likes": 830, "comments": 41, "shares": 17 },
  "previousTotals": { "views": 9800, "likes": 700, "comments": 0, "shares": 20 },
  "change": { "views": 26.5, "likes": 18.6, "comments": null, "shares": -15 },
  "days": [ { "day": "2026-11-25", "views": 1200, "likes": 80, "comments": 3, "shares": 1 } ],
  "platforms": [ { "platform": "YOUTUBE_SHORTS", "views": 500, "likes": 20, "comments": 2, "shares": 0, "unavailable": ["shares"] } ]
}
```

- `ranges` (2026-12-02, additive): every range this server answers, oldest
  first. The app offers a range button only for a listed range; a server
  without the list answers `7d` and `30d` only, so the app keeps those two.
- `updatedAt`: the newest `statsUpdatedAt` of the member's rows, or `null`.
- `totals`: gains in the range (today and the 6, 29 or 89 UTC days before);
  `previousTotals`: gains in the same number of days before that.
- `change`: percent against `previousTotals`, one decimal, `null` when the
  previous value is 0.
- `days`: one entry per UTC day of the range, oldest first, that day's gains.
- `platforms`: gains in the range per platform that has stats, in the order
  TikTok, YouTube Shorts, Instagram Reels, Facebook Page Reels, Threads.

### `GET /post-stats/posts?range=7d|30d|90d[&accountSet=1..10]`

```json
{
  "status": "ok", "available": true, "range": "7d", "accountSet": 2,
  "posts": [ {
    "postId": "post-1", "captionPreview": "First 80 characters of the caption",
    "publishedAt": "2026-11-28T09:00:00.000Z", "accountSet": 2,
    "thumbnailUrl": "https://<signed link to the post's server still>",
    "totals": { "views": 1000, "likes": 45, "comments": 7, "shares": 3 },
    "platforms": [ { "platform": "TIKTOK", "views": 900, "likes": 40, "comments": 6, "shares": 3, "unavailable": [] } ]
  } ]
}
```

Posts with stats inside the range, sorted by views gained in the range
(highest first), at most 50. `totals` and `platforms` are gains in the range;
`captionPreview` is the first 80 characters of the post caption (trimmed);
`publishedAt` is the post's publish time (else its earliest platform's), or
`null`. A post's `accountSet` is its stored account set, left out when it was
stored without one (the app then shows it under the primary set).

`thumbnailUrl` (2026-12-02, additive): a short-lived signed link to the
post's server still (`Post.thumbnailS3Key`, the same link `GET /posts` sends
with `includeMedia=true`), kept after media retention deletes the clip and
cover. Only a key inside the caller's own upload folder is signed; a post
without a still, a key outside that folder, or a signer that fails or takes
longer than 1.5 s leaves the field out and the post is still listed. The
cover image and the video are never linked here. The app shows the still
beside the caption and opens the post's details (`GET /posts/:id`) on a tap;
an older server sends no `thumbnailUrl` and the app shows a placeholder.

Data (migration `20261201100000_post_stats`, additive): `PlatformPublish`
gains `comments` and `shares` (Int, default 0), `statsUpdatedAt` and
`statsCheckedAt` (nullable) and an index on `(status, publishedAt)`; the sync
also writes the existing `views` and `likes`. New table
`PlatformPublishStatsDay` (`platformPublishId` with `ON DELETE CASCADE`, UTC
`day` as `DATE`, `views`, `likes`, `comments`, `shares`, `updatedAt`; unique
per row and day; index on `day`). Deploy order: the migration with the API
(switch off), then the app, then `POST_STATS_SYNC=on` on Staging with the
owner's approval.

## Analytics (retired 2026-11-01)

### `GET /analytics/summary?range=30d`

Authentication is still required. Every authenticated request receives HTTP
`410`, regardless of subscription plan or `range` (including unsupported
values), without reading subscription entitlements or analytics metrics:

```json
{
  "status": "error",
  "code": "ANALYTICS_RETIRED",
  "message": "Post analytics has been retired"
}
```

The route remains for older clients; it no longer serves metrics or a Pro
upgrade gate. Roll out the Mobile entrypoint/package-copy removal before or
together with API retirement. Older installed clients can receive this
explicit error until upgraded. Existing `ANALYTICS_STORE` configuration,
historical metric columns and account-deletion cleanup are retained; no schema
migration or destructive cleanup is needed. Platform publishing and delivery
status continue using their existing records.

## Billing And Subscriptions

### Package rules (2026-11-24, owner decisions)

These rules replace the older per-plan numbers in this file where they differ
(dated sections below keep the history).

- **Account sets.** Every plan includes exactly 1 account set (Basic, Starter,
  Pro and Business; it was Pro 2 and Business 3). More sets are bought only
  through the existing monthly products `postdee_extra_sets_1_monthly` ...
  `postdee_extra_sets_5_monthly`. Since 2026-12-09 (owner) Pro may buy 1 set
  (2 in total) and Business up to 5 (6 in total); Starter, Basic and
  trial-only members cannot buy (before, every paid plan could buy up to 9, 10
  in total). `postdee_extra_sets_6_monthly` ... `postdee_extra_sets_9_monthly`
  are no longer offered; they stay in the catalog for anyone still billed and
  are never repurposed. Bought sets above the plan's cap stay connected but
  locked, and the store keeps charging until the member lowers or cancels the
  purchase there. Thailand reference prices: the 2nd set 99 THB, the 3rd 89
  THB, the 4th to 6th 79 THB each, so 1..5 bought sets cost
  99/188/267/346/425 THB/month; the payable price always comes from the
  store. `subscription.socialAccountSetsByPlan` stays in
  `GET /billing/subscription` while multi-account is on (now all 1) for older
  app builds. Members already holding more sets than the new limit keep them
  connected but locked (the existing downgrade behaviour); PostDee deletes
  nothing, but while `SOCIAL_GROUP_CLEANUP=on` their PostProxy groups follow the
  existing cleanup rules for sets over the limit (warning, then removal).
  `accountSets` in the connections body lists sets 1..limit plus any set that
  still holds an account (locked when over the limit); empty locked placeholder
  sets are no longer listed.
- **Monthly post units.** Starter 120, Pro 250, Business 700 (since
  2026-12-09; unlimited from 2026-11-24, 400 before); Basic has none since
  2026-12-07 (it had 3) and gets the one-time welcome grant instead (see "Free
  plan welcome credits"). AI captions are unchanged: Starter 50, Pro 120,
  Business 220 per month; Basic 0 per month plus the welcome grant. The
  billing status keeps `unlimitedPosts: boolean`, now `false` for every plan;
  `monthlyPostLimit`, `baseMonthlyPostLimit`, `remainingPostsThisMonth` and
  `availablePostUnits` are numbers (Business `monthlyPostLimit: 700`). The
  `null` shape for an unlimited plan stays in the contract but no plan uses it.
  Business posts get the monthly-quota refusal like Starter and Pro and use
  leftover add-on credits after the monthly units.
- **Add-on packs are retired from sale** (see Retired Features in
  `AGENTS.md`). `GET /billing/addons` answers `enabled: false`, `eligible:
  false` and every product `enabled: false, eligible: false`, and still reports
  the leftover `addonPostUnits` / `addonAiCaptions`. `POST /billing/addons/confirm`
  and the RevenueCat webhook keep crediting a purchase that was already
  charged. Leftover credits stay usable by Starter, Pro and Business (Business
  since 2026-12-09) and never expire.
- **Daily posting limit (every plan).** Each connected account (user, account
  set, platform) may post at most 15 posts in any rolling 24 hours on every
  platform (TikTok, YouTube Shorts, Instagram Reels, Facebook Reels), and at
  most 5 TikTok inbox drafts (`upload_as_draft`) in the same window, counted
  within the 15. The numbers live in one code table
  (`apps/api/src/modules/posts/platformDailyPostLimits.ts`) so the owner can
  change them. A post counts at its publish time (the scheduled time, or the
  send time for "post now"); cancelled or deleted posts and posts that failed
  without reaching the platform do not count. A create, reschedule, publish-now
  or clip-group create that would make any 24-hour window exceed the limit
  (including the new post) is refused before anything is queued or charged with
  `409 PLATFORM_DAILY_LIMIT_REACHED` (`platform`, `limit`, `accountSet`, and
  `draft` for the TikTok draft limit). One multi-channel `POST /posts` is
  all-or-nothing. Clip groups and separate per-channel schedules are several
  `POST /posts` calls, so the app first calls the read-only preflight
  `POST /posts/daily-limit-check` with `{ posts: [{ platforms, scheduledAt?,
  accountSet?, platformSettings? }] }` (1 to 50 items; `200 {status:'ok'}`, the
  same 409, or `400 INVALID_DAILY_LIMIT_CHECK`) and creates nothing when it is
  refused. The check is serialised per member inside one API instance, so it is
  best effort across instances; a platform that still refuses a post goes
  through the normal failure and refund path. Provider retries that move a send
  time later are not re-checked. The billing status adds `platformDailyPostLimits: {
  "TIKTOK": 15, "YOUTUBE_SHORTS": 15, "INSTAGRAM_REELS": 15,
  "FACEBOOK_REELS": 15 }` and `platformDailyDraftLimits: { "TIKTOK": 5 }`.
  Background (researched 2026-11-24, internal only): the platforms' own
  published limits are TikTok about 15 posts per creator per day with at most 5
  pending inbox shares, Instagram 50 (reference) to 100 (guide), Facebook 30
  API-published posts per Page, and YouTube a per-channel daily limit with no
  published number. PostDee uses one simple 15 for every platform.

### Free plan welcome credits (2026-12-07, local candidate)

Owner decision 2026-12-07. Basic (the free plan) has no monthly allowance any
more. After a Basic member verifies a phone number they get, once, 5 post
units and 5 AI caption credits, usable for 30 days (30 x 24 h). Unused credits
end with the window; nothing refills.

- **Start (lazy claim).** The grant starts the first time the server sees the
  member with Basic as the effective plan and a verified phone
  (`GET /billing/subscription`, `POST /posts`, `GET /captions/quota`,
  `POST /captions/generate-from-clip` or the cancel-before-sending charge), in
  practice right after verification because the app reloads the billing
  status. Members who verified before this change get it the first time they
  are seen after the deploy. A paid purchase or admin trial never claims one.
- **One grant per phone number, ever, and one per account.** The server keeps
  a keyed one-way code of the number, `HMAC-SHA256(key,
  'postdee-free-welcome:v1:' + E.164)` in hex, where `key` is an HKDF-SHA256
  subkey (`info = 'postdee-free-welcome-phone-v1'`, 32 bytes) of
  `REVENUECAT_WEBHOOK_AUTH_TOKEN` (required in production with RevenueCat
  billing; a fixed development key without it). No new environment variable.
  A verified token without a usable number (mock auth only) counts as
  `'user:' + userId`. The number itself is never stored. Deleting the account
  keeps the row with `userId` null, so signing up again with the same number
  gets nothing; changing the number on the same account keeps the first grant.
  Rotating `REVENUECAT_WEBHOOK_AUTH_TOKEN` changes every code, so numbers of
  deleted accounts could claim again: rotate only with that in mind.
- **Posts.** Units count like paid units (one per selected platform; a
  platform the post never reached is returned) over posts created inside
  `[startedAt, expiresAt)`, across month boundaries. Basic never spends add-on
  units.
- **AI captions.** Same mode (`AUDIO_WITH_FRAMES`) and prices as paid plans
  (Standard 1, Smart 2 per generation), charged from the welcome pool only,
  never from add-on credits. Usage rows use `RealClipCaptionUsage` with the
  fixed `monthKey` `"free-welcome"`; refunds and cancels follow the paid rules.
- **Data.** Table `FreeWelcomeGrant` (migration
  `20261207100000_free_welcome_grant`, additive): `phoneHash` (primary key),
  `userId` (unique, nullable, `onDelete: SetNull`), `startedAt`, `expiresAt`,
  `postUnitsGranted`, `aiCaptionsGranted` (a snapshot, so a later change of
  the offer never changes a grant already given), `createdAt`.
- **Fail closed.** If the grant cannot be read, `POST /posts` and
  `POST /captions/generate-from-clip` answer `503 FREE_WELCOME_UNAVAILABLE`
  (retryable; nothing stored or charged), the cancel-before-sending charge
  charges nothing, and `GET /billing/subscription` / `GET /captions/quota`
  still answer, reporting status `NOT_APPLICABLE` with nothing usable, and
  report the error to monitoring.
- **Deploy order.** API first (the migration runs before the new code), then
  Mobile. Installed builds keep working through the legacy fields: they show 5
  (then the remaining units) as the free allowance and 0 once it ends.

The `freeWelcome` object (in `GET /billing/subscription` for every plan, and
in `GET /captions/quota` for Basic):

```json
"freeWelcome": {
  "postUnits": 5,
  "aiCaptions": 5,
  "days": 30,
  "status": "ACTIVE",
  "startedAt": "2026-12-07T10:00:00.000Z",
  "expiresAt": "2027-01-06T10:00:00.000Z",
  "remainingPostUnits": 3,
  "remainingAiCaptions": 5
}
```

| `status` | When | Dates | Remaining |
| --- | --- | --- | --- |
| `NOT_APPLICABLE` | The effective plan is not Basic (purchase or admin trial); also a Basic answer when the grant could not be read | `null` | `0` |
| `PHONE_REQUIRED` | Basic without a verified phone; nothing claimed | `null` | `0` |
| `ACTIVE` | Basic, verified, own grant and `now < expiresAt` | set | real (may be `0` when used up) |
| `EXPIRED` | Basic, own grant and `now >= expiresAt` | set | `0` |
| `PHONE_ALREADY_USED` | Basic, verified, the number's code belongs to another or a deleted account and this account has no grant | `null` | `0` |

`postUnits` and `aiCaptions` are the grant's amounts (the offer, 5 and 5,
before a grant exists); `days` is 30.

### Subscription products and billing periods

Each paid plan has a monthly and a yearly store product (yearly added
2026-11-14). All six are auto-renewing subscriptions sold through RevenueCat,
and both products of a plan are attached to that plan's entitlement:

| Plan | Monthly product | Yearly product | RevenueCat entitlement | Thailand reference price |
| --- | --- | --- | --- | --- |
| Starter | `postdee_starter_monthly` | `postdee_starter_yearly` | `starter` | 199 THB/month, 1,990 THB/year |
| Pro | `postdee_pro_monthly` | `postdee_pro_yearly` | `pro` | 299 THB/month, 2,990 THB/year |
| Business | `postdee_business_monthly` | `postdee_business_yearly` | `business` | 399 THB/month, 3,990 THB/year |

Business stays behind `BILLING_BUSINESS_ENABLED` for both periods, exactly as
before. Real prices come from store metadata per country.

Product mapping (webhooks, Restore/resync, `TRANSFER` and plan reconciliation):

- The yearly ids are configurable with `REVENUECAT_STARTER_YEARLY_PRODUCT_ID`,
  `REVENUECAT_PRO_YEARLY_PRODUCT_ID` and `REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID`.
  They are optional; the ids above are the defaults, so an environment needs
  no new value when the store products use them.
- Startup fails when a yearly id equals a monthly id, equals an add-on product
  id, or maps to two plans.
- A Google Play id of the form `<subscription_id>:<base_plan_id>` is matched by
  the part before `:`.
- A known product id decides the plan and wins over the event's entitlement
  ids, so a shared entitlement list cannot relabel an old receipt.
- Monthly and yearly products of one plan grant the same plan.
  `GET /billing/subscription` is unchanged: the server does not store or
  return the billing period.

Plan changes. Moving to a higher plan takes effect immediately and the store
charges the prorated difference. Switching between monthly and yearly of the
same plan, or moving to a lower plan, takes effect when the current paid
period ends. This is the same on Android and iPhone. On iPhone it needs all six
products in one App Store subscription group, ranked Business (both periods on
one level) above Pro (one level) above Starter (one level). With a build that
has the new purchase path, a Business member can schedule a lower plan in the
app (it starts at the end of the paid period); the older "manage it in the
store first" block applies only to the legacy purchase path. When a RevenueCat
subscriber client is configured (`REVENUECAT_REST_API_V1_KEY`), the webhook
resolves `PRODUCT_CHANGE`, `EXPIRATION`, and any event whose plan differs from
the member's current purchased paid plan from a fresh subscriber snapshot
(see `POST /billing/revenuecat/webhooks`).

The legacy direct-store path (`BILLING_PROVIDER=store`,
`POST /billing/store/verify`, `STORE_*_MONTHLY_PRODUCT_ID`) stays monthly-only
and is refused in production; yearly products are sold only through
RevenueCat.

Mobile chooses the product ids with the build defines
`STORE_STARTER_YEARLY_PRODUCT_ID`, `STORE_PRO_YEARLY_PRODUCT_ID` and
`STORE_BUSINESS_YEARLY_PRODUCT_ID` (same defaults). The paywall shows a
Monthly / Yearly switch only when the yearly products load from the store.

No database migration is needed. Deployment order: API, then a compatible app
build, then the store products (Google Play Console and App Store Connect,
attached to the same RevenueCat entitlements), then sandbox tests on a real
device: fresh yearly, monthly → yearly, yearly → monthly, upgrade, downgrade,
cancel, restore and refund.

### Non-expiring post/caption credits

The catalog product `postdee_post100_caption50` represents one repeatable
consumable purchase at a target price of 49 THB: 100 post units and 50 real-clip
caption credits. Quantities come from the server catalog, never the client.
Only effective Starter/Pro members can buy/use it; no subscription or tier
feature is changed. Purchased credits never expire. Included monthly quota is
consumed first; only the excess is allocated to purchased credits. One video
sent to two destinations uses two units and may split its allocation between
monthly quota and purchased credits. AI captions cost one credit per Standard
generation and two per Smart generation, regardless of how many channels are
selected (2026-11-11). Basic retains purchased balances but
cannot spend them until Starter/Pro becomes effective again. Refunds revoke
that transaction's grant without removing existing posts or usage records.
Previously spent purchased credits remain charged internally after a refund;
future purchases cover any resulting deficit before more purchased credits
become available. Monthly included quota remains usable during that deficit.

Native Android and iPhone use the same policy. Purchase grants accept Play
Store and App Store, restricted to `REVENUECAT_ADDON_ENVIRONMENT`. RevenueCat
Test Store is accepted only with `SANDBOX`, including ledger writes and trusted
purchase confirmation. Starter/Pro separately enforce
`REVENUECAT_SUBSCRIPTION_ENVIRONMENT`.

Authenticated `GET /billing/addons` returns the catalog and readiness fields:
`enabled`, `eligible`, `productId`, `postUnits`, `aiCaptions`, `priceThb`,
`policyVersion: 2`, `creditsExpire: false`, `expiresAt: null`, `purchasedPacks`,
`addonPostUnits` and `addonAiCaptions`. Since 2026-11-24 sales are retired:
`enabled` and `eligible` are always `false` (also on every `products` entry)
while the leftover balances are still reported. Pack quantities remain 100/50;
`purchasedPacks` counts valid lifetime grants, while the two `addon*` fields
report unspent purchased balances, clamped to zero for display. There is no
purchase-month binding. Mobile requires policy version 2, explicit non-expiry,
canonical purchase readiness and a matching non-subscription store product
before checkout. `BILLING_ADDONS_ENABLED` defaults to false and controls new
sales only; balances remain available to effective paid members when it is off.

The same response adds `catalogVersion: 3` and `products`, the replacement
top-ups, each with `id`, `productId`, `postUnits`, `aiCaptions`, `priceThb`,
`enabled` and `eligible`. The scalar fields above still describe the legacy
`postdee_post100_caption50` pack (100 / 50, always that grant) for installed
clients.

| `id` | `productId` | Post units | Caption credits | `priceThb` (Thailand reference) |
| --- | --- | ---: | ---: | ---: |
| `small` | `postdee_post40_caption25` | 40 | 25 | 49 |
| `medium` | `postdee_post90_caption50` | 90 | 50 | 99 |
| `large` | `postdee_post190_caption100` | 190 | 100 | 199 |

`products[].enabled` needs both the add-on sale switch and
`BILLING_ADDON_TIERS_ENABLED=true`; `eligible` also needs a paid plan.
`priceThb` is not the checkout price; the store product's localized price is.
The server picks a grant from the verified product and stores its quantities
once per transaction, so refunds, restores and duplicates cannot change them;
an unknown product creates no new grant. `purchasedPacks` counts stored
purchases.

Authenticated `POST /billing/addons/confirm` accepts only the intended
`productId` and `transactionId` as purchase selectors. The server derives the
owner from authentication, verifies the exact transaction using RevenueCat,
and grants idempotently. HTTP 200 with `confirmed: true` confirms fulfillment;
HTTP 202 with `confirmed: false` remains pending. Both responses identify
`policyVersion: 2`, `creditsExpire: false` and `expiresAt: null`, and echo
`productId`, `transactionId` and `transactionIdKind`; a confirmed response
adds that transaction's stored `postUnits` and `aiCaptions`. A pending response is not a
new purchase instruction. Webhook retries and confirmation cannot double grant.
Consumable purchase/refund events are handled separately from Starter/Pro
subscription lifecycle events.

The optional request `transactionIdKind` is `STORE` (default for legacy callers)
or `REVENUECAT`. The immediate SDK purchase result uses `STORE`; SDK Customer
Info history uses `REVENUECAT`, and mobile persists that namespace with a
recovered receipt. The server resolves only the selected namespace through
authenticated RevenueCat data. A grant always uses the canonical
store/environment/transaction ledger identity. `STORE` can read an existing
canonical ledger confirmation directly; an internal history selector never
uses that shortcut, even if its text collides with a canonical ID.
When RevenueCat omits the canonical store ID for a history selector, return
`202 pending` without creating a grant or guessing a ledger match. Purchase
timestamps, quantities and balances cannot prove transaction identity; even a
unique metadata match is unsafe while provider histories are eventually
consistent. Exact mapped refunds remain revoked. The response echoes the
requested selector and namespace. Mobile requires both to match the durable
receipt before clearing it; a legacy missing namespace means `STORE`, so a
recovered `REVENUECAT` receipt requires an explicit matching acknowledgement.
The intent can settle when authoritative proof exists, without another checkout. Native history recovery with
missing canonical IDs is an explicit release gate; keep new sales disabled
until the exact store/environment supplies and passes this mapping path.

Subscription snapshots keep `monthlyPostLimit`, `usedPostsThisMonth` and
`remainingPostsThisMonth` scoped to included monthly quota. They also return
`baseMonthlyPostLimit`, remaining purchased `addonPostUnits`/`addonAiCaptions`,
`addonExpiresAt: null`, `addonCreditsExpire: false`, and `availablePostUnits`.
The latter is included monthly remaining plus usable purchased post credits;
Basic receives only its included remaining in that total. Stored purchased
balances are reported even for Basic or when new sales are disabled.
Caption `quota.limit`, `usedThisMonth` and `remainingThisMonth` likewise describe
included monthly usage; `addonRemaining` and `availableGenerations` expose the
separate purchased balance and usable total. Atomic reservations persist the
allocation source so release/rollback restores the correct balance even after
a monthly reset. Plan changes do not retroactively move earlier allocations.

The former monthly add-on was never released. Its older client rejects the new
null expiry before checkout; the new client rejects the old monthly policy
before checkout and retains any pending receipt when confirmation is not
compatible. Deploy both additive database migrations and the version-2 API
before distributing Mobile or enabling purchases. See
`2026-10-21-nonexpiring-post-caption-credits.md` for release limits and historical
allocation/backfill prerequisites.

### `POST /billing/purchase-readiness`

Authenticated preparation before a new RevenueCat SDK purchase. Send `{}`;
body owner selectors cannot choose another principal. Success:
`{ "status": "ok", "purchaseReady": true, "preparationProtocol": 1 }`.
Optional body fields:

- `plan`: the product about to be bought, `STARTER`, `PRO`, `BUSINESS` or
  `EXTRA_ACCOUNT_SETS` (plan changes included). The success response then
  echoes it, for example `"plan": "BUSINESS"`. With `EXTRA_ACCOUNT_SETS`
  (2026-12-10) the request is ready only when the member is offered at least
  one quantity (`GET /billing/extra-account-sets` `products`), and an optional
  `productId` (base id or `:monthly` form) must be one of them, else
  `409 EXTRA_ACCOUNT_SETS_PRODUCT_UNAVAILABLE`. Any other value present
  (`null` and `BASIC` included) returns `400 PURCHASE_PLAN_INVALID`
  (`"Unknown plan."`). Installed builds send `plan: "BUSINESS"` before a
  Business checkout and no `plan` for the others.
- `salesProtocol: 1`, sent by builds that understand plan sales limits
  (2026-12-04). Any other value counts as absent.
- `purchaseConfirmationProtocol: 2`. When the caller's effective plan differs
  from the purchased plan (an active admin trial), a request without it returns
  `409 PURCHASE_READINESS_UNSUPPORTED` before payment, because an older app
  could mistake trial access for a confirmed purchase.

Checks, in order: authentication; `400 PURCHASE_PLAN_INVALID`;
`409 BUSINESS_PLAN_UNAVAILABLE` when `plan` is `BUSINESS` and the Business
environment gate is off (`subscription.businessPlanOffered` false); the User
ensure; `409 PURCHASE_READINESS_UNSUPPORTED`; then plan sales limits for the
caller's purchased plan (a trial without a purchase counts as Basic), as in
`subscription.planSales`:

- With `plan` and `salesProtocol: 1`: a product that is not open returns
  `409 { "status": "error", "code": "PLAN_SALES_CLOSED" | "PLAN_SALES_FULL",
  "plan": "PRO", "message": "..." }` (`CLOSED` reason: `PLAN_SALES_CLOSED`,
  "New sign-ups for this plan are paused."; `FULL`: `PLAN_SALES_FULL`, "This
  plan is full for now.").
- `plan: "BUSINESS"` without `salesProtocol` (installed builds): Business not
  open for the caller returns `409 BUSINESS_PLAN_UNAVAILABLE` with today's
  body. Another `plan` without `salesProtocol` gets the `PLAN_SALES_*` answer
  above.
- No `plan` (installed builds buying Starter, Pro or extra sets): a caller who
  pays for nothing can only be buying Starter or Pro, so when neither is open
  the answer is `409 PLAN_SALES_CLOSED` with `"plan": null`. Every other
  request is allowed. Known gap on installed builds: a free member can still
  buy whichever of Starter and Pro is full while the other is open, and a
  paying member can still move up into a full plan; deactivating the base
  plan in Google Play is the emergency stop for them.

A closed or full plan stops only a member moving up into it. A member who
already pays for that plan (renewal, period switch, restore) or moves to a
lower plan is never stopped, and a purchase the store already charged is
never refused: the webhook, restore and resync routes do not read sales
limits. The cap is soft (two purchases at the same moment can both pass).
While every plan is open (the default) every request gets the answer it got
before 2026-12-04, and so does every request while the sales limits cannot be
read (every product then counts as open).

The route ensures the canonical User only for an active owner. Authentication
errors remain 401 and a deleting/deleted owner returns
`409 ACCOUNT_DELETION_IN_PROGRESS`. It does not activate entitlement or call a
payment/subscriber provider.

Current Mobile requires this explicit acknowledgement before a new SDK buy.
404/501 or unsupported/missing readiness shows a Thai compatibility message
and prevents purchase. Existing pending-confirmation/retry and Restore flows
remain separate from a new payment. Install the additive API first, then the
preparation-aware app; read-only GET is a separate later rollout step.

### `GET /billing/subscription`

Shop-link limits (2026-10-26 candidate) add numeric
`subscription.maxProfileLinks`: 2 for Basic/free, 7 for Starter and 20 for Pro,
derived from the same current effective plan as other capabilities. Valid
active trials keep their existing effective rights; expired paid access falls
back to Basic unless another entitlement applies. The field is additive:
older clients can ignore it, and new Mobile can map a missing field from a
successful fresh legacy snapshot using those same plan limits. A failed
subscription read grants no new-add or publish permission. Mobile verifies
again before confirming an addition and publishing; the server's publish check
remains authoritative. Existing local content remains editable offline.
Deploy API before Mobile; no schema migration or new provider is required.

Uploader post-quota display (2026-10-25, follow-up candidate) reuses this
existing authenticated response. Its strip appears on entry to the
clip-selection step, including when no clip is selected. It reads
`subscription.plan`, `monthlyPostLimit`,
`usedPostsThisMonth` and `remainingPostsThisMonth` for the included monthly
balance (since 2026-12-10 `usedPostsThisMonth` leaves out posts paid for by the
free welcome grant, `Post.freeWelcome`, and subtracts monthly units that
earlier-month posts returned this month, never below 0); `addonPostUnits` is the retained purchased bank and
`availablePostUnits` is the usable combined total. Paid users can spend that
bank; Basic retains it without adding it to usable availability. The strip uses
`requiresPhoneVerification` to explain Basic's existing phone gate;
`canUseFreePostQuota` remains the existing eligibility field. A missing/failed
snapshot, or absent monthly limit/used/remaining
fields, is unavailable with retry, not a zero balance. This adds no endpoint,
response field or accounting rule. Opening the composer or selecting a clip
does not submit a post, reserve quota, start AI or initiate payment. This UI
requires an updated Mobile build; an API deployment does not update installed
Mobile code.
See the [post-quota strip plan](docs/superpowers/plans/2026-10-25-post-quota-strip.md).

The 2026-10-21 usability follow-up adds optional ISO-8601
`subscription.monthlyQuotaResetsAt`, the start of the next UTC calendar month
using the same observation time as monthly usage. For example, an observation
on 2026-10-21 returns `2026-11-01T00:00:00.000Z`. Mobile displays device-local
time and leaves it unknown when an older API omits the field. This does not
change subscription renewal, allowance limits or the nonexpiring purchased bank.

Returns the current user's plan and feature flags.

`subscription.plan` is the effective plan. With trial access on
(`TRIAL_ACCESS_ENABLED=true`) it is the higher of the purchased plan and an
active admin trial, and `subscription.purchasedPlan` reports the purchase
alone; a trial never counts as a purchase. These fields are always present:
`businessPlanOffered` (true only when `BILLING_BUSINESS_ENABLED=true`,
`BILLING_PROVIDER=revenuecat` and a RevenueCat REST key is set),
`businessPlanAvailable` (`businessPlanOffered` and `planSales.BUSINESS.open`;
both are offer flags, not the user's plan; installed builds hide and refuse
Business when `businessPlanAvailable` is false), `planSales` (below) and
`canUsePremiumProfileThemes` (an effective Starter, Pro or Business plan; see
"Template catalog releases and premium themes"). A Business snapshot reports
400 monthly post units and 50 profile links.

Plan sales limits (2026-12-04): `subscription.planSales` says, for this
member, whether each product can be bought now. An owner closes a plan or
caps it at a number of paying members on the admin console; the default is
every product open.

```json
"planSales": {
  "STARTER": { "open": true, "reason": null },
  "PRO": { "open": false, "reason": "FULL" },
  "BUSINESS": { "open": false, "reason": "CLOSED" },
  "EXTRA_ACCOUNT_SETS": { "open": true, "reason": null }
}
```

- `reason` is `null` when open, `CLOSED` (the owner closed new sales) or
  `FULL` (paying members of that plan reached the owner's cap). Caps and
  counts are never sent to members.
- It is worked out from the purchased plan (`purchasedPlan`; a trial without a
  purchase counts as Basic): a plan the member already pays for, or a plan
  below it, is always open. `EXTRA_ACCOUNT_SETS` is the same for everyone.
- Paying members are counted like the admin revenue page: a Subscription that
  is `ACTIVE`, not Basic, and not past `currentPeriodEnd`. Admin trials do
  not count. The API keeps the owner's settings for up to 30 seconds and the
  counts for up to 60 seconds; an owner's save clears both.
- `POST /billing/purchase-readiness` enforces the same answer.
- If the owner's settings or the counts cannot be read, every product counts
  as open for members (this field, purchase readiness and extra-set
  eligibility) and the error is reported to monitoring, so a read problem
  never breaks the plan screen or blocks a purchase.

Since 2026-12-01 (local candidate), only with
`SOCIAL_FREE_PLAN_PUBLISHER=postpeer`, `subscription.freePlanPlatforms` lists
the platforms the free (Basic) plan can connect and post to:
`["TIKTOK", "YOUTUBE_SHORTS"]`, for every plan, so the app can mark the other
platforms before a member tries them. The field is absent with the switch off;
clients then treat every platform as included, as before.

During the additive security rollout this route retains legacy canonical-user
preparation so existing buying builds continue to work. That User ensure uses
the active-owner final-write fence. This delivery stage does not switch GET to
read-only; retire/disable any incompatible buying builds before a later cutover.

Free plan welcome credits (2026-12-07, local candidate): `subscription.freeWelcome`
is always present (every plan), see "Free plan welcome credits". For Basic the
legacy fields keep meaning "what you can use now":

- `monthlyPostLimit` and `baseMonthlyPostLimit`: the grant's units (5) while
  `ACTIVE`, else `0`.
- `usedPostsThisMonth`: units used inside the grant's window (`0` without a
  grant).
- `remainingPostsThisMonth` and `availablePostUnits`: `max(0, 5 - used)` while
  `ACTIVE`, else `0`.
- `monthlyAiCaptionLimit`: the grant's credits (5) while `ACTIVE`, else `0`.
- `canUseFreePostQuota`: `freeWelcome.status === "ACTIVE"`.
- `requiresPhoneVerification`: unchanged (Basic without a verified phone).
- `canUseAiCaptions`: `plan !== "BASIC"` or `freeWelcome.status === "ACTIVE"`.
- `monthlyQuotaResetsAt`: unchanged (calendar month end); new Mobile does not
  show it for Basic.

Paid plans keep every field unchanged and get `freeWelcome.status:
"NOT_APPLICABLE"`.

Basic response example:

```json
{
  "status": "ok",
  "subscription": {
    "userId": "local-dev-user",
    "plan": "BASIC",
    "maxProfileLinks": 2,
    "status": "INACTIVE",
    "monthlyPostLimit": 0,
    "baseMonthlyPostLimit": 0,
    "monthlyAiCaptionLimit": 0,
    "usedPostsThisMonth": 0,
    "remainingPostsThisMonth": 0,
    "availablePostUnits": 0,
    "phoneVerified": false,
    "requiresPhoneVerification": true,
    "canUseFreePostQuota": false,
    "canSchedule": false,
    "maxScheduleAheadDays": 0,
    "canUseAiCaptions": false,
    "canUseAnalytics": false,
    "canUseAiAudioReview": false,
    "canUseAiVideoReview": false,
    "freeWelcome": {
      "postUnits": 5, "aiCaptions": 5, "days": 30, "status": "PHONE_REQUIRED",
      "startedAt": null, "expiresAt": null, "remainingPostUnits": 0, "remainingAiCaptions": 0
    }
  }
}
```

After Basic phone verification (the grant starts with this read):

```json
{
  "phoneVerified": true,
  "requiresPhoneVerification": false,
  "canUseFreePostQuota": true,
  "canUseAiCaptions": true,
  "monthlyPostLimit": 5,
  "baseMonthlyPostLimit": 5,
  "monthlyAiCaptionLimit": 5,
  "remainingPostsThisMonth": 5,
  "availablePostUnits": 5,
  "freeWelcome": {
    "postUnits": 5, "aiCaptions": 5, "days": 30, "status": "ACTIVE",
    "startedAt": "2026-12-07T10:00:00.000Z", "expiresAt": "2027-01-06T10:00:00.000Z",
    "remainingPostUnits": 5, "remainingAiCaptions": 5
  }
}
```

Starter response sets:

```json
{
  "plan": "STARTER",
  "maxProfileLinks": 7,
  "status": "ACTIVE",
  "monthlyPostLimit": 120,
  "usedPostsThisMonth": 0,
  "remainingPostsThisMonth": 120,
  "canUseAiCaptions": true,
  "canSchedule": true,
  "maxScheduleAheadDays": 10,
  "canUseAnalytics": false,
  "canUseAiAudioReview": false,
  "canUseAiVideoReview": false
}
```

Pro response sets:

```json
{
  "plan": "PRO",
  "maxProfileLinks": 20,
  "status": "ACTIVE",
  "monthlyPostLimit": 250,
  "usedPostsThisMonth": 0,
  "remainingPostsThisMonth": 250,
  "canUseAiCaptions": true,
  "canSchedule": true,
  "maxScheduleAheadDays": 15,
  "canUseAnalytics": false,
  "canUseAiAudioReview": false,
  "canUseAiVideoReview": false
}
```

`canUseAnalytics`, `canUseAiAudioReview` and `canUseAiVideoReview` are legacy
compatibility flags for older clients; the active API keeps them `false` for
every plan, including Pro and trial access.

Post stats (2026-12-01, local candidate): `subscription.postStats` is always
present, `{ "enabled": boolean, "included": boolean }`. `enabled` is
`POST_STATS_SYNC=on` (with `SOCIAL_PUBLISHER=postproxy`); `included` is
whether the effective plan includes stats (Starter, Pro, Business, purchase or
trial), also while `enabled` is false. The app changes Home only when
`enabled` is true; see "Post Stats". Package copy should use "AI caption
from real clip" instead of retired features.

Paid extra account sets (2026-11-24, local candidate): only while they are on
(`SOCIAL_EXTRA_SETS_ENABLED` and its prerequisites, see "Paid extra account
sets"), `subscription.socialAccountSets` counts bought sets too and the answer
adds `socialAccountSetsIncluded`, `socialAccountSetsBought`,
`socialAccountSetsMax` (10) and `extraAccountSetsAvailable` (the member can buy
more now: `eligible` of `GET /billing/extra-account-sets`, so false while an
owner closed extra-set sales or on Starter), and since 2026-12-09
`extraAccountSetsByPlan` (`{ "BASIC": 0, "STARTER": 0, "PRO": 1, "BUSINESS": 5
}`, the most extra sets each plan may buy and use, for the plans page; absent
while extra sets are off and from older servers). `socialAccountSetsByPlan` is
unchanged. Every answer also carries `maxScheduleAheadDays` (since
2026-12-09): how many days ahead the member's current plan may schedule (0 on
Basic, 10 Starter, 15 Pro, 30 Business), absent from older servers, where an
app keeps its own table. While
they are off the answer is exactly as before.

### `GET /billing/extra-account-sets`

Paid extra account sets for the signed-in member (2026-11-24, local candidate).
Always answers 200; while the feature is off `enabled` is `false`,
`ineligibleReason` is `DISABLED`, `subscription` is `null` and `products` is
empty. No prices are sent: the app reads the store's price strings for
`productIds`.

```json
{
  "status": "ok", "enabled": true, "eligible": true, "ineligibleReason": null,
  "entitlementId": "extra_account_sets",
  "productIds": ["postdee_extra_sets_1_monthly", "...", "postdee_extra_sets_9_monthly"],
  "includedSets": 1, "boughtSets": 2, "paidSets": 2, "accountSetLimit": 3, "maxSets": 6, "maxBoughtSets": 5,
  "maxBoughtSetsByPlan": { "BASIC": 0, "STARTER": 0, "PRO": 1, "BUSINESS": 5 },
  "subscription": { "productId": "postdee_extra_sets_2_monthly", "boughtSets": 2, "status": "ACTIVE",
                    "periodEnd": "2026-12-24T00:00:00.000Z", "willRenew": true, "store": "TEST_STORE" },
  "products": [{ "productId": "postdee_extra_sets_1_monthly", "boughtSets": 1, "totalSets": 2, "current": false }]
}
```

- `boughtSets` counts toward the limit (min of `paidSets` and the plan's
  cap); `paidSets` is what the store still bills (they differ on BASIC or above
  the plan's cap: a Pro member paying for 3 sets has `paidSets: 3`,
  `boughtSets: 1`, `maxSets: 2` and `AT_MAXIMUM`).
- `maxBoughtSets` is the current plan's cap (Basic 0, Starter 0, Pro 1,
  Business 5) and `maxSets` = `includedSets` + `maxBoughtSets` (Basic 1,
  Starter 1, Pro 2, Business 6); both were always 9 and 10 before 2026-12-09.
  `maxBoughtSetsByPlan` (2026-12-09) gives every plan's cap. `subscription` is the
  stored row, also after it ended (`status: "EXPIRED"`); `null` when the member
  never bought.
- `ineligibleReason`, the first that applies: `DISABLED`, `BASIC_PLAN`,
  `TRIAL_ONLY` (a trial without a bought plan), `PLAN_LIMIT` (2026-12-09: the
  plan or the purchased plan cannot buy extra sets at all, Starter),
  `SALES_CLOSED` (2026-12-04: an
  owner closed new extra-set sales, `subscription.planSales.EXTRA_ACCOUNT_SETS`
  is closed; sets already bought stay and renew) or `AT_MAXIMUM` (already
  paying for at least the buying cap: Pro 1, Business 5). The buying cap is the
  lower of the effective plan's cap and the purchased plan's cap, so an admin
  trial never raises it. Installed builds treat an unknown reason as "cannot
  buy right now". `products` lists quantities 1..buying cap with `current` on
  the product being billed when `eligible`. With `AT_MAXIMUM` and an active
  extra-set subscription (2026-12-10) it lists the quantities
  1..min(buying cap, the subscription's `boughtSets`) so the member can lower
  the number (it changes at the next renewal); every other ineligible reason
  returns `products: []`. `productIds`
  still lists the whole catalog (1..9) so the app can read the store state of
  a product a member already pays for.
  The refresh answer and the social connections' `extraSetsPurchasable`
  follow the same eligibility.

### `POST /billing/extra-account-sets/refresh`

After a store purchase or quantity change the app calls this instead of waiting
for the webhook: the server re-reads the member from RevenueCat, writes, and
answers the `GET` body. It shares the RevenueCat resync limit (10 per 10
minutes per account). Errors: `501 EXTRA_ACCOUNT_SETS_NOT_CONFIGURED` (feature
off or no REST key), `502 EXTRA_ACCOUNT_SETS_REFRESH_FAILED` (read failed or
unreadable; nothing written), `409 ACCOUNT_DELETION_IN_PROGRESS`. A changed
quantity re-checks the member's waiting PostProxy posts after the answer.

### `POST /billing/revenuecat/webhooks`

Receives RevenueCat subscription lifecycle events when
`BILLING_PROVIDER=revenuecat`.

This endpoint requires:

```http
Authorization: Bearer <REVENUECAT_WEBHOOK_AUTH_TOKEN>
```

The token (and the Google Play notification token) is compared in constant
time over SHA-256 digests (2026-10-27), so response timing reveals neither its
length nor a matching prefix.

RevenueCat `app_user_id` must match the PostDee user id. In production this
should be the Firebase uid used by the mobile app. The backend maps RevenueCat
product ids (monthly or yearly; see "Subscription products and billing
periods") or, for an unknown product, entitlement ids to PostDee plans, stores
the billing id as `revenuecat:<app_user_id>`, and keeps
`GET /billing/subscription` as the single app-facing entitlement endpoint.

Example request:

```json
{
  "event": {
    "id": "event-id-from-revenuecat",
    "type": "INITIAL_PURCHASE",
    "app_user_id": "firebase-user-id",
    "product_id": "postdee_pro_monthly",
    "entitlement_ids": ["pro"],
    "environment": "PRODUCTION",
    "store": "PLAY_STORE",
    "event_timestamp_ms": 1780444800000,
    "expiration_at_ms": 1780531200000
  }
}
```

Success response:

```json
{
  "status": "ok",
  "ignored": false,
  "eventType": "INITIAL_PURCHASE",
  "subscription": {
    "userId": "firebase-user-id",
    "plan": "PRO",
    "status": "ACTIVE"
  }
}
```

Supported active event types include `INITIAL_PURCHASE`, `RENEWAL`,
`PRODUCT_CHANGE`, `UNCANCELLATION`, and `NON_RENEWING_PURCHASE`. `EXPIRATION`
cancels the existing RevenueCat-bound subscription and removes paid access.
Actionable events must include a non-empty event `id` and positive integer
`event_timestamp_ms`. The subscription update and per-user ordering cursor are
committed atomically. A retried event id or a timestamp that is not newer is
acknowledged with `ignored: true` and cannot overwrite newer entitlement state.
`SUBSCRIPTION_PAUSED` is acknowledged without revoking access because the
subscription can still be active until the paid period expires.

`BILLING_ISSUE` (a renewal payment failed; since 2026-12-08) keeps the paid
plan through the store's grace period. Google Play keeps the subscription
active for the grace period of the base plan (7 days on every PostDee base
plan) and RevenueCat sends the end as `grace_period_expiration_at_ms`. When that
value is a number still in the future the event is actionable (it then needs
the event `id` and `event_timestamp_ms` like other actionable events, or it is
answered `400 REVENUECAT_WEBHOOK_INVALID`, and the same environment, store and
member checks): with a subscriber client configured the row follows a fresh
subscriber snapshot, whose access end already includes the grace period, as
for the other reconciled events (a failed or older lookup answers `502`);
without one, or when the lookup is not configured, the event may only move the
`currentPeriodEnd` of the plan the member already holds out to the grace end.
That fallback applies only when the stored row is `ACTIVE`, on the event's
plan, bound to `revenuecat:<app_user_id>`, and has a known period end earlier
than the grace end, and only when the event is newer than the last applied
RevenueCat event; it never creates, upgrades, relabels or revives a plan,
never shortens access, and a refused fallback is answered `200` with
`ignored: true, subscription: null` and does not move the event order. A
`BILLING_ISSUE` with no grace end, a `null` one, or one that has passed is
answered `202 REVENUECAT_EVENT_NOT_ACTIONABLE` and changes nothing. When the
grace period ends without payment, `EXPIRATION` ends the plan as usual; a
recovered payment arrives as `RENEWAL`. Extra account set `BILLING_ISSUE`
events are routed to their own handler as before (see "Paid extra account
sets").

`CANCELLATION` is sent both when a member turns off renewal and when a
store refunds the purchase, and `REFUND_REVERSED` when a refund is undone;
neither says whether paid access remains. When a subscriber client is
configured (`REVENUECAT_REST_API_V1_KEY`) the handler settles them from a fresh
subscriber snapshot: access stays, with the snapshot's period end, while an
eligible entitlement remains, and is removed at once when none does (the refund
case); a reversed refund restores it. Without a subscriber client, or without
the event `id` / `event_timestamp_ms`, they are acknowledged with
`ignored: true` and change nothing, so a refunded Starter or Pro plan then
lasts until `EXPIRATION` or its stored period end. Unknown product or entitlement ids return
`202` with `ignored: true`.

Plan-change reconciliation (2026-11-14). All RevenueCat plans share one owner
subscription row, and a store can deliver a late event for a product that was
already replaced (for example the monthly product a yearly one replaced). When
a subscriber client is configured (`REVENUECAT_REST_API_V1_KEY`), the handler
therefore resolves the member's strongest remaining eligible entitlement from
a fresh subscriber snapshot, instead of trusting the event's product, for
`PRODUCT_CHANGE`, `EXPIRATION`, `CANCELLATION`, `REFUND`, `REFUND_REVERSED`,
`BILLING_ISSUE` with a future grace end, and any event whose plan differs from the
member's current purchased paid plan. The snapshot write uses the same per-user
cursor; a failed lookup, or a snapshot older than the event, returns
`502 REVENUECAT_SUBSCRIPTION_RECONCILIATION_FAILED` so RevenueCat retries.
Without the key, Starter/Pro events keep the event-based handling above,
unchanged. The Business rules are unchanged: a Business event that needs
reconciliation always uses the snapshot and answers `502` when no subscriber
client is configured.

Actionable subscription events must match
`REVENUECAT_SUBSCRIPTION_ENVIRONMENT` (default `PRODUCTION`) and a supported
store (`APP_STORE` or `PLAY_STORE`; `TEST_STORE` only with `SANDBOX`). Missing
or mismatched environment/store proof returns 202 with `ignored: true`, without
changing the subscription or cursor. This also applies to `EXPIRATION`,
`CANCELLATION`, and `REFUND_REVERSED`, so a sandbox expiration or refund cannot
cancel a production plan.

`TRANSFER` uses its own payload shape: `id`, `event_timestamp_ms`, and non-empty
`transferred_from` / `transferred_to` arrays. It does not require `app_user_id`
or `product_id`. Environment/store on this payload are optional; trusted
subscriber readback supplies purchase proof instead. The handler queries each
distinct existing active PostDee user in both arrays before applying changes.
An eligible remaining paid entitlement is retained; otherwise only that user's
matching RevenueCat subscription is canceled. Unknown or deleting users are
skipped, never created. Each write uses the existing owner mutation barrier
and atomic per-user cursor with the subscriber observation timestamp.
There is no cross-user transaction; retry delivery safely reconciles a partial
application. The destination receives access only when its readback proves it.
Lookup/configuration failures and snapshots older than the transfer are
retryable errors and do not fabricate a cancellation. Eligible but unmapped
entitlements remain a configuration error rather than a reason to revoke.
Bought extra account sets move with the same snapshots (their own marker);
an extra-sets entitlement is never an unmapped plan entitlement.

Paid extra account sets (2026-11-24, local candidate). An event is an
extra-sets event when its `product_id` or `new_product_id` is a
`postdee_extra_sets_<n>_monthly` product (with or without a base plan suffix),
or `entitlement_ids` holds the extra-sets entitlement and the product is no
plan. These are routed right after `TRANSFER`, before the add-on and plan
branches, recorded whatever `SOCIAL_EXTRA_SETS_ENABLED` says, and never touch
the plan or `User.lastRevenueCatEvent*`. Every type (`INITIAL_PURCHASE`,
`RENEWAL`, `PRODUCT_CHANGE`, `CANCELLATION`, `UNCANCELLATION`, `BILLING_ISSUE`
(still counts during grace), `EXPIRATION`, `REFUND_REVERSED`, ...) is settled
the same way: event `id`/`event_timestamp_ms` missing → `400
REVENUECAT_WEBHOOK_INVALID`; another environment or store → `202` with the
usual ignore codes; unknown or deleting member → `202 REVENUECAT_USER_NOT_FOUND`;
no REST key → `503 REVENUECAT_EXTRA_SETS_NOT_CONFIGURED`; otherwise the member
is re-read from RevenueCat (a failed or older read, or an unreadable
extra-sets subscription → `502 REVENUECAT_EXTRA_SETS_RECONCILIATION_FAILED`,
retried) and the stored row follows it. The answer is
`{ "status": "ok", "eventType", "ignored", "extraAccountSets": { "boughtSets",
"paidSets", "status", "periodEnd", "willRenew" } | null }`; after a 200 the
member's waiting PostProxy posts are checked at once.

A plan event's snapshot reconciliation ignores the extra-sets entitlement and
products (2026-11-24): a plan that expires while extra sets stay active now
gives BASIC instead of `502 REVENUECAT_SUBSCRIPTION_RECONCILIATION_FAILED` on
every retry.

### `POST /billing/revenuecat/resync`

Reconciles RevenueCat rights with PostDee's subscription store when
`BILLING_PROVIDER=revenuecat`. This authenticated endpoint accepts an
empty JSON body and always uses the authenticated PostDee/Firebase uid as
RevenueCat `app_user_id`; any user id
in the request body is ignored. Explicit mobile Restore calls RevenueCat
`restorePurchases` first, then this endpoint; SDK Restore is not a prerequisite
for the server lookup.

The implemented AI preflight uses this unchanged endpoint once per Generate
action only after a successful subscription GET denies AI access and RevenueCat is
enabled. It then performs a fresh GET and ignores the resync response's plan;
the fresh `canUseAiCaptions` value controls the unchanged paid gate and Pro frame
selection. Paid users, disabled RevenueCat and failed initial GETs skip resync.
Resync/fresh-GET failure keeps access closed with a Thai verification error and
manual retry. There is no purchase, SDK Restore, free grant or automatic retry
loop. Owner/generation/source guards and quotas remain. Automated checks pass;
the exact-source Staging APK is built and installed. Native Free/denied gating
and button usability pass; live HTTP sequencing and active-paid
reconciliation/generation remain unverified.

Subsequent Staging delivery (2026-10-09): exact-source CI `37918977276` passed
at `c8e463d`, and Render deploy `dep-db4ccku0tbcc73dtlasg` is Live. The installed
`24266aa` APK has the same runtime; no API contract, schema or environment
change accompanies this delivery. Live HTTP sequencing and active-paid AI
remain unverified; see the chronological audit receipt.

This preflight does not reconcile a later caption `402` after upload or retry
the AI provider.
The existing server subscriber lookup is bounded to 8 seconds; these ordinary
JSON calls keep the client deadline of 20 seconds per request.

Mobile does not report a completed store purchase as failed solely because
PostDee confirmation is unavailable. It shows pending confirmation and retries
receipt verification or subscription reads without a new purchase; backend
confirmation remains required to grant paid benefits. Failure to load the
initial current plan disables new purchases but leaves retry and Restore
available. These client states do not change this endpoint's response contract.
Pending confirmation survives paywall reopening only in a memory cache scoped
to the stable signed-in UID. Sign-out/account changes clear it and reject old
results; app restart requires Restore rather than a locally persisted receipt.

The backend requests the subscriber from RevenueCat API v1 using the server-only
`REVENUECAT_REST_API_V1_KEY`. It first filters purchase provenance from
`subscriptions[productId].is_sandbox` and `.store` against
`REVENUECAT_SUBSCRIPTION_ENVIRONMENT`. Missing/invalid proof is ineligible,
including for lifetime entitlements; production never accepts Test Store.
It maps eligible active Starter/Pro entitlements or products,
prefers Pro if both are eligible, preserves a lifetime entitlement, and respects
entitlement/subscription grace-period expiry. When RevenueCat returns no active
entitlement, only the matching `revenuecat:<uid>` subscription is deactivated;
paid access from another provider is left unchanged. A result containing only
ineligible purchases is treated as no eligible paid access. An eligible active but unmapped
entitlement is treated as configuration drift and never downgrades the user.

RevenueCat promotional grants do **not** grant Starter/Pro access in PostDee.
They are not a substitute for a verified store purchase: an entitlement lacking
boolean `is_sandbox` or a supported `store` is ineligible, even when its ID maps
to Pro/Starter or it has no expiry. If a fresh subscriber snapshot contains only
such promotional entitlements and no eligible purchase, resync applies
`CANCELED` to the existing matching `revenuecat:<uid>` subscription and returns
`plan: BASIC`; this is a cancellation, not an unmapped-entitlement 409. Existing
ordering protection still ignores stale/equal observations. Other-provider
subscriptions and separately granted admin trials are not canceled by this path.
Grant trial access through the PostDee admin console instead, using the existing
trial-access configuration and audited owner-only trial command; do not grant
trials as promotional entitlements in the RevenueCat dashboard. `effectivePlan`
continues to report any valid admin trial separately from purchased access.

The subscriber response's positive integer `request_date_ms` advances the same
per-user ordering cursor used by webhooks, in the same serializable transaction
as the subscription change. A snapshot older than, or equal to, the stored
cursor is ignored and the response reports the effective stored plan instead of
claiming that stale snapshot was applied.
For an empty RevenueCat result, top-level `plan` is `BASIC` so the client does
not report a successful Restore; `effectivePlan` separately reports any access
that remains active from another provider. If an empty snapshot is stale,
top-level `plan` also reports that effective stored plan.

If RevenueCat omits `request_date_ms`, the client records the local API receipt
time as the observation timestamp. This fallback requires synchronized server
clocks: clock skew can temporarily make a legitimate webhook appear older.
Distinct observations with the same millisecond timestamp are deliberately
treated as equal, so the later arrival does not overwrite the committed state.

Request:

```http
POST /billing/revenuecat/resync
Authorization: Bearer <Firebase ID token>
Content-Type: application/json

{}
```

Paid response example:

```json
{
  "status": "ok",
  "plan": "PRO",
  "subscription": {
    "userId": "firebase-user-id",
    "plan": "PRO",
    "status": "ACTIVE"
  }
}
```

The route has a fixed limit of 10 requests per 10 minutes per account per API
instance. Errors are:

- `401` when the user is not authenticated.
- `409 REVENUECAT_ENTITLEMENT_NOT_MAPPED` when RevenueCat reports active access
  that does not match the configured Starter/Pro ids; the existing plan is kept.
  An active extra-sets entitlement never counts here (2026-11-24): with only
  extra sets active the answer is 200 with `plan: "BASIC"`.
- `429` when the restore/resync limit is exceeded.
- `501 REVENUECAT_RESYNC_NOT_CONFIGURED` when the server REST key is absent.
- `502 REVENUECAT_RESYNC_FAILED` when RevenueCat cannot be queried or returns an
  invalid response. A provider failure leaves the existing local plan unchanged.

This route is distinct from the webhook: the webhook handles provider lifecycle
events, while resync repairs or confirms state after an explicit user Restore.

Paid extra account sets (2026-11-24, local candidate): the same read also
reconciles the member's bought extra sets (an unreadable extra-sets
subscription fails the whole resync with `502 REVENUECAT_RESYNC_FAILED` before
any write). Only while the feature is on the answer adds
`"extraAccountSets": { "boughtSets", "paidSets", "status", "periodEnd",
"willRenew" } | null`.

### `POST /billing/store/verify`

Legacy direct Apple/Google store verifier. It activates Starter or Pro from a
mobile store purchase only in local mock mode (`BILLING_PROVIDER=mock` outside
production) or where a test injects a verifier. Production should use
RevenueCat webhooks instead of this custom verifier.
The current server entry point (`src/server.ts`) injects no Apple/Google
verifier, so outside local mock mode the route returns
`501 STORE_VERIFIER_NOT_CONFIGURED`. With `NODE_ENV=production` the API refuses
to start with `BILLING_PROVIDER=store` (`BILLING_PROVIDER=store is not allowed
when NODE_ENV=production: direct App Store / Google Play verification is not
wired into the server. Use BILLING_PROVIDER=revenuecat.`); outside production,
`BILLING_PROVIDER=store` still loads and the route still returns that `501`.

This path is monthly-only: it knows only the three `STORE_*_MONTHLY_PRODUCT_ID`
products below. Yearly products are sold only through RevenueCat (see
"Subscription products and billing periods").

Default product ids:

```env
STORE_STARTER_MONTHLY_PRODUCT_ID="postdee_starter_monthly"
STORE_PRO_MONTHLY_PRODUCT_ID="postdee_pro_monthly"
```

Android request:

```json
{
  "platform": "ANDROID",
  "productId": "postdee_starter_monthly",
  "purchaseToken": "google-play-purchase-token"
}
```

iOS request:

```json
{
  "platform": "IOS",
  "productId": "postdee_pro_monthly",
  "transactionId": "app-store-transaction-id"
}
```

Response:

```json
{
  "status": "ok",
  "purchase": {
    "provider": "mock-store",
    "platform": "ANDROID",
    "productId": "postdee_starter_monthly",
    "purchaseToken": "google-play-purchase-token",
    "verifiedAt": "2026-06-05T08:00:00.000Z"
  },
  "subscription": {
    "userId": "local-dev-user",
    "plan": "STARTER",
    "status": "ACTIVE"
  }
}
```

The backend stores a provider-neutral billing id:

- Android: `google-play:<purchaseToken>`
- iOS: `apple-app-store:<originalTransactionId>` when available, otherwise `apple-app-store:<transactionId>`

### `POST /billing/mock-success`

Activates Starter or Pro for local scaffold testing.
This endpoint is disabled in `NODE_ENV=production` and when `BILLING_PROVIDER`
is not `mock`.
`BILLING_PROVIDER=mock` is also rejected at startup when `NODE_ENV=production`.

Request:

```json
{
  "plan": "PRO"
}
```

Response:

```json
{
  "status": "ok",
  "subscription": {
    "userId": "local-dev-user",
    "plan": "PRO",
    "status": "ACTIVE"
  }
}
```

This endpoint is for local development only.

## Store Server Notifications

These endpoints support the legacy direct Apple/Google verifier path. The
preferred production billing path is RevenueCat.

### `POST /billing/google-play/notifications`

Receives Google Play Real-time Developer Notifications through a Pub/Sub push payload.

Requires `Authorization: Bearer <GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN>`.

Supported scaffold event types:

- `subscriptionNotification`
- `testNotification`
- `voidedPurchaseNotification`

The scaffold maps clear subscription events to entitlement state only when the purchase token was previously bound through `POST /billing/store/verify`.

Response:

```json
{
  "status": "ok",
  "event": {
    "provider": "google-play",
    "eventType": "SUBSCRIPTION_NOTIFICATION",
    "notificationId": "message-id",
    "notificationType": "4",
    "productId": "postdee_pro_monthly",
    "purchaseToken": "purchase-token"
  }
}
```

### `POST /billing/apple/notifications`

Receives App Store Server Notification V2 payloads.

Request:

```json
{
  "signedPayload": "apple-signed-notification-payload"
}
```

The scaffold verifies the signed payload when Apple root certificates and app config are present, extracts transaction ids, and updates subscriptions that were previously bound through `POST /billing/store/verify`.
The current server entry point (`src/server.ts`) injects no decoder, so this
route returns `501 APPLE_NOTIFICATION_DECODER_NOT_CONFIGURED` to every request.

Response:

```json
{
  "status": "ok",
  "event": {
    "provider": "apple-app-store",
    "eventType": "DID_RENEW",
    "notificationId": "notification-uuid",
    "notificationType": "DID_RENEW",
    "subtype": null,
    "transactionId": "transaction-id",
    "originalTransactionId": "original-transaction-id"
  }
}
```

Current notification mapping highlights:

- Apple `DID_RENEW` activates the subscription.
- Apple `EXPIRED` expires the subscription.
- Apple `REFUND` expires the subscription.
- Apple `DID_FAIL_TO_RENEW` with subtype `GRACE_PERIOD` keeps the subscription active.
- Apple `DID_FAIL_TO_RENEW` without grace period marks the subscription as past due.
- Google Play cancellation, expiration, revocation, and voided purchase events can downgrade or expire known subscriptions.

## PostProxy Webhook

### `POST /webhooks/postproxy`

Receives PostProxy webhook deliveries (since 2026-11-22). Mobile does not call
this route. Handled event types:

- `platform_post.published`, `platform_post.failed`,
  `platform_post.failed_waiting_for_retry` and `media.failed`: publishing
  results, while the PostProxy publishing service runs (see "PostProxy
  publishing").
- `profile.disconnected` (since 2026-12-15): only with `origin: "automated"`
  (PostProxy deactivated the profile after the platform rejected its sign-in).
  `origin: "user"` covers every removal made from PostProxy's dashboard or API,
  including PostDee's own disconnects, transfers, group cleanup and account
  deletion, and changes nothing; so does a missing origin. The API finds this
  environment's PostProxy connection by `data.object.id` (the profile id);
  Staging and Production share one PostProxy account, so a profile this
  database does not hold, or whose `platform` disagrees, is acknowledged
  unchanged. It then reads the profile back (`GET /api/profiles/:id`): gone, it
  changes nothing; `active`, it clears the state; otherwise it stores
  `providerDisconnectedAt` with a compare-and-set and only the delivery that
  set it pushes the member (`social_connection_disconnected`), so a repeated
  delivery or a second API instance sends nothing. A read or write failure
  answers `500`, so PostProxy retries; an owner being deleted is acknowledged.
- `profile.connected` (since 2026-12-15): clears the stored state when the
  profile reads back `active`; no push.

Both PostProxy webhooks must be subscribed to `profile.disconnected` and
`profile.connected` for this to run; the subscription is the switch (no
environment variable). Subscribe only after both environments run this code.

- Auth: no user token. The route is public like the RevenueCat webhook and is
  covered by the global per-address rate limit. It verifies PostProxy's
  signature with `POSTPROXY_WEBHOOK_SECRET`.
- Headers: `Content-Type: application/json` and
  `X-Postproxy-Signature: t=<unix seconds>,v1=<hex>`. `v1` is
  HMAC-SHA256(secret, `<t>.<raw body>`) in hex; any matching `v1` is accepted.
  `t` must be at most 6 hours old and at most 5 minutes ahead (PostProxy's last
  retry comes about 2.6 hours after the first attempt). `X-Postproxy-Event` and
  `X-Postproxy-Delivery` are not trusted because they are not signed.
- Body: PostProxy's event envelope
  `{ "id": "whevt_...", "object": "event", "type": "...", "created_at": "...", "data": { "object": { ... } } }`.
- De-duplication uses the signed body `id`, stored in `ProviderWebhookEvent`
  (no payload is stored). A delivery already marked processed answers
  `{ "status": "duplicate" }` without running a handler; a delivery seen but not
  processed (an earlier attempt failed) runs again.
- Logs carry only the event type and delivery id.

Responses:

| HTTP | Body |
| --- | --- |
| 200 | `{ "status": "ok" }` (processed, or an event type without a handler) |
| 200 | `{ "status": "duplicate" }` |
| 400 | `POSTPROXY_WEBHOOK_PAYLOAD_INVALID` |
| 401 | `POSTPROXY_WEBHOOK_SIGNATURE_INVALID` or `POSTPROXY_WEBHOOK_TIMESTAMP_INVALID` |
| 500 | `POSTPROXY_WEBHOOK_HANDLER_FAILED` |
| 503 | `POSTPROXY_WEBHOOK_NOT_CONFIGURED` or `POSTPROXY_WEBHOOK_STORE_UNAVAILABLE` |

Errors use the standard `{ "status": "error", "code", "message" }` shape.

## Queue

### `GET /queue/jobs`

Returns queued publish jobs for the authenticated user in local memory mode.
Canceling or rescheduling a queued post also removes or replaces the matching
publish queue job.

Response:

```json
{
  "status": "ok",
  "jobs": []
}
```

Production direction:

```env
PUBLISH_QUEUE="bullmq"
POST_STORE="prisma"
DATABASE_URL="postgresql://..."
REDIS_URL="redis://localhost:6379"
```

`PUBLISH_QUEUE=bullmq` requires `POST_STORE=prisma` and `DATABASE_URL` because
the API and worker run in separate processes and must share post state through
PostgreSQL.

## Admin Console

The private administrator console is registered only when
`ADMIN_CONSOLE_ENABLED=true` (which also requires Firebase auth and
`TRIAL_ACCESS_ENABLED=true`); otherwise no `/admin` route exists and Express
answers 404. The
authenticated `/admin/api/*` routes are described below; their error codes are
listed under "Admin console" in the Error Code Reference above, and operating
notes are in [docs/ADMIN_CONSOLE.md](docs/ADMIN_CONSOLE.md).

The browser shell, its static assets and its public boot configuration need no
sign-in. Like every `/admin` response they carry `Cache-Control: private,
no-store`, `Referrer-Policy: no-referrer`, `Cross-Origin-Opener-Policy:
same-origin-allow-popups` and a restrictive `Content-Security-Policy`. They
share the API-wide per-IP rate limit (`429 RATE_LIMITED`); `/admin/api/*` adds
its own limit of 90 requests per minute.

| Route | Contract |
| --- | --- |
| `GET /admin` | The console HTML page |
| `GET /admin/config` | Public boot configuration read by `admin.js` on load: `{firebaseWeb: {apiKey, authDomain, projectId, appId}, environment}` from `ADMIN_FIREBASE_WEB_CONFIG` and `ADMIN_ENVIRONMENT` (`STAGING`, `PRODUCTION` or `LOCAL`). A local fixture preview test may add `previewToken`; startup refuses that outside `LOCAL` test mode. Owner/viewer UID lists and the cost rates are never included. No error codes |
| `GET /admin/assets/:name` | Fixed allowlist: names matching `admin(-[a-z]+)?.(js\|css)` (`admin.js`, `admin.css` and the extension page files such as `admin-costs.js`; `.js` as `text/javascript`, `.css` as `text/css`), and the Anuphan fonts `anuphan-regular.ttf` and `anuphan-semibold.ttf` (`font/ttf`, shared with profile-link images). Any other name, or a matching name with no file, returns a bare 404 without a JSON body. Assets are served `no-store`, so a deploy takes effect on the next load |
| `GET /admin/stickers/:id.svg` | The support chat sticker art (`image/svg+xml`, `Cache-Control: public, max-age=86400`, `nosniff`) for the ids listed under `GET /support/chat`, from `shared/support-stickers/`. Any other name returns a bare 404 |

### Administrator API (`/admin/api/*`)

Every `/admin/api/*` request needs a revocation-checked Firebase ID token for a
UID listed in `ADMIN_OWNER_UIDS` (owner) or `ADMIN_VIEWER_UIDS` (viewer).
Another signed-in user gets `403 ADMIN_ACCESS_DENIED`; a non-Firebase or
already-deleted identity gets a bare `403`. Every POST also needs the exact
configured `Origin` (`ADMIN_CONSOLE_ORIGIN`), `X-PostDee-Admin: 1` and a JSON
content type (`403 ADMIN_ORIGIN_REQUIRED`). Error bodies are `{ "code": "..." }`
only. "Recent sign-in" means a Firebase `auth_time` at most 15 minutes old
(`401 ADMIN_REAUTH_REQUIRED`); a viewer calling an owner route gets
`403 ADMIN_OWNER_REQUIRED`.

| Route | Who | What it does | Main errors |
| --- | --- | --- | --- |
| `GET /admin/api/session` | Owner, viewer | `{ role: "OWNER" \| "VIEWER", email, environment }`; the UID lists are never returned | none beyond access |
| `GET /admin/api/support/pending-count` | Owner, viewer | `{ count, checkedAt }`: conversations in `WAITING_TEAM` across all pages and filters (not an unread count). Needs no Origin header | `503 ADMIN_SUPPORT_UNAVAILABLE` |
| `POST /admin/api/view` | Owner, viewer | One read-only page (at most 50 rows) of `view`: `overview`, `members`, `posts`, `trials`, `channels`, `reports`, `audit`, `deletions`, `incidents` or `support`. Optional `query` (up to 120 characters; `deletions` matches an exact Firebase UID) and opaque `cursor` (up to 160); `posts` adds `status` and `platform`; `posts` and `reports` add `from`/`through` (inclusive UTC `YYYY-MM-DD`); `reports` adds `reportScope` (`ALL_ACCOUNTS` or `LATEST_TRIAL`, the default when omitted) and `csv: true` (the current page as CSV). `support` accepts `status` (`WAITING_TEAM`, `WAITING_MEMBER`, `CLOSED`) and `query` (email or name) and adds `bot: { provider, enabled, updatedAt }`; `incidents` lists every notice and adds `signals` (recent Sentry issues when `SENTRY_SIGNALS_TOKEN` is set). Responses carry `rows`, optional `total`, `nextCursor`, `note`, report `window`/`reportScope`/`summary`, `asOf` and `checkedAt` | `400 ADMIN_FILTER_INVALID`, `400 ADMIN_EXPORT_INVALID`, `503 ADMIN_DATA_UNAVAILABLE` |
| `POST /admin/api/member` | Owner, viewer | `{ userId }` → `{ member, checkedAt }`: details, purchased plan, separate trial, current UTC-month usage and the latest automatic group cleanup warnings and removals (`groupCleanupEvents`) | `400 ADMIN_FILTER_INVALID`, `404 ADMIN_MEMBER_NOT_FOUND`, `503 ADMIN_DATA_UNAVAILABLE` |
| `POST /admin/api/trials` | Owner, recent sign-in | Grants, extends or revokes a member's trial: `{ requestId (UUID), userId, expectedEmail, action: GRANT \| EXTEND \| REVOKE, plan: STARTER \| PRO \| BUSINESS, days: 7 \| 14 \| 30, expectedVersion (0 when there was no trial), reason (3-500 characters) }`. Runs inside the member's owner lifetime and commits the trial and its audit row together; replaying the same `requestId` returns the first result. Extensions keep the trial's plan and may reach at most 90 days ahead. Success: `{ status: "ok", trial: { userId, plan, startsAt, expiresAt, revokedAt, version } }` | `400 ADMIN_TRIAL_INVALID`, `404 ADMIN_MEMBER_NOT_FOUND`, `409 ADMIN_MEMBER_CHANGED`, `409 ADMIN_TRIAL_CHANGED`, `409 ADMIN_TRIAL_ALREADY_ACTIVE`, `409 ADMIN_TRIAL_NOT_ACTIVE`, `400 ADMIN_TRIAL_EXTENSION_LIMIT`, `409 ADMIN_REQUEST_CONFLICT`, `503 ADMIN_TRIAL_UNAVAILABLE` |
| `POST /admin/api/account-deletions` | Owner, recent sign-in | Deletes a member on their verified request: `{ requestId (UUID), userId, expectedEmail, reason (3-500 characters, no control characters, no `@`) }`. Stores a `PENDING` audit record without the member's email, then runs the same saga as `DELETE /account` without the member's own recent-sign-in check; a failed saga returns its status and `code` and keeps the record for a retry with the same `requestId`. A completed request replays `{ status: "ok", deletion }` without running again | `400 ADMIN_DELETION_INVALID`, `404 ADMIN_MEMBER_NOT_FOUND`, `409 ADMIN_MEMBER_CHANGED`, `409 ADMIN_DELETE_PROTECTED`, `409 ADMIN_REQUEST_CONFLICT`, `503 ADMIN_ACCOUNT_DELETION_UNAVAILABLE`, saga codes such as `503 ACCOUNT_DELETION_UNAVAILABLE` |
| `POST /admin/api/incidents` | Owner (no recent sign-in needed, so an owner can post during an outage) | Creates or updates a service notice: `{ action: CREATE \| UPDATE, id (UUID, made once per reviewed create and reused on retry), expectedVersion (UPDATE only, at least 1), title (3-80 characters, one line), message (3-500 characters, newlines allowed), titleEn and messageEn (optional English version, since 2026-12-08: same lengths, both or neither, blank counts as not given; an `UPDATE` without them clears them), platforms (unique subset of the four platforms; empty means the whole app), stage }`. `CREATE` takes an open stage (`INVESTIGATING`, `IDENTIFIED`, `MONITORING`); `UPDATE` may also send `RESOLVED`, which closes the notice for good. A retry that already landed returns the stored notice. Success: `{ status: "ok", incident }` | `400 ADMIN_INCIDENT_INVALID`, `409 ADMIN_REQUEST_CONFLICT`, `409 ADMIN_INCIDENT_LIMIT`, `409 ADMIN_INCIDENT_CHANGED`, `409 ADMIN_INCIDENT_RESOLVED`, `404 ADMIN_INCIDENT_NOT_FOUND`, `503 ADMIN_INCIDENT_UNAVAILABLE` |
| `POST /admin/api/support/thread` | Owner, viewer | `{ userId }` → `{ thread, messages, hasEarlier, member, checkedAt }`: the latest 200 messages (`byYou` marks the caller's own replies) and the member's id, email, name and purchased plan. Each message carries `kind` (`TEXT`, `STICKER`, `IMAGE`), a sticker's `sticker` id and a picture's `image: { id, width, height, expired }`; `thread.memberTyping` is true while the member typed within the last 8 seconds | `400 ADMIN_FILTER_INVALID`, `404 ADMIN_SUPPORT_THREAD_NOT_FOUND`, `503 ADMIN_SUPPORT_UNAVAILABLE` |
| `POST /admin/api/support/thread-state` | Owner, viewer | `{ userId, typing? }` → `{ thread: { lastMessageId, status, teamRequested, botEnabled }, memberTyping, checkedAt }`. The open chat calls it every 3 seconds and reloads the whole conversation only when `lastMessageId` or `status` changed; `typing: true` (sent while the reply box has text typed in the last 5 seconds) shows typing dots in the member's app for 8 seconds. Writes nothing else | `400 ADMIN_FILTER_INVALID`, `404 ADMIN_SUPPORT_THREAD_NOT_FOUND`, `503 ADMIN_SUPPORT_UNAVAILABLE` |
| `GET /admin/api/support/images/:imageId?userId=` | Owner, viewer | The bytes of a member's picture in that member's conversation, with its stored `Content-Type`, `Cache-Control: private, no-store`, `nosniff` and a `default-src 'none'; sandbox` CSP. The page keeps it as a blob URL only while the chat is open | `400 ADMIN_FILTER_INVALID`, `404 ADMIN_SUPPORT_IMAGE_NOT_FOUND`, `410 ADMIN_SUPPORT_IMAGE_EXPIRED`, `503 ADMIN_SUPPORT_UNAVAILABLE` |
| `POST /admin/api/support/reply` | Owner, viewer | `{ userId, id (UUID), body (1-1,000 characters) }`. Runs inside the member's owner lifetime, sets `WAITING_MEMBER`, clears `teamRequested` and, the first time the reply is stored, sends the member a `support_reply` push. A retry with the same `id` returns the stored reply. Success: `{ status: "ok", message }` | `400 SUPPORT_MESSAGE_INVALID`, `409 SUPPORT_MESSAGE_CONFLICT`, `404 ADMIN_SUPPORT_THREAD_NOT_FOUND`, `409 ADMIN_SUPPORT_MEMBER_DELETING`, `503 ADMIN_SUPPORT_UNAVAILABLE` |
| `POST /admin/api/support/close` | Owner, viewer | `{ userId, lastMessageId }`; closes only if no newer message arrived, clears `teamRequested` and switches Dot back on for the conversation. Success: `{ status: "ok", thread }` | `409 ADMIN_SUPPORT_THREAD_CHANGED`, `404 ADMIN_SUPPORT_THREAD_NOT_FOUND`, `400 SUPPORT_MESSAGE_INVALID` |
| `POST /admin/api/support/bot-settings` | Owner | `{ enabled }`: Dot's global switch. Success: `{ status: "ok", bot }` | `409 ADMIN_SUPPORT_BOT_UNCONFIGURED`, `400 ADMIN_FILTER_INVALID`, `503 ADMIN_SUPPORT_UNAVAILABLE` |
| `POST /admin/api/support/thread-bot` | Owner, viewer | `{ userId, enabled }`: turns Dot on or off for one conversation. Success: `{ status: "ok", thread }` | `400 ADMIN_FILTER_INVALID`, `404 ADMIN_SUPPORT_THREAD_NOT_FOUND` |
| `POST /admin/api/costs/report` | Owner (no recent sign-in needed) | Estimated cost and profit for one UTC month: `{ month? }` → the report described under "Cost and profit" below. Read-only | `400 ADMIN_FILTER_INVALID`, `503 ADMIN_COSTS_UNAVAILABLE` |
| `POST /admin/api/costs/settings` | Owner (no recent sign-in needed) | Saves the owner-typed monthly amounts: `{ expectedVersion, settings }` → `{ status: "ok", settings, settingsVersion, settingsUpdatedAt }` | `400 ADMIN_COSTS_INVALID`, `409 ADMIN_COSTS_CHANGED`, `503 ADMIN_COSTS_UNAVAILABLE` |
| `POST /admin/api/revenue/report` | Owner (no recent sign-in needed) | Estimated monthly revenue at the moment of the request: any JSON object (no filters) → the report described under "Revenue" below. Read-only | `400 ADMIN_FILTER_INVALID`, `503 ADMIN_REVENUE_UNAVAILABLE` |
| `POST /admin/api/growth/report` | Owner, viewer | Growth counts: `{}` or `{ days: 30 \| 90 }` → the report described under "Growth" below. Read-only | `400 ADMIN_FILTER_INVALID`, `503 ADMIN_GROWTH_UNAVAILABLE` |
| `POST /admin/api/health/report` | Owner, viewer | System health from PostDee's own database: exactly `{}` → the report described under "System health" below. Read-only | `400 ADMIN_FILTER_INVALID`, `503 ADMIN_HEALTH_UNAVAILABLE` |
| `POST /admin/api/capacity/report` | Owner, viewer | Plan sales switches, paying members per plan, the capacity alert checks and the team push mode (`alertPush`): exactly `{}` → the report described under "Capacity and sales" below. Read-only | `400 ADMIN_FILTER_INVALID`, `503 ADMIN_CAPACITY_UNAVAILABLE` |
| `POST /admin/api/capacity/settings` | Owner (no recent sign-in needed) | Saves the plan sales switches and capacity alert levels: `{ expectedVersion, settings }` → `{ status: "ok", settings, settingsVersion, settingsUpdatedAt }`, logged as `CAPACITY_SETTINGS_SAVE` | `400 ADMIN_CAPACITY_INVALID`, `403 ADMIN_OWNER_REQUIRED`, `409 ADMIN_CAPACITY_CHANGED`, `503 ADMIN_CAPACITY_UNAVAILABLE` |
| `POST /admin/api/capacity/alert-push` | Owner (no recent sign-in needed) | Which capacity alert levels are pushed to the team's phones: `{ mode: "ALL" \| "PROBLEM_ONLY" \| "OFF" }` → `{ status: "ok", alertPush: { mode, updatedAt } }`; a change is logged as `CAPACITY_SETTINGS_SAVE`, the same mode writes nothing | `400 ADMIN_CAPACITY_INVALID`, `403 ADMIN_OWNER_REQUIRED`, `503 ADMIN_CAPACITY_UNAVAILABLE` |
| `POST /admin/api/directory/search` | Owner, viewer | Advanced member search: filters and an optional `cursor` → one page of at most 50 members, described under "Advanced member search" below. Read-only | `400 ADMIN_FILTER_INVALID`, `503 ADMIN_DIRECTORY_UNAVAILABLE` |
| `POST /admin/api/directory/export` | Owner, recent sign-in | The whole filtered set as one CSV file (at most 50,000 members), logged as `MEMBER_EXPORT` before the file is sent | `400 ADMIN_FILTER_INVALID`, `403 ADMIN_OWNER_REQUIRED`, `401 ADMIN_REAUTH_REQUIRED`, `409 ADMIN_EXPORT_TOO_LARGE`, `503 ADMIN_DIRECTORY_UNAVAILABLE` |
| `POST /admin/api/notes/list` | Owner, viewer | `{ userId }` → `{ notes, limit: 100, checkedAt }`: the member's internal notes, newest first. Read-only | `400 ADMIN_FILTER_INVALID`, `404 ADMIN_MEMBER_NOT_FOUND`, `503 ADMIN_NOTES_UNAVAILABLE` |
| `POST /admin/api/notes/add` | Owner, viewer (no recent sign-in needed) | `{ id (UUID), userId, body }` → `{ status: "ok", note }`; stores the note and its `MEMBER_NOTE_ADD` log row together. A retry with the same `id`, member, author and body returns the stored note | `400 ADMIN_NOTE_INVALID`, `404 ADMIN_MEMBER_NOT_FOUND`, `409 ADMIN_NOTE_LIMIT`, `409 ADMIN_REQUEST_CONFLICT`, `503 ADMIN_NOTES_UNAVAILABLE` |
| `POST /admin/api/notes/delete` | Owner (any note), viewer (own notes only) | `{ id, userId }` → `{ status: "ok" }`; removes the note for good with its `MEMBER_NOTE_DELETE` log row | `400 ADMIN_FILTER_INVALID`, `404 ADMIN_NOTE_NOT_FOUND`, `403 ADMIN_NOTE_FORBIDDEN`, `503 ADMIN_NOTES_UNAVAILABLE` |
| `POST /admin/api/history/list` | Owner, viewer | The unified administrator history, newest first, 50 per page, described under "Unified history" below. Read-only | `400 ADMIN_FILTER_INVALID`, `503 ADMIN_HISTORY_UNAVAILABLE` |

Routes added by an admin extension (`AdminApiExtension` in
`apps/api/src/modules/admin/adminExtensions.ts`, added 2026-12-02) are installed
on the same `/admin/api` router after every built-in route, so they pass the
same rate limit, authentication, role and POST origin checks and cannot replace
a built-in path. The cost and profit routes were the first extension; the
revenue, growth and system health routes (added 2026-12-03) and the advanced
member search, member notes and unified history routes (added 2026-12-03, not
yet merged) are extensions too.

#### Admin action log (`AdminActionLog`, added 2026-12-03)

Completed administrator actions that have no audit table of their own are
written to one `AdminActionLog` table: `{ id, actorId (administrator Firebase
UID), kind, targetUserId (the member, or null), detail (JSON object, at most
2,000 characters), createdAt }`. `detail` never holds note text, money amounts
or exported rows. Kinds and what writes them:

| `kind` | Written by | `targetUserId` | `detail` |
| --- | --- | --- | --- |
| `STORE_PAGE_UNPUBLISH` | `POST /admin/api/store-pages/unpublish` | The page owner | `{ slug, reason }` |
| `INCIDENT_CREATE` | `POST /admin/api/incidents` `CREATE` | null | `{ incidentId, title, stage, platforms }` |
| `INCIDENT_UPDATE` / `INCIDENT_RESOLVE` | `POST /admin/api/incidents` `UPDATE` (`INCIDENT_RESOLVE` when the new stage is `RESOLVED`) | null | `{ incidentId, title, stage, platforms }` |
| `COST_SETTINGS_SAVE` | `POST /admin/api/costs/settings` | null | `{ version }` |
| `SUPPORT_BOT_SWITCH` | `POST /admin/api/support/bot-settings` | null | `{ enabled }` |
| `MEMBER_NOTE_ADD` / `MEMBER_NOTE_DELETE` | `POST /admin/api/notes/add` / `/notes/delete` | The member | `{ noteId }`; a delete adds `noteAuthorId` |
| `MEMBER_EXPORT` | `POST /admin/api/directory/export` | null | `{ rows, filters }` (the row count and the filters used, search text included) |
| `CAPACITY_SETTINGS_SAVE` | `POST /admin/api/capacity/settings` (added 2026-12-04) and `POST /admin/api/capacity/alert-push` | null | Settings save: `{ version, changes: [{ field, from, to }] }`: every changed setting as a dotted path such as `sales.PRO.mode`, `sales.PRO.cap` or `alerts.youtubePaid.watch` (no money amounts); `{ version, changesOmitted: true }` if the list would pass the size limit. Push mode change: `{ changes: [{ field: "alertPush.mode", from, to }] }` with no `version` (id `capacity-alert-push:v<n>`) |

How each route writes it:

- Store page takedowns, notices, cost and capacity settings saves and the Dot
  switch log best effort after the action succeeded: a failed log write is
  reported in the API log (`Admin action log write failed`, kind and actor
  only) and does not undo the action or change the answer. Notice rows have
  one id per notice version and cost and capacity rows one id per settings
  version (`cost-settings:v<n>`, `capacity-settings:v<n>`, `capacity-alert-push:v<n>`), so a replayed
  request is logged once.
- A note add or delete writes the note change and its log row in one database
  transaction; if either fails, neither is stored.
- An export is fail-closed: the file is sent only after its `MEMBER_EXPORT`
  row is written. If the write fails the answer is
  `503 ADMIN_DIRECTORY_UNAVAILABLE` and no file is sent; a refused export
  (`409 ADMIN_EXPORT_TOO_LARGE`) is not logged.

Rows about a member cascade from `User`, so account deletion removes them (like
`AdminTrialAudit`); rows without a member stay. The migration
`20261203100000_admin_notes_action_log` backfilled what existing tables still
knew, marked `detail.backfilled: true`: the creation and closing of each
service notice (current titles), the last Dot switch and the last cost settings
save. Earlier store page takedowns were only in the API log and are not in the
table. Trial changes (`AdminTrialAudit`) and operator account deletions
(`AdminAccountDeletion`) keep their own tables; the unified history merges all
three when it reads.

#### Advanced member search (`/admin/api/directory/*`, added 2026-12-03)

Both routes take the same filters. Every key is optional; a missing key or an
empty string means "not set". Any other key, a non-string value or a value
outside its choices is `400 ADMIN_FILTER_INVALID`.

| Filter | Values |
| --- | --- |
| `query` | Up to 120 characters, trimmed: part of the email or name (case-insensitive; `%`, `_` and `\` are literal), or the exact account id |
| `plan` | `BASIC`, `STARTER`, `PRO`, `BUSINESS`: the purchased plan in force (an `ACTIVE` `Subscription` whose `currentPeriodEnd` is `null` or after `asOf`; otherwise `BASIC`). An admin trial never changes it |
| `trial` | `ACTIVE`, `NOT_STARTED`, `ENDED` (revoked or expired; wins over not started), `NONE` (never had an admin trial) |
| `signedUpFrom`, `signedUpThrough` | Inclusive UTC days `YYYY-MM-DD` on `User.createdAt`; `signedUpFrom` may not be after `signedUpThrough` |
| `activity` | `ACTIVE_7D`, `ACTIVE_30D` (`lastActiveAt` within that many days before `asOf`), `INACTIVE_30D`, `INACTIVE_90D` (`COALESCE(lastActiveAt, createdAt)` older than that) |
| `channel` | `ANY` (at least one connection), `NONE`, or one platform: `TIKTOK`, `YOUTUBE_SHORTS`, `INSTAGRAM_REELS`, `FACEBOOK_REELS`, `THREADS`, or (since 2026-12-18) a reminder platform `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP` |
| `billing` | `PROBLEM`: the `Subscription` is `PAST_DUE`, or the extra account set subscription is `BILLING_ISSUE` and its period has not ended |
| `posts` | `SOME` or `NONE` |
| `notes` | `SOME`: the member has at least one internal note |

`POST /admin/api/directory/search` also takes `cursor` (up to 200 characters,
the opaque `nextCursor` of the previous page). Members are ordered newest
sign-up first (`createdAt` desc, then `id` desc, served by the
`User_createdAt_id_idx` index) and paged by keyset, never by offset. Response:
`{ rows, total, totalCapped, nextCursor?, filters, asOf, checkedAt }`. `rows`
holds at most 50 members; `total` counts the matches up to 10,000 and
`totalCapped` is `true` when there are more; `filters` echoes the validated
filters (only the keys that are set). Each row: `{ id, email, displayName,
createdAt, lastActiveAt, paidPlan, paidExpiresAt, trial, trialStatus,
postCount, channelCount, channels, billingProblem, noteCount }`, where `trial`
is the member's admin trial (`{ userId, plan, startsAt, expiresAt, revokedAt,
version }`) or `null`, `channelCount` counts connections and `channels` lists
the distinct connected platforms in the order above. Each page and its total
come from one read-only snapshot at `asOf`.

`POST /admin/api/directory/export` (owner, recent sign-in) takes the filters
without `cursor`. When more than 50,000 members match, the API refuses after
one capped count with `409 ADMIN_EXPORT_TOO_LARGE`; otherwise it reads the set
in keyset batches of 1,000 (each its own read-only snapshot at the same
`asOf`), writes the `MEMBER_EXPORT` log row and answers `text/csv` with
`Content-Disposition: attachment; filename="postdee-members-YYYYMMDD.csv"`
(the UTC day). The CSV has a UTF-8 BOM, CRLF line ends, formula protection and
Thai headers, one row per member in the search order, with exactly these
columns (`directoryCsvColumns` in `adminDirectory.ts`): account id, email,
name, signed up (UTC), last active (UTC), purchased plan, plan ends (UTC),
trial status, trial plan, trial ends (UTC), post count, connection count,
connected platforms, payment problem, internal note count. It never contains
note text, phone numbers, photos, social account names, captions or payment
details. No match gives the header line only.

#### Member notes (`/admin/api/notes/*`, added 2026-12-03)

Internal notes administrators write about a member, stored in
`AdminMemberNote` (`{ id, userId, authorId, body, createdAt }`) and shown in the
member drawer. No member-facing route returns them; they cascade from `User`, so
account deletion removes them. `body` is trimmed, CRLF becomes LF, and it must
be 1-1,000 characters (counted in code points, also a database check) with no
control character other than a line break. A member has at most 100 notes
(`409 ADMIN_NOTE_LIMIT`); concurrent adds for one member wait for each other so
the limit holds. `id` is a UUID made by the browser once per draft, so a retried
save returns the stored note instead of adding a second one.

A note in a response is `{ id, body, createdAt, author: { id, role: "OWNER" |
"VIEWER" | null, you }, canDelete }`: `role` is `null` when the author is no
longer a configured administrator, `you` marks the caller's own notes, and
`canDelete` is `true` for an owner or the note's author.
`POST /admin/api/notes/list` returns at most 100 notes, newest first
(`createdAt` desc, `id` desc).

#### Unified history (`/admin/api/history/list`, added 2026-12-03)

Merges, at read time, trial changes (`AdminTrialAudit`), operator account
deletions (`AdminAccountDeletion`) and the admin action log, newest first, in
one read-only snapshot. Body (every key optional; an empty string means "not
set"):

| Key | Values |
| --- | --- |
| `category` | `TRIAL`, `ACCOUNT_DELETION`, `STORE_PAGE` (`STORE_PAGE_UNPUBLISH`), `NOTICE` (`INCIDENT_*`), `SETTINGS` (`COST_SETTINGS_SAVE`, `SUPPORT_BOT_SWITCH`, `CAPACITY_SETTINGS_SAVE`), `NOTE` (`MEMBER_NOTE_*`), `EXPORT` (`MEMBER_EXPORT`) |
| `actor` | `ME`: only the caller's own actions |
| `query` | Up to 120 characters, trimmed: the member's exact id, or part of their email or name. Account deletions match the exact stored UID only (the member no longer exists) |
| `from`, `through` | Inclusive UTC days `YYYY-MM-DD`; `from` may not be after `through` |
| `cursor` | Up to 300 characters: the opaque `nextCursor` of the previous page |

Rows are ordered by time desc, then source (trial, deletion, log), then the
source's own id desc. Response: `{ rows, nextCursor?, asOf, checkedAt }` with at
most 50 rows, each `{ id: "<source>:<sourceId>", source: "TRIAL" | "DELETION" |
"LOG", kind, category, createdAt, actor: { id, role, you }, member, memberId,
detail }`. `kind` is `TRIAL_GRANT`, `TRIAL_EXTEND`, `TRIAL_REVOKE`,
`ACCOUNT_DELETION` or an action log kind; `category` is the category above, or
`OTHER` for an unknown log kind. `member` is `{ id, email, displayName }` or
`null` (always `null` for deletions and for log rows without a member).
`detail` is `{ plan, days, reason, before, after }` for a trial change,
`{ status, reason, lastErrorCode, completedAt }` for a deletion, and the stored
log `detail` otherwise.

#### Cost and profit (`/admin/api/costs/*`, added 2026-12-02)

Both routes are owner only: a viewer gets `403 ADMIN_OWNER_REQUIRED` and the
console shows viewers no navigation entry for the page. Every figure is an
estimate from recorded usage and the amounts an owner typed, not an invoice.
Money is rounded to 2 decimal places; `null` means "cannot be worked out" (an
amount not entered, or no members to divide by) and is never a hidden zero.

`settings` (the same shape in requests and responses):

```json
{
  "thbPerUsd": 34,
  "storeFeePercent": 15,
  "vatPercent": 7,
  "planPriceThb": { "STARTER": 199, "PRO": 299, "BUSINESS": 399 },
  "postingProvider": { "baseMonthlyUsd": 49, "includedGroups": 20, "extraGroupUsd": 2 },
  "lines": [
    { "id": "ai", "label": "...", "amount": null, "currency": "USD", "basis": "CAPTION_CREDITS" }
  ]
}
```

| Field | Rule |
| --- | --- |
| `thbPerUsd` | Number above 0, at most 1,000 |
| `storeFeePercent`, `vatPercent` | Number 0-100 |
| `planPriceThb.STARTER` / `PRO` / `BUSINESS` | Number 0-1,000,000 (Thailand reference monthly prices) |
| `postingProvider.baseMonthlyUsd`, `extraGroupUsd` | Number 0-10,000,000 or `null` (not entered) |
| `postingProvider.includedGroups` | Integer 0-100,000 or `null` |
| `lines` | At most 20, unique `id` |
| `lines[].id` | `^[a-z0-9-]{1,40}$` |
| `lines[].label` | 1-60 characters after trimming (stored trimmed), no control characters or line/paragraph separators |
| `lines[].amount` | Number 0-10,000,000 or `null` (not entered) |
| `lines[].currency` | `USD` or `THB` |
| `lines[].basis` | `FIXED`, `CAPTION_CREDITS`, `FREE_DELIVERIES`, `UPLOAD_BYTES` or `BOT_REPLIES` |

Every object must have exactly these keys; a missing or unknown key anywhere is
`400 ADMIN_COSTS_INVALID`. Until an owner saves, the API uses built-in starting
values (the example above, with four lines `ai` (`CAPTION_CREDITS`),
`free-posting` (`FREE_DELIVERIES`), `storage` (`UPLOAD_BYTES`) and `server`
(`FIXED`), all with `amount: null`) and reports `settingsSaved: false`. The
settings are one `AdminCostSetting` row (id `global`) and apply to every month
viewed.

`POST /admin/api/costs/settings` body: exactly `{ expectedVersion, settings }`.
`expectedVersion` is an integer of at least 0 that must equal the stored version
(0 when nothing is saved); otherwise `409 ADMIN_COSTS_CHANGED` and nothing is
written. Any other key, a non-integer or negative `expectedVersion`, or invalid
`settings` is `400 ADMIN_COSTS_INVALID`. A save raises the version by one and
answers `{ status: "ok", settings, settingsVersion, settingsUpdatedAt }`
(`settings` normalised, labels trimmed). The API logs
`Admin cost settings saved` with the actor id and the new version only, never
the amounts. A stored row that no longer validates is reported as not saved
(starting values, `settingsSaved: false`, `settingsUpdatedAt: null`) but keeps
its `settingsVersion`, so the next save with that version replaces it.

`POST /admin/api/costs/report` body: `{}` or `{ month }`. Only `month` is read;
`month` is `YYYY-MM` from `2026-01` to the current UTC month, and omitting it
means the current UTC month. Any other `month` value, or a body that is not a
JSON object, is `400 ADMIN_FILTER_INVALID`. The window is the UTC month
`[from, until)`; for the current month `until` is the request time. Response:

| Field | Meaning |
| --- | --- |
| `month`, `currentMonth` | The month reported and whether it is the current UTC month |
| `window` | `{ from, until, timezone: "UTC" }` (ISO-8601) |
| `asOf`, `checkedAt` | Time of the usage snapshot and of the answer |
| `settings`, `settingsSaved`, `settingsVersion`, `settingsUpdatedAt` | The settings used (see above); `settingsUpdatedAt` is `null` when not saved |
| `missing` | Ids not counted because no amount was entered: `posting-provider` and line ids |
| `members` | `{ total, active, paying }`. `total` is every account created before the window ends; `active` had activity, a post, a caption credit or a completed upload in the window; `paying` has a purchased Starter, Pro or Business plan now |
| `totals` | `{ costThb, costUsd, fixedCostThb, usageCostThb, revenueThb, profitThb, costPerMemberThb, costPerActiveThb, costPerPayingThb }`; the per-member figures are `null` when the count is 0 |
| `breakEven` | `{ payingNow, payingNeeded, contributionPerPayingThb, reason }`; `reason` is `NO_PAYING_MEMBERS`, `NEGATIVE_CONTRIBUTION` or `null`, and `payingNeeded` is `null` whenever `reason` is set |
| `provider` | Posting provider of paying members: `{ groupsUsed, includedGroups, extraGroups, baseThb, extraThb, averagePerGroupThb, extraGroupThb, freeDeliveries, paidDeliveries }`. `baseThb` is `null` when `baseMonthlyUsd` is `null`; `extraThb` is `null` when `extraGroupUsd` is `null` and groups exceed the included count (0 when none exceed it); `averagePerGroupThb` is `null` with no groups |
| `lines[]` | `{ id, label, basis, amountThb, amountUsd, units, perUnitThb, allocated: "USAGE" \| "FIXED" }`. A `FIXED` line has `units: null` and `perUnitThb: null`; a usage line reports its units in the window (gigabytes, 3 decimals, for `UPLOAD_BYTES`) and is `allocated: "FIXED"` when there were none. Amounts are `null` when not entered |
| `plans[]` | Always `BASIC`, `STARTER`, `PRO`, `BUSINESS` in that order: `{ plan, members, active, usageCostThb, revenueThb, contributionThb, usageCostPerMemberThb, revenuePerMemberThb, contributionPerMemberThb }` (per-member `null` with no members) |
| `top[]` | Up to 20 members with the highest usage cost above 0: `{ userId, email, displayName, plan, groups, captionCredits, freeDeliveries, paidDeliveries, uploadGb, botReplies, usageCostThb, revenueThb, contributionThb }` |
| `lossMakingPaying` | Paying members whose usage cost is above their estimated revenue |
| `notes` | Five fixed Thai notes on the estimate's limits |

How the figures are worked out: amounts in USD are converted with `thbPerUsd`.
The provider base and every `FIXED` line are fixed costs. Extra groups above
`includedGroups` cost `extraGroupUsd` each and are split by each member's
connected groups. A usage line is split in proportion to each member's units in
the window: `CAPTION_CREDITS` (`RealClipCaptionUsage` rows), `FREE_DELIVERIES`
(`PlatformPublish` rows with status `PUBLISHED` whose post's `publishProvider`
is not `POSTPROXY`, `null` included), `UPLOAD_BYTES` (`sizeBytes` of completed
`ManagedUploadSession` rows) or `BOT_REPLIES` (support messages sent by Dot);
with no units in the window it counts as fixed. `paidDeliveries` are the same
rows with `publishProvider = POSTPROXY` and are shown only. Revenue per member
is the plan's reference price, plus the reference price of the extra account
sets bought (active `ExtraAccountSetSubscription`), each divided by
`1 + vatPercent / 100` and multiplied by `1 - storeFeePercent / 100`; `BASIC` has
no plan revenue. The plan is the purchased plan now (an active `Subscription`
whose period has not ended, else `BASIC`); an admin trial does not change it.
Connected groups and extra sets are the current state, not the state during a
past month. `breakEven.payingNeeded` is the fixed cost plus free members' usage
cost, divided by the average contribution (revenue minus usage cost) of a paying
member, rounded up. The usage is read in one read-only snapshot with one grouped
query.

#### Revenue (`/admin/api/revenue/report`, added 2026-12-03)

Owner only: a viewer gets `403 ADMIN_OWNER_REQUIRED` and the console shows
viewers no navigation entry for the page. The body may be any JSON object; no
key is read. A body that is not a JSON object is `400 ADMIN_FILTER_INVALID`.
Every amount is an estimate: members times a Thailand reference price, not what
the app stores paid out. The plan prices, `vatPercent`, `storeFeePercent` and
`thbPerUsd` are the cost and profit settings above (one settings store serves
both routes), so a save through `POST /admin/api/costs/settings` changes the
next revenue report. "Gross" is the reference price (VAT included); "net" is
the price divided by `1 + vatPercent / 100` and multiplied by
`1 - storeFeePercent / 100`. Money and percentages are rounded to 2 decimal
places; a percentage is `null` when the whole it is taken of is 0.

The figures come from one read-only snapshot (RepeatableRead) at `asOf`. A
member counts only when `User.createdAt` is before `asOf`. "Paying" (a
purchased plan in force) means a `Subscription` with status `ACTIVE`, a plan
other than `BASIC` and `currentPeriodEnd` `null` or after `asOf`; an admin trial
never counts. Response:

| Field | Meaning |
| --- | --- |
| `asOf`, `checkedAt` | Time of the database snapshot and of the answer |
| `settingsSaved` | `false` while the cost settings are still the built-in starting values |
| `prices` | `{ planPriceThb: { STARTER, PRO, BUSINESS }, vatPercent, storeFeePercent, thbPerUsd }`: the values used |
| `members` | `{ total, paying, payingPercent }`: accounts created before `asOf`, paying members, and paying as a share of `total` |
| `monthly` | `{ grossThb, netThb, netUsd, plansGrossThb, plansNetThb, extraSetsGrossThb, extraSetsNetThb, netPerPayingThb, yearlyNetThb }`: plans plus extra account sets; `netUsd` is `netThb / thbPerUsd`; `netPerPayingThb` is `null` with no paying member; `yearlyNetThb` is `netThb` times 12 (a run rate, not a forecast) |
| `plans[]` | Always `STARTER`, `PRO`, `BUSINESS` in that order: `{ plan, members, priceThb, grossThb, netThb, sharePercent, dueIn7Days, dueIn30Days, lapsed30Days }`. `members` are paying members of that plan; `sharePercent` is the plan's share of `monthly.plansNetThb`; the last three are that plan's counts in `dueSoon` and `lapsed` |
| `extraSets` | `{ members, sets, grossThb, netThb, billingIssue, notRenewing, expired30Days }`. Counted: `ExtraAccountSetSubscription` rows with status `ACTIVE` and `periodEnd` `null` or after `asOf`; `sets` adds up `boughtSets`; the price is the reference price for that many bought sets (above the largest product, that product's price). `billingIssue`: `BILLING_ISSUE` rows whose period has not ended (not revenue). `notRenewing`: counted rows with `willRenew` false. `expired30Days`: rows no longer counted whose sets stopped in `(asOf - 30 days, asOf]` (an `EXPIRED` row stops at `lapsedAt`, else at the earlier of `periodEnd` and `updatedAt`; an `ACTIVE` or `BILLING_ISSUE` row whose period passed stops at `periodEnd`) |
| `dueSoon` | `{ members7Days, grossThb7Days, members30Days, grossThb30Days, list }`: paying members whose `currentPeriodEnd` is in `(asOf, asOf + 7 days]` and `(asOf, asOf + 30 days]`, with the gross amount. `list` holds up to 20 of the 7-day members, earliest end first |
| `lapsed` | `{ members30Days, grossThb30Days, list }`: members whose purchased plan (not `BASIC`) is not in force at `asOf` and ended in `(asOf - 30 days, asOf]`. The plan ended at `currentPeriodEnd` when the status is still `ACTIVE`, else at the earlier of `currentPeriodEnd` and `updatedAt` (a refund can leave `currentPeriodEnd` in the future). `grossThb30Days` is the monthly gross that went with them. `list` holds up to 20, latest end first |
| `dueSoon.list[]`, `lapsed.list[]` | `{ userId, email, displayName, plan, at, priceThb }`: `at` is the period end (for `lapsed`, when the plan ended) and `priceThb` the plan's reference price |
| `trials` | `{ activeNow, activeByPlan: { STARTER, PRO, BUSINESS }, activeNowPaying, ended30Days, ended30DaysPaying, conversion30DaysPercent, endedEver, endedEverPaying, conversionEverPercent }` from `AdminTrialAccess` (each member's latest trial). Active: not revoked and `startsAt <= asOf < expiresAt`. Ended: the earlier of `expiresAt` and `revokedAt` is in `(asOf - 30 days, asOf]`, or at or before `asOf` for `endedEver`. The `...Paying` counts are those members who are paying now; the conversion percentages are `...Paying` of the ended count |
| `notes` | Six fixed Thai notes on the estimate's limits |

#### Growth (`/admin/api/growth/report`, added 2026-12-03)

Owners and viewers. Counts only, no money. Body: `{}` or `{ days }`, where
`days` is `30` or `90` and defaults to `30`. Any other key or value, or a body
that is not a JSON object, is `400 ADMIN_FILTER_INVALID`.

Days are UTC days and weeks are UTC weeks starting on Monday. Windows are
half-open and end at `asOf`: a row exactly at `asOf` is not counted yet. A
member counts only when `User.createdAt` is before `asOf`, and every other row
only when its own time column is before `asOf`. The figures come from one
read-only snapshot. Percentages have one decimal and are `null` when the whole
is 0. Step definitions, used by `totals`, `funnel` and `weeks`:

- `signedUp`: the member exists at `asOf`.
- `ageConfirmed`: `User.ageConfirmedAt` before `asOf`.
- `connected`: a `SocialConnection` created before `asOf`.
- `posted`: a `Post` that is not `DRAFT` created before `asOf`.
- `delivered`: a `PlatformPublish` with status `PUBLISHED` whose
  `COALESCE(publishedAt, updatedAt)` is before `asOf` (draft deliveries
  included).
- `paying`: a `Subscription` with status `ACTIVE` and `currentPeriodEnd` `null`
  or after `asOf` (its plan is the plan in force; otherwise `BASIC`). An admin
  trial never counts.

Response:

| Field | Meaning |
| --- | --- |
| `asOf`, `checkedAt` | Time of the database snapshot and of the answer |
| `days` | `30` or `90`, the period used |
| `totals` | `{ signedUp, ageConfirmed, connected, posted, delivered, paying, onTrial }` over every member; `onTrial` has an `AdminTrialAccess` that is not revoked with `startsAt <= asOf < expiresAt` |
| `signups` | `{ last7, previous7, last30, previous30, change7, change7Percent, change30, change30Percent }`: members created in `[asOf - 7 days, asOf)`, `[asOf - 14 days, asOf - 7 days)`, `[asOf - 30 days, asOf)` and `[asOf - 60 days, asOf - 30 days)`; `change7` is `last7 - previous7` and `change7Percent` that change as a share of `previous7` (the same for 30) |
| `active` | `{ last24Hours, last7Days, last30Days, tracked, last7DaysPercent, last30DaysPercent }`: members whose `User.lastActiveAt` is in the last 24 hours, 7 or 30 days before `asOf`; `tracked` have any `lastActiveAt` before `asOf`; the percentages are of `totals.signedUp`. `lastActiveAt` is the first signed-in API request of the member's latest active UTC day |
| `series[]` | Exactly `days` entries, oldest first, the last being the UTC day of `asOf` (not complete yet): `{ day: "YYYY-MM-DD", signups, posts, deliveries, captions }`. `signups` by `User.createdAt`; `posts` by `Post.createdAt` (not `DRAFT`); `deliveries` are `PUBLISHED` `PlatformPublish` rows by `COALESCE(publishedAt, updatedAt)`; `captions` are `RealClipCaptionUsage` rows by `createdAt` |
| `seriesTotals`, `seriesPeaks` | `{ signups, posts, deliveries, captions }`: the sum and the largest day of `series` |
| `funnel[]` | The six steps in the order above: `{ step, cohort, cohortPercent, all, allPercent }`. `cohort` counts the members created from 00:00 UTC of `series[0].day` up to `asOf`; `all` equals the `totals` count; each percentage is of that group's `signedUp`. Each member's state at `asOf`, not an ordered path |
| `weeks[]` | The 8 weeks ending with the week of `asOf`, oldest first: `{ weekStart: "YYYY-MM-DD", signedUp, activeLast7Days, posted, paying, activePercent, postedPercent, payingPercent }`. Members are grouped by the week they were created; `activeLast7Days` is `lastActiveAt` in the 7 days before `asOf` (not during that week); the percentages are of the week's `signedUp` |
| `plans` | `{ BASIC, STARTER, PRO, BUSINESS }`: members by plan in force |
| `channels[]` | `{ platform, connections, members }`: `SocialConnection` rows created before `asOf` of members that exist at `asOf`, by platform, most connections first |
| `devices[]` | `{ platform, members }`: distinct members per `DeviceToken.platform` (upper-cased and trimmed; empty or missing is `null`), most members first, `null` last among equals |
| `languages[]` | `{ language, members }`: distinct members per `DeviceToken.language` (lower-cased and trimmed, `fil` counted as `tl`; empty or missing is `null`), ordered like `devices` |
| `membersWithDevice` | Distinct members with any `DeviceToken` created before `asOf` |
| `notes` | Five fixed Thai notes on these limits |

#### System health (`/admin/api/health/report`, added 2026-12-03)

Owners and viewers. The body must be an empty JSON object (`{}`); any key, or a
body that is not a JSON object, is `400 ADMIN_FILTER_INVALID`. The report reads
only PostDee's own database, in one read-only snapshot at `asOf`, and calls no
outside provider. Every count leaves out rows created after `asOf`. The levels
and the Thai wording are decided by the server (`computeHealthReport` in
`adminHealth.ts`, rules in `healthThresholds`). Response:

| Field | Meaning |
| --- | --- |
| `asOf`, `checkedAt` | Time of the database snapshot and of the answer |
| `overall` | `{ level, watch, problem }`: the worst check level (`OK`, `WATCH` or `PROBLEM`) and how many checks are at `WATCH` and at `PROBLEM` |
| `checks[]` | Always these ten first, in this order: `scheduled`, `publishing`, `failures`, `retrying`, `providerDeletes`, `uploads`, `webhooks`, `support`, `media`, `accountDeletions`; then, when the capacity alert report is wired (2026-12-04), one row per capacity check at `WATCH` or `PROBLEM` (id `capacity:<check id>`, for example `capacity:posts:YOUTUBE_SHORTS:PAID`, same level, Thai text, no items), or a single `capacity:unavailable` row at `WATCH` when that report could not be read. `overall` counts these rows too. Each is `{ id, title, level, value, detail, items }`, with Thai `title`, `value` and `detail`. `items` holds up to 10 rows, oldest first: `{ text, at, userId?, email? }`, where `at` is the ISO time the row has waited since; `userId` is left out when no member still exists for the row and `email` when there is none. `failures`, `providerDeletes` and `webhooks` have no items |
| `deliveries[]` | First `{ platform: "ALL", ... }` (always present), then each platform with at least one final result in the last 7 days, in the order `TIKTOK`, `YOUTUBE_SHORTS`, `INSTAGRAM_REELS`, `FACEBOOK_REELS`, `THREADS`, `SHOPEE_VIDEO`, `LAZADA_VIDEO`: `{ platform, published24h, failed24h, successPercent24h, published7d, failed7d, successPercent7d }`. `PUBLISHED` rows count by `COALESCE(publishedAt, updatedAt)` and `FAILED` rows by `updatedAt`, in `(asOf - 24 hours, asOf]` and `(asOf - 7 days, asOf]`. The success percentage is published of published plus failed, one decimal, `null` with no results |
| `failureReasons[]` | Up to 5 `{ reason, count }`, most first: the `errorMessage` of the newest (at most 500) `FAILED` rows of the last 24 hours, translated with the same fixed texts as the posts view (`adminPublishFailure`); an unknown or empty message becomes the fixed "no confirmed cause" text, never the raw provider message |
| `failureReasonsSampled` | `true` when the last 24 hours had more failures than the 500 read |
| `info[]` | Three `{ title, value, detail, at? }` lines: automatic account group warnings and removals (`SocialGroupCleanupEvent`) in the last 7 days; the latest post stats check (`PlatformPublish.statsCheckedAt` within the last 30 days, on a row published within 60 days; `at` is that time or `null`); and upload sessions started in the last 24 hours, completed out of total |
| `notes` | Four fixed Thai notes |

Checks (`healthThresholds`; "more than" is strict, "or more" includes the bound):

| `id` | Counts | `WATCH` | `PROBLEM` |
| --- | --- | --- | --- |
| `scheduled` | Posts more than 10 minutes past their time and not sent: in-process `QUEUED` posts without a `publishProvider` (due at `scheduledAt`, or `createdAt` for post now), and PostProxy posts whose `PENDING` `PlatformPublish` rows have no `providerPostId` (due at `providerDueAt`), one row per post | Any | Oldest more than 60 minutes late, or 10 or more |
| `publishing` | Posts more than 30 minutes without a result: in-process posts with `Post.status` `PUBLISHING` (since `updatedAt`), and PostProxy rows accepted by the provider (`providerPostId` set) still `PENDING` (since `providerDueAt`), one row per post | Any | Oldest more than 3 hours, or 10 or more |
| `failures` | Failed share of the 24-hour final results (`deliveries` row `ALL`) | 10% or more | 30% or more; `OK` with fewer than 20 results |
| `retrying` | PostProxy `PENDING` rows without `providerPostId` after 3 or more create attempts (`providerAttempts`), one row per platform | Any | 20 or more |
| `providerDeletes` | `PostProxyPendingDelete` rows (deletes still owed) | Oldest 24 hours or more | Oldest more than 72 hours |
| `uploads` | `ManagedUploadSession` rows `UPLOADING` whose `expiresAt` passed more than an hour ago, or `COMPLETING` since `COALESCE(operationStartedAt, updatedAt)` more than 15 minutes ago | Any | 10 or more |
| `webhooks` | `ProviderWebhookEvent` rows received in the last 24 hours, more than 10 minutes ago, not processed by `asOf` | Any | Oldest more than 2 hours, or 20 or more |
| `support` | `SupportThread` rows in `WAITING_TEAM`, waiting since the member's first message after the last team or Dot reply (else the thread's `updatedAt`) | Longest wait 12 hours or more | Longest wait more than 48 hours |
| `media` | Video files due for deletion more than 24 hours ago and not confirmed purged: `Post.mediaDeletedAt` without `mediaPurgedAt`, and `ReleasedPostMedia.claimedAt` without `purgedAt` (cancelled posts) | Any | Oldest more than 72 hours |
| `accountDeletions` | Deletions started more than an hour ago and not finished, one row per member: `AdminAccountDeletion` still `PENDING` (source `ADMIN`) and `ManagedUploadOwner` in `DELETING` (since `COALESCE(deletionAuthorizedAt, updatedAt)`) | Any | Oldest more than 24 hours |

A check with nothing in it is `OK`.

#### Capacity and sales (`/admin/api/capacity/*`, added 2026-12-04)

The admin page **ความจุและการขาย**. Owners and viewers read; only owners save.
The settings are one `AdminCapacitySetting` row (id `global`, migration
`20261204100000_admin_capacity_settings`, no member data); members see their
effect as `subscription.planSales` (see "Plan sales limits"). `settings` has
exactly these keys (anything else, anywhere, is invalid):

```json
{
  "sales": {
    "STARTER": { "mode": "OPEN", "cap": null },
    "PRO": { "mode": "CAPPED", "cap": 500 },
    "BUSINESS": { "mode": "CLOSED", "cap": null },
    "EXTRA_ACCOUNT_SETS": { "mode": "OPEN" }
  },
  "alerts": {
    "youtubePaid": { "watch": 300, "problem": 800 },
    "youtubeFree": { "dailyCap": 5, "watchPercent": 80 },
    "freeCredits": { "monthlyCredits": 20, "watchPercent": 80 },
    "otherChannels": { "watch": 1000, "problem": 3000 },
    "failures": { "watchCount": 10, "watchPercent": 10, "problemCount": 30, "problemPercent": 25 },
    "planCapWatchPercent": 90
  }
}
```

Plan `mode` is `OPEN`, `CLOSED` or `CAPPED`; `cap` is an integer
1-1,000,000 when `CAPPED` and `null` otherwise. Extra sets are `OPEN` or
`CLOSED`. Every count is an integer 1-1,000,000 and every percent 1-100;
`watch` is below `problem`, `failures.watchCount` is at most `problemCount` and
`watchPercent` at most `problemPercent`. The defaults are the values above with
every product `OPEN`.

`POST /admin/api/capacity/report` body: exactly `{}` (any key, or a body that
is not a JSON object, is `400 ADMIN_FILTER_INVALID`). The settings are read
from the store and the paying-member counts are read fresh, so the answer never
shows the 30/60-second member cache. Response:

| Field | Meaning |
| --- | --- |
| `checkedAt` | Time of the answer |
| `settings`, `settingsSaved`, `settingsVersion`, `settingsUpdatedAt` | The saved settings; until an owner saves, the defaults (every product open) with `settingsSaved: false`, `settingsVersion: 0` and `settingsUpdatedAt: null`. A stored row that no longer validates reads as the defaults but keeps its version |
| `plans[]` | `STARTER`, `PRO`, `BUSINESS` in that order: `{ plan, mode, cap, paying, trials, overshoot }`. `paying` uses the revenue page's rule (active, not Basic, period not ended); `trials` are active admin trials of that plan, never counted as paying; `overshoot` is `max(0, paying - cap)` for a `CAPPED` plan, else `0` |
| `extraAccountSets` | `{ mode }`: `OPEN` or `CLOSED` |
| `alertPush` | `{ mode, updatedAt }`: which capacity alert levels are pushed to the team's phones (see below). `ALL` with `updatedAt: null` until an owner saves, or when the stored row does not validate. A client that does not know this field may ignore it; a client that gets no `alertPush` (an older server) should show `ALL` |
| `report` | The capacity alert report `{ checkedAt, windowHours: 24, checks[] }` (each check `{ id, kind, platform, provider, plan, value, attempts, watchAt, problemAt, level, lastSentLevel, lastSentAt }`, see `capacityReport.ts`), or `null` when the server has no report reader |
| `reportError` | Present (`true`) only when the report reader failed; `report` is then `null` and the rest of the answer is unchanged |

`POST /admin/api/capacity/settings` (owner only; a viewer gets
`403 ADMIN_OWNER_REQUIRED`): exactly `{ expectedVersion, settings }`. Any other
key, a non-integer or negative `expectedVersion`, or invalid `settings` is
`400 ADMIN_CAPACITY_INVALID`; an `expectedVersion` other than the stored version
(0 when nothing is saved) is `409 ADMIN_CAPACITY_CHANGED` and nothing is
written. A save raises the version by one, clears the process's plan sales
cache at once (other API processes follow within their 30/60-second cache),
writes a `CAPACITY_SETTINGS_SAVE` action log row with the changed fields, logs
`Admin capacity settings saved` with the actor id and the new version, and
answers `{ status: "ok", settings, settingsVersion, settingsUpdatedAt }`.
Without a database (local preview) the routes run on memory settings, zero
counts and no report.

`POST /admin/api/capacity/alert-push` (owner only; a viewer gets
`403 ADMIN_OWNER_REQUIRED`): exactly `{ "mode": "ALL" | "PROBLEM_ONLY" | "OFF" }`.
Any other key, a missing or unknown `mode`, or a body that is not a JSON object
is `400 ADMIN_CAPACITY_INVALID`. `ALL` (the default) pushes `WATCH` and
`PROBLEM` checks, `PROBLEM_ONLY` only `PROBLEM`, `OFF` nothing; it changes only
the `team_capacity_alert` push, never the report above or the health page.
Last write wins (no version check). The same mode as stored answers at once
without a write or a log row; a change is saved, logged as
`Admin capacity alert push saved` with the actor id, mode and save count, and
written to the action log as `CAPACITY_SETTINGS_SAVE` (id
`capacity-alert-push:v<n>`, detail `{ changes: [{ field: "alertPush.mode", from, to }] }`).
Both answer `{ status: "ok", alertPush: { mode, updatedAt } }`. The mode is a
second `AdminCapacitySetting` row (id `alertPush`, `settings` `{ mode }`), never
a key of the `global` row, whose strict check would otherwise turn every plan
back on sale if the API were rolled back to code without this field. Migration
`20261207110000_admin_capacity_alert_push_row` lets the table's id check accept
that row and changes no data. The alert
monitor reads it once per check run (every 15 minutes); a level the mode does
not allow is skipped before it is recorded as pushed, and a run whose mode
cannot be read sends nothing.

With trial access on, an active trial raises the effective plan used by billing
and capability checks; `GET /billing/subscription` reports the purchase
separately as `purchasedPlan` (see that route and
`POST /billing/purchase-readiness`).

## Environment Variables

| Variable | Example | Purpose |
| --- | --- | --- |
| `NODE_ENV` | `production` | Runtime environment; production disables local mock shortcuts |
| `PORT` | `4000` | API port |
| `DATABASE_URL` | `postgresql://...` | PostgreSQL connection string |
| `DATABASE_CONNECTION_LIMIT` | unset | Prisma connection pool size for each API or worker process (1–100). Unset keeps Prisma's default, which follows the CPUs the host reports. Added to `DATABASE_URL` as `connection_limit`; a `connection_limit` already in the URL wins |
| `REDIS_URL` | `redis://localhost:6379` | Redis connection string for BullMQ |
| `AUTH_PROVIDER` | `mock`, `firebase` | Auth adapter |
| `FIREBASE_PROJECT_ID` | `postdee-prod` | Firebase project id |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | `{...}` | Firebase Admin service account JSON; when Firebase auth is selected, enables revoked-token checks even with deletion off and must match `FIREBASE_PROJECT_ID`. Also used for account deletion; keep secret |
| `FIREBASE_AUTH_DELETE_ENABLED` | `false`, `true` | Enables Firebase identity/account cleanup; requires the service account. Keep disabled until the shared-drain migration/all-process rollout and real Redis/provider/Firebase, legacy upload/OAuth and device cleanup acceptance pass |
| `PUSH_SENDER` | `mock`, `firebase` | Push sender adapter; keep `mock` until the Firebase sender is verified with the installed Admin SDK |
| `VIDEO_STORAGE` | `mock`, `r2`, `s3` | Temporary video storage adapter |
| `CLOUDFLARE_R2_BUCKET` | `postdee-video-temp` | R2 bucket name |
| `CLOUDFLARE_R2_ACCOUNT_ID` | `...` | Cloudflare account id |
| `CLOUDFLARE_R2_ACCESS_KEY_ID` | `...` | R2 S3-compatible access key id |
| `CLOUDFLARE_R2_SECRET_ACCESS_KEY` | `...` | R2 S3-compatible secret access key |
| `CLOUDFLARE_R2_ENDPOINT` | `https://<account>.r2.cloudflarestorage.com` | Optional custom R2 endpoint |
| `CLOUDFLARE_R2_UPLOAD_EXPIRES_SECONDS` | `300` | Signed upload URL lifetime; legacy retries request one fresh URL after explicit expiry, while multipart retries refresh only the affected part URL |
| `UPLOAD_PROTOCOL_MODE` | `legacy`, `dual`, `multipart` | Upload rollout mode; defaults to `legacy`, Staging uses `dual`, and Production uses strict `multipart`, which rejects old clients without the opt-in |
| `MULTIPART_UPLOAD_PART_SIZE_BYTES` | `16777216` | Server-selected managed multipart part size in bytes (16 MiB default) |
| `MULTIPART_UPLOAD_SESSION_EXPIRES_SECONDS` | `3600` | Managed multipart session lifetime in seconds |
| `UPLOAD_MAX_SIZE_BYTES` | `524288000` | Maximum declared upload size accepted by `POST /uploads` |
| `RATE_LIMIT_WINDOW_MS` | `60000` | API-wide rate limit window in milliseconds, keyed by client address |
| `RATE_LIMIT_MAX_REQUESTS` | `300` | Max requests per window per client address for anonymous requests, and per account for signed-in requests; exceeding returns `429` with code `RATE_LIMITED` (`GET /health` is exempt). Fixed route limits, some per account, are listed under Rate Limits and are not set by these variables |
| `RATE_LIMIT_ADDRESS_MAX_REQUESTS` | `3000` | Added 2026-11-18. Max requests per window from one address for requests carrying a sign-in token, and separately for store visitors. A flood ceiling for shared mobile-network addresses; unset, it never falls below `RATE_LIMIT_MAX_REQUESTS`, and startup fails if it is set below it |
| `AWS_REGION` | `ap-southeast-1` | Legacy S3 region |
| `AWS_S3_BUCKET` | `postdee-video-temp` | Legacy S3 bucket |
| `AWS_S3_UPLOAD_EXPIRES_SECONDS` | `900` | Legacy S3 signed upload URL lifetime |
| `CAPTION_PROVIDER` | `mock`, `gemini`, `openai` | Caption provider |
| `GEMINI_API_KEY` | `...` | Gemini API key |
| `GEMINI_CAPTION_MODEL` | `gemini-2.5-flash-lite` | Gemini caption model (Standard tier) |
| `GEMINI_CAPTION_SMART_MODEL` | `gemini-3.5-flash-lite` | Smart tier primary model (2 credits per generation) |
| `GEMINI_CAPTION_FALLBACK_MODEL` | `gemini-3.1-flash-lite` | Hedged backup for both tiers; `none` disables it |
| `GEMINI_CAPTION_HEDGE_DELAY_MS` | `8000` | A Standard primary stage running longer starts the backup |
| `GEMINI_CAPTION_SMART_HEDGE_DELAY_MS` | `16000` | The same for Smart, which reads video |
| `CAPTION_GENERATION_TIMEOUT_MS` | `55000` | Standard server deadline (minimum 8000; hedge must be 3 s shorter) |
| `CAPTION_SMART_GENERATION_TIMEOUT_MS` | `85000` | Smart server deadline |
| `AI_CAPTION_MAX_CONCURRENT` | unset (sized from memory) | Clip-caption requests that may hold media at once per API instance (1–64; 1–16 before 2026-12-07); extra requests get `503 AI_MEDIA_BUSY`. Since 2026-11-28, when unset the API sizes it at startup from the container memory limit Node reports: (limit − 250 MB) ÷ 80 MB, at least 1 and at most 64, so 3 on a 512 MB instance, 22 on 2 GB and 48 on 4 GB; 3 when the limit cannot be read. The ceiling of 64 stays inside the Gemini Tier 1 per-minute quota (4,000 requests and 4 M input tokens per model) at the measured 5,000–8,500 tokens per request. A request with a 15 MB clip and ten frames was measured at about 80 MB while the primary and backup models both send it. Startup logs `AI caption slots` with `slots` and `source` (`memory`, `setting` or `fallback`). Setting the key overrides the sizing |
| `AI_CAPTION_MEDIA_INPUT` | `inline` | `inline` downloads the clip and sends its bytes to Gemini; `url` sends its signed storage link for Gemini to fetch (about 8 MB per request instead of about 80 MB). Any other value stops startup. Since 2026-12-12 only tiers whose primary model is Gemini 3 or later get the link (Smart with the defaults); Standard on `gemini-2.5-flash-lite` still downloads the clip. Off until verified on Staging (2026-11-28) |
| `PUBLISH_MAX_CONCURRENT` | `4` | Posts the in-process publish scheduler publishes at once (1–32). Protects the publishing provider; a waiting publish holds no database connection |
| `AI_CAPTION_SMART_ENABLED` | `false` | Offers and accepts Smart captions; `true` on Staging and, since 2026-12-01, on Production |
| `POSTPROXY_TIKTOK_PRIVATE_ONLY` | `false` | With `SOCIAL_PUBLISHER=postproxy`: TikTok Direct Post is offered, accepted and sent to PostProxy as Only me (`SELF_ONLY`) instead of public. For PostDee's own TikTok app saved at PostProxy (BYOK) while TikTok has not audited it, because TikTok then refuses public posts. Turn it off once the audit passes |
| `TIKTOK_DIRECT_POST_ENABLED` | `false` | Offers and accepts member-chosen TikTok Direct Post; Staging only until the TikTok audit is approved. With `SOCIAL_PUBLISHER=postproxy` it governs public-only Direct Post through PostProxy the same way (since 2026-11-23). Inbox drafts are unaffected |
| `OPENAI_API_KEY` | `...` | Legacy OpenAI API key |
| `OPENAI_CAPTION_MODEL` | `gpt-4o-mini` | Legacy OpenAI caption model |
| `SUPPORT_BOT_PROVIDER` | `off` (default), `mock`, `openai`, `gemini` | Dot, the support-chat helper; `mock` is refused in production, `openai` requires `OPENAI_API_KEY` and `gemini` requires `GEMINI_API_KEY` (models: `GEMINI_SUPPORT_BOT_MODEL`, `GEMINI_SUPPORT_BOT_FALLBACK_MODEL`). Dot also needs an owner's switch in the admin console |
| `OPENAI_SUPPORT_BOT_MODEL` | `gpt-4o-mini` | OpenAI model used by Dot |
| `TRANSCRIPTION_PROVIDER` | `mock`, `openai`, `elevenlabs`, `disabled` | AI caption fallback and AI edit transcription provider. `disabled` builds no speech client, needs no key, and fails each transcription without downloading audio; Production uses it since 2026-11-24 because Gemini captions read the clip directly |
| `ELEVENLABS_API_KEY` | `...` | Server-only ElevenLabs Speech-to-Text API key |
| `ELEVENLABS_TRANSCRIPTION_MODEL` | `scribe_v2` | ElevenLabs batch transcription model |
| `ELEVENLABS_TRANSCRIPTION_KEYTERMS` | empty | Optional comma/newline-separated brand terms; blank avoids the provider keyterm surcharge |
| `WHISPER_MODEL` | `whisper-1` | Legacy OpenAI transcription model |
| `BILLING_PROVIDER` | `mock`, `store`, `revenuecat` | Billing verifier adapter; `NODE_ENV=production` refuses `mock` and `store` at startup, so production uses `revenuecat` |
| `REVENUECAT_WEBHOOK_AUTH_TOKEN` | `...` | Bearer token required by the RevenueCat webhook endpoint |
| `REVENUECAT_REST_API_V1_KEY` | `...` | Server-only secret used to read a subscriber during authenticated restore/resync |
| `REVENUECAT_SUBSCRIPTION_ENVIRONMENT` | `PRODUCTION` | Starter/Pro purchase environment, `PRODUCTION` or isolated `SANDBOX`; Test Store is never accepted in production |
| `REVENUECAT_STARTER_ENTITLEMENT_ID` | `starter` | RevenueCat entitlement mapped to Starter |
| `REVENUECAT_PRO_ENTITLEMENT_ID` | `pro` | RevenueCat entitlement mapped to Pro |
| `REVENUECAT_STARTER_PRODUCT_ID` | `postdee_starter_monthly` | RevenueCat product mapped to Starter |
| `REVENUECAT_PRO_PRODUCT_ID` | `postdee_pro_monthly` | RevenueCat product mapped to Pro |
| `REVENUECAT_BUSINESS_ENTITLEMENT_ID` | `business` | RevenueCat entitlement mapped to Business |
| `REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID` | `extra_account_sets` | Added 2026-11-24. RevenueCat entitlement of the paid extra account set products (`postdee_extra_sets_<n>_monthly`). Startup fails if it equals a plan entitlement or any plan, add-on or extra-sets product id, or if a plan/add-on id reuses an extra-sets product id |
| `REVENUECAT_BUSINESS_PRODUCT_ID` | `postdee_business_monthly` | RevenueCat product mapped to Business |
| `REVENUECAT_STARTER_YEARLY_PRODUCT_ID` | `postdee_starter_yearly` | Optional; RevenueCat yearly product mapped to Starter (default applies when unset) |
| `REVENUECAT_PRO_YEARLY_PRODUCT_ID` | `postdee_pro_yearly` | Optional; RevenueCat yearly product mapped to Pro (default applies when unset) |
| `REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID` | `postdee_business_yearly` | Optional; RevenueCat yearly product mapped to Business (default applies when unset). Startup fails if any yearly id equals a monthly or add-on id or maps to two plans |
| `BILLING_BUSINESS_ENABLED` | `false` | Offers new Business sales (`subscription.businessPlanOffered`; `businessPlanAvailable` also needs Business open in `planSales`); also needs `BILLING_PROVIDER=revenuecat` and `REVENUECAT_REST_API_V1_KEY` |
| `BILLING_ADDONS_ENABLED` | `false` | Enables new post/caption consumable sales after rollout verification; existing purchased balances remain usable by paid members |
| `REVENUECAT_ADDON_PRODUCT_ID` | `postdee_post100_caption50` | Consumable SKU, distinct from all Starter/Pro product identifiers |
| `REVENUECAT_ADDON_ENVIRONMENT` | `PRODUCTION` | Accept only the configured `PRODUCTION` or isolated `SANDBOX` purchase environment |
| `BILLING_ADDON_TIERS_ENABLED` | `false` | Offers the three replacement top-ups in `GET /billing/addons` `products`; the add-on sale switch must also be on |
| `STORE_STARTER_MONTHLY_PRODUCT_ID` | `postdee_starter_monthly` | Starter store product id |
| `STORE_PRO_MONTHLY_PRODUCT_ID` | `postdee_pro_monthly` | Pro store product id |
| `STORE_BUSINESS_MONTHLY_PRODUCT_ID` | `postdee_business_monthly` | Business store product id (the legacy direct-store path is monthly-only) |
| `GOOGLE_PLAY_PACKAGE_NAME` | `com.postdee.postdee_mobile` | Android package name; no longer read (verifier scaffold removed 2026-12-16) |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_KEY_JSON` | `{...}` | Was the Google Play verifier service account JSON; no longer read (verifier scaffold removed 2026-12-16) |
| `GOOGLE_PLAY_ACCESS_TOKEN` | `...` | Was an optional Google Play access token; no longer read (verifier scaffold removed 2026-12-16) |
| `GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN` | `...` | Bearer token required by the Google Play RTDN endpoint |
| `APPLE_APP_BUNDLE_ID` | `com.postdee.postdeeMobile` | iOS bundle id; no longer read (verifier scaffold removed 2026-12-16) |
| `APPLE_APP_STORE_ISSUER_ID` | `...` | App Store Server API issuer id; no longer read (verifier scaffold removed 2026-12-16) |
| `APPLE_APP_STORE_KEY_ID` | `...` | App Store Server API key id; no longer read (verifier scaffold removed 2026-12-16) |
| `APPLE_APP_STORE_PRIVATE_KEY` | `...` | App Store Server API private key; no longer read (verifier scaffold removed 2026-12-16) |
| `APPLE_APP_STORE_ROOT_CERTIFICATES_BASE64` | `...` | Root certificates for notification verification; no longer read (verifier scaffold removed 2026-12-16) |
| `APPLE_APP_APPLE_ID` | `1234567890` | Apple app id; no longer read (verifier scaffold removed 2026-12-16) |
| `APPLE_APP_STORE_ENVIRONMENT` | `sandbox`, `production` | App Store environment; startup still rejects other values, but it is no longer read (verifier scaffold removed 2026-12-16) |
| `TEMPLATE_STORE` | `memory`, `prisma` | Template and channel preset persistence |
| `POST_STORE` | `memory`, `prisma` | Post and platform publish record persistence in the API |
| `SUBSCRIPTION_STORE` | `memory`, `prisma` | Subscription persistence |
| `ANALYTICS_STORE` | `memory`, `prisma` | Retained historical analytics compatibility/cleanup; does not enable the retired summary route |
| `CAPTION_USAGE_STORE` | `memory`, `prisma` | Real-clip AI caption monthly usage persistence |
| `AI_EDIT_USAGE_STORE` | `memory`, `prisma` | AI editing monthly minute usage persistence |
| `PUBLISH_QUEUE` | `memory`, `bullmq` | Publish queue adapter; `bullmq` requires `POST_STORE=prisma` and `DATABASE_URL` |
| `SOCIAL_PUBLISHER` | `mock`, `disabled`, `postpeer` | Local fake success, explicit fail-closed staging/maintenance mode, or real PostPeer publishing. `disabled` makes readiness, post create, post reschedule, and publish-now return `503 SOCIAL_PUBLISHING_UNAVAILABLE`; cancel remains available |
| `SOCIAL_EXTRA_SETS_ENABLED` | `false`, `true` | Added 2026-11-24. Sells paid extra account sets and counts them toward the set limit (see "Paid extra account sets"). Takes effect only with `SOCIAL_MULTI_ACCOUNT_ENABLED=true`, `BILLING_PROVIDER=revenuecat` and `REVENUECAT_REST_API_V1_KEY`; otherwise it reads as off. Default `false`: every answer is as before. Extra-sets webhooks are recorded either way |
| `SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG` | `false`, `true` | Optional `PUBLISH_QUEUE=memory` activation guard. With `postpeer`, startup runs one atomic global aggregate count with status in `QUEUED` or `PUBLISHING` (including future schedules) before starting the scheduler or listening; a non-zero total or inspection failure blocks startup. Defaults to `false`; Staging sets `true` and Production is unchanged |
| `POSTPEER_API_KEY` | `...` | PostPeer API key for real social publishing |
| `POSTPEER_API_BASE_URL` | `https://api.postpeer.dev` | Optional PostPeer API host override |
| `POSTPEER_LEGACY_RECOVERY_FINGERPRINT` | 64 hex characters | Temporary one-user repair proof: `HMAC-SHA256(POSTPEER_API_KEY, "postdee-legacy-recovery:<firebase-user-id>")`; must be paired with the exact profile id and removed after refresh succeeds |
| `POSTPEER_LEGACY_RECOVERY_PROFILE_ID` | `...` | Exact PostPeer profile id allowed for the temporary legacy repair; must be paired with the fingerprint |
| `POSTPEER_TIKTOK_ACCOUNT_ID` | `abc123` | Operator PostPeer TikTok integration id used only when no per-user connection resolver is wired; forbidden in production |
| `POSTPEER_YOUTUBE_ACCOUNT_ID` | `abc123` | Operator PostPeer YouTube Shorts integration id used only when no per-user connection resolver is wired; forbidden in production |
| `POSTPEER_INSTAGRAM_ACCOUNT_ID` | `abc123` | Operator PostPeer Instagram Reels integration id used only when no per-user connection resolver is wired; forbidden in production |
| `POSTPEER_FACEBOOK_ACCOUNT_ID` | `abc123` | Operator PostPeer Facebook Page integration id for `FACEBOOK_REELS` (Page Reels only via `contentType: 'reel'`) used only when no per-user connection resolver is wired; forbidden in production |
| `POSTPROXY_API_KEY` | `...` | Optional, not set yet; server-only PostProxy key for the planned switch from PostPeer. Nothing uses it while `SOCIAL_PUBLISHER` has no PostProxy value |
| `POSTPROXY_API_BASE_URL` | `https://api.postproxy.dev` (default) | Optional PostProxy API origin override; must be a bare origin, https in production |
| `REMINDER_CHANNELS` | `off` (default), `on` | Reminder channels (see "Reminder channels"): `on` lets members add Instagram personal accounts and Facebook profiles or groups by name and post to them as reminders. Needs `PUBLISH_QUEUE=memory`, or startup fails. Pinned `off` in `render.yaml` and `render.staging.yaml`; reminders already scheduled still fire while it is off |
| `POST_STATS_SYNC` | `off` (default), `on` | Post stats on Home for paid plans (see "Post Stats"). `on` runs the hourly PostProxy stats sync and opens `/post-stats/*`; needs `SOCIAL_PUBLISHER=postproxy`, or startup fails. Not set on any service yet |
| `POSTPROXY_WEBHOOK_SECRET` | `...` | Optional, not set yet; secret PostProxy returns when the webhook is registered. Without it `POST /webhooks/postproxy` answers `503 POSTPROXY_WEBHOOK_NOT_CONFIGURED` |
| `TIKTOK_PUBLISHER` | `postproxy` (default), `direct` | Who handles TikTok. `direct` = PostDee's own TikTok app (Login Kit + Content Posting API) while YouTube, Instagram and Facebook stay on PostProxy; needs `SOCIAL_PUBLISHER=postproxy` and the four values below, or startup fails. Since step 2 (2026-11-26) TikTok connects through it (see "Direct TikTok connections"); since step 3 (2026-11-29) posts to a direct TikTok account are sent by PostDee's own TikTok app (see "Direct TikTok publishing") |
| `TIKTOK_APP_AUDITED` | `false` (default), `true` | Set `true` only after TikTok approved PostDee's app audit. While `false`, publishing options for direct TikTok accounts offer only `SELF_ONLY` (TikTok refuses other privacy levels from an unaudited app). Read only with `TIKTOK_PUBLISHER=direct` |
| `TIKTOK_CLIENT_KEY` | `...` | Client key of PostDee's TikTok app (Sandbox key on Staging). Required when `TIKTOK_PUBLISHER=direct` |
| `TIKTOK_CLIENT_SECRET` | `...` | Server-only client secret of that TikTok app (secret). Required when `TIKTOK_PUBLISHER=direct` |
| `TIKTOK_TOKEN_KEY` | base64 of 32 bytes | Secret AES-256-GCM key that seals stored TikTok tokens (`TikTokCredential`); startup fails unless it decodes to exactly 32 bytes. Losing or changing it means every member reconnects TikTok. Required when `TIKTOK_PUBLISHER=direct` |
| `TIKTOK_REDIRECT_URI` | `https://postdee.link/social-connections/tiktok/callback` | Login Kit redirect URI exactly as registered in the TikTok portal: absolute https (http only outside production), no query or fragment, under 512 characters, and the path must be `/social-connections/tiktok/callback` (the public callback route; the API host or the short-link host). Required when `TIKTOK_PUBLISHER=direct` |
| `TRIAL_ACCESS_ENABLED` | `false`, `true` | Lets active admin trials raise the effective plan; required by the admin console |
| `ADMIN_CONSOLE_ENABLED` | `false`, `true` | Registers `/admin`; requires `AUTH_PROVIDER=firebase` and `TRIAL_ACCESS_ENABLED=true` |
| `ADMIN_CONSOLE_ORIGIN` | `https://...` | Exact HTTPS origin every `/admin/api/*` POST must send (localhost HTTP outside production) |
| `ADMIN_OWNER_UIDS` | `uid1,uid2` | Comma-separated owner Firebase UIDs; at least one is required |
| `ADMIN_VIEWER_UIDS` | `uid3` | Comma-separated viewer Firebase UIDs |
| `ADMIN_FIREBASE_WEB_CONFIG` | `{"apiKey":...}` | Public Firebase Web config (`apiKey`, `authDomain`, `projectId`, `appId`); `projectId` must equal `FIREBASE_PROJECT_ID` |
| `ADMIN_ENVIRONMENT` | `STAGING`, `PRODUCTION`, `LOCAL` | Environment label shown by the console; `LOCAL` is refused in production |
| `ADMIN_COST_RATES_JSON` | `{"captionRequestUsd":0.01,...}` | Optional USD estimates (`captionRequestUsd`, `editMinuteUsd`, `postUnitUsd`) for report `estimatedUsd`; null without it. The cost and profit routes (`/admin/api/costs/*`) do not read it |
| `SENTRY_DSN` | empty | Opt-in API error reporting to a Sentry ingest DSN; empty disables it |
| `SENTRY_ENVIRONMENT` | `development`, `staging`, `production` | Required when `SENTRY_DSN` is set |
| `SENTRY_RELEASE` | `postdee-api@<commit>` | Optional safe release identifier |
| `SENTRY_SIGNALS_TOKEN` | `...` | Optional read-only Sentry token; lets Dot and the admin `incidents` view read recent unresolved issues. Needs `SENTRY_DSN` and `SENTRY_ENVIRONMENT` |
| `SENTRY_SIGNALS_WINDOW_MINUTES` | `30` | Issue look-back window, 5-240 minutes |
| `SENTRY_SIGNALS_PROJECT_IDS` | `123,456` | Extra numeric Sentry project ids to read besides the DSN's project |
| `MOCK_USER_ID` | `local-dev-user` | Default mock user id |

## Production Gaps

The following work is still required before production launch:

- Verify the per-user PostPeer connect/refresh and full publish-result flow with
  connected test accounts before enabling production user publishing; do not
  use shared `POSTPEER_*_ACCOUNT_ID` values in production. Apply the Phase 2
  migration/API first, verify `platformSettingsVersion: 1`, and inspect or drain
  queued legacy-null rows before releasing Mobile.
- Verify the new TikTok creator-info/privacy/consent/revision flow and the
  provider's TikTok audit approval before production/public Direct enablement.
  The successful read-only creator-info request alone is not audit evidence. Run controlled
  provider E2E for TikTok `INBOX_DRAFT` and Facebook `PAGE_DRAFT`; confirm the
  provider id/final state without exposing internal ids to clients.
- Complete YouTube compliance/provider verification for title, made-for-kids,
  synthetic-media disclosure, and Private/Unlisted/Public. The
  platform may keep non-private uploads Private until its API audit allows the
  requested visibility.
- Prove immutable target snapshots on immediate and scheduled posts: connection
  replacement/disconnect between review, commit, and worker execution must fail
  closed, while public APIs/logs must redact provider account/post ids.
- Store social access tokens securely only if direct platform APIs replace the
  PostPeer provider later.
- Complete provider-level R2 upload and cleanup testing.
- Close the completed-upload orphan path: a lost create-post response can make
  Mobile upload a new video/cover before an idempotent replay returns the old
  post. Persist/reuse completed remote keys or delete superseded objects, and
  verify the lifecycle rule against real R2 before launch.
- Account deletion is not production-safe. The implementation delivered to
  Staging implements
  durable operation tickets and an exclusive cleanup claim, with synthetic
  separate-process verification. For any other target environment, deliver the
  additive migration and every API/
  worker upgrade, quiesce/drain older binaries, and verify actual Redis/BullMQ,
  provider/Firebase cleanup and delayed OAuth/legacy signed-PUT effects before
  activation. Unknown outcomes and crashed claims require verified private
  reconciliation; elapsed time never authorizes destructive cleanup. No
  reconciliation endpoint or automatic ticket repair is implemented.
- Run the local-draft, stable-request replay, explicit destination, truthful
  status, future/14-day Starter and 30-day Pro limits, preservation of accepted
  queues after downgrades, and publish-now matrix on physical Android and iPhone
  release candidates and through controlled Staging provider E2E.
- Replace the in-app Privacy Policy and Terms working drafts with finalized,
  hosted legal text, and make Android/iOS backup plus Data Safety/App Privacy
  disclosures match app-owned draft video/cover storage.
- Test real-clip caption/transcription with real R2 videos, Gemini, and ElevenLabs before
  production launch. Mobile frame extraction/upload (up to 3 frames) is
  implemented and still needs real-device/provider verification.
- Apply and verify the Prisma `RealClipCaptionUsage` migration in production
  before selling paid AI caption quotas.
- Keep legacy AI review compatibility flags false while validating real-clip AI
  captioning and Pro ElevenLabs + Gemini editing.
- Validate Pro AI auto editing with ElevenLabs transcription, Gemini planning,
  minute quotas, top-up handling, mobile FFmpeg export, retries, and failure handling.
- Complete Firebase Google Sign-In and Phone Auth device testing.
- RevenueCat Test Store purchase and true Restore/resync E2E pass on the Android
  Emulator after the current backend was deployed and
  `REVENUECAT_REST_API_V1_KEY` was configured in Render Staging.
- The RevenueCat dashboard now has a Play Store app, Starter/Pro products,
  entitlements, the default offering, and a production Android public SDK key;
  a signed AAB is also ready. Still create the Play Console app/subscriptions,
  configure Google service credentials, open an internal-testing track, and run
  a real Google Play purchase/restore. Those steps are blocked until Play Console
  access is verified with a physical Android device; an Emulator is not accepted.
- Create the yearly products `postdee_starter_yearly`, `postdee_pro_yearly` and
  `postdee_business_yearly` in Google Play Console and App Store Connect (one
  App Store subscription group with the monthly ones), attach them to the
  existing RevenueCat entitlements, then run sandbox tests on a real device:
  fresh yearly, monthly → yearly, yearly → monthly, upgrade, downgrade, cancel,
  restore and refund.
- Add full RevenueCat renewal, cancel, refund, billing-issue, and notification
  replay coverage.
- Verify and activate the opt-in Sentry error reporter separately for each
  authorized API/worker environment. Audit logging and production monitoring
  beyond errors remain separate work (per-IP rate limiting is live via
  `RATE_LIMIT_WINDOW_MS` / `RATE_LIMIT_MAX_REQUESTS`).
