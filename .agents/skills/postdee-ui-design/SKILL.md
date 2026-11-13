---
name: postdee-ui-design
description: Change or add PostDee Flutter screens, layout, copy, or translations so they match the app's current look, the owner's design preferences, and both Thai and English. Use for visual or wording changes in apps/mobile; not for API or build work.
---

# PostDee UI and copy

## Use what exists

- **Tokens:** `apps/mobile/lib/core/theme/app_theme.dart` (`AppTheme`). Use its colors, spacing scale (`spaceXs` to `spaceXl`), radius scale (`radiusSm` 8, `radiusMd` 12, `radiusLg` 16, `pillRadius`; `cardRadius`/`tileRadius` alias Lg/Md), type scale (`fontTitle` 24, `fontHeading` 17, `fontBody` 15, `fontLabel` 13, `fontCaption` 12, `fontMicro` 11, `fontButton` 14) with the ready styles `screenTitle`, `sectionTitle`, `bodyText`, `bodyStrong`, `labelText`, `captionText`, and paddings (`screenPadding`, `tabScreenPadding`, `navOverlap` for content under the floating bottom nav). Weights are 400, 600 and 700 only (Anuphan ships nothing heavier). Do not hard-code a new color, size, radius or spacing value when a token fits. Light and dark palettes both exist; light is the default.
- **Guard:** `test/design_system_guard_test.dart` fails when screens add raw font sizes or radii above its ceilings, heavier weights, the sparkle `Icons.auto_awesome`, off-glossary spellings, a bare `TextStyle(...)` as a button `textStyle` or `DefaultTextStyle(style: ...)`, or a `FilledButton` on the lighter `AppTheme.accent` green. Lower a ceiling after migrating a screen; never raise it.
- **Three header patterns only:** bottom-tab screens use `PostDeeScreenHeader` (large leading title, trailing actions, no tagline); pushed screens use an `AppBar` (title style comes from the theme); full-screen flows use a leading close button plus `AppTheme.sectionTitle`. No subtitle or tagline under a screen title.
- **Buttons:** use `FilledButton` for the one primary action and `OutlinedButton`/`TextButton` for the rest. Height (48), shape (`radiusMd`) and the primary green come from the theme; do not override them per button or build a button from a `Container`. A button with white text sits on `AppTheme.actionBackground`, never the lighter `AppTheme.accent` (too little contrast). If a button really needs its own label size, set it with `textStyle: AppTheme.uiFont(...)`: a button `textStyle` replaces the theme text instead of merging, so a bare `TextStyle` drops Anuphan and shows the system font.
- **Cards:** flat surface (`AppTheme.glass`) with a hairline `AppTheme.border`, no drop shadow, no gradient, no colored glow. One card level only; group rows in one card with dividers instead of stacking cards or nesting a card inside a card. This also covers illustrations and avatars: a flat mint shape, never a glow `BoxShadow` or gradient.
- **Notices:** `PostDeeNotice` draws a tinted box for errors and warnings that need action. Plain information (for example "keep this screen open") uses `PostDeeNotice(subtle: true)`, a quiet icon-and-text line, so the boxed notices on a screen are the ones that matter. A subtle notice given a `color` tints its icon only. Success messages in the create-post form ("เปิดฉบับร่างแล้ว", "บันทึกร่างแล้ว") are subtle lines, not green boxes.
- **Tab roots:** the first page of a bottom tab has no back arrow; the Store link tab uses `PostDeeScreenHeader` like the others, and only its sub-pages (and the pushed route) show an arrow (owner decision 2026-11-13).
- **Refreshing:** a list refreshes by pull-down and when its tab opens. Do not print a "last updated HH:MM" line. Keep one non-gesture way to refresh for screen-reader and switch users (Calendar has a refresh icon button beside its view controls, with a screen-reader-only live region for progress), and name the data's age only inside the notice shown when a refresh failed and older data is still on screen (owner decision 2026-11-13).
- **One notice per situation:** do not say the same thing in two boxes. A warning that blocks a step turns into the error in place, next to its action, instead of adding an error box elsewhere (the channels step's unconnected-channels notice does this). A screen that only opened something does not greet the seller with a red box.
- **Help-style pages:** content pages that belong to the app (Help, Security) are built from `features/legal/support_page_parts.dart`: group labels, rows in one white card with hairline dividers, expandable questions, and a direct "แชทกับทีมงาน" button. Only legal documents (Privacy, Terms) stay plain text in `LegalDocumentScreen`.
- **Font:** Anuphan, bundled in the app.
- **Shared widgets:** `apps/mobile/lib/features/shared/`, for example `PostDeeCard`, `PostDeeSectionHeader`, `PostDeeSoftPill`, `PostDeeNotice`, `PostDeeSkeleton`, `PostDeePressFeedback`, `showPostDeeUndoToast`, `showPostDeeStatusSheet`, `showPostDeeTimePicker`, `PostDeeHaptics`, the publishing motion widgets, `PostDeeCopyIcon`/`PostDeeCopyLabel` for a copy button's brief check and "copied" state, `PostStatusPill` for a post's status, and `PostVideoThumbnail` for a post's cover or still frame. Reuse them before writing a new one.
- **Page background:** the shell paints `AppTheme.screenBackground` behind every bottom tab. A tab screen paints no page fill of its own, so all tabs sit on the same page in both themes.
- **Post status:** draw it with `PostStatusPill` and `postStatusInfo` (`post_status.dart`), which carry the word, icon and colours. Home, All posts, Post details and Calendar share it; do not rebuild a status badge per screen.
- **Bottom sheets:** open a list, picker or form sheet with `showPostDeeSheet` and start it with `PostDeeSheetHeader` (`postdee_sheet.dart`): app surface, drag handle, title in `AppTheme.sectionTitle`, optional subtitle and leading widget, close button (`closeKey` when a test or caller needs to find it). Do not call `showModalBottomSheet` with a per-screen background, a hand-drawn grab handle or a `titleLarge` title. A confirmation that needs a decision is a different family: the floating card of `showPostDeeStatusSheet` (the delete-account confirmation matches it), with no drag handle.
- **Dates and times:** format them with `postdee_date_format.dart`: `postDeeDate` ("12 พ.ย. 2026" / "12 Nov 2026"; pass `now` or `withYear: false` to drop the current year), `postDeeTime` ("17:44", 24-hour, no "น." suffix) and `postDeeDateTime` ("12 พ.ย. 2026 · 17:44"). Do not build `d/m/yyyy` strings or keep a private month list. A date inside a sentence may keep its own connecting words around these pieces. Relative times ("3 ชม.ก่อน", "วันนี้") stay as they are.
- **A link to a post:** show an action ("เปิดใน YouTube Shorts" plus a copy button), never the raw URL as text.
- **Springs:** small feedback motion (a check landing, a progress line filling) uses `PostDeeSpringValue` or `PostDeeSpringPop` with `PostDeeSprings` (`postdee_spring_motion.dart`), whose stiffness/damping values come from the DesignBookmark motion reference the owner chose. Keep it paint-only so layout and hit targets never move, and keep it for moments that matter, not every control.
- **Touch feedback:** `PostDeeHaptics` is kept rare on purpose: `selection(context)` for a real bottom-nav tab change, `primary(context)` for the center create button, `success(context)` when the server accepts a post. It honors reduced motion and treats unavailable platform haptics as optional. Do not add it to every button.
- **Navigation:** the bottom tabs are listed in `AGENTS.md`. Retired features get no entry point, card, or teaser.
- **Design reference:** on the owner's machine a hi-fi prototype lives at `D:\ออกแบบแอปมือถือใหม่ (2)\design_handoff_postdee` (`PostDee.dc.html` holds exact values). Use it for spacing and styling of screens it covers. Where it differs from the shipped app (navigation, removed features), the current code and `AGENTS.md` win. It may be absent on other machines.

## Owner's design preferences

- Clean and breathable: generous spacing, flat light cards with a hairline border (no shadow, no colored glow), fewer elements per screen. The owner wants the app not to look AI-generated or assembled screen by screen (2026-11-08): consistency across screens matters more than decoration.
- Remove decorative tags and pills; keep functional badges (platform, status, plan).
- No fake content: no demo names, sample metrics, or charts drawn from made-up data. Greet with the real signed-in name or no name, without emoji. If the API does not provide a number, do not show one.
- Avoid a template look: group related items into one card with rows and dividers instead of stacking identical cards.
- An empty state points somewhere real instead of adding decoration: an empty Calendar day links to the next day that has a post ("โพสต์ถัดไป · 3 พ.ย. 2026") when one exists.
- Plan comparisons show missing features with a neutral gray dash, never a green check (`paywall_screen.dart`).
- The plans screen has one filled subscribe button: the recommended plan when it is above the member's plan, otherwise the next plan up; the other plans get outlined buttons. "แนะนำ" and the accent border never sit on the plan the member already has, and the "อัปเกรดเพื่อปลดล็อก…" heading is only for Basic (`paywallPlanEmphasis`, 2026-11-13). The multi-size top-up tab still has several filled buttons; which pack to feature is an owner decision.
- Home's continue card and the drafts sheet name a clip set from the same record (shared caption, latest save time). A screen that lists drafts must be given the clip-set records as well as the drafts.
- Home's plan line shows one number: the post credits the seller can spend now (this month's quota plus spendable purchased credits), for example "เหลือ 800 เครดิตโพสต์". The monthly/purchased split and AI credits live on Account. Purchased credits a free plan cannot spend stay visible on Home with their note (owner decision 2026-11-12).
- The create-post credit card (`PostQuotaStrip`) uses the same one line plus the per-channel cost, "เหลือ 800 เครดิตโพสต์ · ช่องทางละ 1 เครดิต", and the plan badge, with the same total as the pre-post credit check (owner decision 2026-11-12). No heading, used count or progress bar; an unverified Basic phone shows its free-allowance prompt instead of numbers.
- Account's plan card leads with the same spendable number, then a thin monthly bar, one monthly line with the short reset date, and the purchased balance, which always stays on screen. The explanations (unit rule, expiry rule, full reset time) sit behind "รายละเอียดเครดิต" (2026-11-13).
- Name the balance in a headline: "เครดิตโพสต์" for posts and "เครดิต AI" for AI captions, never a bare "เครดิต", because the two balances appear on neighbouring steps.
- An error names the cause the seller can see and offers the way out. The channels step names the draft's unconnected channels and offers "เอาออกจากโพสต์นี้"; "เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน" is only for an empty selection.
- Name a draft by its caption; without one, by its save time ("ฉบับร่าง วันนี้ 14:20"), never by a raw camera file name. Home and the drafts sheet share `features/uploader/publish_draft_label.dart` for this.
- Avoid competing green create buttons: Calendar's own "create for this day" header action is outlined because the green center nav button is already the create action.
- A small UI request is not a redesign. Do not touch billing, publishing, or account behavior while restyling.

