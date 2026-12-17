# Adding an interface language

Status: written 2026-11-29 with "step 0" (one language registry and
per-language tables with an English fallback). Planned next languages, in the
owner's order: Japanese (`ja`), then Indonesian (`id`). See `ROADMAP.md`
"Global Readiness Plan".

Japanese progress (2026-12-03): selectable in every build, Production
included (owner decision 2026-12-03, together with opening Japan as a market).

- Done: steps 1-8 (iOS `ja` bundle localization and `ja.lproj` permission
  strings were added 2026-12-03), 10 (catalog tests in
  `test/japanese_ui_copy_test.dart`), 11, 12 and 13 (Japan's phone code, store
  prices and the seller notice). The website front page has Japanese too. The
  working files (glossary, translation chunks, checks and the Dart generator)
  are outside the repository in `E:/PostDeeWork/ja-work`.
- Open: step 9 (layout check on a small phone with the system Japanese font),
  native review of the machine translation, and the lawyer's answers for Japan
  (`docs/LEGAL_REVIEW_QUESTIONS.md`). The owner chose to offer Japanese before
  these, knowing the translation is unreviewed.

Spanish and Portuguese progress (2026-12-09): Latin-American Spanish (`es`,
"Español", neutral wording with `tú`) and Brazilian Portuguese (`pt`,
"Português (Brasil)", `você`) are selectable in every build, Production
included, and on every website host (owner decision 2026-12-09, together with
opening thirteen Latin-American countries). From 2026-12-03 to 2026-12-09
they were a Staging-only preview: the registry had
`selectable: AppConfig.isStagingBuild`, and the website head script
(`web/index.html`) offered them only on `staging.postdee.link`, its Pages
address and local hosts, while `web/site/site.js` removed their picker
entries everywhere else. The release was the worked example of step 16:

- **App:** the two registry entries lost their `selectable` argument (so
  they default to `true`) and the registry no longer imports `AppConfig`.
  The registry and language tests now expect seven selectable languages.
- **Website:** the head script's host check and the `data-staging-languages`
  attribute were removed; `es` and `pt` sit in the same `supported` table as
  the other languages, and `site.js` no longer removes picker entries or
  refuses a language. The website has no Staging-only language switch any
  more: a language with a table in `copy.js` and the head script shows on
  every site.
- **API:** nothing to deploy for the languages themselves; `APP_LANGUAGES`
  has had `es` and `pt` since 2026-12-03, and the Production API has carried
  them since its 2026-12-05 deploy (main `e725e2ea`). As with Japanese,
  `wildcardPageLanguages` (now in
  `apps/api/src/modules/linkInBio/linkInBioPageLanguage.ts`) stays `en`,
  `th`, `vi`, `tl`: a visitor sees a Spanish or Portuguese store page after
  naming the language.
- **Markets (step 13 and beyond):** phone verification countries, Play
  prices and the legal country list were opened in the same change; see
  `ROADMAP.md`, "Global Readiness Plan". The `es-419` and `pt-BR` store
  listing texts are drafts in `docs/PLAY_STORE_LISTING.md`.

- Done: steps 1-7, 9 (Anuphan covers both; onboarding checked at 320 dp and
  2x text in `test/spanish_portuguese_widgets_test.dart`), 10 (catalog and
  table checks in `test/spanish_portuguese_ui_copy_test.dart`), 11, 12 and
  16 (above; `wildcardPageLanguages` left as it is, as for Japanese). Each
  catalog is split into three files to stay under the file size budget:
  `postdee_copy_es.dart` spreads `postdee_copy_es_create.dart` (create-post,
  trim, clip editor, Threads) and `postdee_copy_es_account.dart` (the
  rest); Portuguese has the same `_pt` files. The working files (glossary, translation chunks, checks and the
  Dart generator) are outside the repository in `E:/PostDeeWork/es-pt-work`.
- Not done: step 8 (iOS). `Info.plist` (`CFBundleLocalizations`) does not
  declare `es`/`pt` and there are no Spanish or Portuguese `.lproj`
  permission strings; iOS has no store release yet.
- Open: native review of the machine translation, a layout check on a real
  small phone, entering the store listings (step 13), the lawyer's answers
  for the new countries (step 14, `docs/LEGAL_REVIEW_QUESTIONS.md` group M),
  and step 15. The owner chose to offer both languages before these, knowing
  the translations are unreviewed. Customers get them with app build 2021,
  the first store build that offers them.

The interface language is separate from the AI caption output language
(`caption_language_catalog.generated.dart`), which already covers 109
languages. This guide is only about the app's own screens, pushes and the
public store page.

## How it works

- **One registry:** `apps/mobile/lib/core/localization/postdee_ui_languages.dart`
  lists every interface language (`code`, `nativeName`, `aliases`,
  `selectable`).
  - **The picker:** it shows only selectable languages.
  - **Startup:** phone preferences and saved choices normalize only to
    selectable languages.
  - **Per-language tables:** they are keyed by the canonical code, and a
    language without an entry falls back to English.
- **App copy:**
  - Screens call `postDeeText(context, thai, english)`.
  - Thai is written inline at the call site, and English is the source text.
  - Every other language comes from a catalog in
    `postDeeUiTranslationsByLanguage` (`core/localization/postdee_text.dart`),
    keyed by the English message. `{placeholders}` are filled with the same
    values.
  - Vietnamese and Filipino are still stored as `(Vietnamese, Filipino)` pairs
    in `postdee_copy_*.dart`. The pair map's keys are the master list of
    app-owned English messages.
  - A missing message shows English.
