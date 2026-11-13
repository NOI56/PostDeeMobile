# Vietnamese and Filipino interface — 2026-11-13

Status: local candidate; final Mobile verification in progress. No Production change,
store upload, real-account publishing or shared-device update is part of this work.

## Scope

The owner requested Vietnamese and Filipino/Tagalog before other additional
interface languages, reviewed the plan, then authorized implementation. Keep Thai
and English working. Preserve drafts, selected videos, caption output language,
channel selection, schedules, account scope, billing and retired-feature gates.

The app's canonical interface codes are `th`, `en`, `vi`, `tl`. A phone's `fil`
preference is an alias for `tl`. The Flutter SDK bundled with the root checkout
includes Material, Cupertino and Widgets localizations for both `vi` and `tl`.
Caption output continues using its separate catalog and canonical `fil` code.

## Baseline and isolation

- Started after fetching `origin/main` at `79b1aa64f70b331699d10aa489e7f011aea42576`.
- The root checkout was on a stale branch with unrelated uncommitted work; none
  of it was reset, copied or included.
- Managed worktree: `C:/Users/stopp/.codex/worktrees/vietnamese-filipino-ui/PostDeeMobile`.
- Task branch: `codex/vietnamese-filipino-ui`.
- A subsequent fetch found PR #115's profile-mode Staging build. Fast-forwarded
  to `f49809d03c33f8ab33cd5deb9c64413d8d29d32a`, preserving the task's uncommitted
  changes and the new connection-screen behavior.
- Before the final build, main advanced to
  `1640f6f98cab8c9450e4dfd4443888b4609943d5` with the TikTok Direct Post server
  switch. The task was checkpointed and main merged, preserving its API/worker
  checks, Mobile closed-by-default guard, remembered-setting recovery and legal
  wording. The interrupted Mobile run is not counted as a full-suite pass;
  combined-source verification follows the merge.

## Implementation

1. Share one selectable-locale registry between preference loading, normalization,
   onboarding and Account. Preserve serialized preference writes and the guard
   against a late load overwriting a new explicit selection.
2. Extend existing feature localization helpers with Vietnamese/Filipino app-owned
   copy. Static copy has explicit translations; known dynamic UI templates keep
   their original values. Never walk or translate arbitrary Text widgets,
   customer captions, templates, shop content, account names or support messages.
3. Keep UI locale separate from spoken language and explicit AI output choice.
   Pass the full current UI language to device registration and caption requests.
4. Extend backend locale normalization, private push templates and public-page
   chrome while retaining old-client defaults and every existing CSP/cache rule.
   `DeviceToken.language` is already a nullable string; no schema/data migration
   is needed. API must be delivered before the corresponding Mobile build.
5. Use localized date labels with local wall-clock times and Gregorian years.
   Translate legal summaries faithfully without changing the legal policy or
   claiming that the drafts have been reviewed by a lawyer.

## Changed areas

- Mobile core: `postdee_ui_languages.dart`, `language_controller.dart`,
  `postdee_text.dart` and the explicit `postdee_copy_*.dart` catalogs; shared API
  notices, request locale forwarding and `postdee_date_format.dart`.
- Active app flows: auth/onboarding/shell, Home/Calendar, create-post/captions/
  splitting/review/publish/cover/preview/drafts, posts/templates, Account/billing,
  store-page editing, notifications and support. Built-in Privacy/Terms summaries
  get faithful full-body translations; custom documents remain unchanged.
- API: `shared/appLanguage.ts`, Prisma device-language reads, private push
  notifiers, public store-page localization/negotiation and the final caption
  UI-language fallback. Request shapes/error codes and publishing/billing rules
  are retained.
- Regression tests, current contract/product/architecture docs, history records
  and the shared UI skill/Claude pointer are updated together. No dependency,
  schema, environment, Production, store or account-data mutation.

## Verification record

- Red: three new controller cases reproduced fallback to English for `vi`, `tl`
  and the `fil` alias.
- Green: 25 initial core/controller tests, including persistence, aliases,
  API notice copy, dates, unknown-content preservation and Flutter delegates.
- Accessibility regression found: the full Filipino language label overflowed
  at 320 logical pixels and 2x text. The language button now wraps its text.
- Onboarding at 320 logical pixels/2x text and both themes, including a live
  language change without losing the step, now passes. Existing English login
  and onboarding behavior was retested; the later focused run passed 41 tests.
- Actual widget screenshots, loaded with the bundled Anuphan font, are stored
  outside the repository in the chat's visualization directory under
  `language-qa/step-1-{vi,tl}-2x-{light,dark}.png`.
- Pre-merge API suite on Node **22.23.3**: **4,272 passed / 88 skipped**,
  223 suites passed / 16 skipped (4,360 tests total). The skipped PostgreSQL
  suites remain opt-in; no hosted database was accessed. Typecheck, build,
  Prisma validation and seed/config TypeScript validation pass. The final route
  hash stayed unchanged during the API verification pipeline.
- Compiled-API smoke: **12 HTTP requests** over loopback, four languages,
  Filipino alias/regional exclusion, HTML/404 copy, owner content, `Vary`,
  `no-store` and CSP. In-memory fixture only; no external publishing or paid AI.
- Final create-post verification: **119 tests passed** across 13 files,
  including both new locales, both themes, 320px/2x, retained caption/selection,
  independent AI output language and fallback previews. Long preview intros and
  the platform preview heading now scroll instead of overflowing; the apply
  footer stays fixed. Whole-project Flutter analyze reports no issues.
- A read-only inventory checked 1,808 bilingual UI call/map sites against
  2,032 explicit copy keys/templates. The 16 remaining lexical findings are
  nested English singular/plural or countdown expressions; their resolved
  messages have explicit translations. Raw-content and template-placeholder
  regression tests protect against accidentally translating customer data.
- Independent reviews found and corrected unknown-message boundary gaps in
  store/billing/growth notices and alias/region/whitespace exclusions on public
  pages. Added tests reproduced each issue before the fix. Review found no
  additional provider activation, ownership or migration regression.
- After integrating main `1640f6f9`, added translations for its three closed
  Direct Post notices and failed-post reason, and retained the conditional
  Direct Post wording in both translated Terms summaries. New regressions went
  red before those copy additions, then the create-post/TikTok group passed
  **69 tests** and the account/legal/post-detail group passed **123 tests**.
  The tests retain main's fail-closed behavior and unchanged customer captions.
- Shared catalog generators validate 160 profile templates and 109 caption
  languages; their generator/CI-area regression group passed **69 tests**.

Remaining before completion: finish the full Mobile suite, inspect the final
diff, recheck main, and build/smoke-test the delivery candidate. Physical
device/iOS acceptance, native-speaker review and multilingual live-AI quality
must be reported separately from automated and rendered-widget evidence.