## Copy and translations

- Thai and English are supported. Startup uses the saved choice, then a supported phone language, then English; the controller's pre-bootstrap fallback is Thai. Every new user-visible string needs both.
- Feature copy lives in per-feature `*_localizations.dart` files (for example `features/onboarding/onboarding_localizations.dart`, `features/uploader/channel_localizations.dart`): a Thai/English text helper and a Thai→English map. Add to the file for that feature. `core/localization/postdee_localizations.dart` holds app-wide strings and the language list.
- Leave user data, platform names, and native language names untranslated.
- Thai copy is short, friendly, and plain; avoid technical terms the seller would not use.
- Do not name the outside providers, models, or internal products the app runs on in anything a customer reads (`AGENTS.md`, "Guidelines for Adding Features"). Write the category, for example "AI", "ผู้ให้บริการ AI ภายนอก" or "PostDee's servers". Google, Apple, the stores, and the connected social platforms stay named.
- Glossary (one spelling each): แคปชั่น; ฉบับร่าง for the noun and บันทึกร่าง for the action; หน้าหลัก for Home; ลิงก์ร้าน for the store link. A screen title matches its bottom-nav label where one exists. Do not explain a screen with a marketing tagline, and use "AI" only where the feature itself is named.
- PostDee serves many countries (`AGENTS.md`, "Multi-Country Direction"). Use localized store prices and the user's locale/time zone; avoid fixed THB amounts, Thai-only phone examples, Bangkok time, or Thai-only legal wording.

## Behavior to keep

- Saved drafts and in-progress input survive navigation, rebuilds, and language or theme switches.
- Loading, empty, and error states use the shared skeleton and notice widgets; errors offer a retry when one makes sense.
- Animations respect reduced motion (`MediaQuery.disableAnimationsOf`), as existing screens do.

## Verify

1. Widget tests for the changed behavior, including an English variant when copy changed (existing examples: `test/*_english_test.dart`). Run `flutter analyze` and the related tests with the workspace SDK.
2. Check light and dark themes, a small phone width, and long Thai text for overflow.
3. Show the change on a device with `postdee-android-build` and capture a screenshot. `apps/mobile/tool/account_ui_preview.dart` is an offline visual-QA entry for account screens; run it only on a separate emulator, never on the device holding the owner's app.
