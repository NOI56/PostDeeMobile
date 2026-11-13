# Vietnamese and Filipino interface — 2026-11-13

Status: implementation merged in PR #120/#121; corrected Staging API verified.
APK built, not installed. No Production change, store upload,
real-account publishing or shared-device update is part of this work.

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
- Main advanced again to `63079b3049a7e7618a3e9e44938909731ca70142` with only
  Staging/history documentation. Merged it as `c849d866`; the verified API tree
  and Mobile runtime source are unchanged by that merge.
- Integrated the later documentation-only main
  `1ec21114817cd1cdef7fe11398db097654dc125d` before pinning the build and PR head
  `8163aa1784f2eec34b244eda19ee45b44cb1f33e`. The build began only after another
  fetch and a successful main-ancestor check, with a clean worktree.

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
- iOS declares Vietnamese and Filipino (`fil`) in its bundle and Xcode project,
  with localized photo-library permission descriptions. Dart keeps canonical
  `tl` and normalizes the phone's `fil` preference. Native iOS execution still
  requires separate Mac/device acceptance.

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
- Combined API suite on Node **22.23.3**: **4,291 passed / 88 skipped**,
  223 suites passed / 16 skipped (4,379 tests total). The skipped PostgreSQL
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
- iOS native-locale/permission regressions went red before the bundle/resource
  patch, then passed. Both plist files parse and existing native keys are
  unchanged; PBX resource references and UTF-8 strings were checked. The later
  combined core/native/quota regression group passed **8 tests**. These checks
  do not replace a native iOS build.
- A Vietnamese billing-copy review clarified two notices so "monthly quota is
  used first" cannot be read as "use last month's quota". The new regression
  failed before the literal-only correction, then passed. Real Paywall widget
  checks passed **4 tests** across both new languages/themes at 320px/2x,
  including main plans and all three add-on sizes. Store-supplied currency
  strings remain verbatim; no purchase/provider call was made.
- The long local Mobile run finished with 6,320 passed / 17 skipped and three
  failed assertions sharing an obsolete Thai
  Privacy fixture that still named the internal chat helper. Only that obsolete
  name was removed from the fixture, retaining the full-document assertion.
  The complete Privacy/legal follow-up passed **31 tests**.
- Authoritative final-head [CI 43444910617](https://github.com/NOI56/PostDeeMobile/actions/runs/43444910617)
  completed successfully on `8163aa17`: **Mobile 6,330 passed / 17 skipped**,
  **API 4,291 passed / 88 skipped**, with analyze, typecheck, build, Prisma,
  generators and dependency-audit gates green. Both jobs were complete before
  PR #120 was merged.
- Hosted acceptance exposed a valid .NET-style header whose quality parameters
  contained whitespace. The existing negotiator read those weights incorrectly.
  A small API-only correction retained the same negotiator and original headers;
  see the [header work record](2026-11-13-store-language-header-whitespace.md).
  Its full API suite passed **4,303 / 88 skipped**, and its compiled HTTP smoke
  passed **16 requests**. [CI 43453328132](https://github.com/NOI56/PostDeeMobile/actions/runs/43453328132)
  completed successfully before PR #121 merged; Mobile was skipped by design for
  this API-only diff. Its Mobile tree is identical to the 6,330-test head.

## Source and APK receipt

- Feature [PR #120](https://github.com/NOI56/PostDeeMobile/pull/120) merged as
  `0cf486163a4219f1e2575172a0641d13f3980b3c`; every file matches tested head
  `8163aa1784f2eec34b244eda19ee45b44cb1f33e`.
- Header [PR #121](https://github.com/NOI56/PostDeeMobile/pull/121) merged as
  `fae242ffe178784fcdf05eaecaeb3be9f96ec4c3`; every file matches its tested head
  `2e291259413cfcb374fec9291e3b2ce320646d56`. No Mobile file changed.
- Guarded `build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi
  --build-number=8154` passed with Flutter 3.44.1 / Dart 3.12.1, Java 21 and
  Android SDK 36. The ABI offset makes the actual version code **12154**;
  `aapt` confirms `com.postdee.postdee_mobile.staging`, `0.1.0-staging`, x86_64,
  min SDK 24 and target SDK 36. APK size: **132,895,809 bytes**.
- APK SHA-256:
  `034f5c9abbd86539da4541e08f3c4311ad5e5f43695614ba163d4cda751cceea`.
  Signature verification passed; debug certificate SHA-256:
  `014e1d98cb4c6161015f33be988d9a9bc43575c3adcf9226f9f8ee6948380cdb`.
- Preserved read-only APK and generated `build-receipt.json` on the owner's
  machine under
  `D:/PostDeeMobile/.tools/task-artifacts/vietnamese-filipino-ui/8163aa1784f2eec34b244eda19ee45b44cb1f33e/`;
  APK filename: `postdee-staging-vi-tl-12154-x86_64-profile.apk`.
- The guarded helper used the checked-in Staging defines plus the existing
  ignored Test Store overlay; no key was copied or printed. API origin is
  `https://postdee-api-staging.onrender.com`; Firebase Auth is on, local mock auth
  off, Staging banner on, Test Store billing on, Sentry/experimental hooks off.
  The APK's compiled Firebase resource identifies the isolated Staging project
  `project-798caf7e-85b8-45e3-af7`, distinct from Production. AOT code and the
  bundled Anuphan fonts are present.
- No device was installed, launched or automated. Login, drafts, UID and storage
  were not touched. This APK targets an x86_64 emulator; it is not a store release.

Remaining acceptance: physical-device/native flow and OS push delivery, native
iOS build/permission dialogs, native-speaker review and multilingual live-AI
quality. No schema/data migration, dependency or environment change is required.

## Staging receipt

- Initial feature deploy `dep-dbrijc0u01pc73bc75m0` served main `0cf48616` at
  22:17:35 Thailand time (15:17:35 UTC). Hosted quality-weight checks found the
  valid-header whitespace issue described above; acceptance continued after
  the API-only correction instead of declaring that first deploy complete.
- Corrected [deploy dep-dbris1rm8hqs73d6a1d0](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbris1rm8hqs73d6a1d0)
  runs exact main `fae242ffe178784fcdf05eaecaeb3be9f96ec4c3`. Started
  **22:34:31 Thailand time / 15:34:31 UTC**, Live
  **22:36:01 Thailand time / 15:36:01 UTC** on 2026-11-13. The prior Live source
  was `0cf48616`; neither deploy changed an environment variable or Production.
- Post-deploy **11 read-only HTTP requests passed**: health 200; ready 200 with
  database/queue `ok` and `no-store`; unauthenticated posts 401; missing public
  pages in all four languages, `fil-PH`, `vi-VN`, explicit-zero alias exclusions
  and the .NET-style weighted wildcard header. Public responses retain
  `Vary: Accept-Language` and `no-store`. No authenticated request or data write.
- Startup logs show **32 migrations found / no pending migrations**, publishing
  startup with its existing guard, and listening on port 10000. No application
  error logs were returned for the corrected deploy window.
- Hosted smoke JSON is alongside the immutable APK as
  `staging-locale-smoke-fae242ff.json`; build/config/source receipt remains
  `build-receipt.json`. Published-page owner-content and CSP/nonce checks use
  the compiled loopback fixture; no hosted customer profile was created.
