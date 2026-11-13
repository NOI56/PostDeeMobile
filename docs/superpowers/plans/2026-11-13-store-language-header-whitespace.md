# Public store-page language header whitespace — 2026-11-13

Status: merged as main `fae242ff`; corrected Staging acceptance passed.
No environment, dependency, database or Mobile change.

## Baseline and problem

- Fresh task branch `codex/locale-header-whitespace` starts from verified
  `origin/main` `0cf486163a4219f1e2575172a0641d13f3980b3c`.
- Hosted read-only checks and the compiled local fixture agreed: the compact
  header `vi;q=0,*;q=1,en;q=0.8,th;q=0.7` selects Filipino, while the equivalent
  .NET-formatted header `vi; q=0.0, *; q=1.0, en; q=0.8, th; q=0.7` incorrectly
  selected English. Uppercase `VI` behaved the same way. Responses were dynamic
  with `no-store`; the problem reproduced without an external proxy.
- The existing negotiation dependency does not trim the quality parameter name.
  It reads ` q` as an unknown parameter and gives the range its default weight
  of 1. The existing explicit-exclusion guard still removed Vietnamese, but
  English then incorrectly tied the allowed wildcard languages.

## Correction and preserved behavior

- Normalize whitespace around the quality parameter name on an isolated request
  header view, and use the existing Express negotiation method for both the
  preference list and wildcard candidates. The original incoming headers remain
  unchanged. Missing headers retain their original path.
- Preserve the existing ordering, regional-language folding, `fil`/`tl` aliases,
  explicit-zero exclusions and English fallback. Do not replace the negotiation
  algorithm or add a dependency.
- Only app-owned public-page chrome and missing/unpublished/invalid-page 404 copy
  are localized. Owner-written names and link labels, `Vary: Accept-Language`,
  `Cache-Control: no-store` and CSP/nonce remain intact.
- No schema, migration, stored-data, authentication, entitlement, queue,
  publishing, provider, environment or Mobile change. This is an API-only deploy;
  already installed clients need no update or rollout dependency.
- The reference contract is updated in `API.md`. The high-level four-language
  product scope and architecture are unchanged.

## Validation

- Added 12 HTTP regression cases covering .NET-style headers, uppercase language
  and quality names, spaces/tabs, regional tags, positive quality order, equal
  quality/header order, wildcard behavior, Filipino aliases and original-header
  preservation. Every negotiation case checks the published page and all three
  missing/unpublished/invalid 404 paths; page checks retain owner text and headers.
- Before the correction: 7 failed / 61 passed. After the correction: all 68
  public-page language tests passed on pinned Node 22.23.3.
- Full API suite: 4,303 passed / 88 skipped (4,391 total), 223 files passed /
  16 skipped, on pinned Node 22.23.3 with two workers. Typecheck, build, Prisma
  validation and seed/config TypeScript verification passed. Main was fetched
  again before build and remained the verified baseline. Real database suites
  remained opt-in; no fixture was started and this patch has no database-model
  or repository change.
- Compiled loopback smoke passed 16 HTTP requests across four languages, regional
  tags and Filipino aliases, including the exact .NET-style header and positive
  weights with spaces. Published pages retained owner text, no-store, Vary and
  CSP, and missing-page copy followed the same selected language. The source
  route SHA-256 stayed unchanged throughout the full checks:
  `3b407b6ceb6151707d61f2f1e453089066ae8b21dba219603a7c9713c547104c`.
- Full-run and smoke output is in the ignored local artifact
  `artifacts/locale-header-whitespace-api.log`. `git diff --check` passed.
- Hosted verification of the corrected deploy belongs in the later Staging
  receipt below. No hosted write or real-account publishing test was performed.

## Integration

[PR #121](https://github.com/NOI56/PostDeeMobile/pull/121) head
`2e291259413cfcb374fec9291e3b2ce320646d56` passed
[CI 43453328132](https://github.com/NOI56/PostDeeMobile/actions/runs/43453328132)
before merging as `fae242ffe178784fcdf05eaecaeb3be9f96ec4c3`. Every file in the
merge matches the tested head. Backend API passed; Flutter Mobile was skipped
by design (`ci-changed-areas.mjs` reports `mobile=false`). The Mobile tree is
identical to PR #120's 6,330-pass head and the prepared Staging APK 12154.

## Hosted acceptance

[Deploy dep-dbris1rm8hqs73d6a1d0](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbris1rm8hqs73d6a1d0)
became Live from exact main `fae242ffe178784fcdf05eaecaeb3be9f96ec4c3` on
2026-11-13 at 22:36:01 Thailand time / 15:36:01 UTC. The PowerShell client that
reproduced the bug then passed the full 11-request Staging smoke, including its
normalized .NET-style wildcard header. Health, ready/database/queue, auth fencing,
four languages, aliases, explicit-zero exclusions, Vary and no-store passed.
Startup found 32 migrations with none pending; the deploy-window error log query
returned no application errors. No environment, Production or device change.
The complete receipt is in [STAGING.md](../../STAGING.md) and the
[language delivery record](2026-11-13-vietnamese-filipino-ui.md).