- **API:** `APP_LANGUAGES` in `apps/api/src/modules/shared/appLanguage.ts`
  must list the same codes and aliases as the app registry. An API test
  reads the Dart registry to check this.

## Steps

Keep the new language `selectable: false` until every step below is done. A
registered language that is not selectable can be translated and tested, but
customers cannot pick it. To let the owner try it first, use
`selectable: AppConfig.isStagingBuild` (as Japanese did from 2026-12-01 to
2026-12-03, and Spanish and Portuguese from 2026-12-03 to 2026-12-09):
Staging builds offer it, while tests and Production builds keep it hidden.
The website no longer has such a switch (see the Spanish and Portuguese
progress above).

### App

1. **Registry:** add `PostDeeUiLanguage(code: 'xx', nativeName: '...',
   selectable: false)`, plus `aliases` if phones send another code.
2. **Copy catalog:** create `core/localization/postdee_copy_xx.dart` with
   `const xxUiTranslations = <String, String>{ 'English message': 'translation', ... }`
   and add `'xx': xxUiTranslations` to `postDeeUiTranslationsByLanguage`.
   - `postDeeMissingUiTranslations('xx')` lists the messages still to
     translate.
   - Keep every `{placeholder}` name unchanged.
   - Never translate customer content.
3. **Legacy app-wide labels:** `postdee_localizations.dart` holds 48 older
   labels per locale (Japanese, Indonesian, Malay and Chinese already have
   some). Check them for the language and add it to `supportedLocales` if it
   is missing.
4. **Dates:** add the language to `postDeeShortMonthsByLanguage`,
   `postDeeFullMonthsByLanguage` and `postDeeWeekdayLabelsByLanguage` in
   `features/shared/postdee_date_format.dart`.
5. **Legal summaries:** add the in-app Privacy and Terms summaries for the
   language in `features/legal/postdee_legal_translations.dart`. Until then
   the English summary is shown.
6. **Phone countries:** add the country names in the language (`moreNames`)
   in `features/auth/phone_verification_countries.dart`. A missing name falls
   back to English. If the language belongs to a launch country, also map it
   in `defaultPhoneVerificationCountry` (as Vietnamese -> Vietnam). The
   sign-in SMS code and Firebase's emails take their language from
   `firebaseAuthLanguageCode` in `features/auth/firebase_auth_language.dart`;
   add the language's Firebase tag there (a regional tag such as `pt-BR`
   where Firebase has one). `test/firebase_auth_language_test.dart` fails
   until you do.
7. **Notifications screen:** `socialConnectionMovedCopy` in
   `features/notifications/notifications_screen.dart` re-words one server
   push per language; add the language there or it shows English.
8. **iOS:** declare the language in the bundle and Xcode localizations, and
   translate the native permission strings (`ios_locale_config_test`).
9. **Fonts and layout:**
   - Anuphan covers Thai and Latin script. Japanese, Chinese and Korean fall
     back to the system font, so check line breaks and button widths at 320
     dp and 2x text.
   - A right-to-left language (Arabic) needs a separate layout review.
   - Calendar day counts: if "{count} posts" in the language is wider than a
     Calendar day column (about 44 dp; the count is 11 dp text), add a short
     form to `calendarShortDayCountByLanguage` in
     `features/calendar/calendar_day_count.dart`, or the number shows alone.
   - Phrase separator: a language that does not separate phrases with ", "
     (Japanese uses "、") needs an entry in `postDeePhraseSeparatorByLanguage`
     in `core/localization/postdee_phrase_join.dart`.
10. **Tests:** widget tests for the main flows in the new language, as
    `test/*_english_test.dart` and `test/vietnamese_filipino_core_test.dart`
    do. `test/ui_language_registry_test.dart` fails if a selectable language
    has untranslated messages or missing date tables.

The website keeps its own text outside the Dart catalogs: one table per
language in `apps/mobile/web/site/copy.js` (the front page) and one entry in
the loading-line table inline in `apps/mobile/web/index.html` (shown at
`/app/` while the app downloads). A language the head script of `index.html`
can choose needs both; `test/web_front_page_test.dart` checks them.

### API (deploy before the app build that makes the language selectable)

11. **Language list:** add the code (and aliases) to `APP_LANGUAGES` and
    `APP_LANGUAGE_ALIASES`. TypeScript then points at every per-language copy
    table that needs the language:
    - push notifiers in `modules/notifications`. Pushes that Mobile re-words
      (`_notificationMessageCopy`) must equal the app catalog's translation of
      the same English message;
    - the public store page and its 404 in
      `linkInBio/linkInBioLocalizations.ts`. A `*` wildcard falls back only
      to `wildcardPageLanguages` in `linkInBioPageLanguage.ts`; add the language
      there when it becomes selectable.
12. **AI caption fallback:** check the UI-language fallback in
    `modules/captions` (`captionAppLanguage`, `realClipCaptionProvider`
    language names, `captionService` language profiles).

### Store and operations

13. **Play listing:** translate the store listing and screenshots.
14. **Legal drafts:** check whether the market needs the full Terms and
    Privacy in its language (see `docs/LEGAL_REVIEW_QUESTIONS.md`).
15. **Support:** plan how support chat replies in the language.
16. **Release:** set `selectable: true`, add the language to
    `wildcardPageLanguages` in `apps/api/src/modules/linkInBio/linkInBioPageLanguage.ts`,
    update the "four selectable languages" tests, run the full mobile and API
    suites, and check the app on a real device.
