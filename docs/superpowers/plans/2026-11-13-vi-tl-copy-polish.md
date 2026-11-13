# Vietnamese and Filipino copy review

## Request and baseline

The owner requested a detailed review of the added Vietnamese and Filipino UI,
correction of unnatural or misleading text, and delivery of the improvements.
Work began on a clean checkout of verified `origin/main`
`13de57abadf39efab21e16e0c74efdc55eb81af2`, with merge base equal to HEAD and
ahead/behind 0/0, on `codex/vi-tl-copy-polish`.

## Review method

- Read both translations in every one of the six explicit UI catalogs. Compare
  potentially ambiguous wording with the English key, the original Thai, the
  calling screen, and the actual behavior. Check duplicate-key precedence in
  the combined runtime catalog before changing a value.
- Also read the active Vietnamese/Filipino app-wide labels, all four built-in
  legal translations, native iOS permission strings, date labels, API push
  messages and public store-page labels. Leave already-clear wording intact.
- Keep familiar Filipino app terms such as `post`, `caption`, `account` and
  `I-save`; English borrowing alone is not a defect. Keep Vietnamese credit
  units explicit, distinguishing a balance from a count of posts.
- Use an independent second pass for changed wording. This is model-assisted
  editorial review, not acceptance by native-speaking reviewers.

## Corrections

- Scheduling limits explicitly refer to future days; caption editing requires
  more than one minute remaining before the scheduled time, not one minute
  spent editing. Credit notices say whether credits are deducted.
- Sponsored-content copy identifies `Only me` as an audience option. YouTube
  copy asks about intended children audiences without narrowing the concept
  to only the primary audience.
- Account, deletion and purchase notices name post/AI credit units and clarify
  subscription periods, access, and purchase confirmation without changing
  prices, quotas, expiry rules or entitlements.
- Vietnamese distinguishes uploading from downloading and describes a pill
  button by its shape. Filipino names clip sets, shared captions, preview
  volume and submitted posting requests in their app context.
- Help and legal copy use clear sentence structure while retaining all data
  disclosures, age/country limits, deletion caveats and provider categories.
  Active support chrome uses the generic AI-helper label in all four languages
  as required by the existing terminology policy; message bodies stay verbatim.
- The Filipino social-account-moved push names the reconnect page clearly.
  Mobile recognizes both the old and revised complete message templates when
  switching languages, preserving account names and rejecting unknown content.

## Behavior preserved

No API shape, schema, migration, dependency, environment variable, billing or
publishing behavior changes. Locale selection, saved drafts/input, customer
text, dates, AI output-language choice, platform permissions, feature gates and
retired-feature state remain as before. Public store and native permission copy
that already reads clearly is unchanged.

## Verification and delivery

- Catalog review covers 2,106 source entries (2,032 unique runtime keys), both
  translations per entry. Revised 167 runtime keys: 98 Vietnamese and 126
  Filipino values, including the four AI-helper key renames. Active shared
  labels, 12 legal paragraphs and the moved-account notice were reviewed and
  corrected separately. All placeholder occurrence counts match; no unexpected
  key loss, added numeric restriction or deleted file was found.
- The 14 meaning-focused tests failed on the old copy before the patch. The
  focused Mobile group then passed **95 tests**, including both themes at
  320px with 2x text, legal summaries, the four-language support chat and old/new
  notification round trips. A second group passed **111 tests** covering locale
  persistence, uploader, home, draft labels, customer-content boundaries and
  iOS resource declarations. These groups overlap in the core copy tests.
- `flutter analyze --no-pub` passed with no issues using Flutter 3.44.1 /
  Dart 3.12.1. API full suite passed **4,304 / 88 skipped** with two workers.
  The first unconstrained API run timed out in the unchanged 100-image catalog
  test; the complete bounded-worker rerun passed, without increasing a timeout
  or changing that test. Typecheck, build, Prisma validation and seed/config
  TypeScript checks passed. Database tests remain opt-in and were not enabled.
- Updated one stale support-layout expectation for the generic AI label. The
  layout suite passed **14 tests**, including added Vietnamese/Filipino cases
  in both themes at 2x text and existing English cases through 3x. Viewed
  captured Vietnamese light and Filipino dark screens with the bundled font;
  the revised explanatory copy wraps and scrolls, and chat data stays intact.
- Guarded Staging profile x86_64 APK **12155** built from clean source
  `6efcb04784d41b501f8413ba2070c9dd444baeaa`, after fetching and verifying main
  `13de57abadf39efab21e16e0c74efdc55eb81af2` as an ancestor. Package, version,
  signature, bundled fonts, AOT code and compiled Staging Firebase project were
  checked. Four revised phrases were also found in the compiled AOT binary.
  SHA-256: `3c4bc1a17da0929ce2abbc23cdf2af91f81e0d4da6f4419c216f6bb0a57599a8`;
  132,895,809 bytes. The read-only APK and `build-receipt.json` are under
  `D:/PostDeeMobile/.tools/task-artifacts/vi-tl-copy-polish/6efcb04784d41b501f8413ba2070c9dd444baeaa/`.
  The subsequent layout-test commit changes no Mobile runtime/build inputs.
- [PR #125](https://github.com/NOI56/PostDeeMobile/pull/125) head
  `a343b41ee673c537fa1f3cec1692e8f0fa66cd5c` passed the entire
  [CI 43464748806](https://github.com/NOI56/PostDeeMobile/actions/runs/43464748806)
  before merging: Mobile **6,350 passed / 17 skipped**, API **4,304 passed /
  88 skipped**, with analyze, typecheck, build, Prisma and the production
  dependency audit passing. Merge `2a4c51b49a389aee38130c42a23893b7ef6ca2a6`
  has the identical tree to that tested head. Main was freshly fetched before
  merge and delivery; the APK's Mobile runtime/build inputs are also identical
  to the merge. The first CI run `43463755275` was canceled after Backend API
  passed to replace the stale layout expectation; it is not merge evidence.
- Staging API deploy `dep-dbrkavu1egvs73cl96gg` is Live on the exact merge
  `2a4c51b49a389aee38130c42a23893b7ef6ca2a6` at **2026-11-14 00:16:08 ICT**
  (**2026-11-13 17:16:08 UTC**). Post-deploy read-only HTTP smoke passed all
  **11 requests**: health, database/queue readiness, unauthenticated protection,
  four public-page locales, aliases, exclusions and weighted negotiation.
  Logs show 32 migrations, none pending, successful startup guards and no
  application errors in the checked deploy window. The API/public HTML/content
  boundary also passed **16 compiled local HTTP checks** before delivery.
  No schema migration or environment change was needed. See
  [Staging receipt](../../STAGING.md) for the previous deploy and full scope;
  `staging-locale-smoke-2a4c51b4.json` is beside the immutable APK receipt.

A native-speaker review, real-device/iOS acceptance, live AI output and
real-account publishing are not established by these checks. No shared device
or installed app has been touched.
