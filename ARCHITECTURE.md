# ARCHITECTURE.md

Architecture overview for the PostDee mobile app and backend.

PostDee serves many countries, starting with Thailand; see "Product Goal"
below. Headings that carry a date record their original scope. The delivery
records in `docs/STAGING.md` and the "Current status snapshot" in
`docs/history/ROADMAP-history.md` reconcile source integration, hosted API
state, and installed Mobile artifacts.

This file describes the current architecture. Dated delivery records are in
[docs/history/ARCHITECTURE-history.md](docs/history/ARCHITECTURE-history.md),
newest first. Add new dated records there, not here, and update the reference
sections below in place when the architecture changes. The "Retired Features"
table in [AGENTS.md](AGENTS.md) wins over anything in either file.

## Product Goal

PostDee helps e-commerce sellers, affiliate marketers, and creators upload one video in any orientation (vertical 9:16 fits best) and publish or schedule it across multiple short-form platforms from one app. The owner's direction (2026-11-05) is to serve many countries, starting with Thailand. The architecture must support other languages, currencies, timezones, phone formats, billing markets, and compliance requirements. Rules are in `AGENTS.md` ("Multi-Country Direction"); current state and remaining gaps are in `ROADMAP.md` ("Global Readiness Plan").

Target platforms:

- TikTok
- YouTube Shorts
- Instagram Reels
- Facebook Page Reels through PostPeer (`FACEBOOK_REELS` retains its existing
  value; PostPeer always receives `platform: 'facebook'` with
  `platformSpecificData.contentType: 'reel'`, with no Page feed fallback;
  real-account E2E remains pending)

Reminder channels (2026-12-16; `REMINDER_CHANNELS`, on in Production since 2026-12-21) cover the
Instagram personal accounts and Facebook personal profiles or groups that no
provider can post to: PostDee reminds the member by push and hands the clip
and caption to the Instagram or Facebook app on an Android phone, and the
member posts there. Since 2026-12-18 each kind is a platform value of its own
(`INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`), so an account
set holds them beside its automatic Instagram and Facebook Page.

## Project Layout

```text
D:\PostDeeMobile
  apps
    mobile  Flutter mobile app
    api     Express + TypeScript backend
  README.md
  API.md
  ARCHITECTURE.md
  AGENTS.md
```

## System Overview

```mermaid
flowchart LR
  Mobile["Flutter Mobile App"] --> API["Express API (Render, 1 instance)"]
  Mobile -->|"Support chat / service status"| API
  Admin["Admin Web Console (when enabled)"] -->|"Verified owner / viewer"| API
  Mobile -.->|purchases_flutter| RC["RevenueCat"]
  RC -.->|Webhooks| API
  API -.->|Subscriber read for Restore| RC
  API --> Auth["Firebase Auth & FCM"]
  API --> DB["PostgreSQL (Render)"]
  API --> Storage["Cloudflare R2 Video Storage"]
  API --> Scheduler["In-process publish scheduler (PUBLISH_QUEUE=memory)"]
  API --> Captions["Gemini Real-Clip Captions"]
  API -.->|"Dot: configured provider + owner switch"| SupportBot["Gemini / OpenAI Support Helper (off by default)"]
  Browser["Public Profile Page Visitor"] -->|"GET /p/:slug"| API
  Scheduler --> Social["PostPeer API (Unified)"]
  Scheduler --> Storage
  Scheduler --> DB
  Mobile -.->|"opt-in Dart errors only"| Sentry["Sentry (errors only)"]
  API -.->|"opt-in errors only"| Sentry
  Mobile -.->|"Android store builds with TIKTOK_APP_ID + TIKTOK_APP_SECRET, after sign-in + 18+"| TikTokAds["TikTok App Events (ad measurement)"]
```

TikTok ad measurement (2026-12-10) runs only in Android store builds whose
`production.local.json` sets `TIKTOK_APP_ID` and the App Secret Events Manager
showed for it as `TIKTOK_APP_SECRET` (the SDK signs each event upload with it;
the build refuses an ID without a secret); an empty ID keeps it off, and Staging,
iOS and the website never run it. `lib/core/monitoring/postdee_ad_measurement.dart`
starts TikTok's App Events SDK (`TikTokAdMeasurement.kt`, from JitPack, group
limited to `com.github.tiktok`) once per app run after a signed-in member passes
the 18+ confirmation (`AgeConfirmationGate.onAdultMember`). The SDK logs install,
launch and second-day retention itself; the app adds `Registration` when a new
account confirms its age and `Purchase` (store price, currency, product id) after
a Google Play purchase. It never calls `identify()`, and automatic purchase and
screen/tap tracking and SDK metrics are requested off. The manifest keeps
`com.google.android.gms.permission.AD_ID` for it, while Firebase Analytics still
does not read the advertising ID. No ads are shown inside the app.

`render.yaml` selects `PUBLISH_QUEUE=memory` and `numInstances: 1`.
`server.ts` starts the scheduler attached by `app.ts`; there is no separate
worker or Redis service in this Blueprint. Redis/BullMQ and
`worker:publish` remain optional adapters for a future separately verified
deployment. Scaling beyond one API instance requires that queue/worker change
first. Support chat and service notices use the API's memory/Prisma stores;
the optional admin console manages support, notices, trials and account
deletion, and shows owners an estimated monthly cost and profit page. Sentry reporting requires explicit configuration and is separate
from the retired social post analytics feature.

Production และ Staging ต้องเป็นคนละ data boundary: `render.yaml` ชี้ไป
`postdee-api`/`postdee-postgres` ส่วน `render.staging.yaml` ชี้ไป
`postdee-api-staging`/`postdee-postgres-staging` และต้องใช้ R2, Firebase,
RevenueCat และ PostPeer ชุดทดสอบแยกกัน รายละเอียดอยู่ใน `docs/STAGING.md`
Android Debug เพิ่ม suffix `.staging` และใช้ `src/debug/google-services.json`;
Profile/Release ยังคงใช้ Firebase Production จึงห้ามผสมกับ Staging Dart defines

Security Batch 6 (2026-10-24): Android disables app-data backup and device
transfer (`allowBackup="false"` plus data extraction rules) so the Firebase
session stays on the signing-in device, and drops the unused `postdee://billing`
intent filter. `PostDeeApiClient` refuses a non-HTTPS base URL in release builds
with Firebase auth before loading auth headers, and the iOS CI IPA pins the
production `API_BASE_URL`. Both workflows run with `permissions: contents:
read`, check out without persisted credentials, pin actions by commit SHA, and
restrict a manual `apk_source_ref` to commits on this repository's branches.

## Backend Runtime Dependency Boundary

The backend imports `firebase-admin/app`, `firebase-admin/auth`, and
`firebase-admin/messaging` for Firebase Auth and FCM. The Staging candidate
switches the FCM sender to lazy modular imports and reuses the named
`postdee-backend` app; initialization failures can retry. It does not use the
optional Firestore or Google Cloud Storage clients; persistent application data remains in Render
PostgreSQL through Prisma and video media remains in Cloudflare R2.

The 2026-10-20 candidate, now integrated into main under the user's main/push
request, updates Firebase Admin to 14.5.0 and Morgan to 1.12.1,
while retaining Prisma 6.19.3. Its exact `@prisma/config@6.19.3` override selects
`deepmerge-ts@8.0.2`; recheck that override when upgrading Prisma. These changes
require no schema migration and do not enable Firebase delivery or change the
ElevenLabs/Gemini providers. Predeploy checks found live Node 26.12.0 without an
override; source `0a43e7b` now runs Node 22.23.3 on Live Staging deploy
`dep-dbbmva3bc2fs73bnpemg`, confirmed in the new instance. Live Social
`postpeer` differs from the Blueprint's `disabled`, so this release preserves
Dashboard environment values with a manual specific-SHA deployment rather than
a Blueprint sync/main merge. Environment identity and credential presence were
checked, but provider key validity and delivery E2E remain unverified. Candidate
checks and deployment status belong in `docs/STAGING.md`. Startup confirms 20
migrations with none pending; health/readiness pass. Documentation follow-up
does not change the deployed API SHA or require another API deployment.

CI keeps optional native packages during build and test, but its production
audit excludes unused optional packages. Render keeps the same build-time
packages through Prisma migration and prunes development plus optional packages
before the API starts. This avoids removing platform-native build tools too
early while keeping unused Firebase clients out of the running service.

Express trusts two forwarding hops (`trust proxy = 2`), the chain measured on
Render. Its compatible `proxy-addr` dependency is locked to `2.0.8` for
`GHSA-jqcg-44mw-7w3h`; this dependency patch changes no proxy setting, route, authentication policy, custom rate limiter,
database schema, or environment setting.

Security Batch 4 (2026-10-24) narrows the identity and pre-auth paths. Both Firebase verifiers pass `email` to the user
store only when `email_verified === true`; the Prisma user repository retries
an email unique conflict once with the per-UID fallback address and never
rewrites the other row. The built-in verifier single-flights certificate
refreshes with a 5-second fetch timeout and a 5-second failure cache. The
in-process rate limiter sweeps once per window and caps each limiter at
10,000 remembered client keys, evicting the oldest. See
`docs/superpowers/plans/2026-10-24-identity-preauth-security-batch4.md`.

Rate limits. On Render the API sits behind two forwarding hops, and
`trust proxy = 2` makes `request.ip` the caller's own address (second from the
right in `X-Forwarded-For`; entries a caller forges are ignored). The API-wide,
`/auth`, `/ai-edits` and `/admin/api/*` limiters count per caller address. The
signed-in limiters for uploads, store-link images, AI caption generation,
social connections (separate write and read buckets), RevenueCat resync and
support chat count per account; they run after the token check and before the
account lock. The first refused request per key and window logs
`Rate limit trace`, and a bounded `Proxy chain shape` check records the
forwarding chain without addresses so the hop count can be verified. Limits are
listed under Rate Limits in `API.md`.

## Mobile App

Path:

```text
apps/mobile
```

Current mobile pieces:

- Light and dark Flutter themes; light is the current default.
- The same app builds as a website (`flutter build web`; phase 1 view-only
  and phase 2 create/schedule posts, both 2026-11-29). Posts are created on
  the website by `features/web_composer/` (browser file, original clip sent,
  no FFmpeg) and uploaded through `core/network/upload_source.dart`. It calls the same API with the same Firebase accounts.
  Web-only pieces: a `dart:io` `HttpClient` adapter over browser fetch
  (`core/network/browser_http_client*.dart`), the wide-screen sidebar shell
  and page frames (`core/layout/postdee_layout.dart`,
  `features/shell/postdee_web_sidebar.dart`), web-native pages for wide
  windows (`features/web/`: `WebShellScope` hands each page the shell's
  loaders and actions, a content-area navigator keeps pages beside the
  sidebar, and each destination page reuses its phone screen's state through
  a layout flag), and guards that keep the web out
  of the phone composer (`webCanCreatePosts` routes to the web composer),
  store billing (`canBuyPlans`) and on-device drafts. Phones and tablets never take a web branch. The web
  Firebase app follows `POSTDEE_STAGING_BUILD` (Staging or Production
  project). Since 2026-12-01 Cloudflare Pages serves the Production website (project
  `postdee-web`), at `postdee.app` since 2026-12-02 and still at
  `app.postdee.link`, and Staging at
  `staging.postdee.link` (project `postdee-web-staging`). Since 2026-12-03
  `web/index.html` serves two modes: `/app` and `/app/...` start Flutter
  (hash routes), every other path shows a plain HTML front page
  (`web/site/`: styles, script and four-language copy) that loads no app
  code; `/#/...` links are sent to `/app/#/...`.
- Home dashboard prioritizes a saved-draft/new-post action, with compact
  subscription status, supported-channel connections, the next future queued
  post, recent posts and store-link publication state. Monthly views/likes
  cards remain removed; package/Basic Phone OTP gates stay in their existing
  billing/profile flows.
- Full-screen four-step uploader, walked as destinations, clip, caption,
  review/send since 2026-12-06 (owner decision; before that the clip came
  first). A step keeps its identity number (0 clip, 1 caption, 2 channels,
  3 review) in keys, drafts and tests; only the order moved, and it lives in
  `UploaderStepOrder` (`uploader_step_order.dart`). Each Next checks what its
  own step decides (leaving the channels step also applies the device's
  remembered channel settings), and entering review runs every check in step
  order and stops on the step that owns the first problem. A channel whose
  settings still need an answer (TikTok Direct Post's per-post choices and
  agreements, a first YouTube answer) gets its settings sheet over the step
  the seller is on; saving runs the check again, closing it unsaved goes to
  the channels step, and Next on a step the check sent the seller back to
  returns straight to the review check (`uploader_step_navigation.dart`).
  Since 2026-12-16 (owner decision) the channels step asks every answer,
  TikTok's music and Branded Content agreements included, and a later clip,
  caption, cover, time or channel change keeps them: TikTok's consent covers
  only TikTok's own choices (`_tikTokConsentIntent`), the account details are
  read again when the post is sent, and only a different TikTok account, a
  restored draft, a channel set, a sign-in change or changed account details
  ask again. Since 2026-12-17 (owner decision) a channel is set up the
  moment it is chosen, on every plan (`uploader_channel_ready.dart`):
  remembered answers apply, YouTube's two questions are answered "no", and
  TikTok reads the account's details and keeps interactions off with
  nothing commercial or AI-made; a short toast ("ตั้งค่า … ให้แล้ว", with
  "แก้ไข") says so. Only a TikTok account that lets the seller pick the
  audience (the free plan; TikTok does not let an app choose it) gets one
  inline question below the channels (`tiktok_audience_choice.dart`).
  Answers are bound to the active account, session and selection. TikTok's
  music declaration is shown there and on review. Next reveals an unanswered
  question in place. Dismissing it leaves the full settings available on
  Next, as for any other incomplete channel.
  The set-up also runs silently when a draft is restored, without counting
  as an unsaved edit; it skips clip sets, posts already uploaded and sent,
  and any moment a channel's settings sheet is open.
  Picking another clip keeps every channel's answers; only a typed
  YouTube title goes back to following the caption. Every post
  goes out public (owner decision 2026-12-15): after every state change the
  composer passes its settings, and each editable clip-set part's, through
  `PlatformPublishSettings.withPublicPosting` (`uploader_public_posting.dart`),
  which makes YouTube public, Facebook publish on the Page and TikTok a
  Direct Post whenever the connection offers it, so Facebook, Instagram and
  Threads never stop the channels step. The flow
  has local poster/full-screen
  playback, manual AI caption requests, explicit draft saving and
  changed-form exit choices. The final step embeds
  `PublishReviewSummary` beside scheduling, with one confirm action and edit
  callbacks returning to the original form steps. Controllers/form state remain
  owned by one uploader instance. It checks each destination against the file
  that destination receives (see "Per-destination video files"), explicit platform
  selection, and progressive settings: a selected row shows one outcome summary;
  detailed TikTok/YouTube/Instagram/Facebook controls open only in that
  platform's bottom sheet. Review shows the connected account/channel/page and
  requested outcome for every selected destination; missing identity, incomplete
  settings, or an unknown outcome disables confirmation. Since 2026-11-22 the
  TikTok Direct Post sheet opens with the creator info the uploader read for the
  same connection in the last 30 minutes (its background duration lookup or an
  earlier sheet), so the member can choose at once. Each opening still loads the
  latest creator info, and Save stays off until that answer arrives; changed
  details reset the affected choices and confirmations with a notice. Submission
  and the worker check the creator info again as before.
- First-visit guide on the caption step (owner decision 2026-11-22,
  `features/uploader/caption_settings_guide_layer.dart` with the per-account
  flag in `features/captions/caption_settings_guide_store.dart`): until an
  account has opened the AI caption settings from it once, every plan sees the
  step dimmed with only a copy of the settings button tappable and a short
  explanation of language, writing style and extra instructions. Back still
  leaves the step and the guide returns on the next visit. The flag is local
  to the device per account, cleared on account deletion; a failed read or a
  settings button that is not on screen never blocks the step. It is not shown
  in the clip set's shared caption editor.
- Saved channel sets on the single-clip destinations step
  (`features/uploader/channel_presets.dart` for the save/apply rules,
  `channel_preset_bar.dart` for the row and manage sheet, and the
  `uploader_channel_presets.dart` part of the uploader). They load from
  `/channel-presets` for the signed-in owner and reload when the owner
  changes; an older API (404) hides the row. Applying a set chooses each
  channel's saved account first, then fills only the allowlisted reusable
  values (for YouTube: made-for-kids and, since 2026-11-15, the AI-media
  answer; its saved visibility is turned public since 2026-12-15; for
  Instagram and Facebook also their AI label) and records
  them as the channel's settings binding, so this device's
  remembered per-channel defaults do not override them; a channel whose saved
  account is gone or locked is left out instead of posting to another account.
  Since 2026-12-07 (owner decision) a set no longer leaves out a channel the
  clip is too long for; the clip step's checks handle the length.
- Failed connection-status reads remain unknown, with connection actions
  disabled until a successful refresh; they do not fabricate zero connected
  accounts or a confirmed disconnect.
- Calendar tab refreshes only while visible, polls queued/publishing posts every
  30 seconds, displays terminal posts by their actual publish time, and opens
  completed results read-only.
- Upload AI caption entry point after a video is selected.
- AI video editing is retired and has no navigation entry since 2026-10-05;
  its code (`features/ai_editing`) was deleted on 2026-11-29.
- AI captioning is gated by paid Starter/Pro status. Starter should use
  audio-only understanding from the selected clip; Pro can add selected visual
  frames.
- Legacy Clip Review UI, route, config, and internal mock/provider code have
  been removed from the active app path.
- Saved caption templates screen (`features/templates`): retired from the
  customer app on 2026-11-15 and unreachable; kept as compatibility code (see
  Retired Features in `AGENTS.md`).
- Store link tab (`features/link_in_bio`): edits and publishes or unpublishes
  the member's public `/p/:slug` page (or the short `postdee.link/<slug>` link
  when the server sends one on the trusted host), with links, images and a catalog of
  templates. Minimal templates are free; other categories need the server's
  `canUsePremiumProfileThemes` flag with an `ACTIVE` Starter/Pro/Business plan
  or admin trial, otherwise the page renders the simple style without changing
  the saved draft. Button destinations follow one rule on every side of the
  app (`isSafeLinkInBioDestination` in
  `core/models/link_in_bio_destination.dart`: http(s), one `mailto:` address
  or one `tel:` number), the same as the server's `readLinkInBioUrl`; the
  editor's validator and the API client reading a saved profile back share it,
  so an email or phone button the server stored no longer makes the editor
  fail to load (audit run-4 ส3, 2026-12-03). Picked images are resized to PNG
  on the phone and on the website alike: `readLinkInBioImageSize`
  (`link_in_bio_image_size.dart`) takes the size from the image descriptor
  where the engine knows it and otherwise (the web engine) decodes the
  picture once, which also keeps EXIF-rotated photos upright. Each device's
  own copy of the page names the published page it was made from
  (`LinkInBioDraftBase`, 2026-12-23): without edits of its own it follows a
  newer page, and when both changed the seller chooses before anything is
  published (`link_in_bio_page_versions.dart`). Publishing sends that page's
  time as `expectedUpdatedAt`, so the server refuses an older copy.
- Age confirmation (`features/age_confirmation`): after sign-in and before
  onboarding, an account that has not confirmed sees a one-time self-declaration
  (age of majority where the member lives, at least 18; no date of birth).
  `AgeConfirmationGate` is local-first: it keeps the confirmation per account in
  SharedPreferences, lets the member through at once, and records it through
  `POST /account/age-confirmation` in the background, retrying at the next
  signed-in start. An account with no local record is checked once with
  `GET /account/age-confirmation` (about 6 seconds) so a confirmation made on
  another device is not asked again. An older API that answers 404 leaves the
  confirmation on the device only. "Not old enough" signs the member out and
  records nothing. `PostDeeShell` shows the screen only when a gate is injected;
  `PostDeeApp` always injects one. The API stores `User.ageConfirmedAt` (first
  confirmation wins) and gates no other route on it.
- First-run onboarding (`features/onboarding`): after the first sign-in the
  shell shows a short skippable intro with a language switch once, remembered
  on the device.
- Cold-start splash (`features/splash`): `PostDeeSplashGate` shows the brand
  mark for at least 1.8 seconds and holds while a saved Firebase sign-in is
  still restoring (bounded at 30 seconds), so a signed-in member does not see
  the login screen first.
- In-app notifications (`features/notifications`): `PostDeeNotificationCenter`
  keeps each signed-in account's list on the phone
  (`notification_history_store.dart`, SharedPreferences, at most 50 for 30
  days, times saved in UTC and shown in the phone's current zone). A push that
  arrives while the app is in the background or closed is kept by the
  Firebase background handler in `main.dart` (`background_push_recorder.dart`)
  in `BackgroundNotificationInbox` (`SharedPreferencesAsync`, one key per
  push, only for the account the app recorded as signed in); the next load of
  the list (start-up, sign-in, or coming back to the foreground through an
  `AppLifecycleListener`) moves those copies in, and the push service's
  `messageId` keeps one entry when the same push is also tapped. Not on the
  website, and off in widget tests. Android pushes go to the high-importance
  channel `postdee_alerts` (`PushNotificationChannel.kt`), which pops them up
  at the top of the screen; it replaced the default-importance
  `postdee_updates` channel, which is deleted on the first launch, and a
  member who had silenced or blocked that channel keeps the choice. A
  `publish_result` push received while the app is open (Android shows nothing
  then) reaches the shell through `onForegroundPostResult`, which drops down
  `PostResultBannerPresenter` (`post_result_banner.dart`) on the root overlay.
  It reads the post (`GET /posts/:id`) for at most 0.9 seconds before it drops
  down, so it can show the clip and how each channel went
  (`post_result_channels.dart`); without an answer it shows the push's text.
- Reminder channels (`features/reminders/`, 2026-12-16; shown only while the
  connection list says `reminderChannelsEnabled`): the account type sheet's
  personal Instagram, Facebook profile and Facebook group rows offer a
  reminder (`connect_account_type_reminder.dart`, also on the free plan, where
  automatic Instagram and Facebook stay locked). Every plan lists
  professional before personal on Instagram and Page, profile, then group
  on Facebook. `reminder_channel_name_sheet.dart` saves or renames it, and
  Connections lists it
  (`connections_reminder_channels.dart`). The app sends `REMINDER` in
  `X-PostDee-Platforms` and `capabilities: ["reminders"]` to `POST /devices`
  (the API of 2026-12-18 no longer honours either: it lists and accepts the
  reminder platforms only when the app names them, and pushes need
  `reminder_platforms`; the Mobile change follows)
  (`api_client/api_reminders.dart`). Create post gives reminder rows no
  settings apart from an optional first comment and note to self
  (2026-12-17: one of each per post, kept in `PlatformPublishSettings` and
  sent as `firstComment` / `note` in each reminder platform's settings; the
  finish screen shows the note and copies the comment; since round 2 the
  same `firstComment` also goes in the `INSTAGRAM_REELS` / `FACEBOOK_REELS`
  settings when the connection says `firstCommentEnabled`, and since round 3
  in `TIKTOK` (Direct Post, comments allowed), `YOUTUBE_SHORTS` (not made for
  kids) and `THREADS`; the API maps it to PostProxy's `first_comment`, and
  since 2026-12-18 checks it through PostProxy's per-post comment list on the
  PostProxy scheduler, pins it on TikTok and pushes `first_comment_not_posted`
  or `first_comment_unconfirmed`; post results carry `firstComment.status`) and splits a mixed choice into one post per channel in one send
  group (`uploader_reminder_channels.dart`; the website splits automatic and
  reminder channels into two posts, `web_composer_reminder_split.dart`, each
  under a request id of its own. It saves those ids with the form right before
  the first request, and when the answer was lost it asks
  `POST /posts/submissions/recover` about them once the page is open again and
  before another post leaves; until it knows, the same clip, told by its size,
  does not go to the same channels again, `web_composer_open_send.dart`). A
  `post_reminder` push (`shell_push_wiring.dart`, moved out of
  `postdee_shell.dart`), its notification, the Home card
  (`reminder_home_card.dart`, filled from `waitingReminderPosts`) or the
  post's details (also from the phone's Calendar) opens
  `reminder_finish_screen.dart`: it
  downloads the clip into a kept-work folder (`reminder_clip_downloader.dart`,
  `reminder_clips`, kept after an answer, stale after 8 days), copies the
  caption and hands the clip over through `reminder_share_channel.dart` and the
  native `ReminderShare.kt` (share into Instagram, Facebook or Facebook Lite
  with its own FileProvider limited to `files/reminder_clips`; else save to
  Movies/PostDee on Android 10+ and open the app; else the phone's share
  sheet), then records "posted" or "didn't post". `reminder_status.dart`
  keeps reminder rows from reading as published before the answer. The
  website and iPhone show the caption and ask to finish on an Android phone.
- Social post analytics is retired; no dashboard or post-result statistics action.
- Firebase/Google auth gateway with an isolated Android Debug Staging config;
  Google login/token/Staging API smoke passes on Emulator. Firebase Phone Auth,
  iOS, Production, and physical-device tests remain.
- PostPeer social authorization uses a browser-owned surface and never a
  Flutter WebView. A guide sheet (`connect_guide_sheet.dart`) runs before the
  connect link is created. Android uses a dedicated native Custom Tab bridge
  whose only fallback is the external browser; the tab is a partial (bottom
  sheet) Custom Tab started for a result, sized by
  `socialConnectSheetHeightFraction`, with background taps disabled. iOS
  opens the link in `ASWebAuthenticationSession` through the Runner's
  `SocialConnectAuthSession` plugin (`ios/Runner/AppDelegate.swift`, channel
  `com.postdee.postdee_mobile/social_connect_auth_session`); the Dart side
  (`social_connect_auth_session.dart`) ignores app lifecycle changes while the
  sheet is open and refreshes once when the Runner reports it closed. The same
  plugin, as a Flutter scene delegate, swallows an app return opened from
  another app so it never reaches Flutter navigation. A sheet that cannot open
  falls back to the external browser. Connect requests may send only
  `returnTarget: android|android-staging|ios|ios-staging`; the API maps these
  to fixed `postdee://social-connect/return` or
  `postdee-staging://social-connect/return` provider redirects. Omitted targets retain the legacy request; unsupported
  targets and arbitrary redirect URIs cannot reach the provider.
  The native warm return keeps the original screen and triggers one
  authenticated refresh. The deep link is a signal, not evidence of success;
  only the user's refreshed provider integrations establish connection state.
  A cold start goes through the normal authentication gate and may lack the
  previous in-memory screen. Open App confirmation, X and manual refresh remain
  possible. The iOS sheet is not yet checked on a real iPhone. The Android
  fixed-target API is Live on Staging; the iOS targets, and other
  environments, must deploy API before mobile. Only newly
  generated connect links receive the new redirect. No new
  permission, provider OAuth app, schema or environment setting is required.
  An injected VIEW URI verified warm return to the same Connections screen on
  the installed Staging APK; its production URI had no handler in the Staging-only
  installation. Real provider/browser handoff, Open App confirmation and cold
  callback remain unverified.
- Result sounds: `PostDeeSounds` (`features/shared/postdee_sounds.dart`)
  calls the channel `com.postdee.postdee_mobile/result_sounds` (`play` with
  `sound: success|failure`) fire-and-forget. Android answers it with
  `ResultSounds.kt` (a `SoundPool` with notification-event attributes and no
  audio focus). iOS answers it with the Runner's `ResultSounds` plugin
  (`ios/Runner/AppDelegate.swift`), which uses System Sound Services, so the
  Ring/Silent switch silences it and the shared audio session that
  video_player sets is left alone. Both play the same two WAV files from
  `android/app/src/main/res/raw`, which the iOS Runner project bundles by
  reference. iOS playback is not checked on a real iPhone.
- RevenueCat purchase/restore integration for Starter, Pro and Business, each
  monthly or yearly, with webhooks and authenticated server resync; direct
  store verification remains a monthly-only legacy path.

Important mobile services:

- `PostDeeApiClient` calls the backend.
- `PostDeeApiAuthHeaders` sends Firebase bearer tokens when available. The
  production Firebase source returns the live UID and token in one credential
  snapshot; the session store rejects it if the UID differs from the stable
  session owner or changes while the async refresh is running.
- Without Firebase auth, the app falls back to local mock headers.
- `PostDeeAuthSessionStore` stores the active mobile auth session.
- Session generations supplement the existing stable UID/credential snapshot.
  Sign-in/logout invalidate delayed operations; display-name/token refresh do
  not. Bound HTTP clients retain API deadlines while checking generation across
  request/response work. Native auth serialization covers phone linking and
  Apple deletion revocation together with login/logout.
- Store link retains its current published profile, images/appearance and local
  per-UID draft structure; generation checks discard stale loads, saves and
  owned modal results without replacing the current UI.
- In-app FCM history clears on identity transitions; registration is bound to
  the original auth operation and publish-result messages require an exact
  recipient UID. Existing token rotation, authenticated unregistration and
  cold-start tap handling are retained. Recipient filtering alone does not
  establish cleanup or OS background suppression; runtime checks remain pending.
- Home uses the legacy `POST /billing/store/verify` path by default for local
  scaffold runs, and can use RevenueCat `purchases_flutter` when
  `ENABLE_REVENUECAT_BILLING=true`; entitlements are then updated by
  `POST /billing/revenuecat/webhooks`. A user-initiated Restore first calls the
  RevenueCat SDK, then the authenticated `POST /billing/revenuecat/resync` route
  to reconcile the server subscription store.

Global readiness principles (PostDee targets many countries):

- Keep visible copy in localization helpers. Thai/English/Vietnamese/Filipino/Japanese/Spanish/Portuguese startup loads the saved device-local choice, then the first supported phone preference, then English; the constructor's pre-bootstrap fallback remains Thai. The selectable registry uses `th`, `en`, `vi`, `tl`, `ja` (Japanese selectable in every build since 2026-12-03), `es` (Latin-American Spanish) and `pt` (Brazilian Portuguese), and normalizes `fil` to `tl`. `es` and `pt` were registered with `selectable: AppConfig.isStagingBuild` from 2026-12-03, so only Staging builds offered them; since 2026-12-09 they are selectable in every build, and the website's head script no longer limits them to the Staging host. Their catalogs are split into a main file plus `_create` and `_account` parts to stay under the file size budget. Since 2026-11-29 that registry (`core/localization/postdee_ui_languages.dart`) is the single language list. Each language can be registered but not selectable while it is being translated. Every per-language table is keyed by its canonical code and falls back to English: copy catalogs in `postDeeUiTranslationsByLanguage`, month and weekday names, legal summaries and phone country names. The API's `APP_LANGUAGES` mirrors the registry, and a test keeps the two in step. Adding a language follows `docs/ADDING_A_UI_LANGUAGE.md`. Explicit app-owned copy catalogs provide Vietnamese/Filipino static and dynamic messages while preserving placeholder values and leaving customer content untouched. Other legacy app-wide locale labels remain unselectable.
- Store schedules in UTC and send UTC ISO-8601 from Mobile; display/edit in the user's local time zone. Schedule pickers count dates in calendar days (`features/shared/calendar_days.dart`: `addCalendarDays`, `calendarDaysBetween`), never as 24-hour durations, so "Tomorrow", quick days, picked dates and the plan's last schedulable day stay right across a daylight-saving change (Australia, New Zealand). Monthly post-unit and caption-credit windows remain UTC calendar months.
- Keep plan ids provider-neutral (Basic, Starter, Pro, Business) and read checkout prices from store metadata. Scheduling copy no longer hard-codes THB amounts; add-on packs (top-ups) are retired from sale since 2026-11-24.
- Phone verification offers a country picker limited to the launch countries (Thailand, the other ASEAN member states except Brunei and Timor-Leste, Australia, New Zealand, the United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, Micronesia, Papua New Guinea, Belize, and since 2026-12-09 Mexico, Colombia, Chile, the Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua and Brazil: 36 countries, `features/auth/phone_verification_countries.dart`). It accepts each country's local mobile format (one trunk `0` dropped; the Bahamas keep area code 242 inside their `+1 242` code, and the Dominican Republic lists its area codes 809, 829 and 849 in `areaCodes` and drops a leading long-distance `1`, so other `+1` numbers stay closed) or a `+` number from one of those countries, sends E.164, and names a `+` code from any other country as not open yet. A `+` number from one of the 14 sale-only island countries (`phoneSaleOnlyCountryPrefixes`, owner decision 2026-12-10: Google Play sells plans there, but no verification SMS is sent) instead shows that the free credits are not offered there, with a button to the plans page (`phone_sale_only_notice.dart`); a device region in one of them shows the same notice before a number is typed. The starting country follows the device region, then the interface language (Vietnamese -> Vietnam, Filipino -> Philippines, Japanese -> Japan, Portuguese -> Brazil, Spanish -> Mexico), then Thailand. Firebase's SMS region policy must allow the same list (`FIREBASE_SETUP.md`); the app check alone does not stop SMS to other countries. From build 2014 the Android app carries the reCAPTCHA SDK so the sign-in system can score each SMS request for toll fraud (reCAPTCHA SMS defense, audit mode first; `FIREBASE_SETUP.md`, "SMS fraud check").
- While a code is requested or confirmed, the phone and code fields are locked. The phone field refuses typing or a paste longer than the country's numbers (`phoneNumberFits`, `maxNationalDigits`) and says so (`phoneVerificationTooLongMessage`) instead of cutting the paste down to another number; deleting always goes through. When the SMS provider gives no answer at all, the screen offers a retry after the native timeout plus 5 seconds, counted only while PostDee is on screen: a browser page that checks the seller is not a robot does not use it up, and the full wait starts again on return (`_SendDeadline` in `phone_verification_service.dart`). On iOS that check opens inside the app, so there it still counts.
- Public store pages negotiate Thai/English/Vietnamese/Filipino from `Accept-Language` (`fil` aliases `tl`), default to English, and preserve owner-written content, `Vary`, `no-store` and CSP/nonce. Fonts and artwork remain unchanged. Private pushes group devices by the same four interface languages; older devices with no language retain Thai. Caption output remains separate: explicit output and clip evidence keep priority over the final UI-language fallback, with UI `tl` mapped to the caption catalog's `fil`. No schema/data migration is needed; deploy API before Mobile.
- Keep country-specific legal, tax, platform-policy, and privacy requirements behind explicit launch checklists before opening each market.

Design system:

- Light is the default; the saved theme preference can select dark mode.
- `AppTheme` supplies shared palettes, spacing and component tokens. Light
  backgrounds use `#F2F5F2` with white cards; dark backgrounds use `#0E1411`
  with `#19221D` cards.
- Green is the shared action accent; social platform colors remain small
  accents/icons.

## Backend API

Path:

```text
apps/api
```

Backend stack:

- Node.js
- Express
- TypeScript
- Prisma
- PostgreSQL schema (Render)
- Upstash Redis/BullMQ adapter (not enabled in the current single-instance deployment)
- Cloudflare R2 video storage and managed multipart adapters
- Firebase ID token verifier
- Firebase Cloud Messaging (FCM) sender
- Gemini caption provider with production provider/device verification remaining
- ElevenLabs Scribe v2 transcription (available to the real-clip caption fallback); the Gemini AI auto-editing recipe flow is retired, its routes always answer `410`, and its code was deleted 2026-11-29
- RevenueCat webhook and authenticated Restore/resync adapters
- PostProxy client (`modules/postProxy`, with a test fake) and the signed `POST /webhooks/postproxy` receiver with `ProviderWebhookEvent` de-duplication (processed deliveries purged after 30 days)
- Channel disconnect alerts (2026-12-15, `modules/postProxy/postProxyProfileWebhooks.ts`): `profile.disconnected` with `origin: automated` reads the profile back and, through a compare-and-set on `SocialConnection.providerDisconnectedAt`, pushes the member once (`notifications/socialConnectionDisconnectedNotifier.ts`, type `social_connection_disconnected`); `profile.connected`, a completed connect into the slot, or a refresh that lists the profile active clears it. The connection list reads such an account `reconnectRequired` with `reconnectReason: disconnected`. The PostProxy webhook subscription is the switch
- PostProxy connections (`SOCIAL_PUBLISHER=postproxy`, local candidate): one PostProxy profile group per account set (`PostProxyProfileGroup`), connect/return/refresh/Facebook Page choice/transfer/disconnect/readiness/account-deletion in `modules/socialConnections/postProxyConnectionFlow.ts`; saved connections carry `provider` (`POSTPEER | POSTPROXY`), and rows of the inactive provider read as "reconnect needed". Profiles PostProxy lists with another group's id are set aside (warning log `SOCIAL_POSTPROXY_PROFILE_GROUP_MISMATCH`, a count only); profiles listed without a group id are kept for every step (leftover cleanup, completing a connect, transfer), because whether PostProxy always sends `profile_group_id` is not confirmed live, and how many lacked it is logged as info (`SOCIAL_POSTPROXY_PROFILE_GROUP_MISSING`, a count only, never ids) so the rule can be tightened once logs show the field is always present. Publishing readiness (`publishingReadinessRoutes.ts`) also checks that a ready Facebook row's saved Page is still in its profile's Page list (one lookup per profile per request; a found Page is remembered for 10 minutes per instance)
- PostProxy publishing (`SOCIAL_PUBLISHER=postproxy`, local candidate; `modules/postProxy/postProxyPublishing.ts`): PostProxy holds the schedule. `POST /posts` writes the post (`publishProvider = POSTPROXY`) and one `PENDING` `PlatformPublish` row per platform in its quota transaction; the in-process scheduler's poll runs the outbox instead of the due-post loop and creates one PostProxy post per row (stable idempotency key, retries, provider pauses); result webhooks (`platform_post.*`, `media.failed`) and a 5-minute reconciler (first read 15 minutes after the post's time, plus one read 10 minutes after acceptance for rows accepted more than 30 minutes ahead, 2026-12-10) finish rows with compare-and-set writes, then the post status and the one push follow. Posts queued for PostPeer before the switch fail as reconnect required when due. Caption edits, reschedules, publish now and cancels change PostProxy first (`postProxyPostSync.ts`; edits close 6 minutes and cancels 5 minutes before the time), account changes cancel waiting posts (`pendingPlatformPostCanceller.ts`), and a schedule guard (`postProxyScheduleGuard.ts`: a cycle every 10 minutes over the owners with a platform due within 30 minutes or overdue in the outbox, one batch of 50 owners per scheduler poll with 30-second pauses between batches until a short batch ends the cycle, so one poll never carries more than one batch; and at once after RevenueCat events) fails waiting posts whose paid plan ended or whose account set is locked (a paid plan or bought extra set still `ACTIVE` and renewing counts for 24 hours past its stored end, for a late RevenueCat renewal, 2026-12-10). Deleting a post one platform already received (`PUBLISHED`, or `FAILED` with its unit kept) keeps it: `postProxyPostSync.keepDeliveredPost` cancels only the platforms still waiting (units back) and settles the post, the route answers `409 POST_ALREADY_PUBLISHED` with the latest post, and `cancelPost`/`removePlatform` and the Prisma `remove`/`removePlatform` (a `platformPublishes: { none: … }` condition inside the transaction) refuse to remove such a post or a delivered platform for every caller, transfers included. Each row has a due time (`providerDueAt`) that moves with publish now and reschedules; the 24-hour create give-up runs even while PostProxy refuses creates. A platform that never reached the social platform is refunded once (`Post.refundedPlatforms`; since 2026-12-10 a monthly unit returned in a later UTC month than the post was created is also recorded in `MonthlyPostUnitReturn` and counts in the month it was returned, and posts paid by the free welcome grant carry `Post.freeWelcome` so a paid plan's monthly count leaves them out; decided per row by `PlatformPublish.providerRefundable`, applied by the post settler); results show `refunded: true`. A YouTube refusal for an upload limit (quota, rate or channel upload limit; PostProxy does not retry it) is refunded too and gets its own "try again later" message (2026-11-28). PostProxy deletes that fail while the local change goes on are owed in `PostProxyPendingDelete` and retried until PostProxy confirms. A 402 pauses only creates; 401, 429 and 5xx pause every PostProxy call; each pause start alerts administrators by push. Since 2026-12-08 the in-process scheduler's PostPeer refusals (free plan) alert administrators too (`workers/providerRefusalAlerts.ts`: used-up credits and a refused key at once, 503/429 after 30 minutes without an accepted post, one push per reason per hour), and a scheduled row's signed video and Instagram cover URLs live until its time plus 24 hours (at most 7 days) in case PostProxy reads them late. A 403 never pauses PostProxy calls; the refused post backs off on its own and fails as reconnect required only after five 403s and once another group's create went through after its first 403 (in-memory evidence, single scheduler instance; a restart only delays a failure), so an account-wide refusal of writes fails nobody before the 24-hour give-up. After a rollback to another `SOCIAL_PUBLISHER` with the key kept, the outbox, webhooks, reconciler, owed deletes and guard keep serving existing PostProxy posts next to the due-post loop (scheduler `runSideWork`, started on every poll beside the due-post round with its own single flight, so a slow due-post round never delays it). Every post response carries `changeRules` so the app follows the right edit and cancel windows per post
- Direct TikTok foundation (`TIKTOK_PUBLISHER=postproxy|direct`, default `postproxy`; step 1 of `docs/superpowers/plans/2026-11-26-direct-tiktok-publishing.md`, not wired into routes yet): `modules/tikTok` holds the typed TikTok Login Kit + Content Posting API client (OAuth code exchange, rotating refresh, revoke, user info, creator info, Direct Post and inbox init, status) with a test fake, and the AES-256-GCM token box that seals tokens bound to a context (the member and TikTok account since step 2). `TikTokCredential` (one row per `SocialConnection`, cascades with it) stores only sealed tokens and expiries.
- Direct TikTok connections (step 2, `TIKTOK_PUBLISHER=direct` only): `modules/tikTok/tikTokConnectionFlow.ts` issues the Login Kit URL on the usual nonce attempt (`provider TIKTOK`, OAuth `state` = return token), the public `GET /social-connections/tiktok/callback` only seals the code into the attempt, and the authenticated refresh exchanges it and saves the connection with its sealed credential in one store write. `tikTokTokenService.ts` refreshes access tokens on use (single-flight per connection, compare-and-swap on the rotated refresh token, `invalid_grant` drops the credential) and revokes on disconnect, slot replacement and account deletion; `tikTokRefreshSweeper.ts` (started by `server.ts`) refreshes credentials within 30 days of refresh-token expiry every 12 hours. `socialConnectionProviders.ts` is the one rule for which provider can post per platform (connections payload, readiness, post targets, publishing options); posting to a direct TikTok account stays refused until step 3.
- Direct TikTok publishing (step 3, `TIKTOK_PUBLISHER=direct` only): a POSTPROXY post's TikTok row bound to a direct TikTok account is marked `PlatformPublish.deliveryProvider = 'TIKTOK'` and waits for its time; `modules/tikTok/tikTokPublishing.ts` (run by the in-process scheduler poll next to PostProxy's work) re-checks plan, set lock, connection and `creator_info`, calls TikTok `init` with `FILE_UPLOAD`, records the `publish_id` by compare-and-set, uploads 10 MB ranges read through `tikTokMediaReader.ts` (signed ranged GETs), polls `status/fetch`, and settles with the shared PostProxy settler (refund once, one push). PostProxy's outbox, result checks, webhooks, guard and sync skip `TIKTOK` rows; its 24-hour give-up still covers them (rollback safety).
- Threads (`THREADS` platform, PostProxy only, local candidate; `modules/posts/threadsPlatform.ts`, `modules/socialConnections/socialPlatformListing.ts`): a fifth destination through PostProxy (slug `threads`, `platforms.threads.topic_tag`, 500-character text, Instagram Reels file); the server (`normalizeThreadsTopicTag`) and the app (`cleanThreadsTopic`) both remove every leading `#` from a topic and trim it; other publishers answer `PLATFORM_NOT_AVAILABLE`. Connection lists include it only for apps that send `X-PostDee-Platforms: THREADS`, so installed builds keep four platforms. Free members see it locked (paid plans only). Design: `docs/superpowers/plans/2026-12-01-threads.md`.
- Post stats (`POST_STATS_SYNC=off|on`, default `off`, PostProxy mode only, local candidate; `modules/postStats/`): an hourly in-process sweeper, started by `server.ts`, reads PostProxy post stats (`GET /api/posts/stats`, 50 ids a call) for paid members' published PostProxy posts on PostProxy's own rhythm (1 h, every 2 h to 48 h, every 6 h to day 7, daily to day 30), stores the latest totals on `PlatformPublish` (`views`, `likes`, `comments`, `shares`, `statsUpdatedAt`, `statsCheckedAt`) and one snapshot per UTC day in `PlatformPublishStatsDay`; `GET /post-stats/summary` and `/post-stats/posts` turn snapshots into daily gains over 7, 30 or 90 days (the summary lists the ranges it answers in `ranges`; 90 days added 2026-12-02 and still sums each post's first 30 days), for every account set together or, with `?accountSet=`, one set (a post stored without a set counts in the primary set). The app's Home shows the design-B card (paid) or a teaser (free) in place of the connected-channels card, only while `subscription.postStats.enabled`; Home counts every set, and with two or more sets the stats screen shows every choice as a button ("ทุกบัญชี", then each account by name). Each ranked post shows its server still (`thumbnailUrl`, signed by the shared `modules/posts/optionalPreviewUrl.ts`) and opens the post's details on a tap; a note under the totals, and on Home's card instead of a last-updated time, says only posts sent through PostDee count and the numbers may trail each app. Design: `docs/superpowers/plans/2026-12-01-post-stats.md`.
- Free plan on PostPeer (`SOCIAL_FREE_PLAN_PUBLISHER=off|postpeer`, default `off`, PostProxy mode only, local candidate; `modules/socialConnections/memberPostingProvider.ts`): one posting provider per member — paid plans and trials post through PostProxy, `BASIC` members through PostPeer (a `BASIC` member who still has a saved PostProxy account stays on PostProxy until cleanup removes it); both connect flows are registered at once and chosen per request, rows of the other provider read `reconnectRequired` with `reconnectReason: plan_changed`, `BASIC` may use only TikTok and YouTube Shorts (`planLocked`, `403 PLAN_PLATFORM_NOT_INCLUDED`), the scheduler starts the PostPeer due-post loop and the PostProxy work side by side on every poll, each with its own single flight, so slow PostPeer publishes never delay paid posts, and group cleanup deletes every set after a paid plan ends (`every_set`). Design: `docs/superpowers/plans/2026-12-01-free-plan-postpeer.md`.
- PostProxy group cleanup (`SOCIAL_GROUP_CLEANUP=off|dry_run|on`, PostProxy only, local candidate; `modules/postProxy/postProxyGroupCleanup.ts`): an hourly in-process sweeper, started by `server.ts`, deletes the PostProxy groups of sets locked by the plan for 7 days, of free members inactive for 30 days, of bought extra sets that are not renewed (rule 4, `EXTRA_SET_ENDED`, at the add-on's access end; kept sets include bought sets the store still counts) and of sets without a working connection for more than 14 days, after a warning push 3 days before (and at least 48 hours old); PostProxy bills even an empty group (support answer 2026-12-01), so an empty group whose set has no saved account (an abandoned connect, or every account disconnected) goes, without a warning, as soon as a later run confirms it empty; condition times and the warning live on `PostProxyProfileGroup` (the warning is a compare-and-set, listed to the member as `cleanupWarnings` on `GET /social-connections`), each warning and removal is a `SocialGroupCleanupEvent` row shown on the admin member detail, and the sweep cursor is a `BackgroundJobCursor` row. PostProxy is deleted first, then the set's waiting posts fail and its local rows go in one owner-fenced write; provider-wide PostProxy failures stop the run, any other PostProxy error skips that group
- Reminder channels (`REMINDER_CHANNELS=off|on`, default `off`, pinned `on` in `render.yaml` since 2026-12-21 (owner) and `off` in `render.staging.yaml`, `on` needs `PUBLISH_QUEUE=memory`; owner decisions 2026-12-16 and 2026-12-17; `docs/superpowers/plans/2026-12-16-reminder-channels.md`, `docs/superpowers/plans/2026-12-17-ig-fb-kinds-per-account-set.md`): a REMINDER provider that never calls a posting service. Since 2026-12-18 each kind is its own `Platform` value, `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE` or `FACEBOOK_GROUP` (`modules/reminders/reminderChannels.ts`: `AutomaticPlatform` is the five posting platforms, `ReminderPlatform` the three, `readBrandPlatform` maps a reminder platform to Instagram or Facebook for captions and push labels). A reminder channel is a `SocialConnection` on its reminder platform with `provider = 'REMINDER'`, a server-made `reminder:<uuid>` account id, no external id, the member's name and `accountKind` written from the platform; routes in `modules/socialConnections/reminderConnectionRoutes.ts`; the usual one-account-per-platform-per-set rule therefore gives each set one automatic Instagram, one Instagram personal account, one Facebook Page, one profile and one group. The PostPeer/PostProxy connect, refresh, reconcile, readiness and cleanup paths loop over the automatic platforms only, and the provider rules read reminder rows as active. Apps opt in per platform by naming the reminder platforms in `X-PostDee-Platforms` (`socialPlatformListing.ts`; the 2026-12-16 token `REMINDER` is retired), so older apps never see more than the original platforms plus `THREADS`, and get `409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED` on the reminder routes and posts. A post whose platforms are all reminder platforms is stored with `publishProvider = 'REMINDER'` and rows with `deliveryProvider = 'REMINDER'` (`modules/reminders/reminderPostRouting.ts`; mixed posts answer `409 REMINDER_CHANNEL_SEPARATE_POST`; a Facebook profile and group are one post with two rows); the PostProxy outbox, workers and guard skip them, and the PostPeer and PostProxy publishers refuse a reminder platform with `PlatformNotAvailableError`. The runner `modules/reminders/reminderPublishing.ts` (run by the in-process scheduler poll, whatever the switch says, so reminders already scheduled still fire after it is turned off) checks owner, plan, set lock and the bound channel at the due time (else `FAILED` with the unit returned), then one compare-and-set moves the post to `PUBLISHING` and marks its rows pushed for 7 days, and only then `modules/notifications/reminderNotifier.ts` sends one `post_reminder` push (seven languages, each brand named once, Android high priority, an "update PostDee" body for devices without the `reminder_platforms` capability). The member answers through `modules/reminders/reminderRoutes.ts` (`GET /posts/:id/reminders`, `POST /posts/:id/reminders/:platform/result`): `POSTED` publishes the row, `NOT_POSTED` and expiry after 7 days fail it without a refund, and the post settles once every row is final, with no result push. Pro and Business reminder posts carry `Post.unitFree` and skip the monthly count; reminder platforms are exempt from `platformDailyPostLimits.ts`. Media retention keeps a waiting post's files because it deletes only finished posts' files. The admin console's system health leaves reminder rows out of deliveries and failure reasons. Migration `20261218100000_reminder_platform_values` adds the enum values; `20261218100100_reminder_platform_backfill` moves 2026-12-16 reminder rows; an API rollback past 2026-12-18 first runs `prisma/rollback/20261218_reminder_platform_values_reverse.sql`.
- Opt-in Sentry reporter verified by local API/APK12041 ingestion, isolated cloud event and actual drained-main-process fatal/restart; clean Staging a0540a3, temporary hook removed, native Crashlytics retained/enabled

Main route groups:

This is a summary; `API.md` is the full route and payload contract.

- `GET /health`
- `GET /publishing/readiness`
- `GET /auth/me`
- `POST /uploads`
- `POST /uploads/:uploadId/parts/:partNumber`
- `POST /uploads/:uploadId/complete`
- `GET /uploads/:uploadId`
- `DELETE /uploads/:uploadId`
- `GET /posts`
- `POST /posts`
- `PATCH /posts/:id`
- `POST /posts/:id/publish-now`
- `DELETE /posts/:id`
- `GET /captions/quota`
- `POST /captions/generate`
- `GET /templates`
- `POST /templates`
- `GET /channel-presets`
- `POST /channel-presets`
- `PUT /channel-presets/:id`
- `DELETE /channel-presets/:id`
- `GET /analytics/summary` (authenticated legacy route; `410 ANALYTICS_RETIRED`)
- `GET /billing/subscription`
- `POST /billing/revenuecat/webhooks`
- `POST /billing/revenuecat/resync`
- `POST /billing/store/verify`
- `POST /billing/mock-success`
- `POST /billing/google-play/notifications`
- `POST /billing/apple/notifications`
- `POST /devices`
- `DELETE /devices`
- `GET /social-connections`
- `POST /social-connections/:platform/connect`
- `POST /social-connections/refresh`
- `POST /social-connections/transfer`
- `DELETE /social-connections/:platform`
- `GET /social-connections/publishing-readiness`
- `GET /social-connections/TIKTOK/publishing-options`
- Store-link profile, image and customization routes, including public `GET /p/:slug`
  and, when `PUBLIC_STORE_LINK_BASE_URL` is set, `GET /:slug` on that short-link
  host (`linkInBioPublicHost.ts` routes that host to store pages, their assets
  and the public legal pages only; every other path there answers 404)
- Public legal pages `GET /privacy`, `/terms`, `/privacy/en` and `/terms/en`
  (`modules/legal`), generated from `docs/PRIVACY_POLICY*.md` and
  `docs/TERMS_OF_SERVICE*.md` by `npm run legal:generate`
- `GET /support/status` and authenticated support chat/message/handoff routes
  (writing is for paid plans since 2026-12-09, `supportChatAccess.ts`; the free
  plan reads its chat and gets `403 SUPPORT_CHAT_PAID_PLAN_REQUIRED` on writes),
  plus stickers, pictures and typing signals (2026-12-03): app-owned stickers
  from `shared/support-stickers/` (`scripts/generate-support-stickers.mjs`
  writes the TypeScript and Dart lists and the app's PNGs); pictures checked
  and stripped of metadata byte by byte (`modules/supportChat/supportImage.ts`),
  stored through `VideoStorage` under the member's `uploads/<owner>/` prefix
  (`supportImageFiles.ts`, not an upload session, so the unused-upload cleanup
  never sees them) and deleted after 30 days by an hourly in-process sweeper
  started by `server.ts` (`supportImageRetention.ts`); typing is a timestamp
  per side on `SupportThread`, read by the app's 5-second chat poll and the
  admin console's 3-second `thread-state` check
- Account deletion readiness and `DELETE /account`, with public `/account-deletion`
- Optional `/admin` web console and role-protected `/admin/api/*` routes,
  including the owner-only `POST /admin/api/costs/report`,
  `/admin/api/costs/settings` and `/admin/api/revenue/report`, and
  `POST /admin/api/growth/report` and `/admin/api/health/report` for owners and
  viewers (see "Admin console extensions" below)
- `GET /queue/jobs`

Retired compatibility routes: `/ai-edits/*` (including
`POST /ai-edits/prepare`) always return `410 AI_EDITING_RETIRED`
(`modules/aiEdits/aiEditRetirement.ts`); the editing code and the
`AI_EDITING_ENABLED` rollback switch were deleted 2026-11-29. They are not current
product features. The analytics compatibility route above always returns its retirement
response after authentication.

## Module Layout

```text
apps/api/src
  app.ts
  server.ts
  config
  monitoring
  readiness.ts
  modules
    account
    admin
    aiEdits        (retired: 410 router + usage history for account deletion)
    analytics
    appCheck
    auth
    billing
    capacity       (plan sales limits and capacity alerts)
    captions
    captionStyles
    channelPresets
    clipReviews  (empty local leftover; no tracked source or active routes)
    devices
    legal
    linkInBio
    notifications
    platformPublishes
    postProxy
    posts
    postStats
    queue
    security
    serviceStatus
    shared
    socialConnections
    storage
    subscriptions
    supportBot
    supportChat
    templates
    tikTok
    transcription
    uploads
    users
  routes
  workers
```

The local modules directory can contain 34 names above; `clipReviews` is an
empty untracked leftover, so a clean checkout has 33 tracked module
directories (list checked against the tree on 2026-12-04).
`monitoring/` and `readiness.ts` are siblings of `modules/`, not feature modules.

Key idea:

- Routes parse HTTP requests and return responses.
- Services validate business input.
- Stores/repositories hide memory vs Prisma persistence.
- Factories select mock/local implementations from environment config.

### Admin console extensions

New admin console features plug in without growing `adminRoutes.ts` or
`web/admin.js` (added 2026-12-02):

- Backend: `modules/admin/adminExtensions.ts` defines `AdminApiExtension`, a
  function that receives the `/admin/api` router and an `AdminApiContext`
  (`config`, `now`, `data`, `actor`, `role`, and the `ownerOnly`,
  `recentSignIn` and `fail` helpers). `createAdminExtensions` lists them;
  `app.ts` passes the result to `registerAdminConsole` as `extensions`, which
  installs them after every built-in route and after rate limiting,
  authentication, the role check and the POST origin check, so an extension can
  add paths but never replace one. The local preview passes its own
  memory-backed extensions.
- Browser: each page is its own classic script `web/admin-<name>.js` that pushes
  `{ id, name, iconPath, after, ownerOnly, messages, create(ctx) }` onto
  `globalThis.PostDeeAdminPages`; `web/admin.html` loads it with a
  `<script type="module">` tag before `admin.js`. `admin.js` adds the page to the
  navigation (hidden from viewers when `ownerOnly`), creates one instance per
  page and sign-in, calls its `load`/`render`/`asOf`, and skips the 60-second
  refresh while its optional `paused()` is true. The asset route and
  `scripts/copy-admin-assets.mjs` serve and copy every `admin(-[a-z]+)?.(js|css)`.
- The first extension is the owner-only cost and profit page:
  `adminCosts.ts` (settings validation, the UTC month rule and the pure
  `computeCostReport`), `adminCostStore.ts` (the `AdminCostSetting` store with an
  optimistic version, and the usage read: one read-only snapshot with one
  grouped SQL query, one row per member), `adminCostRoutes.ts`
  (`/admin/api/costs/report` and `/costs/settings`) and `web/admin-costs.js`.
  It needs no environment variable; `ADMIN_COST_RATES_JSON` still feeds only
  the Reports page's `estimatedUsd`.
- Three read-only report pages follow the same split (added 2026-12-03): a pure
  file with the types, arithmetic and Thai notes and no clock, a store with a
  memory source and a Prisma source that reads one read-only RepeatableRead
  snapshot through `readSnapshot` (`adminDataSource.ts`) with every query
  bounded by `asOf`, a route file, and a page script:
  - Revenue, owner only: `adminRevenue.ts`, `adminRevenueStore.ts`,
    `adminRevenueRoutes.ts` (`/admin/api/revenue/report`) and
    `web/admin-revenue.js`. It reads the prices, VAT, store fee and exchange
    rate from the cost page's settings: `createAdminExtensions` builds one cost
    settings store and passes it to both extensions, and `adminCosts.ts`
    exports `netOfVatAndStoreFee` and `extraSetsPriceThb` so both reports price
    the same way.
  - Growth, owners and viewers: `adminGrowth.ts` (the 30/90-day period, the UTC
    day and Monday-start week calendar), `adminGrowthStore.ts` (five grouped
    queries, never one per day or per member), `adminGrowthRoutes.ts`
    (`/admin/api/growth/report`) and `web/admin-growth.js`.
  - System health, owners and viewers: `adminHealth.ts` (ten checks with levels
    `OK`, `WATCH` and `PROBLEM` from `healthThresholds`, the deliveries table and
    the failure reasons through `adminPublishFailure`), `adminHealthStore.ts`,
    `adminHealthRoutes.ts` (`/admin/api/health/report`) and
    `web/admin-health.js`. It reads only PostDee's own database and calls no
    outside provider.
  Without a database each of the three answers from a memory source for a
  service with no members. They add no table, migration or environment
  variable. `navigate()` in `web/admin.js` scrolls the window back to the top
  when another page is opened.
- Admin action log (added 2026-12-03, not yet merged): `adminActionLog.ts`
  writes one `AdminActionLog` row per completed admin action that has no audit
  table of its own (`adminActionKinds`: store page takedown, service notice
  create/update/resolve, cost settings save, Dot switch, member note add and
  delete, member export). `app.ts` builds one recorder
  (`createPrismaAdminActionLog`, or a memory log without a database) and passes
  it both to `registerAdminConsole` (`actionLog`, used by the built-in routes)
  and to `createAdminExtensions` (`AdminExtensionDeps.actionLog`). Built-in
  routes and the cost settings save log best effort through
  `recordAdminActionSafely` (a failed write is logged, never thrown); the notes
  store writes the note and its log row in one transaction
  (`writeAdminActionRow` with the transaction client); the export writes its
  row before sending the file and refuses without it. Without a database the
  notes store and the history reader share one memory log.
- Three more extensions use the action log (added 2026-12-03, not yet merged):
  - Advanced member search, owners and viewers, export owners only with a
    recent sign-in: `adminDirectory.ts` (strict filter validation, the
    `(createdAt, id)` keyset cursor, the memory matcher and the CSV columns
    `directoryCsvColumns`), `adminDirectoryStore.ts` (one typed Prisma where
    clause of relation filters, no raw SQL; keyset pages of 50 read backwards
    on the new `User(createdAt, id)` index, a total count capped at 10,000, and
    an export that refuses after one capped count above 50,000 or else reads
    keyset batches of 1,000, each its own read-only snapshot),
    `adminDirectoryRoutes.ts` (`/admin/api/directory/search` and `/export`),
    `web/admin-directory.js` and `web/admin-directory.css`. Measured on 200,000
    synthetic members: every search page under 1 s, a 6,667-row export about
    2 s, an over-limit export refused well under 1 s.
  - Member notes, owners and viewers: `adminNotes.ts` (validation, limits and
    `adminRoleOf`), `adminNotesStore.ts` (memory and Prisma; a per-member
    `pg_advisory_xact_lock` keeps the 100-note limit under concurrent adds),
    `adminNotesRoutes.ts` (`/admin/api/notes/list`, `/add`, `/delete`) and
    `web/admin-notes.js`, a member panel rather than a page.
  - Unified history, owners and viewers: `adminHistory.ts` (request rules, the
    kind-to-category map, the `(time, source rank, id)` cursor and a stable
    merge that never compares ids in JavaScript), `adminHistoryStore.ts` (memory
    reader, and a Prisma reader that reads `AdminTrialAudit`,
    `AdminAccountDeletion` and `AdminActionLog` in one read-only snapshot,
    each already ordered and cut after the cursor by the database),
    `adminHistoryRoutes.ts` (`/admin/api/history/list`), `web/admin-history.js`
    and `web/admin-history.css`.
- Member panels: a section inside the member drawer is a classic script that
  pushes `{ id, messages, create(ctx) }` onto
  `globalThis.PostDeeAdminMemberPanels`. `admin.js` creates one instance per
  panel and sign-in on first use (`ctx` gives `h`, `button`, `when`,
  `translate`, `role` and `api`), calls `open(member)` when a member is opened,
  `render(member)` on every drawer render (the panel keeps its own state and
  root node so typing survives a re-render) and `close()` when the drawer
  closes; instances are dropped on sign-out. The page and panel `api` helper
  takes `{ signal, csv }`; with `csv: true` a successful response body comes
  back as text instead of parsed JSON (errors are still read as `{ code }`),
  which the member export turns into a download. The sidebar now scrolls when the
  menu is taller than the window. Owners see 17 menu entries and viewers 15.
- Capacity and sales (added 2026-12-04), owners and viewers, saving owners
  only. It follows the same split:
  - `adminCapacity.ts`: plan rows, changed-field paths and Thai check names.
  - `adminCapacityRoutes.ts`: `/admin/api/capacity/report`, `/settings` and
    `/alert-push`.
  - `web/admin-capacity.js`.

  It reads the settings store and plan-sales service from
  `modules/capacity/` (`AdminExtensionDeps.capacity`, built once in
  `app.ts` and shared with the member billing routes):
  - `capacitySettings.ts`: types, defaults with every plan open, validation.
  - `capacitySettingsStore.ts`: `AdminCapacitySetting`, optimistic version.
  - `capacityAlertPush.ts`: the team push mode (`ALL`, `PROBLEM_ONLY`, `OFF`)
    in its own `AdminCapacitySetting` row (id `alertPush`), so the strict
    `global` row keeps its keys.
  - `planSales.ts`: sales rules per member, paying and trial counts, a
    30 s / 60 s cache cleared on save, and the fail-open helper for
    member routes.
  - `capacityReportReader.ts`, which builds the live checks out of:
    - `capacityAlerts.ts`: checks, levels and the repeat rule;
    - `capacityAlertSource.ts`: delivery counts that match the health
      page, split by `Post.publishProvider`; `POSTPROXY` is paid, null is
      the free plan;
    - `platformLimitFailure.ts`.

  `capacityAlertMonitor.ts` is created in `app.ts` as
  `app.locals.capacityAlertMonitor` only while the admin console is
  configured, and is started and stopped by `server.ts`. Every 15 minutes it
  claims a push in `AdminCapacityAlert` before sending `team_capacity_alert`
  to owners and viewers, so two instances during a deploy push once. It reads
  the push mode once per run and skips a level the mode does not allow before
  the claim (a run whose mode cannot be read sends nothing). The health page
  adds every capacity check at WATCH or PROBLEM as a row, whatever the mode.

## Data Model

Prisma schema path:

```text
apps/api/prisma/schema.prisma
```

Important models:

- `User`: app user identity.
- `Post`: server-side queued/publishing/result lifecycle record with caption,
  platforms, optional schedule time, an immutable `platformSettings` snapshot,
  and an internal/redacted `platformTargets` snapshot. It has no local-draft
  API contract; the older Prisma `DRAFT` enum value is normalized to `QUEUED`.
- `Template`: reusable text snippets.
- `ChannelPreset`: a member's saved channel setup for the create-post flow
  (name plus a JSONB `channels` list of platform, optional connection id and
  allowlisted reusable settings), at most 5 per member, cascading from `User`.
  The API re-validates `channels` on every read.
- `PlatformPublish`: per-platform publish record with retained historical metric
  columns and public
  `deliveryOutcome` (`LIVE|PRIVATE|UNLISTED|DRAFT`) and internal/redacted
  `providerPostId`.
- `Subscription`: Basic/Starter/Pro entitlement state.
- `RealClipCaptionUsage`: monthly usage ledger for paid AI caption generations
  from selected clips. Free plan welcome caption credits are recorded in the
  same table under the fixed `monthKey` `free-welcome` (one grant per account).
- `FreeWelcomeGrant` (2026-12-07): one free plan welcome grant per phone number
  and per account. Keyed by `phoneHash`, an HMAC-SHA256 of the normalized E.164
  number under an HKDF subkey of `REVENUECAT_WEBHOOK_AUTH_TOKEN` (never the
  number itself), with `startedAt`, `expiresAt` and the post units and AI
  caption credits granted. `userId` is unique and set to null when the account
  is deleted, so the row outlives the account and the same number never claims
  again; the Privacy Policy (sections 2, 4 and 8) discloses this. Rotating the
  webhook token lets every number claim once more.
- `AiEditUsage`: monthly minute ledger for the retired Pro AI editing feature;
  kept so account deletion can clear historical rows.
- `DeviceToken`: per-user FCM registration token, with the app's
  `capabilities` list (for example `reminders`, 2026-12-16).
- `User.lastActiveAt`: last signed-in request, written at most once per UTC day.
- `ProviderWebhookEvent`: received provider webhook delivery ids (no payload)
  for de-duplication; not owned by a user.
- `SocialConnection` and `PostPeerProfile`: per-user provider connection state.
  Since 2026-11-14 each row has a `setNumber` (account set "account 1/2/3"),
  unique on `userId` + `platform` + `setNumber`. A reminder channel
  (2026-12-16) is a row with `provider = 'REMINDER'` and `accountKind`
  (`PERSONAL`, `PROFILE`, `GROUP`); its post rows record
  `PlatformPublish.memberNotifiedAt`, `memberConfirmedAt` and `memberResult`,
  and `Post.unitFree` marks reminder posts that use no monthly unit.
- `SocialAccountSet`: per member and set number, an optional member-chosen name
  and `activeSelectedAt` (the member's choice of active sets after a
  downgrade). A set without a row is unnamed and unchosen.
- `SocialConnectAttempt`: expiring per-user/platform connection admission state,
  with a hashed nonce and baseline provider integration IDs. A refresh with
  the nonce completes it; since 2026-12-10 a refresh without the nonce (the
  app lost it) may complete the caller's own live attempt on a clean success
  (`lostPostPeerConnectAttempts.ts`, `postProxyConnectionFlow.ts`).
- `SocialConnectionTransfer`: one row per social account moved from one member
  (`fromUserId`) to another (`toUserId`), with platform, account display name
  and `kind` (`USER_TRANSFER`). It backs the previous holder's moved-away
  notice; account deletion removes the member's outgoing rows and clears
  `toUserId` on incoming ones.
- `LinkInBioProfile`: store-link content, appearance and publication state.
- `LinkInBioSlugReservation`: temporary protection for released slugs, retained
  after account deletion without a `User` relation.
- `LinkInBioImage`: owned R2 image metadata and draft-reference/deletion guards.
- `SupportThread` and `SupportMessage`: a member's support conversation and
  messages, cascading from `User` on deletion.
- `SupportBotSetting`: the global owner-controlled Dot enablement switch;
  no setting means off.
- `ServiceIncident`: customer-facing service notices and their resolution state;
  since 2026-12-08 an optional English title and message (`titleEn`,
  `messageEn`, both or neither, a CHECK constraint) that apps in languages
  other than Thai show.
- `AdminTrialAccess` and `AdminTrialAudit`: trial grants and the corresponding
  operator audit records.
- `AdminAccountDeletion`: durable operator deletion requests, retained without
  a `User` relation; `COMPLETED` rows are pruned 1,092 days after `completedAt`
  (see the deletion evidence retention rule below).
- `AdminCostSetting`: the monthly amounts an owner typed on the admin cost and
  profit page (JSON `settings`, `version`, `updatedBy`, `updatedAt`); one row,
  id `global`, enforced by a check constraint. No member data and no `User`
  relation; without a row the API uses built-in starting values. Added by the
  additive migration `20261202120000_admin_cost_settings`, which runs before
  the new code starts; older code ignores the table.
- `AdminMemberNote`: internal notes administrators write about a member in the
  admin console (`id` a browser-made UUID, `userId`, `authorId` an
  administrator UID, `body` 1-1,000 characters by a check constraint,
  `createdAt`). No member-facing route returns them; cascades from `User`.
- `AdminActionLog`: admin actions without a table of their own (`actorId`,
  `kind`, optional `targetUserId`, JSON `detail` that never holds note text,
  amounts or exported rows, `createdAt`). A row about a member cascades from
  `User`; rows without a member stay. Both tables, the `User(createdAt, id)`
  index and a backfill of earlier notices, the last Dot switch and the last
  cost settings save come from the additive migration
  `20261203100000_admin_notes_action_log`, which runs before the new code
  starts; older code ignores them.
- `AdminCapacitySetting`: the plan sales switches and capacity alert levels
  an owner saved on the admin "capacity and sales" page.
  - Shape: JSON `settings`, `version`, `updatedBy`, `updatedAt`. One row,
    id `global`, enforced by a check constraint. No member data.
  - Without a row every plan is open and the alert levels are the built-in
    defaults.
  - Added by the additive migration `20261204100000_admin_capacity_settings`.
- `AdminCapacityAlert`: the last capacity alert push per check.
  - Shape: `checkId` (primary key), `level` (`WATCH` or `PROBLEM`, checked),
    `value`, `lastSentAt`, `updatedAt`. No member data and no `User`
    relation.
  - Added by the additive migration `20261204110000_admin_capacity_alerts`.

  Both migrations run before the new code starts; older code ignores them.
- `MonthlyAddonPurchase`: add-on purchase/revocation records; consumed
  transaction tombstones survive account deletion to prevent reuse.
- `ManagedUploadOwner`: durable account lifecycle and deletion-authorization
  marker, separate from `User` so cleanup state can survive deletion; `DELETED`
  markers are pruned 1,092 days after their last write.
- `ManagedOwnerOperation` and `ManagedOwnerDeletionRun`: admitted operation
  lifetimes and the exclusive deletion run used to drain work before cleanup.
- `ManagedUploadSession`: owned multipart upload state, expiry and completion
  metadata used by upload recovery and account deletion.

Subscription fields are provider-neutral:

- `billingCustomerId`
- `billingSubscriptionId`

This keeps the schema usable for Apple App Store, Google Play, or other future billing providers.

Migration `20260811130000_add_platform_publish_configuration` adds the nullable
Post snapshots and PlatformPublish outcome/provider-id fields. Null keeps old
rows readable: legacy posts normalize to the historical direct/private/publish
defaults, while old platform results keep the old status UI because their exact
delivery visibility cannot be reconstructed.

## Adapters And Stores

| Feature | Local/Mock | Production path |
| --- | --- | --- |
| Templates | `TEMPLATE_STORE=memory` | `TEMPLATE_STORE=prisma` |
| Channel presets | Selected with `TEMPLATE_STORE=memory` | Selected with `TEMPLATE_STORE=prisma` (no separate variable) |
| Publish drafts | App-owned Application Support files scoped by stable authenticated user ID | The same local-only store; no backend record or cross-device sync |
| Post and draft stills | `PostThumbnailStore`: 288x512 JPEGs in Application Support (`post_thumbnails/<hashed user>/`), at most about 400 per account, cleared on in-app account deletion; widget tests leave it off. Since 2026-11-18 a sent post's still is also uploaded (`purpose: "post-thumbnail"`, `features/shared/post_thumbnail_server_upload.dart`) and its key added to the post request through `PostDeeApiClient.postThumbnailKeyResolver` (set in `main.dart`, waits at most 5 s; resent without it on `POST_THUMBNAIL_INVALID`) | The same store. A still is made from the clip on the phone when the post is sent, otherwise once from the server `thumbnailUrl`, the signed cover or the clip link, in that order, and then Home, Post details, the Calendar and drafts read it instead of the cover or a paused video frame. The server still (`Post.thumbnailS3Key`) outlives media retention, so a new phone still shows a picture |
| Posts | `POST_STORE=memory` | `POST_STORE=prisma` |
| Subscription | `SUBSCRIPTION_STORE=memory` | `SUBSCRIPTION_STORE=prisma` |
| Platform publish records | Selected with `POST_STORE=memory` | Selected with `POST_STORE=prisma` in the API; retained for delivery status and account cleanup |
| Retained analytics adapter | `ANALYTICS_STORE=memory` | `ANALYTICS_STORE=prisma`; the authenticated summary route stays retired with `410` |
| Queue | `PUBLISH_QUEUE=memory` | Current Blueprint: `memory`, one API instance and its in-process scheduler. Optional `bullmq` requires Redis, Prisma posts and a separate publish worker. |
| Video storage | `VIDEO_STORAGE=mock`, `UPLOAD_PROTOCOL_MODE=legacy` | `VIDEO_STORAGE=r2`, with strict `UPLOAD_PROTOCOL_MODE=multipart` (Staging keeps `dual`) |
| Captions | `CAPTION_PROVIDER=mock` | Real-clip caption provider using backend AI |
| Caption usage | `CAPTION_USAGE_STORE=memory` | `CAPTION_USAGE_STORE=prisma` |
| AI auto editing (retired; code deleted 2026-11-29) | `TRANSCRIPTION_PROVIDER=mock` | ElevenLabs Scribe v2 transcribes; `GEMINI_EDIT_PLAN_MODEL=gemini-3.5-flash-lite` plans from visual proxy/transcript with structured JSON and provider-default sampling (no explicit `temperature`); PostDee rules are the final fallback; FFmpeg export stays on mobile |
| Auth | `AUTH_PROVIDER=mock` | `AUTH_PROVIDER=firebase` |
| Billing | `BILLING_PROVIDER=mock` | `BILLING_PROVIDER=revenuecat` |
| Social publishing | Local uses `mock`; initial Staging uses fail-closed `disabled` | `SOCIAL_PUBLISHER=postpeer` with per-user social connections and signed R2/S3 media URLs; `FACEBOOK_REELS` always requests Facebook Page Reels with `contentType: 'reel'`, preserving `PUBLISH` / `PAGE_DRAFT` and optional `isAiGenerated`, with no Page feed fallback; real-account E2E remains pending; shared `POSTPEER_*_ACCOUNT_ID` values are rejected in production; TikTok Direct Post is offered only when `TIKTOK_DIRECT_POST_ENABLED=true` (code default and Production `false`), enforced by the API routes and again by the publish worker |

The authenticated `GET /publishing/readiness` route is deliberately only a
configuration gate: `acceptingPosts: true` means the API process is not using
`SOCIAL_PUBLISHER=disabled`. It does not probe the provider, storage, queue,
separate worker, or a user's connections. Post create, reschedule, and the
publish-now command repeat the gate at their mutation boundaries; cancellation
remains available. Both its
accepting `200` and disabled `503` responses use
`Cache-Control: private, no-store`. This prevents storing either readiness result
but does not prove that caching caused a previous mismatch.

Staging also opts into `SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG=true`. When the
single-process memory scheduler is paired with `SOCIAL_PUBLISHER=postpeer`, its
async start performs one atomic global aggregate Prisma `count` with status in
`QUEUED` or `PUBLISHING` before creating the polling timer or opening the HTTP
listener; future schedules are included. A non-zero total or query error fails
closed with no post, owner, caption, or media data loaded or logged. The flag
defaults to `false`, is rejected with BullMQ because it cannot guard a separate
worker, and does not change the Production Blueprint.

The API entry point parses `ServerConfig` once and passes the same object into
`createApp` and the scheduler-start diagnostics, avoiding two independent
environment reads during one process startup. Before the scheduler starts it
logs only `mode`, `publisher`, and `emptyBacklogGuard`; no credential, post, user,
caption, or media value is included. When the PostPeer empty-backlog guard is
enforced, the explicit guard-pass log is written only after `scheduler.start()`
resolves. A missing pass log is not success, and this instrumentation does not
retroactively prove that a previously deployed process ran the guard.

Social account ownership: a platform account belongs to one member at a time
(`SocialConnection` is unique on `platform` + `externalAccountId`). When a
refresh finds that the member's new integration is an account another active
member holds, it answers `409 SOCIAL_ACCOUNT_ALREADY_LINKED` with
`transferAvailable: true` and keeps the connect attempt pending. After the
member confirms on the Connections screen, `POST /social-connections/transfer`
re-reads the attempt and the provider integrations, then
`SocialConnectionStore.transferConnection` locks both owners and, in one
Serializable transaction, consumes the nonce, deletes the holder's connection
and connect attempts for that platform, saves the caller's connection and
inserts a `SocialConnectionTransfer` row. Afterwards, best effort, the route
disconnects the holder's PostPeer integration, `createPendingPlatformPostCanceller`
removes or trims the holder's still-queued posts for that platform, and
`createSocialConnectionMovedNotifier` sends a Thai or English push. If cleanup
fails, publish-time target revalidation still stops the holder's old posts. For
30 days the holder's disconnected status for that platform carries `movedAway`.

Account sets (2026-11-14, behind `SOCIAL_MULTI_ACCOUNT_ENABLED`, default
off): a member's accounts are grouped in numbered sets, each with at most one
account per platform; `maxSocialAccountSetsByPlan` gives every plan 1 since
2026-11-24 (it was Basic and Starter 1, Pro 2 and Business 3), and with the
switch off every plan gets 1. More sets come only from paid extra sets below.
`rankSocialAccountSets` ranks set numbers 1..3 (chosen active sets first, then
by number); the first is the primary set, which backs the legacy single-account
fields and `getConnection`. Locks are computed, never stored: a set whose rank
reaches the plan limit is locked. A connect carries `setNumber` in its
`SocialConnectAttempt` and replaces only that set's account of the platform.
A post goes to one set: `POST /posts` resolves `accountSet` through
`createSocialAccountTargetResolver` into the existing `platformTargets`
snapshot, and the publisher finds the bound account again by its provider id
(`findSocialAccountForTarget`) with the owner's plan re-read through
`createScheduledPublishPlanReader`. The set number itself is stored beside the
snapshot in `Post.accountSet` (2026-11-27, for the per-account calendar), and
post answers name it as `accountSet`; for older rows the routes work it out
from current connections with one read per request (`createAccountSetNumberReader`). An account in a locked set throws
`SocialAccountLockedError`, which the worker records as the platform result
`SOCIAL_ACCOUNT_LOCKED` without contacting the provider. A transfer moves only
the one account into the caller's attempt set and cancels only posts bound to
it. All sets share the member's one PostPeer profile.

Drafts and clip sets remember their account set (2026-12-03, Mobile only,
audit run-4 finding ส1). Before, a reopened draft or a resumed clip set posted
to whatever set the composer currently showed, usually the primary set. Now
the phone stores the set number next to the rest of the draft: an optional
`accountSet` in a single draft's `manifest.json` (`PublishDraft.accountSet`,
`publish_draft_store.dart`) and in the clip-set journal
(`ClipGroupDraft.accountSet`); splitting a draft copies its set to the clip set
and to every part. Neither format version changed: an older draft or journal
has no field and posts through the current choice as before, and a damaged
value in a manifest reads as none. The set is not media, so it stays out of
`publishMediaContentFingerprint` and upload receipts saved by earlier builds
still match. `uploader_account_sets.dart` makes the remembered set the post's
set (`_requiredAccountSet`): a reopened draft and every part of a clip set,
also on resume, go only there. A remembered set that is removed, beyond the
plan or not active never falls back to the primary set: the channels step
names it ("Account N, saved with this post, can no longer be used to post"),
sending is blocked, and the request would still carry the remembered number so
the server refuses it rather than using another set. A single draft may pick a
set again on purpose; a clip set is fixed once a part may have reached PostDee
(the journal refuses a set change like a channel change), and an unavailable
set stops it with `ClipGroupAccountSetUnavailableException` before anything is
uploaded. While account sets are off (`SOCIAL_MULTI_ACCOUNT_ENABLED=false`, a
plain connection list) the remembered set is ignored: the post request carries
no `accountSet`, exactly as before, and new drafts store none. The server
contract is unchanged.

Paid extra account sets (2026-11-24, local candidate, behind
`SOCIAL_EXTRA_SETS_ENABLED`, default off; it takes effect only with
multi-account on, RevenueCat billing and the REST key): a member buys extra
sets as a monthly subscription group (`postdee_extra_sets_<n>_monthly`, n =
1..9, append-only catalog `billing/extraAccountSetCatalog.ts`, entitlement
`extra_account_sets`). Since 2026-12-09 (owner) each plan's cap is
`maxExtraAccountSetsByPlan` in `subscriptions/subscriptionEntitlements.ts`:
Pro 1, Business 5, Starter and Basic 0, so only n = 1..5 are offered and
6..9 stay only for members already billed. The buying cap
(`readExtraAccountSetBuyingCap` in `billing/extraAccountSetRoutes.ts`) is the
lower of the effective and purchased plans' caps, and a plan with cap 0
answers `PLAN_LIMIT`. `subscriptions/socialAccountSetLimit.ts`
holds the one formula (included by plan plus counted bought sets, capped by
the plan's cap and at 10 in total; max 10 with the switch on, else 3) and `createSocialAccountSetAllowanceReader`,
which app.ts builds once (through `createExtraAccountSetMemberReader` in
`billing/extraAccountSetRoutes.ts`) and passes to the social connection routes,
TikTok options, publishing readiness, `POST /posts`, PostProxy publishing, the
schedule guard and the PostPeer publisher; the BullMQ worker builds its own
from Prisma. With the switch off it reads nothing and every limit is the plan's.
Since 2026-11-24 `rankSocialAccountSets` lists 1..limit plus sets that still
hold an account (locked above the limit), so empty locked placeholder sets are
no longer listed (it used to rank 1..max(3, limit) plus chosen sets). The member's
row lives in `ExtraAccountSetSubscription` (`billing/extraAccountSetStore.ts`
memory store and `prismaExtraAccountSetRepository.ts`; one row per member,
cascades from `User`, kept after the add-on ends, its own event marker). It is
written only from a fresh RevenueCat subscriber read (`extraAccountSetReconcile.ts`
reads the snapshot's `subscriptions` list): the webhook routes extra-sets events
(`extraAccountSetWebhook.ts`) after `TRANSFER` and before the add-on and plan
branches, and `TRANSFER`, `POST /billing/revenuecat/resync` and `POST
/billing/extra-account-sets/refresh` reconcile from the same read. Plan paths
(`revenueCatSubscriptionPolicy.ts`) filter the extra-sets entitlement and
products out, so they never read as unmapped plan access. A quantity drop is
recorded (`lapsedFromSets`, `lapsedAt`, with `billingIssue` and `continuingSets`)
for group cleanup rule 4. Cleanup keeps every set the store still bills and
re-reads a member who bought sets from RevenueCat
(`createExtraAccountSetRefresher`, through the store) before any set-limit or
inactivity warning or deletion, skipping the member when that read fails.

Production account deletion is temporarily disabled with
`FIREBASE_AUTH_DELETE_ENABLED=false`. A controlled environment that enables the
path additionally requires `FIREBASE_SERVICE_ACCOUNT_JSON`. Since 2026-10-27,
whenever `AUTH_PROVIDER=firebase` and a service account is configured (deletion
on or off), the API verifies tokens through Firebase Admin with revocation
checks, so disabled, deleted or revoked users are rejected. Without one, the
certificate-only verifier cannot see revocations. Startup rejects a configured
service account whose project does not match `FIREBASE_PROJECT_ID` before
selecting Firebase Admin authentication, including when the admin console is off.

Account deletion is an idempotent cleanup saga, but is not yet production-safe.
Its durable owner marker applies in legacy upload mode too. Explicit final User
ensure, Post create/quota/reschedule/publish-now and Subscription
activation/RevenueCat event writes lock ACTIVE in the same Serializable
transaction as their final write. The 2026-10-14 implementation delivered to
Staging records admitted
HTTP handler/finally work, managed uploads, queue admission and whole worker
execution in `ManagedOwnerOperation`. Admission/sealing share the owner row
lock; remote I/O runs outside SQL transactions. Deletion seals before shared
drain, claims `ManagedOwnerDeletionRun` exclusively and re-reads provider scope
before cleanup. Memory-only coordination remains process-local. Production
stays off pending its own migration/all-process rollout and real
Redis/provider/Firebase,
legacy upload/OAuth and device/slow-network acceptance.
The admin console's owner-only deletion action reuses this saga through
`deleteAccountAsOperator`, replacing only the member's recent sign-in with the
owner's verified request and recording an `AdminAccountDeletion` row that has
no User relation. Queued jobs are then removed and PostPeer
integration pages are listed so every external integration id can be
disconnected. Only after every disconnect succeeds is the emptied PostPeer
profile deleted, closing late browser OAuth completion, and its local mapping
dropped so a retry skips the deleted profile. An active completion is allowed a short drain window; a stale
completion is reconciled against the R2 object size before persisted and orphan
multipart sessions are aborted. Every R2 object under the user's exact encoded
owner prefix is attempted, user-scoped database records are deleted, and the
Firebase identity is deleted last.
External cleanup failure stops before database deletion and can be retried;
external deletion is not transactional, so some already-deleted objects or
integrations may remain deleted after a retryable response. Late RevenueCat
active and `EXPIRATION` events are ignored when their local user no longer
exists: they cannot recreate the account, and an expiration that arrives after
the deletion evidence below was pruned cannot write a new `ManagedUploadOwner`
marker for the deleted UID.

Deletion evidence is kept 1,092 days: the Privacy Policy (section 8) promises
no more than three years, and 1,092 days leaves three days for a late sweep
inside the shortest three calendar years (1,095 days). The rule is a code
constant in `src/modules/account/deletionEvidenceRetention.ts`, not an
environment variable. `createApp` builds `app.locals.deletionEvidenceSweeper`
whenever the API has a database, whatever `PUBLISH_QUEUE` is and whether or
not the admin console is on, but never starts it; `server.ts` starts it (first
run one minute after start, then every 12 hours, unreferenced timers) and stops
and drains it in graceful shutdown. It is not part of readiness. Each run
deletes, at most 500 rows per statement until a batch comes back short,
`ManagedUploadOwner` rows with `status = DELETED` whose `updatedAt` is strictly
older than the cutoff and that hold no `ManagedOwnerOperation` or
`ManagedOwnerDeletionRun`, and `AdminAccountDeletion` rows with
`status = 'COMPLETED'` and `completedAt` strictly older than the cutoff.
`DELETED` is written only after the Firebase identity is gone, so its
`updatedAt` is at or after completion; refused requests for a deleted UID do
not rewrite it (only a repeated deletion run's row lock does). `DELETING`
markers and `PENDING` records are never pruned. It logs counts only
(`Deletion evidence pruned`) and failures by code
(`DELETION_EVIDENCE_PRUNE_FAILED`), and retries on the next interval. A pruned
UID is then treated like one never seen; the API only verifies and deletes
Firebase users and never creates one with a chosen UID, so no new sign-in can
carry it. `MonthlyAddonPurchase` keeps its hashed purchase tombstone and is not
part of this rule. Pruning happens only while an API process runs; the first
run after a long stop catches up.
Firebase deletion authorization is separate from owner lifecycle status.
`ManagedUploadOwner.deletionAuthorizedAt` is a nullable server timestamp on the
UID-keyed owner record, independent of the cascading `User` row. Only the
account route with an extant Firebase identity and finite `auth_time` within
five minutes (future skew at most 60 seconds) may call `authorizeOwnerDeletion`.
It atomically sets `DELETING` and records authorization before cleanup, retaining
the first proof on an idempotent retry. Generic `beginOwnerDeletion`,
`finishOwnerDeletion` and mock deletion do not grant authorization.

`getOwnerDeletionAuthorization` supplies proof only for the same UID. A valid
stored timestamp plus `DELETING`/`DELETED` permits an authorized stale-token or
missing-identity retry. A missing Firebase UID or a lifecycle tombstone with a
`NULL` timestamp is insufficient. The account-only verifier may recognize a
valid token for a UID Firebase confirms is missing; the account routes still
enforce this proof, and revoked tokens remain rejected. An extant-identity
readiness preflight returns `200`/`identityAlreadyDeleted=false` before mobile
reauthentication. Missing-identity readiness returns `200`/`true` only with
proof, otherwise `403 ACCOUNT_REAUTHENTICATION_REQUIRED`. Missing repository
methods or failed proof reads/writes return
`503 ACCOUNT_DELETION_AUTHORIZATION_UNAVAILABLE` before cleanup. Proof is
rechecked under the owner lock before persistence and cleanup, and a failed
proof operation does not mark the owner deleting locally. Busy write/drain
operations retain `ACCOUNT_WRITE_DRAIN_FAILED`.

Migration `20261014003000_authorize_account_deletion` adds the nullable column
without backfilling legacy tombstones. Apply it and regenerate the Prisma client
before deploying the patched API. An old missing-identity account lacking proof
requires verified operator recovery, not inferred or automatic authorization.
This closes the authorization gap observed with an SDK fixture; it does not
prove that Firebase accepts the same condition in a live environment or close
the separate multi-process mutation-drain/provider-call boundary; the later
shared-drain implementation below addresses admitted callback lifetimes. Mobile
response fields, dependencies and feature flags remain unchanged.

### Shared operation lifetimes (2026-10-14, delivered to Staging)

`ManagedOwnerOperation` contains a private random ID, owner FK and start time;
`ManagedOwnerDeletionRun` contains one owner-keyed random run ID and start time.
Both reference the durable owner marker rather than `User`, use restrictive
deletion FKs and receive no backfill. Migration
`20261014020000_track_owner_operations` must commit before new API/worker code
handles authenticated work; build-time Prisma generation may precede migration.
Source `7576ee3` is pushed on main and Live on Staging, where all 18 migrations
are complete. Exact-source feature/main CI pass and post-Live account/R2/native
checks retain the existing session/shop draft. This does not activate deletion,
publishing or Production. See [the delivery receipt](docs/superpowers/plans/2026-10-14-shared-owner-operation-drain.md#main-and-staging-delivery-2026-10-14).
For later target environments, upgrade every API/worker process. Quiesce and
drain older binaries before activation: an old process does not register its
already-running work.

The final registered HTTP handler promise, including its `finally` work,
defines the shared lifetime, not response `end`, `finish` or client `close`.
Known mutating reads include auth bootstrap, billing, social refresh and upload
reconciliation; account deletion/readiness use their separate deletion path.
`runWithOwnerLifetime` admits HTTP/worker callbacks concurrently;
`runWithActiveOwner` keeps explicit queue/store FIFO ordering. An AsyncLocalStorage
context shares same-owner nested admission within each surface without FIFO
deadlock; cross-surface calls obtain their own tracked ticket. Started unawaited
children keep the ticket until their promises settle;
later work after context closure must re-admit against the marker.

Worker lifetime covers claim, provider polling/results, post status and
notification, including scheduler retry/failure work. Coordinated ownerless
jobs fail closed. An unknown provider result can return terminal `FAILED` with
an internal `requiresReconciliation` signal; it retains the ticket and makes
scheduler readiness unavailable rather than claiming remote completion.
Callback exceptions, uncertain HTTP server errors, process crashes and failed
ticket releases likewise retain blockers. Explicit configuration failures before
remote work may release normally; not every error response is treated alike.
Successful remote acknowledgement is preserved if ticket release fails.

Only an empty durable ticket set permits the owner-exclusive cleanup claim.
A default five-second drain polling budget returns `ACCOUNT_WRITE_DRAIN_FAILED`
before cleanup while preserving committed proof/`DELETING`; normal SQL wait/
timeout limits still apply. Exact run-token release
occurs after cleanup settles; a crash or failed release leaves the claim.
No TTL, automatic takeover or public ticket endpoint is implemented. Verified
private reconciliation is required for unresolved work; neither ticket age nor
process death proves a remote effect has stopped.

#### Owner operation review (2026-12-03)

Audit run-4 (finding ส2) found that nothing ever reconciled a retained ticket,
so a deletion sealed the owner and then failed its drain on every retry: the
account could be neither used nor deleted. Three changes, none of which
releases a ticket by elapsed time:

- Fewer retained tickets. Mutating GET/HEAD reads (`/auth/me`,
  `/social-connections`, `/billing/subscription`, `/uploads/:id`) always
  release their ticket, even when the handler throws or answers 5xx; the error
  reaches Express after the release. `SOCIAL_CONNECTION_FAILED` (502, social
  connection routes only: connect, refresh, Page choice, transfer, disconnect)
  joins the codes that release, because those routes never create a post.
  Posting, scheduling and publish workers keep their retention unchanged.
  Since 2026-12-23 the same holds for the writes that can only change PostDee's
  own data, whatever they answer: `/billing/*`, `/uploads/*`, `/link-in-bio/*`,
  `/support/chat/*`, `/devices/*`, `/channel-presets/*`,
  `/caption-style-memory/*` and `/templates/*` (`networkFreeWritePaths` in
  `ownerOperationRouter.ts`). Account deletion removes everything they store,
  so a failed purchase check, upload or Store link save no longer leaves an
  account that cannot be deleted. `POST /posts` also releases for
  `SOCIAL_PUBLISHING_UNAVAILABLE`, `PLATFORM_TARGET_LOOKUP_FAILED` and
  `FREE_WELCOME_UNAVAILABLE`, which it answers before it stores or sends
  anything. Posts, social connections, captions and any route not listed keep
  the ticket after an unknown outcome, so a new route is safe by default.
  Tickets kept before this change still need the operator release below.
- No sealing behind a stale ticket. A ticket older than
  `staleOwnerOperationMinutes` (120 minutes, `ownerOperationReview.ts`; the
  longest legitimate lifetime found is a PostPeer publish job at about 66
  minutes worst case) cannot be running work. `GET /account/deletion-readiness`,
  `DELETE /account` and operator deletion answer
  `409 ACCOUNT_DELETION_NEEDS_REVIEW` before any consent or `DELETING` write.
  The log carries codes and counts only, and Sentry gets operation
  `account.deletionReview`.
- An explicit operator release. From a local checkout in `apps/api`, with
  `DATABASE_URL` set to the target database (`.env` files are not read; the
  script needs `tsx`, a dev dependency, so it does not run on Render):
  `npm run owner-operations -- list [--older-than-minutes N]` prints one line
  per owner holding tickets older than N minutes (default and minimum 120):
  owner id, row count, oldest start (UTC) and account state. After checking
  that none of that owner's posts or connections is still being processed,
  `npm run owner-operations -- release --owner <id> --confirm` deletes only that
  owner's tickets older than N minutes; without `--confirm` it opens no
  database. A sealed owner's deletion then finishes on the next retry.

A crashed `ManagedOwnerDeletionRun` claim is not covered by the script and
still needs manual reconciliation.
`finishOwnerDeletion` requires a sealed owner and no tickets before erasing
sessions. See the local two-process receipt and remaining gates in
[`2026-10-14-shared-owner-operation-drain.md`](docs/superpowers/plans/2026-10-14-shared-owner-operation-drain.md).

On iOS/macOS, the mobile app first checks `GET /account/deletion-readiness`, then
reauthenticates and revokes Apple access before calling the delete endpoint.
Apple Sign-In must not be exposed on Android/web until server-side Apple token
revocation is implemented for those platforms.
On every platform, a Google or email/password member whose sign-in is more than
3 minutes old signs in again before the delete request
(`features/auth/account_deletion_reauthenticator.dart`,
`features/profile/account_deletion_identity_check.dart`), so the request meets
the server's 5-minute `auth_time` rule.

## Upload And Scheduling Flow

### Per-destination video files (2026-11-22, local candidate)

Sellers can post a clip in any orientation. Mobile decides on the phone which
file each destination receives. When a clip exceeds what a destination accepts,
it is reduced only to that destination's highest accepted quality. The server
does no transcoding.

Every file is 1080p class at most (short side up to 1080 pixels; owner
decision 2026-12-02). Short videos are shown at about 1080p on every
destination, so a 1440p or 4K clip is encoded once as a 1080p-class main that
every channel shares, YouTube included, instead of a 4K main plus a compact
copy. `publishMainSize` applies the cap; the web composer still uploads the
original untouched because a browser cannot re-encode.

- `features/uploader/publish_video_plan.dart` plans the files from the probed
  source, which is upright after rotation and measured in square pixels: a
  file whose FFprobe `sample_aspect_ratio` is not 1:1 is widened (ratio above
  1) or heightened (below 1) before the rotation, as Media3 does
  (`publish_picture_shape.dart`). It makes at most three files:
  - **Main:** `videoS3Key`. TikTok always uses it. Other destinations use it
    when it satisfies them.
    - Without TikTok, main is the untouched original,
      except for an HDR original, which is always re-encoded to SDR (see
      "HDR clips" below), a source above 1080p class, which is always
      re-encoded at 1080p class, and a source stored in non-square pixels,
      which is always re-encoded in square pixels (it never passes
      through, because a destination may show its stored pixels squeezed). Both go through the remux-only request,
      also for a source that is not the original, such as a stream-copied
      4K cut.
    - With TikTok, it is a constant-frame-rate H.264 file. An already
      compliant original of 1080p class or smaller passes through without
      re-encoding.
  - **Compact:** a 1080p-class copy for Instagram or Facebook when main exceeds
    them, such as more than 60 FPS, more than 300 MB, above 25 Mbps, or an
    unsupported codec.
  - **Portrait:** a 1080x1920 canvas padded with black bars and never cropped.
    It goes to Facebook Reels when the clip is not 9:16, and to YouTube Shorts
    when the clip is landscape. Both destinations share this one file.
  - **Fill the screen (seller's choice):** a landscape clip shows a small
    vertical switch on the right of its clip card (`PictureFitSwitch`, owner
    request 2026-12-10, switch since 2026-12-11): "เห็นภาพครบ" (the default,
    the plan above) or "เต็มจอ"; the clip card and the full-screen preview
    follow it, the preview in the clip's square-pixel shape. With `PublishPictureFit.fill`
    the plan treats the clip as the 1080x1920 picture its middle makes:
    main is always encoded (with or without TikTok, never passed through)
    with `PublishVideoEncodeSpec.cropToFill`, which cuts the middle of the
    square-pixel picture to 9:16 before scaling (FFmpeg
    `publishFillCropFilter`, Media3 the same cut as `MediaRenderItem.crop`),
    and every destination takes that one file unless Instagram's limits need
    compact. The draft stores `pictureFit: "fill"` only when chosen (older
    drafts and builds read the whole picture), split parts inherit it, and
    it enters the media fingerprint only when "fill", so a letterboxed
    upload is never reused for a filled post. The choice exists only in the
    phone app; the web composer uploads the original.
- Encoding rules (`tiktok_video_preparer.dart`, which is also used for split
  parts):
  - **Frame rate:** keeps the source rate up to 60 FPS (24/25/30/50/60). 120
    and 240 FPS sources become 60.
  - **Bitrate:** follows the source. It is capped by output size and frame
    rate, the upload limit, and Instagram's 300 MB / 25 Mbps.
  - **HDR:** tone-mapped to SDR, with one retry without tone-mapping on
    failure. That fallback is reported to the seller (see "HDR clips"
    below).
  - **Hardware fallback:** a failed >1080p hardware encode retries once at
    1080p class. Planned files are 1080p class already, so this only guards
    a larger spec.
  - **Never stretched:** every publish render (FFmpeg `publishFitScaleFilter`
    + `publishFitPadFilter`, Media3 `MediaRenderFit.fitWhenShapeDiffers` /
    `ShapeKeepingResize` in `MediaRenderer.kt`, and the FFmpeg split parts of
    `clip_segmenter.dart`) scales the picture to the planned size only when
    its shape as decoded is within 1% of it; a picture of another shape (a
    source whose shape was read wrongly) is fitted inside the planned size
    on black. Correctly read clips render exactly as before. Cover frames
    and the clip editor's FFmpeg export first redraw non-square pixels as
    square (`publishSquarePixelsFilter`).
- Extra files upload like main. `POST /posts.platformVideoS3Keys` maps each
  destination to its file. The worker publishes
  `platformVideoS3Keys[platform] ?? videoS3Key`, and media retention deletes
  every key. Receipts saved in drafts keep the map, so a retry does not
  upload again.
- Trimmed channel parts (trim to fit) are planned per cut, with the cut as
  the source and only the channels that receive it. A landscape YouTube or
  Facebook cut uploads the cut plus its black-bar copy, mapped through
  `platformVideoS3Keys`. The shared helper is
  `features/uploader/uploader_publish_files.dart`.
- Clip sets (2026-12-02): when a clip's upload starts, the next unsent clip's
  whole-clip files are made beside it (`uploader_clip_prefetch.dart`,
  `_ClipPrefetch`), so preparing on the phone's video engine overlaps
  uploading on the network. They are made under the same
  `_PublishPreparationKey` the clip's own send computes (account, draft,
  clip path, bytes and fingerprint, channels, picture fit, TikTok limit),
  and that send takes them through `_takeKeptPublishPreparation` only on an
  equal key, waiting for them when they are still being made; any
  difference prepares from the start. Clips with an upload receipt,
  per-channel trims or schedules, or a TikTok direct post without its
  duration limit are not made ahead. A stopped set, an account change or
  closing the composer cancels the work and deletes its files.
- Single posts on Android (2026-12-12): a post whose clip must be cut or
  rendered has its files made while the seller writes the caption
  (`uploader_early_render.dart`, `_EarlyPublishRender`), so Post mostly only
  uploads. Nothing is uploaded ahead (the privacy policy promises nothing
  reaches cloud storage before the member confirms the post). The work
  starts once the seller is past the clip step and nothing else is busy,
  for a trimmed part (cut through `_makeTrimSendFiles`, which the trimmed
  send itself uses) or a whole clip whose plan encodes main or needs a
  channel's own copy (a landscape clip padded or filled to 9:16, a source
  above 1080p class or in HDR); a clip that only needs its streams copied
  gets nothing. The AI caption goes first: nothing starts while
  `_captionPreparation` is still preparing (watched until its media and
  frames settle), while the caption allowance is loading for a requested
  preparation, or while `_isGeneratingCaption`; work already running is
  not stopped for it. Every state change schedules one check
  (`setState` → `_scheduleEarlyPublishRender`) that compares the
  composer's inputs (account, clip path, name, channels to send, trim plan,
  picture fit, size, TikTok limit, as the send's own key text) with the
  running work and deletes the work on any difference. Post's take matches
  the send's `_PublishPreparationKey` on everything but the draft ID and the
  fingerprint, which a never-saved post does not have yet: the clip path
  stands for its content, and Post's own save registers the draft's copy
  of the clip as the same clip (`_earlyPublishRenderClipSaved`). A send
  that finds the work still running waits for it, shows its render line
  and stops it on Cancel. Files that are the picked clip itself (a stream
  copy that fell back to the original) are not used once that save has
  moved the clip. Another clip, another post, another account, a kept "Try
  again" set, closing the composer or any failure deletes the files, and
  the send then prepares as before. The web, iPhones and clip sets keep
  preparing at Post. A process the phone kills mid-render leaves its file
  where an interrupted send would (cut folders are swept on the next cut;
  renders stay in the cache folder the system clears).
- Smaller uploads (2026-12-12, owner): once those files exist, a main file
  that would be uploaded with the clip's own streams (the remuxed original,
  TikTok's untouched file, a fast cut) is encoded again before Post when its
  video rate is at least 1.5 times the recommended rate for its size
  (`publishShrinkSpec`: 8 Mbps for 1080p up to 30 FPS, 12 Mbps above, under
  Instagram's limit when Instagram or Threads takes main), so the upload is
  about half as big (`uploader_early_shrink.dart`). A clip that needs only
  this still gets its usual files made first, and the smaller encode is a
  second step that follows the same AI-first and nothing-else-busy rules.
  A smaller file is used only when it is at most 85 % of the file it
  replaces, lasts as long, keeps TikTok's preparation policy and length
  limit, and serves every destination that takes main
  (`_publishFileServes`); otherwise that file goes out as before. A send
  never waits for it: Post uses the smaller set when it is finished, and
  otherwise uploads the usual files at once while the unfinished encode
  stops and deletes itself. HDR, above-1080p and non-square sources are
  left to the send's own rules, and the draft's upload receipt keeps the
  clip's fingerprint as before.
- Nothing renders ahead while the seller is in another app (hidden, paused
  or detached; `AppLifecycleListener` in the early-render slot): Android
  may end a background app, and a run that ends during a Media3 job counts
  against the phone in `Media3CrashGuard` (two such runs turn Media3 off for
  that build). Work still making the usual files is deleted and starts
  again on return; a smaller encode stops and deletes itself while the
  usual files stay, and is made again on return.
- Nothing renders ahead while the composer's full-screen preview ("ดูคลิป"
  or the review's "พรีวิว") is open either (2026-12-18, owner report: an
  older Samsung showed "ยังเปิดคลิปไม่ได้" while a POCO played the same
  clip; a budget phone's video engine may not open one more decoder while
  a render holds it). `_holdEarlyRenderForPreview` counts the open preview
  in the early-render slot and stops work as for another app, and hands the
  slot's stopping future to the preview (`PostVideoPreviewScreen.
  videoEngineFree`), which opens the clip once it completes or after 8 s;
  `_releaseEarlyRenderAfterPreview` lets the work start again when the
  preview closes.
- Mobile preflight checks each destination against the file it will
  receive.
- Follow-ups (2026-11-22): a render whose FFmpeg progress stalls for 75 s
  counts as a failed attempt; time budgets scale with the input size and
  rate; trim cuts honour Cancel and show a percent; a MOV
  whose stream copy fails is re-encoded within the receiving platforms'
  limits and checked against its measured metadata; WebM/MKV originals stop
  before upload with a translated message. Facebook Page Reels keep `contentType: 'reel'`, with no feed-video
  fallback.
- Generic video uploads accept any orientation. Generic images keep the 9:16
  rule.

### HDR clips (2026-11-27)

Phones can record HDR video: 10-bit HLG or PQ with BT.2020 colours. Without a
conversion, HDR looks pale and grey on screens and services that treat it as
normal video.

- **Detection:** `isHdrColorTransfer` in `publish_video_plan.dart` treats FFprobe
  `color_transfer` values `arib-std-b67` (HLG) and `smpte2084` (PQ) as HDR.
- **Posting:** every file of an HDR source is converted to SDR BT.709 on the
  phone, whichever channels are chosen.
  - `planPublishVideos` gives an HDR source a prepared main even without TikTok.
  - The remux-only request encodes an HDR original instead of copying it.
  - The cover frame is converted the same way.
  - The formula is `publishHdrToneMapFilter`. It maps HDR reference white
    (203 nits, BT.2408) to SDR white and folds highlights in with Mobius.
- **Fallbacks:** when the conversion cannot be done, the post still goes out
  and the seller is told.
  - The cases: the render without tone-mapping was the only one that worked,
    or an HDR original went out untouched.
  - The results carry `hdrToneMapSkipped`. The send's done screen then shows a
    note, and a clip split shows a SnackBar.
- **Progress line:** while an HDR clip is prepared, the line reads "กำลังเตรียมวิดีโอและปรับสี...".
- **Preview:** on Android, the full-screen preview plays a local HDR clip
  through a platform view (a SurfaceView), so Android shows HDR itself.
  Flutter textures have no HDR-to-SDR conversion. Other clips keep the
  texture view, because `video_player` does not recommend platform views on
  Android in general (flutter/flutter#164899).
- **A clip that does not open (2026-12-18):** the preview tries a local
  clip once more by itself 0.8 s after its first failure (an error or the
  15 s limit), in the texture view when the platform view failed, and only
  a second failure shows "ยังเปิดคลิปไม่ได้" with a white "ลองอีกครั้ง" kept
  clear of the mock-up's side icons. That failure, or an error while the
  clip plays, is sent once per preview to the crash reports as a non-fatal
  `PostDeeHandledProblem` named `preview_open_failed`
  (`post_video_preview_problem.dart`): stage, attempts, timeout, view, HDR,
  whether other video work had to stop first, and fixed labels read from
  the player's error (failing part, `format_supported`, codec, size, frame
  rate, bit depth), never a path, a file name or the player's free text.
  `lib/core/monitoring/postdee_handled_problems.dart` sends these to
  Crashlytics whenever Firebase monitoring runs, also when Sentry owns Dart
  errors. Online previews of sent posts still show their failure at once
  and are not reported.
- **A clip the phone cannot play (2026-12-18, owner's OPPO A15):** older
  video chips refuse pictures larger than 1080x1920 and 10-bit clips. Two
  steps now stand behind the chip, on Android only:
  1. `apps/mobile/third_party/video_player_android` is PostDee's copy of the
     player plugin (`dependency_overrides`; `POSTDEE_PATCH.md` lists the
     changes). It tries the phone's other decoders, so a picture up to a
     1080x2400 screen recording plays in software. This covers every screen
     that plays a local clip. A picture no decoder plays (AV1 on Android 10)
     is now an error instead of sound alone or a closed app. Its Media3
     version must stay equal to the app's.
  2. `post_video_preview_light_copy.dart`: when the player says the clip is
     beyond the phone, or after the second try failed, the preview makes a
     720-short-side H.264 copy with FFmpeg (its own decoders, tone-mapped for
     HDR), shows the percentage, and plays that copy. The copy is only
     watched, never posted; the latest one is kept for reopening and older
     ones are deleted. Leaving the preview stops the work. The clip editor,
     split preview, cover and trim screens have no such copy yet: a 4K or
     10-bit clip still cannot move there on such a phone.
  The report carries `shown_as_copy=yes` when the copy saved the preview.
  On the OPPO A15 the chip refused every clip, small ones too (error reports
  of 2026-12-18). `VideoSurfaces` in the same plugin copy therefore gives
  MediaTek phones on Android 10 a SurfaceTexture instead of Flutter's
  ImageReader, on every screen. When software still plays an H.264 or HEVC
  picture larger than 1280x720, a preview of up to 60 seconds shows the small
  copy to reduce stutter (`preview_video_decoder.dart`). If that optional
  copy cannot be made, opened or played, the preview reopens the original
  without asking for another copy. A copy required because the original
  failed keeps the usual error and manual retry. `preview_software_decoder`
  reports the decoder, the surface and the chip's own error code. While the
  smooth copy is made, the wait says the clip may stutter on this phone and
  offers "ดูคลิปเดิมเลย", which stops the copy and opens the original as it
  is (no new copy on that screen). The owner saw smooth playback on the OPPO
  A15 with build 2033 (2026-12-21), so the SurfaceTexture choice works there.
- **Not yet verified:** a real phone with an HDR screen and real HDR
  recordings. iOS keeps the texture view.
- Deploy order: API with migration `20261122120000_post_platform_video_keys`
  first, then Mobile.
- Plan and verification:
  `docs/superpowers/plans/2026-11-22-any-orientation-video-quality.md`.

Security Batch 5 (2026-10-24) bounds per-owner state in the single shared API
and scheduler process. Managed upload sessions accept file names up to 255
characters and exact video/image types, and an owner holds at most 10
unexpired `UPLOADING` sessions (counted inside the serializable create
transaction). Templates are capped at 200 per owner with 120/5000-character
fields and a bounded list. Device tokens are FCM-shaped, capped at 10 per owner
with oldest-first eviction, and the notifier reads at most 10. Limited post
lists push `take` into Postgres, single-post reschedule and publish-now read
one owned row, and new captions stop at 63,206 UTF-16 units. Expired upload
sessions are retired by the scheduler sweep described in the upload rules
below. Calendar reads cursor pages (see the `GET /posts` rule below). Still
open: owner/post indexing before BullMQ is enabled. See
`docs/superpowers/plans/2026-10-24-resource-caps-security-batch5.md`.

The 2026-10-07 composer revision changes Mobile presentation only. A local
poster/player uses the selected device file; preview and step navigation do not
publish or consume post quota. AI generation starts only when explicitly
requested and keeps the existing paid-plan/provider contract; late results must
not overwrite a changed clip, account, guidance or caption. Cover editing and
EP tools remain secondary controls rather than simultaneous main-form panels.
Caption templates were removed from Create post on 2026-11-15.

Trim to fit (2026-11-22, Mobile only) lets a single clip reach a channel whose
time limit is shorter than the clip. The composer keeps a per-channel trim plan
(`channel_trim.dart`, saved in the draft as `channelTrimPlan`); a channel with
a valid part counts as fitting in every duration gate. At send time the app
cuts each distinct part from the seller's clip with the clip-split
segmenter (a part TikTok receives then goes through TikTok preparation),
uploads only the files a sent channel uses, and records every upload with its
part in the draft receipt before any post request. A post carries one video
key, so two or more channels with any trimmed part are sent as one post per
channel at the shared time (request id `<base>:<PLATFORM>`, the separate-posts
checkpoints, a `trimSplit` plan marker, on every plan); one channel alone stays
a combined post with its own file. A trimmed post sends a fingerprint derived
from the source fingerprint and its part, and its cover frame time shifted into
the part. The server contract and stores are unchanged. Clip sets never use a
trim plan. The seller starts a trim from the clip step's long-clip box, which
sits above the length card beside "split into parts" (2026-12-06; the card
lists the channels chosen on the channels step before it, or the connected
ones while none is chosen, and the trim covers those). Since 2026-12-07
(owner decision) the channels step shows no length warning and offers no
trim: a channel row looks and ticks the same whatever the clip's length,
"select all" and saved channel sets choose every channel, and a trimmed
channel's part shows on the clip step's length card and on review only.
Next does not prompt (2026-11-23); since the channels come first
(2026-12-06) the clip step's Next stays on the step, with the channel's
message, while a chosen channel is too long (or too short) and has no part,
and the review check and review's length notice ("แก้คลิป") send the seller
back to the clip step. See
`docs/superpowers/plans/2026-11-22-trim-to-fit.md`.

Clip editor (2026-11-29, Mobile only). On phones the full-screen editor
(`clip_editor_screen.dart`) replaces the "เลือกช่วงคลิป" trimmer of trim to
fit (owner decision 2026-11-30): "Choose" in the trim sheet and the length
card's "Edit part" open it with a `ClipEditorSection` (the channels, their
strictest minimum and maximum, and the part to start from), and picking a
clip no longer opens it. Opened from the clip step's box for several channels it
chooses one part for all of them under the strictest limit; each channel's
"Edit part" can still give it its own part. The editor shows whether the
edit fits and refuses Next while it does not. One uncropped piece of the
original clip comes back as a `ChannelTrimRange` for those channels only, so
the trim plan, drafts and the trimmed send path are unchanged and the other
channels keep the whole clip. Any other edit (split apart, a deleted middle,
a crop, an added clip) asks first, then makes a new file that replaces the
clip on every channel through `_applyPickedVideo`
(`uploader_clip_editor.dart`). The composer's full-screen preview
(`PostVideoPreviewScreen` with `offerClipEdit`, opened from "watch clip" and
the review's "พรีวิว" in `uploader_video_preview.dart`) shows scissors in its
top-right corner (owner request 2026-12-02); they close the preview with
`PostVideoPreviewAction.editClip` and the composer opens the editor with no
`ClipEditorSection`, so any edit, a plain trim included, makes a new clip for
every channel and closing the editor changes nothing. Previews of clip set
parts and sent posts have no scissors. On the clip split screen "ปรับ" on a
part opens the editor too (owner request 2026-12-04, in place of the
frame-button `ClipSplitPartScreen`, which stays only for a plan without its
clip file): `clip_split_part_editor.dart` gives the `ClipEditorSection` a
`ClipEditorPart` (`clip_editor_part.dart`: where the parts beside it end and
start, whether the parts are shared, and the plan's own check). The editor
looks and works as it does for trim to fit (the owner asked for the same
screen): trim, split, delete, undo and the fit line, with every edge kept
between the part's neighbours. Crop is greyed out and no clip can be added,
since the split engines cut each part from the original clip; Next needs one
uncropped piece (else a toast asks the seller to delete the extra piece), asks
the plan and shows its reason when the plan refuses, and gives the part's
microsecond range back to the plan. Nothing is exported or cut until the
seller confirms the split. The website and clip sets keep the
plain trimmer (`video_trim_screen.dart`). The edit is an immutable `ClipEditProject`
(`clip_edit_project.dart`): source files plus ordered pieces, each a source
range with an optional crop (fractions of the upright frame), kept in an undo
history. The seller can add clips (up to 10), trim a piece's head or tail,
split at the play line, delete a piece, and crop a piece
(`clip_crop_screen.dart`: 9:16, 4:5, 1:1 or the original frame). The first
piece's frame after its crop sets the finished shape; other pieces are fitted
inside it with black bars. The preview shows that frame centred on a black
upright 9:16 stage (`clip_edit_stage.dart`, owner pick 2026-12-02), like the
clip card on the clip step. Next with nothing changed keeps the original file.
Otherwise `FfmpegClipEditExporter` (`clip_edit_export.dart`) makes one new MP4:
a single uncropped piece is cut by `FastClipSegmenter`; anything else is one
render. On Android an SDR export tries Media3 first (see "Media3 renders"
below, request from `clip_edit_media3.dart`); otherwise, or when that fails,
one FFmpeg render (per-piece input seek, crop, fit, silent audio for silent
clips, concat), hardware H.264 first, then a lower-rate retry, then MPEG-4,
each checked by a probe. The short side is at most 1080 and the long side at
most 2560. The edited file then replaces the clip exactly like picking a new
one, so drafts copy it and every later step (trim to fit, splitting,
AI captions, cover) works on it unchanged. Working folders start
with `postdee-clip-edit-` and live in the app support folder's
`clip-edit-work` (`clipEditExportFolder`), not the OS cache folder, which
Android empties whenever storage runs low while Create post still holds the
edit as its clip. A replaced edit is deleted; a folder an earlier app run
left, untouched for 24 hours, is removed before the next export unless it
holds a clip being edited again, and a folder the current run made never is;
Create post also sweeps such leftovers once per app run when it opens.
The chosen cover (`FfmpegCoverImageProcessor`, also the clip's preview
poster) is kept the same way in `cover-work` (`createCoverWorkDirectory`),
because a save or a send fails when its file is gone. Both use the shared
helpers in `kept_work_directory.dart`. The server contract is unchanged.
The edit history is not saved: reopening a draft edits its saved file as one
clip.

Clip-split engines (2026-11-27, Mobile only). `ClipSplitDraftService` cuts
parts with `FastClipSegmenter` (`fast_clip_segmenter.dart`; the split screen
uses it too). For light SDR H.264 sources (1080p class or smaller, at most 60
FPS, AAC or silent, bitrate at most 10% above what an encode would use) the
automatic
split's cut points (`ClipSplitPart.automatic`) move up to 1 s to the nearest
keyframe within every part's length limits, and each part that starts on a
keyframe is stream-copied by FFmpeg with no encoding; a B-frame copy that runs
past its end is copied once more, shorter by the excess. Cut points the
seller chose stay exact. Parts that cannot be copied, and heavier, larger or
HEVC SDR sources, are encoded on Android's video hardware by Media3
Transformer (`ClipCutter.kt`, `clip_cutter` MethodChannel, Media3 1.9.2 like
the video player) at FFmpeg's size and bitrate rules. Media3 keeps the
source's own frames up to 60 FPS (its frame dropper only keeps every n-th
frame, so 40 FPS stays 40 and 120 becomes 60); rates it cannot bring to 54-60
FPS that way (70, 90 or 144 FPS) go straight to FFmpeg, and a part is checked
against the source's own frame count, so a variable-rate screen recording
passes (a part whose last picture Media3 held past the range, up to 1 s, has
that picture's time cut back by a stream copy). Media3 stops reading a source
at the first frame past a part's end in decode order, so with B-frames it
lost the pictures just before the cut; a Media3 part (or piece) of a source
whose probe reports B-frames (`has_b_frames`), ending anywhere but the
source's end, is encoded 0.5 s past its cut and cut back to its range by a
stream copy, and its tail is decoded. Overlapping channel plans are encoded once as pieces and joined by
stream copy with the source's AAC sound for each part's exact range; each
piece is placed at its planned start (a concat `duration` line) and the
picture is moved back to start at 0 (`setts`), so sound and picture stay in
step across seams. Every part is probed and
checked (decode at the tail for copies and at join seams; an SSIM picture
match for Media3 output); a failure moves that part and the rest to the next
engine, ending with `FfmpegClipSegmenter`, which also encodes overlapping
plans once. HDR and iOS use FFmpeg. Trims at send time use this engine too
(`channelTrimClipSegmenter`), held to `ChannelTrimCutPlan`
(`channel_trim_send.dart`): a part may be copied (at the source's own rate,
up to Instagram's limit) or made on the hardware only when the result needs no
render for its channels that FFmpeg's constant-rate part would not, judged
with `planPublishVideos` before the cut and again on the part made; every such
part gets its index at the front. So a TikTok part from a variable-rate clip
stays on FFmpeg exactly as before. Part drafts and the
clip group record the real (possibly moved) ranges. Parts are written in
work folders under the app support folder's `clip-split-work`
(`createClipSplitWorkDirectory`, through `kept_work_directory.dart`); a
folder an earlier app run left
(unchanged for 6 hours, `clipSplitWorkStaleAfter`) is removed before a new
split, but a folder made in the current run never is, because Create post may
still hold one of its parts as its clip. Media fingerprints hash
video files with the platform's SHA-256 (Android `FileDigest.kt`; iOS
`FileDigest` in `AppDelegate.swift`, CryptoKit; `file_digest` channel) and
fall back to Dart's identical digest. The split's Stop can end a draft save
at once (2026-12-07): the save of the original and of each part carries
`PublishDraftSaveRequest.isCancelled`, and the file draft store then copies
the clip in 4 MB chunks, stops waiting for the platform digest (polled every
100 ms, its answer ignored) or stops Dart's digest between chunks, deletes
its `.next` folder, puts a moved part back and throws
`PublishDraftSaveCancelledException`. A stopped save keeps nothing new and
leaves the stored draft unchanged; once promotion starts the save completes.
Every other save has no check and behaves as before. A `clip_split_engine`
analytics
event records the engines, skip/fallback codes and time buckets; test builds
also keep `clip-split-debug.log` in the app support folder. See
`docs/superpowers/plans/2026-11-04-clip-splitting.md`.

Media3 renders (2026-12-02, Mobile only). Full re-encodes ran FFmpeg with
software decoding. On Android, SDR renders now try Android's Media3
Transformer on the video hardware first through `MediaRenderer.kt`
(`media_render` MethodChannel; contract in `native_media_render.dart`):
clipped pieces with an optional crop, stretched or fitted to one size, an
optional logo and centred canvas padding, H.264 without B-frames, and
`ConstantFrameRateEffect.kt`, because Media3 1.9.2 keeps source timestamps
while every publish file must have an exact constant frame rate.
`runCheckedMedia3Render` (`media3_render_check.dart`) conforms each output
with a stream copy (index at the front) and checks size, exact frame rate,
decoded frame count, duration, sound, the start offset of sound and picture,
bitrate, size, a clean tail decode and SSIM against one frame made with
today's FFmpeg filter; the caller's own check then still applies. Any failure
runs the caller's FFmpeg path unchanged, and HDR, iOS and the
`nativeMediaRenderEnabled` switch never use Media3. Media3's encoder size
fallback stays on only when one of the H.264 encoders it chooses from keeps
the exact output size (`Media3EncoderSize.kt`, 2026-12-12); otherwise Media3
asks for the exact size, as FFmpeg does, because encoders that list only
landscape sizes or a 16-pixel grid made the fallback shrink 1080x1920 to
816x1440 or less, which the checks then rejected. The render size check
rounds sizes up to the codec's grid, and the clip splitter's transcoded
parts (`ClipCutter.kt`) follow the same rule (Test Lab results in
`docs/DEVICE_BENCHMARK.md`). Users: the per-channel
publish files (`tiktok_video_preparer.dart` with `publish_media3_render.dart`:
TikTok's file, the compact copy, the 9:16 padded copy and the MOV fallback
encode) and the clip editor export. A `media3_render` analytics event records
kind, outcome and time buckets; test builds keep `media3-render-debug.log`
and the last rejected outputs.

A failed Media3 job falls back to FFmpeg, but a crash inside a phone's video
codec ends the whole app, and `nativeMediaRenderEnabled` only changes with a
release. `Media3CrashGuard` (`media3_crash_guard.dart`, 2026-12-12) therefore
writes a small running file in the app support folder (`media3-guard/`) for
every native render (`startNativeMediaRender`) and clip cut
(`startNativeClipCut`) until the native side answers. A running file left by
an earlier run of the same app build counts one strike for that build, since
one may be Android ending the app in the background or the seller closing it;
at the second strike (`media3CrashGuardStrikes`) that build stops using Media3
on the phone: the capabilities read as null and native starts answer
`unavailable`, so every render and split goes to FFmpeg. A new build starts
again from no strikes, and running files from another build (an update ends
the app) are dropped. Every step fails open. A `media3_crash_guard` analytics
event counts the unfinished jobs once, when a build is blocked.

Frame strip stills (2026-12-16, Mobile). The small stills under every
slider (the clip editor's strip, the split screen, the trim screen and the
cover picker's frame strip) and the crop screen's still come from
`video_strip_stills.dart`. On Android a second reader works beside FFmpeg:
`VideoStills.kt` (`video_stills` MethodChannel) runs Media3's `FrameExtractor`
(`media3-inspector`, already shipped with the Transformer), which keeps the
clip open between stills, decodes with the phone's software decoders (its
default; the hardware decoders were slower for single stills and failed on
4K on a Galaxy A15), seeks with a tolerance of half the gap between stills
(`stripStillToleranceMs`; the crop screen asks for the exact frame), scales
and fill-crops on the GPU, halves to the still's size and returns a JPEG.
It squares non-square pixels and applies rotation like the FFmpeg stills
(checked on the clip-shape matrix), but ignores a mirror flag in the display
matrix, and HDR clips answer nothing. On real phones each reader took about
0.2-0.3 s a still, so each strip asks for three stills at a time and a still
asked for while the Media3 reader is busy goes to FFmpeg
(`FfmpegCalendarLegacyCoverFrame` at 72x128 for strips, `FfmpegCoverFrameStills`
at 108x192 for the cover; both stop at the keyframe before the time,
`-noaccurate_seek`, while the crop screen's still stays exact): the two work
side by side. Strips read from the middle outwards (`spreadStillOrder`) and a tile
still loading shows the nearest loaded still. Stills read once are kept in
memory (400 at most) per signed-in account, clip path, file size and time,
still size, frame time and whether the still is exact, so a screen opened again fills at once. Each
Media3 still is a `Media3CrashGuard` job. A null answer, an error or an
empty still sends that clip to FFmpeg for the rest of the app run; a still
slower than 6 s (`nativeVideoStillTimeout`) does the same, and two such
stills turn the Media3 reader off until the app restarts. Extractors close
after 15 s without a request. iOS and the website keep FFmpeg only.

Frame strip drags (2026-12-16, Mobile). Seeks of a drag go through
`ClipEditSeekQueue` (the clip editor's strip and trim handles, the cover
picker's slider) or the trim screen's own queue, one at a time. On Android a
seek marked `scrub` turns on ExoPlayer's scrubbing mode for that player
(`VideoScrubbingMode` in `video_scrubbing.dart`, `video_scrubbing`
MethodChannel, `VideoScrubbing.kt`, Media3 1.9.2): the decoder keeps running
between seeks instead of flushing and starting again from a keyframe, and the
sound track is skipped. The next plain seek (the finger lifting) and Play
turn it off first, so the last picture is exact and playback has sound. At
most one player is in scrubbing mode; a player that cannot switch is left to
plain seeks for the rest of the screen. `video_player_android` keeps its
players in a private `LongSparseArray videoPlayers`, read by reflection with
the Dart controller's `playerId`; `VideoScrubbingTest` guards the field and
`getExoPlayer()`, and `proguard-rules.pro` keeps the field's name under R8.
Any failure answers false and changes nothing. The clip editor redraws only
its clock (`ValueListenableBuilder`) while the strip moves, unless the piece
under the play line, the split button or the loading still changes, and
while playing it moves the play line every frame between the player's
position reports (ten a second) with `ClipEditPlayheadGlide`: at playing
speed from the last report, at most 0.25 s past it, never back for a late
report, and from scratch after a jump.

Step headers identify the current step out of four. The primary Next button
names the destination; progress buttons remain optional navigation shortcuts.
An earlier step's check mark follows that step's own Next check: channels pass
`_channelsRefusal`, a clip is chosen and no chosen channel finds it too long
(a channel's chosen part counts instead), and a caption exists. These cues keep the
existing validation and publishing behavior.

Local Save draft is explicit. The full-screen close action offers continue,
discard or save-and-exit when the form differs from its saved snapshot. The
existing owner-scoped draft store and automatic submission persistence remain:
save the complete request ID/form before publishing side effects, reuse that
ID on retry, and preserve uncertain/failed drafts. The shell tracks composer
route identity and owner, prevents duplicate opens, and closes that route and
its children on an account change. The Finish callback closes only its own
current composer after the publishing route has returned. The former Analytics
callback is retired.

Per-channel schedule (single clip only; clip sets keep per-clip schedules):
when the review step's separate-schedule switch is on, the draft manifest
carries an optional `platformSchedulePlan` (`PlatformSchedulePlan` in
`features/uploader/platform_schedule_plan.dart`) with each channel's UTC time
or null for post now, the channels the server already accepted with their post
ids, and a `started` flag. The key is written only when the switch is on, with
no manifest version bump; an absent or malformed value reads as off. Sending
keeps the single-post pipeline up to the upload receipt, once for the union of
selected channels, then creates one `POST /posts` per pending channel in plan
order (post now first, then earliest time) with `clientRequestId`
`<draft submissionRequestId>:<PLATFORM>` and the same video and cover keys. The
draft is saved with `started` before the first channel request and after each
accepted channel, so a retry, the earlier-submission check and "start a new
post request" act only on channels not yet accepted. The switch is locked once
`started` is set, a channel is accepted, or an upload receipt exists, because
the combined post and the per-channel posts use different request ids and a
mode change could let a retry create a duplicate the server cannot match. The
API already lets several posts of one user share a completed upload.

Every per-channel post of one send (separate times, or channels trimmed to
fit) carries `sendGroupId` = the draft's `submissionRequestId` (2026-12-08,
`separateSendGroupId` in `platform_schedule_plan.dart`). The server stores it
in the nullable `Post.sendGroupId` column, outside the publishing intent.
Lists join posts that share the group and the same `scheduledAt` into one row
(`groupPostsBySend` and `combinePostsForDisplay` in
`features/shared/post_send_groups.dart`): Home (which reads 15 posts for its
three rows), All posts and its website table, the website Home, and Calendar
through `CalendarSendRows` (counts, day list and the website calendar's
`CalendarLayoutView.rowFor`). A joined row shows every channel, all channel
results and one combined status; a tap opens `pickPostFromSendGroup`
(`post_send_group_sheet.dart`), and the chosen channel's own post opens as
before. Filters apply to the posts first, so a channel filter shows that
channel's own post.

Clip-set review (embedded `ClipGroupReviewScreen`): the fourth step lists
the set's parts as compact rows (`ClipGroupReviewPartRows` in
`features/uploader/clip_group_review_parts.dart`) under one timing card that
holds the set's send-now/schedule mode. A row opens that part's
`PublishSchedulePanel` and `PublishReviewSummary` in a bottom sheet; the sheet
edits the review's state directly through the same plan-window checks as
before and rebuilds from a notifier the review bumps on every state change.
The whole-set helper (`showClipGroupScheduleFillSheet`) returns one UTC time
per part that is not accepted, not started and still on the device, from a
first time plus a spacing; day spacing keeps the local wall-clock time. The
review checks the times again (future, plan window, same parts) before
writing them as ordinary per-part schedules, so saving, confirmation and
`ClipGroupSubmission` are unchanged.

Clip-set send (2026-12-02): both set reviews (the embedded step and a saved
set's review route) confirm into `_sendClipGroupOnPublishScreen`
(`features/uploader/uploader_clip_group_send.dart`), which opens the same
`PublishFlowScreen` as a single post and runs `_submitSavedClipGroup` as its
publish operation. Each part's own progress becomes one bar for the set,
with the part named by `PublishFlowProgress.partLabel`; the done view takes a
`PublishFlowSetResult` (`publish_flow_set_result.dart`) with one row per part
opening its post; a set with parts not received fails the attempt with
`_ClipGroupSendIncomplete`, so Try again resends only the rest and Back
returns to the review. The reviews pass `showsSendProgress: false`, so they
keep their layout and only add a notice; Done calls the composer's
`onPublishFinished` as after a single post.

Sending in the background (2026-12-11, Android): `PublishFlowScreen._publish`
starts `PostDeeBackgroundSend.begin` (`core/platform/postdee_background_send.dart`)
while the page is on screen, before the publish operation runs, and ends it in
every outcome. On Android this starts `BackgroundSendService.kt`, a `dataSync`
foreground service with a silent progress notification and a partial wake
lock, so the Dart preparation and upload keep running when the member leaves
the app; the work itself does not move out of Dart. A send that ends while
the app is not resumed leaves a notice (`publish_background_send.dart`); a
failed or stopped one uses the push alert channel. The service never restarts
itself (`START_NOT_STICKY`), stops with the Activity and the task, and has a
2 h wake-lock ceiling and a 30 min silence stop. The web and iOS return null
from `begin` and keep the keep-this-page-open notice. Google Play needs the
matching foreground service declaration (`docs/PLAY_STORE_LISTING.md`, 6.1).

Part numbers in clip-set captions (Mobile only): builds from 2026-12-10 to
2026-12-11 started each part's captions and YouTube title with its place
among the parts its channel gets, such as "(ตอน 1/3)", added only in the
request that sent the part. The owner removed that on 2026-12-11 because the
seller could not see or delete it; a part now goes out exactly as its draft
says. `clipGroupPartNumber` still counts a channel's parts in source order
(`features/uploader/clip_group_part_numbers.dart`), the same numbers
`clipGroupPartLabel` shows and "EP 2" uses; a channel that gets the whole
clip has none. `ClipPartNumbering.caption`, `apply` and `youtubeTitle` remain
only for the receipt lookup (`_recoverClipGroupMember`): it asks first for
the part as this build sends it and, when the server answers
`IDEMPOTENCY_KEY_REUSED`, once more as those builds sent it, so a part one
of them sent is found and not posted twice. `ClipGroupDraft.numberPartsInCaptions`
(saved only when off; older sets read as on) tells that lookup whether
numbers were added: the composer saves it off, and a set a part of which may
have reached PostDee keeps what it had. The server contract is unchanged.

Part opening lines and EP (2026-12-10, Mobile and API; EP since 2026-12-11):
with separate captions each part's own text starts with "EP 2" and one short
line about that part, then the channel's caption on the next line
("EP 2 บอสเริ่มป้องกันสูงขึ้น\n…"). When AI writes a set's
caption, `_composerCaptionParts` (`uploader_clip_part_openings.dart`) sends
the numbered parts' time ranges in the original clip as `parts` (`p1`…, 2–30,
none once a part may have been sent, or when the AI is
not shown the set's original clip) and, when every uploaded frame has one,
`selectedFrameSeconds` (recorded by `FfmpegClipFrameExtractor` in
`captionFrameSeconds`). The server's evidence stage notes what each part's
time range holds, the writing stage answers `partOpenings`, and the audit
checks them; a missing or unusable line never fails or re-prices the caption
(see `API.md`). The lines have no fields of their own since 2026-12-11: an
accepted answer is kept in the composer (`_ClipCaptionComposer.openings`,
put back when the seller undoes the caption), and
`ClipGroupDraft.partOpenings` saves each line with its part's time range
(`ClipPartOpening`, `clip_part_openings.dart`); a line whose part has since
moved is not used. An accepted AI caption for the whole set that brought
lines turns separate captions on (`_applyComposerPartOpenings` with
`openPartCaptions`), every channel starting from the new caption; undoing it
(`_undoSharedAiCaption`, offered as the separate captions' undo through
`_separateAiCaptionUndo`) turns them off again and puts back the earlier
channel captions and lines. While the set has lines, each numbered part's
text is `_ClipCaptionComposer.partText`: `ClipPartNumbering.withOpening`
with `episode` from the account's EP memory, shown and saved per part, so
the seller can change or delete EP and the line; reading a set back strips
"EP 2 line", "line" or "EP 2" with `withoutOpening` to find the channel's
caption, and a part whose text is exactly what the app writes is not the
seller's own. A head that would pass the channel's limit is left out. With
one caption for the set nothing is added. The YouTube title is never
changed. The EP memory (`features/captions/caption_episode_memory_store.dart`,
`postdee.caption_episodes.v1.<account>` on the phone, removed with the
account) is on until the seller deletes EP from every numbered part of
every channel of a set: reaching review then saves it off
(`_rememberClipPartEpisodes`, `learnedClipPartEpisodes`), and typing EP back
into every part saves it on. It is separate from the caption style examples,
which only show the AI how the seller writes and learn from whole captions,
not from per-part text. The caption step hides the main caption
while separate captions are on; it keeps its text, and a single post's
channel without its own text shows the main caption it would be sent with.

The inline summary reuses the standalone review's account-identity,
`canSubmit` and known-outcome checks. Its optional schedule row is hidden when
the fourth-step schedule panel already displays the same choice. TikTok inbox
draft, YouTube visibility/compliance, Instagram feed choice and Facebook Page
Video publish/page-draft semantics remain unchanged. Server contracts,
package/phone/quota rules, storage/queue adapters, flags and schema are unchanged;
this revision requires no database migration. Final QA is tracked in
`docs/superpowers/plans/2026-06-06-mobile-ui-refresh.md`.

```mermaid
sequenceDiagram
  participant U as User
  participant M as Mobile
  participant A as API
  participant S as Storage
  participant Q as Queue
  participant W as Worker
  participant P as Social Platforms

  U->>M: Select a video (any orientation)
  opt User chooses the cover
    U->>M: Scrub to one video frame (no cover text or styling)
    M-->>M: Render that frame as a plain 1080x1920 JPEG
  end
  U->>M: Write caption; optionally request AI help
  opt User saves a local draft
    M-->>M: Copy video, optional cover, and manifest to Application Support / stable UID
    M-->>U: Saved locally; no publish API, R2, provider, queue, or quota mutation
  end
  U->>M: Explicitly select destinations
  M-->>U: Reveal one settings summary; open only the selected platform sheet
  M-->>U: Review exact requested outcome for every selected platform
  U->>M: Choose post now or a future schedule in the inline review step
  U->>M: Confirm publish
  M-->>M: Persist owned submission and stable request ID before publish side effects
  M->>A: GET /publishing/readiness
  break SOCIAL_PUBLISHER is disabled
    A-->>M: 503 SOCIAL_PUBLISHING_UNAVAILABLE
    M-->>U: Thai unavailable message; stop before upload
  end
  A-->>M: 200 acceptingPosts=true
  M->>A: POST /uploads (uploadProtocol: multipart-v1)
  alt Managed multipart in dual/multipart mode
    A->>S: Initiate multipart upload
    A-->>M: Session id + videoS3Key + part plan
    loop Every part, up to three at once
      M->>A: POST /uploads/:id/parts/:number
      A-->>M: Just-in-time signed part URL
      M->>S: PUT exact byte range
    end
    M->>A: POST /uploads/:id/complete + ETags
    A->>S: Complete multipart upload
    A-->>M: Upload status COMPLETED
  else Legacy mode or old client during dual rollout
    A->>S: Create upload key / signed URL
    A-->>M: videoS3Key + uploadUrl
    M->>S: PUT full video file
  end
  opt A cover frame was chosen
    M->>A: POST /uploads for JPEG/PNG cover
    M->>S: Upload the rendered frame image (Instagram cover, Facebook best-effort thumbnail, PostDee history)
  end
  M->>A: POST /posts + stable clientRequestId + complete platformSettings
  break Publishing was disabled after preflight
    A-->>M: 503 SOCIAL_PUBLISHING_UNAVAILABLE
    Note over M,S: Uploaded media remains temporary and needs cleanup
  end
  A->>A: Resolve/revalidate and persist internal platformTargets snapshot
  A->>A: Create or find durable owner-scoped QUEUED post
  A->>Q: Enqueue or repair publish job
  alt Queue handoff succeeds
    A-->>M: 201 new post or 200 idempotent replay + post/job
    opt This publish came from an active local draft
      M-->>M: Delete after accepted/recovered lifecycle response
    end
  else Queue unavailable
    A-->>M: 503; durable post remains for same-key repair
  end
  Q->>W: Run job immediately or at scheduled time
  W->>A: Revalidate current connection against target snapshot
  W->>P: Publish to selected platforms
  W->>A: Record platform publish result
  Note over A,S: 7 days after every post using a file has finished,<br/>the media retention sweep deletes the video and cover
```

Rules:

- Mobile checks `GET /publishing/readiness` after confirmation and before
  preparing or uploading the video. A disabled response is shown in Thai and stops the
  client-side flow.
- `acceptingPosts: true` is only a configuration signal. It does not prove that
  PostPeer, R2/S3, the queue/worker, or every selected account is operational.
- `POST /posts` and `PATCH /posts/:id` return
  `503 SOCIAL_PUBLISHING_UNAVAILABLE` before upload-readiness, quota, post-store, or
  queue mutations when publishing is disabled. `DELETE /posts/:id` remains
  available so users/operators can cancel old queued or scheduled records.
- Old clients do not run the preflight, and a configuration change can race a
  new client after its preflight. Media uploaded before the authoritative `503`
  is not deleted by the post route and must be covered by temporary-object
  cleanup.
- Basic users can create real-time posts only.
- Basic users must verify a phone number before using the free welcome credits.
- Basic users get one free welcome grant after phone verification (owner
  decision 2026-12-07; it was 3 post units every month): 5 post units and 5 AI
  caption credits, valid for 30 days from the first time the server sees the
  member on Basic with a verified phone, once per phone number and once per
  account, never refilled. Posts count only inside `[startedAt, expiresAt)`;
  without an active grant Basic cannot post or use AI captions
  (`402 POST_LIMIT_REACHED` or `402 PAID_PLAN_REQUIRED` with
  `freeWelcomeStatus`). Existing free members get the grant lazily the same way.
- Starter can schedule posts up to 10 days in advance, Pro up to 15 days and
  Business up to 30 days (since 2026-12-09; 14, 30 and 30 before). The billing
  status sends the member's number as `maxScheduleAheadDays`, which the app
  prefers over its own table. The mobile date picker and post API enforce the current plan's limit
  for new schedules and reschedules. Previously accepted queue entries retain
  their time after a policy change or a downgrade between paid plans, without
  data migration. Since 2026-10-24 the worker re-reads the owner's plan
  (including admin trials) when a scheduled post comes due:
  - If the plan is now `BASIC`, it sends nothing. It records each platform as
    `FAILED` with `errorMessage: "PAID_PLAN_REQUIRED"`, marks the post `FAILED`
    and sends the usual failure push.
  - Units charged at creation stay counted.
  - Post-now posts are not re-checked.
  - The plan is read before the owner's operation lifetime and before the post
    is claimed. A read failure leaves the post `QUEUED` for the pre-publish
    retry and never keeps the owner's operation ticket, which would otherwise
    block a later account deletion.
  - With an ended plan, the worker claims the row with one atomic
    `UPDATE ... RETURNING "scheduledAt"` (`claimForPublishWithSchedule`). It
    accepts a row still scheduled at its run time or one the owner switched to
    Publish now, and reports which:
    - Still scheduled: the post fails with `PAID_PLAN_REQUIRED`.
    - Switched to Publish now: the post publishes in the same run, because
      post-now is not plan-checked.

    A single statement leaves no gap in which a schedule rollback could strand
    the row without a job, which matters in BullMQ mode where nothing polls.
    There is no extra read inside the owner lifetime. Scheduled-at and
    updated-at values are compared and written as UTC timestamps without time
    zone, so the session time zone doesn't matter.
  - Local mock auth, whose plan came from a request header, skips the check.
  - The scheduler and the BullMQ worker share the rule.

  The API accepts only calendar-valid
  RFC 3339 timestamps with `Z` or `±HH:mm`, normalizes them to UTC, and rejects
  past, timezone-free, or malformed values for create and reschedule requests.
- Starter is limited to 120 post units per month.
- Pro is limited to 250 post units per month.
- Business is limited to 700 post units per month since 2026-12-09
  (unlimited from 2026-11-24, 400 before); it uses leftover add-on credits like
  Starter and Pro. `monthlyPostUnitLimits` keeps its `number | null` type and
  the billing status keeps `unlimitedPosts` (now `false` for every plan). AI captions stay Starter 50 / Pro 120 / Business 220 a month;
  Basic has only the 5 one-time welcome caption credits above.
- Every plan is limited to 15 posts per connected account (user, account set,
  platform) per platform in any rolling 24 hours, and 5 TikTok inbox drafts
  within those, from one table in `modules/posts/platformDailyPostLimits.ts`;
  create, reschedule, publish-now and clip-group create refuse with
  `409 PLATFORM_DAILY_LIMIT_REACHED` before anything is queued or charged.
- Post units count unique selected platforms, not post rows. Duplicate platform
  values are collapsed, and the monthly-unit check plus post insert is atomic
  (a serializable Prisma transaction in the persistent store).
- Upload metadata is capped by `UPLOAD_MAX_SIZE_BYTES`. Managed multipart part
  sizes are selected by the server, and a post can reference the key only after
  its session reaches `COMPLETED`.
- Cover fields are optional. The post, queue, scheduler, and worker carry
  `coverImageS3Key` and `coverFrameTimeMs` only after the seller saves a cover.
  Both storage keys remain owner-scoped and must be completed before queueing.
- Managed cover uploads accept JPEG or PNG up to 2 MiB. Mobile avoids uploading
  an unused image for TikTok/YouTube-only posts.
- Platform adapters send controls per destination: Instagram uses the signed
  image or frame offset. Facebook Page Reels always sends `contentType: 'reel'`
  and optionally sends the signed image as best-effort `videoThumbnailUrl`;
  display on the Reel still needs real-account verification, and the provider
  may choose the cover. TikTok receives the frame time, and YouTube Shorts
  receives no custom thumbnail.
- New clients opt in with `multipart-v1`. `UPLOAD_PROTOCOL_MODE` defaults to
  `legacy`; Staging uses `dual`, and Production uses strict `multipart`
  because no legacy build was distributed for it.
- Managed part URLs are issued just in time and can be retried per part. The
  server owns completion and abort, which lets account deletion invalidate
  unfinished sessions before object cleanup.
- Mobile sends up to three parts at once (`multipartPartConcurrency` in
  `core/network/api_client/api_multipart_parts.dart`, 2026-12-02): one request
  rarely fills a phone's uplink, and each part's signing request overlaps the
  other parts' bytes. Each part has its own 60-second idle window (below), so
  parts sharing a slow uplink slow down but do not time out. A cancel, or a
  part that fails after its retries, closes
  the parts on their way, starts no new part, aborts the session and reports
  that first failure. Completion lists the parts in order. The API is
  unchanged: signing a part only reads the session.
- Completion and abort transitions use compare-and-set rules. If R2 completes
  an object before the database acknowledgement survives, `GET /uploads/:id`
  verifies its exact size with `HEAD` and reconciles the session.
- The in-process scheduler sweeps expired sessions on its own 10-minute timer,
  separate from the publish poll. Each sweep takes at most 25 `UPLOADING`
  sessions that expired more than five minutes ago, using the
  `(expiresAt, status)` index. It aborts the R2 multipart upload first, then
  retires the row to `ABORTED` only if the row is still expired and
  `UPLOADING`. A failed abort is retried by the next sweep. Sweep errors go to
  monitoring as `scheduler.uploadSweep` and never change `/ready`. Expiry
  already blocks new parts and completion, so the sweep cannot race a
  completing upload. R2 uploads with no session row are still aborted only
  by account deletion or a bucket lifecycle rule.
- The legacy single-file signed `PUT` remains a bearer URL that cannot be
  revoked individually. It keeps a replay window while `legacy` or `dual` mode
  accepts old clients; strict `multipart` closes that remaining path.
- Every route except `GET /health` sits behind a global per-address rate limit (`RATE_LIMIT_WINDOW_MS`); since 2026-11-18 it counts anonymous requests (`RATE_LIMIT_MAX_REQUESTS`), requests carrying a sign-in token and store visitors (both `RATE_LIMIT_ADDRESS_MAX_REQUESTS`) separately per address, so customers sharing a mobile-network address do not share one limit, and every signed-in request also counts per account (`RATE_LIMIT_MAX_REQUESTS`). Auth and admin routes add fixed per-address buckets, and upload, store-link image, AI caption, social-connection, resync and support-chat routes add fixed per-account buckets (see Rate Limits in `API.md`).
- Public store pages read their page, owner membership and image bytes through short in-process caches (`publicStoreCache.ts`: 10 s, 10 min for images); writes through the store clear the page cache at once. Public images carry an ETag and `private, max-age=300`. This relies on the single API instance, like the in-process publish scheduler.
- A clip-caption request that finds every AI media slot busy waits up to 10 s, first come first served, before answering `503 AI_MEDIA_BUSY`. Since 2026-11-28 it waits only while the AI work could still finish (10 s Standard, 20 s Smart must remain), and an app that sends `clientTimeoutMs` may spend the rest of its time in the queue instead of the fixed 10 s; the caption trace records `slotWaitMs`. With `AI_CAPTION_MEDIA_INPUT=url` (off by default, 2026-11-28) the clip goes to Gemini as its signed storage link (`fileData`) after a one-byte type and size check, so a request holds only its still frames. Since 2026-12-12 that applies only to tiers whose primary model is outside the Gemini 1 and 2 families (`captionClipLinks.ts`): Smart on `gemini-3.5-flash-lite` takes the link, while Standard on `gemini-2.5-flash-lite` downloads the clip as in inline mode, because 2.5 reads a linked clip about three times slower.
- Starter unlocks real-clip AI captioning from audio.
- Pro unlocks AI captioning from audio plus selected frames, subject to its
  release gates. Social post analytics and AI auto editing are retired;
  hashtag radar, AI comment center and team/editor access remain planned
  rather than active package promises.
- A PostPeer `202 pending/publishing` response stays inside the publisher until
  `GET /v1/posts/{postId}` reaches a terminal result or the roughly two-minute
  bounded poll expires. Success requires a real platform URL/id; no synthetic
  external id is stored.
- `GET /posts` joins each authenticated user's posts with their persisted
  `platformResults`, including partial and failed platform outcomes.
- Calendar reads history in cursor pages (2026-10-24):
  - The app sends `GET /posts?pageSize=100`, then `cursor=<nextCursor>`. Each
    page is a `createdAt desc, id desc` keyset query of at most 101 rows on
    `(userId, createdAt)`.
  - Since 2026-10-25 the app adds `activeSince` = the start of the oldest
    period the user has viewed. The API then keeps only posts created,
    scheduled or published at or after it (an `AND (createdAt >= s OR
    scheduledAt >= s OR publishedAt >= s)` filter on the same keyset query).
    The app pages until `nextCursor: null` or 20 pages.
  - The earlier rule ("stop 31 days before the window, by creation time") was
    replaced after the Codex review: every reschedule allows 30 days from the
    reschedule, so a post can move arbitrarily far from its creation date.
  - The first window starts at the earlier of the current month's first day
    and the current week's Monday, because the default week view can begin in
    the previous month.
  - Browsing to an earlier month or week, or switching week/month view,
    extends that window and reloads.
  - Plain `GET /posts` and `GET /posts?scheduled=true` without paging, `limit`,
    `includeMedia` or `upcoming` (installed builds' Calendar) return at most
    the 2000 newest-created posts (`legacyPostListMaxPosts`, a `take` in the
    store), above the 20 pages of 100 the current Calendar reads; the
    scheduled form is sorted earliest `scheduledAt` first in the route. An
    older API that ignores `pageSize` returns everything in one response, which
    the new app treats as the last page.
- Mobile presents the returned post lifecycle without upgrading it to success:
  `QUEUED`, `PUBLISHING`, `PUBLISHED`, and `PARTIAL_PUBLISHED` have distinct
  messages; an unknown status retains the local draft and blocks a success view.
  Recovered requests are labelled as the existing item.
- Post detail shows each failed platform's `errorMessage` as `สาเหตุ: …`,
  mapping known server messages to Thai. Since 2026-10-24 the reason
  `PAID_PLAN_REQUIRED` (a scheduled post stopped because the owner's paid plan
  ended) reads "แพ็กเกจหมดอายุก่อนถึงเวลาโพสต์ …". The "ทบทวนช่องทางนี้"
  channel-review action is hidden for it, because reconnecting an account
  cannot fix an expired plan.
- Per-platform `deliveryOutcome` separates `LIVE`, `PRIVATE`, `UNLISTED`, and
  `DRAFT`. Internal `PUBLISHED` means the requested delivery was confirmed; it
  does not imply public visibility. Existing null outcomes fall back to legacy
  status wording.
- Provider retries are explicit-safe-only. Unknown network/polling outcomes are
  terminal and tell the user to inspect the destination before trying again.
- In-process result checks (2026-12-08, `workers/inProcessPublishResults.ts`):
  with `PUBLISH_QUEUE=memory`, a platform PostPeer accepted is saved as a
  `PUBLISHING` `PlatformPublish` row with its PostPeer id before the two-minute
  poll (`PlatformPublishStore.inProcess`, compare-and-set writes). A poll that
  runs out leaves the row and the post `PUBLISHING`; a scheduler lane of its
  own (single flight, every 30 s, 50 rows, 4 owners at a time, inside
  `runWithActiveOwner`) reads PostPeer with `GET` only until a final result or
  24 hours, then settles the post once (one push, `onPostSettled`). The same
  pass, and startup recovery, finish free posts left `PUBLISHING` more than 15
  minutes after their claim (`PostStore.listInterruptedPublishes`), so a
  restart no longer leaves them sending forever. These rows are `PUBLISHING`
  on posts without `publishProvider` and never match PostProxy's `PENDING`
  rows; the BullMQ worker does not opt in. No schema change.
  Failures before any provider call are retried by the in-process scheduler up
  to 3 times; the `FAILED` push waits for the final attempt
  (`processPublishJobForPost`'s `sendThrownFailurePush`, 2026-12-03).
- Each in-process scheduler poll reads due posts in batches of 50 across all
  owners (`take: 50`), selecting only publish fields (no media fingerprint or
  add-on allocation). Since 2026-11-17 a batch is post-now posts (no
  `scheduledAt`) in `id` order, then due scheduled posts in (`scheduledAt`,
  `id`) order; both reads are ranges of the `Post (status, scheduledAt, id)`
  index, so a poll touches only due rows. The former single read in `id` order
  walked every finished post and took 8.3 s per poll at 1,000,000 posts on a
  0.1-CPU database (2026-11-16 local load test). A cursor kept across polls
  (the last post tried: its id and schedule time) resumes after that post and
  wraps to the start at the end of the due list. Posts the scheduler cannot
  start, for example an owner whose account deletion is in progress, are
  visited once per cycle and never hide later owners' posts. One poll reads at
  most 10 batches (500 posts), and the next poll continues about five seconds
  later. Up to `PUBLISH_MAX_CONCURRENT` posts (default 4) publish at once.
  When PostPeer refuses a post without creating it (`402` credits used up,
  `429`, `503`), the scheduler returns the post to `QUEUED` unchanged and
  pauses new publishes (10 minutes for used-up credits) instead of failing it;
  a post refused more than 24 hours after it was due fails as before
  (2026-11-18, see API.md "Provider refusals").
- Post media retention (2026-11-17, owner decision): the publish worker never
  deletes files itself (`deleteVideoAfterPublish` stays false, because a
  provider may fetch the signed URL after accepting a post). Instead a separate
  sweep in the API process (`modules/posts/postMediaRetention.ts`, started by
  `server.ts` two minutes after start, then every 30 minutes) deletes the video
  and cover of posts that finished (`PUBLISHED`, `PARTIAL_PUBLISHED`, `FAILED`)
  more than `postMediaRetentionDays` (7) days ago. Files are shared by the posts
  made from one upload, so a file is deleted only when every post of the owner
  using it finished before the cutoff; owners being deleted are skipped. Each
  post is first claimed under the owner lock (`Post.mediaDeletedAt` set, in a
  serializable owner transaction like post creation), then its files are
  deleted and `Post.mediaPurgedAt` records it. The claim is never undone: a
  deletion that failed part way, or reported a failure after storage already
  deleted the file, leaves the post marked, and each later run first retries
  the marked posts still missing `mediaPurgedAt` (`Post (mediaPurgedAt,
  mediaDeletedAt, id)` index, paged), then claims new ones; after a failed
  deletion a run claims no more. The candidate read follows the
  `Post (mediaDeletedAt, updatedAt)` index (0.6 s for a batch of 50 when all
  1,000,000 test posts qualified, 0.04 ms when none did). `POST /posts`
  refuses a new post that points at a given-up file
  (`409 UPLOAD_MEDIA_EXPIRED`): the route answers early, and the post store
  checks again inside the owner-locked insert, so a post created while the
  sweep claims its file is either refused or seen by the claim as a waiting
  post that keeps the file (second change on 2026-11-17, after a review by the other
  assistant). Post reads omit preview links for marked posts.
  Store-link images share the `uploads/<owner>/` prefix but no post refers to
  them, so a bucket lifecycle rule on that prefix must not be used instead.
- Files of deleted posts (2026-11-22): deleting a waiting post
  (`PostStore.remove`, behind `DELETE /posts/:id`, the pending-platform
  canceller and the queue-failure rollback) used to drop only the row, so its
  files stayed in storage until account deletion. Now the Prisma store deletes
  the row and upserts one `ReleasedPostMedia` row per file (video,
  `platformVideoS3Keys` copies, cover, thumbnail; unique per owner and key) in
  one serializable owner transaction, and never calls storage. The retention
  sweep has two more phases after its post phases: retry claimed files still
  missing `purgedAt` (`(purgedAt, claimedAt, id)` index, paged), then list
  files released more than `releasedPostMediaGraceHours` (24) ago
  (`(claimedAt, releasedAt, id)` index) and settle each under the owner lock:
  `KEPT` deletes the release row when any post of the owner, in any status,
  still names the key (that post's lifecycle owns the file); `CLAIMED` sets
  `claimedAt`, then the file is deleted and `purgedAt` recorded. Claimed rows
  stay as tombstones, and `hasDeletedMedia` and the owner-locked insert in
  `createWithinMonthlyLimit` refuse a new post naming one as its video, cover
  or platform copy (`409 UPLOAD_MEDIA_EXPIRED`); the route refuses one named
  as the display-only thumbnail with `409 POST_THUMBNAIL_INVALID`, which the
  app answers by sending the post again without it. Both phases share the run's de-duplicated
  deletes and its stop-claiming-after-a-failure rule. The table cascades from
  `User`; owners being deleted are skipped. Store-link images are never
  released.
- Unused uploads (2026-12-03, owner decision): the managed-upload sweep
  (`sweepExpiredSessions`, every 10 minutes in the publish scheduler) also
  calls the store's optional `releaseUnusedCompleted`
  (`modules/uploads/unusedUploadRelease.ts`). It walks `COMPLETED` sessions
  that completed more than 7 days ago, in `(completedAt, id)` order after a
  `BackgroundJobCursor` row (`unused-upload-release`; index
  `20261203120000_managed_upload_session_completed_index`), and inserts a
  `ReleasedPostMedia` row for each file no post of an `ACTIVE`, existing
  owner names and no `LinkInBioImage` uses. The released-file phases above
  then delete it after their day of grace and keep the tombstone, so an
  upload no post used is gone about 8 days after it completed. The cursor
  moves only from the value the run read, so two API instances at worst
  repeat a batch. Mobile treats `409 UPLOAD_MEDIA_EXPIRED` as "drop the
  draft's upload receipt" (`uploader_publish_refusals.dart`), so a draft or
  clip set resumed later uploads again instead of naming the deleted file.
- Serializable owner transactions (`retryOwnerSerializationConflict`) retry
  raw-query serialization failures and deadlocks (`P2010` with PostgreSQL
  `40001`/`40P01`) the same way as ORM `P2034` conflicts, up to six attempts,
  since 2026-11-22. Post creation's own retry in `prismaPostRepository.ts`
  (`isRetryableTransactionConflict`) treats the same raw-query conflicts like
  `P2034`.
- Post thumbnails (2026-11-18, owner decision): `Post.thumbnailS3Key` is a
  small display-only JPEG the app uploads with the post. It is deliberately
  left out of the files media retention lists, claims and deletes, and out of
  the publish queue job, so it survives the 7-day deletion and is never sent
  to a platform. Reads with `includeMedia=true` sign it even after
  `mediaDeletedAt`. Account deletion removes it with the rest of
  `uploads/<owner>/`. It is not part of the idempotent publishing intent.

The mobile HTTP client applies an end-to-end 20-second deadline to ordinary
JSON requests, including token refresh, connection, and body consumption.
Transcription, prepare, planning, and caption-generation POSTs use 120 seconds.
Legacy upload PUTs and each multipart part PUT follow progress
(`_UploadDeadline` in `core/network/api_client/api_upload_deadline.dart`): they
time out only when the connection takes no body bytes for `uploadIdleTimeout`
(60 seconds), or when the answer does not come within `uploadRequestTimeout`
(180 seconds, or the time the body took if longer) after the last byte. A
browser hands the body to fetch at once without progress, so there a part
gets `uploadRequestTimeout` × `multipartPartConcurrency`. A slow uplink that
keeps moving is never cut off; before 2026-12-03 the 180 seconds bounded the
whole PUT, which three parts in flight turned into a ~2.2 Mbit/s minimum
(audit run-4 ก1). Constructor overrides support deterministic tests. On `API_REQUEST_TIMEOUT` (client-local
`ApiException` status `408`), a pending request is aborted or an active response
subscription is canceled; late completions cannot start the next HTTP stage.
The client does not close a shared HTTP client to cancel unrelated requests.
The server may already have accepted a timed-out mutation. Draft/request IDs,
explicit publish retry, signed-URL expiry retry, and multipart completion
reconciliation retain their existing rules; remote-object orphan cleanup is
still a separate release gate. Local FFmpeg rendering has its own deadlines.

## RevenueCat Subscription Flow

PostDee uses RevenueCat as the main mobile paid subscription provider.

Billing periods (2026-11-14). Each paid plan has a monthly and a yearly store
product (`postdee_<plan>_monthly` / `postdee_<plan>_yearly`), both attached to
that plan's entitlement (`starter`, `pro`, `business`). Business stays behind
`BILLING_BUSINESS_ENABLED`. `subscriptionProductCatalog.ts` maps a RevenueCat
product id, with or without a Google Play `:<base_plan_id>` suffix, to
`{ plan, period }`; the webhook (`planForRevenueCatEvent`) and the subscriber
policy (`selectRevenueCatPaidEntitlement`, used by Restore, `TRANSFER` and
reconciliation) use it, and a known product id still wins over entitlement
ids. The yearly ids come from optional `REVENUECAT_*_YEARLY_PRODUCT_ID` keys
with those defaults; startup rejects a yearly id that equals a monthly or
add-on id or maps to two plans. The server stores only the plan, never the
billing period, so `GET /billing/subscription` is unchanged, and quotas stay
per UTC calendar month (`monthKey`, `readMonthlyAddonWindow`,
`readUtcMonthBounds`) for yearly members too. The legacy direct-store path
stays monthly-only.

Plan changes follow the stores: a higher plan starts immediately with a
prorated charge; a period switch within a plan, or a lower plan, starts at
the end of the paid period. Mobile's `StoreSubscriptionService.startSubscription`
handles all six products: it first checks that the server's purchased plan and
the SDK's single active subscription agree (otherwise it asks for Restore),
then makes a fresh purchase, an immediate change (Android
`chargeProratedPrice`) or a deferred change (Android `deferred`), and never
retries a refused change as a new purchase. On iPhone the six products share
one App Store subscription group (Business above Pro above Starter, both
periods of a plan on one level), so the store applies the same timing.
Gateways without the change capability keep the old purchase path and hide
yearly. The ownership check accepts only the device store (Google Play on Android,
the App Store on iPhone), except that a Staging build configured with a
RevenueCat Test Store key (`test_`) also accepts Test Store subscriptions
(including their empty ownership type) so Staging shows the right current
product and runs the change checks; release builds never do, and
entitlements from more than one store stay ambiguous. The Test Store itself
refuses product changes on Android (`PurchaseNotAllowedError`, "No active
purchase found"), so completing a change needs Google Play internal testing. When the store product
(and so its period) is unknown, the paywall marks both cards of the billed
plan as current instead of offering a period switch. Because all plans share one owner subscription row and a store can
send a late event for a replaced product, the webhook resolves
`PRODUCT_CHANGE`, `EXPIRATION` and any event whose plan differs from the
current purchased paid plan from a fresh subscriber snapshot when
`REVENUECAT_REST_API_V1_KEY` is configured (retryable `502` on a failed or
stale lookup). Without the key, Starter/Pro events keep the event-based
handling; Business reconciliation rules are unchanged. No database migration.

Starter/Pro eligibility is bound to `REVENUECAT_SUBSCRIPTION_ENVIRONMENT`
(`PRODUCTION` by default), independently from the add-on environment. The
subscriber adapter retains boolean `is_sandbox` and normalized `store` from
the product subscription, including lifetime access. The shared selection policy
filters provenance before prioritizing Pro over Starter. Only App Store and
Play Store are accepted in production; Test Store requires `SANDBOX`. Missing
or invalid proof cannot grant access. Subscription lifecycle webhooks apply the
same checks before any subscription/cursor mutation; mismatches receive 202.
Add-on confirmation, webhooks and both ledger adapters also disallow production
Test Store grants.

RevenueCat promotional grants are ineligible paid access. If only promotional
entitlements without purchase provenance remain, a fresh resync cancels the
matching RevenueCat subscription through the normal cursor fence. Trial grants
belong to the existing audited admin-console trial store, which is separate
from purchased subscriptions and is not canceled by subscriber reconciliation.

Authenticated webhook `TRANSFER` has a separate parser and reuses the same
subscriber client as Restore. It admits mutations only for existing active
owners, loads all participating subscriber snapshots before writing, then
reconciles each via `applyRevenueCatEvent`. No entitlement is inferred from a
destination ID. Sources retain independently verified purchases; sources with
no eligible access lose only their matching RevenueCat subscription. Unknown
and deleting owners are skipped, without `ensure`. Provider failures and
snapshots older than the transfer remain retryable, while eligible unmapped
access is treated as configuration drift. Snapshot observation timestamps and
namespaced event IDs use the existing durable per-user cursor and active-owner
transaction fence. Cross-user application is not atomic; retries repair partial
delivery without overriding newer state. See
`docs/superpowers/plans/2026-10-23-billing-security-batch1.md` for rollout limits.

Add-on packs are retired from sale since 2026-11-24 (`GET /billing/addons`
reports sales off; confirm and the webhook still credit purchases already
charged; leftover credits remain usable). History: the 49 THB post/caption add-on is a distinct consumable, never a perpetual
Starter/Pro entitlement. Its server-owned grant is 100 post units plus 50 caption
credits, usable only with an effective paid tier. Purchased credits never
expire and share the same policy on native Android and iPhone. Included UTC
monthly quota is consumed first; purchased credits pay only the remainder.
The purchase ledger supplies lifetime non-refunded grant totals. Each post
persists its exact purchased portion in `addonPostUnits`; each caption
reservation persists `usesAddonCredit`. Monthly usage excludes those purchased
allocations, while lifetime purchased usage is subtracted from lifetime grants.
There is no independently mutable wallet counter or editing-minute allowance.

Post multi-platform allocation, caption reservation, grant/refund updates and
account deletion share the active-owner transaction fence. Quota reads and the
usage write occur in the same Serializable transaction. Memory adapters do not
await between their final quota check and write. A post can split between
included and purchased units; rollback/release restores its original allocation
after month rollover too. Plan changes do not reallocate earlier usage. Refunds
retain spent allocations, including an internal deficit, instead of minting
credits by clamping history. Only displayed availability is clamped to zero.
Basic retains balances but cannot use purchased credits; turning off new sales
does not disable credits already bought by paid members.

The purchase ledger deduplicates store/environment/transaction identity across
webhooks and authenticated confirmation. Immutable ownership and sticky refund
tombstones prevent replay after a refund, account switch or account deletion.
Consumable events do not advance the subscription lifecycle cursor or activate
a subscription. Mobile uses the shared RevenueCat owner-bound SDK queue and
checks the specific transaction with the server before reporting fulfillment;
a pending confirmation retries that purchase without another checkout.
The immediate store result and SDK history may use different transaction ID
namespaces. Durable receipt recovery explicitly preserves `STORE` or
`REVENUECAT`; confirmation resolves only that namespace using trusted provider
data while preserving canonical ledger identity. Internal IDs never take a
canonical-ledger shortcut. Missing canonical IDs remain pending; matching
timestamps or balances cannot safely prove identity under eventual consistency.
An exact trusted internal-to-store mapping can settle restart recovery without
creating a second grant alongside its store webhook. Missing-mapping recovery
remains a native acceptance/release gate, with new sales default-off.
Catalog and confirmation identify non-expiring policy version 2. The app blocks
checkout against an incompatible/old monthly policy before any store payment.
Rollout starts disabled and requires the purchase-ledger and usage-allocation
migrations, API, matching consumable products and separate sandbox/production
environment configuration. The monthly prototype never received live purchases;
default-zero allocation columns are not a safe backfill if an environment has
historical spent add-on credits. Such an environment needs explicit migration
reconciliation before switching policy. See
`docs/superpowers/plans/2026-10-21-nonexpiring-post-caption-credits.md`.

```mermaid
sequenceDiagram
  participant U as User
  participant M as Mobile (purchases_flutter)
  participant RC as RevenueCat
  participant Store as Apple/Google Store
  participant A as API Webhook
  participant DB as Subscription Store

  U->>M: Tap Start Starter or Start Pro
  M->>A: POST /billing/purchase-readiness
  A->>DB: Check active owner and ensure canonical User
  A-->>M: purchaseReady true, preparationProtocol 1
  M->>RC: Request purchase
  RC->>Store: Process payment
  Store-->>RC: Receipt/Token
  RC-->>M: Entitlement unlocked
  RC->>A: POST webhook with event id + timestamp
  A->>DB: Atomically advance cursor + apply subscription
```

Actionable RevenueCat events require `id` and `event_timestamp_ms`. PostgreSQL
stores the latest per-user cursor in the same serializable transaction as the
subscription change; retries and older events are acknowledged without
overwriting newer entitlement state.

Restore is an explicit user action and uses a separate reconciliation path:

```mermaid
sequenceDiagram
  participant U as User
  participant M as Mobile (purchases_flutter)
  participant A as Authenticated API
  participant RC as RevenueCat Subscriber API
  participant DB as Subscription Store

  U->>M: Tap Restore purchases
  M->>RC: restorePurchases with Firebase uid
  RC-->>M: Customer info refreshed
  M->>A: POST /billing/revenuecat/resync
  A->>RC: GET subscriber using server REST key
  RC-->>A: Entitlements, expiry, request_date_ms
  A->>DB: Atomically advance cursor + reconcile subscription
  A-->>M: Current subscription
```

The implemented AI preflight reuses only the server
resync endpoint. A successful initial subscription GET denying AI access with
RevenueCat enabled allows one resync per Generate action, then a fresh GET.
The resync reply's plan is ignored; the second GET controls the existing paid
gate and Pro frames. Paid users, disabled RevenueCat and failed initial GETs
do not resync. Lookup/read failures keep the gate closed, show a Thai
rights-verification error and allow manual retry. It calls neither SDK Restore
nor purchase, grants no free access, and preserves owner/generation/source
guards and quotas. The server lookup keeps its 8-second bound, ordinary client
calls keep 20 seconds per request, and resync shares the existing per-account
10-per-10-minute limit per API instance. No API route, response contract, schema
or key handling changes.
Automated verification passes; the exact-source Staging APK is built and
installed. Native Free/denied gating and button usability pass; live HTTP
sequencing and active-paid reconciliation/generation remain unverified.

Subsequent Staging delivery on 2026-10-09 is Live at source `c8e463d`, Render
deploy `dep-db4ccku0tbcc73dtlasg`, after exact-source CI `37918977276` passed.
The installed `24266aa` APK has the same runtime. API/schema/environment,
memory scheduler and disabled social publishing stay unchanged; 16 existing
migrations have none pending. This delivery adds no live HTTP trace or
active-paid AI acceptance; the chronological audit receipt retains those gates.

The mobile app never receives `REVENUECAT_REST_API_V1_KEY`. The API derives the
RevenueCat app user id only from the authenticated Firebase user, prefers Pro if
both paid entitlements are active, and leaves the existing plan unchanged if the
provider lookup fails. Zero active RevenueCat entitlements deactivates only the
matching RevenueCat-backed record. Active but unmapped access returns a
configuration error and does not downgrade the user. Webhooks and subscriber
resync share the same per-user serializable cursor, so a stale snapshot cannot
undo a newer lifecycle event. Equal millisecond timestamps are non-newer. When
RevenueCat omits `request_date_ms`, the API falls back to local receipt time;
server clock skew remains an operational risk and clocks must stay synchronized.

Mobile distinguishes store purchase completion from PostDee confirmation. If
verification or the subscription read fails after a purchase, it retains a
pending-confirmation state and offers receipt/read retry without another
purchase; paid benefits require backend confirmation. A failed initial
current-plan lookup disables new purchases while preserving retry and Restore.
`StoreSubscriptionSessionCache` retains this service in memory under the stable
signed-in UID, so reopening the paywall preserves pending confirmation. Token
rotation under the same UID keeps it; sign-out/account changes invalidate the
service, clear pending state, and reject old in-flight verification results.
The cache does not persist receipts. After app restart, recovery uses Restore.
Package entitlements and API/database contracts are unchanged.

Production status and remaining work:

- RevenueCat already has the Play Store app, `postdee_starter_monthly` and
  `postdee_pro_monthly` products, Starter/Pro entitlements, and the default
  offering.
- The yearly products (`postdee_starter_yearly`, `postdee_pro_yearly`,
  `postdee_business_yearly`) do not exist in any store yet. Deploy the API
  first, then a compatible app build, then create them in Google Play Console
  and App Store Connect (same subscription group as the monthly ones), attach
  them to the existing entitlements, and run real-device sandbox tests (fresh
  yearly, monthly → yearly, yearly → monthly, upgrade, downgrade, cancel,
  restore, refund). The app reads products by id, so the RevenueCat offering
  layout is for reporting only.
- Link Apple and Google service credentials to the RevenueCat dashboard after
  the matching store apps are available.
- Configure `REVENUECAT_WEBHOOK_AUTH_TOKEN` and the RevenueCat webhook URL.
- Staging already has the server-only `REVENUECAT_REST_API_V1_KEY`; Test Store
  true Restore/resync E2E passes there.
- The production Android public SDK key is configured through an ignored local
  production config, and a signed AAB is ready. The iOS platform key and store
  configuration still remain.
- Create the Play Console app/subscriptions, configure its service credentials,
  and open internal testing after the developer account is verified on a
  physical Android device. The Emulator cannot complete this verification.
- Run sandbox/device purchases and renewal/cancel/refund webhook tests.

## Real-Clip AI Caption Flow

AI caption video uploads use `POST /uploads` with the explicit
`purpose: "ai-caption-video"`. This accepts `.mp4` / `video/mp4` at any aspect
ratio within the existing upload size limit. Mobile retains known dimensions,
including `1080x2400` (9:20); dimensions can be omitted together, otherwise both
must be positive finite integers. Since 2026-11-22, generic video uploads and
mobile posting accept any orientation; generic image uploads keep 9:16. The generation endpoint keeps its Starter/Pro gate,
owner checks, monthly quota and media-processing limits.

The additive video purpose is Live on Staging at `9f0b729`. Other environments must
deploy it before the mobile build; no migration is required for this purpose.
Older APIs ignore that purpose and still reject known non-9:16
dimensions. Generation sends clips and optional Pro frames to configured
storage/providers and may consume mobile data. No real remote user upload,
provider generation or paid state change was performed for this fix; production
generation remains unverified. The 2026-10-27 transport follow-up keeps whole
MP4 uploads when the clip is at most 15,000,000 bytes. Larger clips use temporary
on-device M4A extraction and the existing `purpose: "ai-edit-audio"` upload path;
the caption request sends exactly one of `videoS3Key` or `audioS3Key`. The M4A
must fit the same clip budget. Release the API that accepts `audioS3Key` before
the corresponding Mobile build; older Mobile requests remain compatible.

```mermaid
sequenceDiagram
  participant M as Mobile
  participant A as API
  participant Sub as Subscription Store
  participant Usage as Caption Usage Store
  participant S as Storage
  participant AI as Caption Provider

  M->>A: POST /uploads for AI-only MP4 or extracted M4A, plus optional frames
  A-->>M: user-scoped media keys
  M->>A: POST /captions/generate-from-clip with media keys and deleteAfterUse
  A->>Sub: Check user plan
  A->>A: Verify media keys belong to auth user
  A->>Usage: Reserve monthly caption quota
  alt User is Starter
    A->>AI: Generate from MP4 or M4A (legacy AUDIO_ONLY)
    A-->>M: caption + hashtags + SEO + hooks
  else User is Pro
    A->>AI: Generate from MP4 or M4A + up to 3 selected frames
    A-->>M: caption + hashtags + SEO + hooks
  else User is Basic with active free welcome credits (since 2026-12-07)
    A->>AI: Generate from clip audio + still frames (welcome pool)
    A-->>M: caption + hashtags + SEO + hooks
  else User is Basic without them
    A-->>M: 402 PAID_PLAN_REQUIRED + freeWelcomeStatus
  end
  A->>S: Best-effort delete AI-only media when requested
```

Current local mode has two caption routes:

- `POST /captions/generate` remains the legacy keyword scaffold, but paid users still spend monthly AI caption quota and each keyword is capped at 80 characters.
- `POST /captions/generate-from-clip` is the implemented clip-first flow with
  historical `AUDIO_ONLY` / `AUDIO_WITH_FRAMES` modes, SEO fields, hook
  ideas, transcription-backed language/market context, authenticated media-key
  ownership checks, opt-in cleanup for AI-only clip/frame uploads, and monthly
  quota reservation through memory or Prisma-backed usage storage.

Both Gemini modes transport the whole MP4 when it fits the clip budget, or
extracted M4A for a larger source; Pro adds up to three selected frames. The
15,000,000-byte cap applies to the clip, not the complete provider request:
frames, base64 expansion and request overhead can still cause provider fallback.
A legacy video above the clip budget, up to the existing 200 MiB media ceiling,
returns the local template without buffering the whole clip. Cleanup remains
best effort after the caption request; a completed upload abandoned before that
request can still be orphaned. The caption-quality follow-up
changes prompt instructions and result normalization, keeping models, retries,
mode enums, paid rules, quota and four-platform posting unchanged. The prompt
grounds the opening hook and caption in speech and visible evidence, including
silent clips, and avoids invented instructions or claims. Thai is the prompt
default unless actual speech or dominant meaningful text across the clip clearly
establishes another language; brands, account names, dates and numbers do not
override it. Captions use creator voice rather than an analysis summary, in one
or two short sentences. Silent menu navigation only previews visible menus/data;
the same evidence boundary applies to options, hooks and metadata, without
inferred business setup, store creation or promotional benefits. Visible buttons,
plan and link labels
do not prove setup, editing, purchase, scheduling or integrations. Real-clip
temperature decreases from 0.8 to 0.4 to reduce speculation. Prompt rules cannot
guarantee factual accuracy. Hooks remain separate from the primary caption;
missing/invalid Gemini hashtags or SEO keywords stay empty, and valid items are
normalized and deduplicated up to five each without unrelated generic defaults.

Mobile keeps SEO suggestions in a collapsed current-screen area instead of
appending `SEO:` to publish text, and deduplicates hashtags against the caption.
Actual clip replacement retains caption/guidance and flags a nonempty caption
for review; applied fallback AI also sets the flag. The optional boolean
`captionNeedsReview` stays within local manifest version 3, defaults to false
when absent, and persists across draft reopening. Explicit `ตรวจแล้ว` or an
applied non-fallback AI result clears it; ordinary edits do not. Cancelled or
same-path selection does not add a review flag. Keyword suggestions clear on
source change, draft restoration and owner reset. No API field or database
migration is added. Limited direct-provider probes improved one final primary
caption but still returned wrong silent-language metadata. This metadata is
echoed in Mobile's DTO and does not control caption selection, routing or
entitlements. General quality, deployed API/quota and authenticated caption UI
remain unverified; the local Staging APK is installed and this patch is not
pushed/deployed.

### Caption writing style follow-up (2026-10-09, verification in progress)

The additive optional `writingStyle` request carries selected tone, length,
emoji and at most three trimmed examples of 500 UTF-16 code units each. Omitted
style keeps legacy behavior; invalid supplied data is rejected. Presets have
priority over untrusted examples, which guide writing form only. Current
clip/frame evidence and clip-language rules retain priority; no social-history
fetch, model training or additional provider call is introduced. Local fallback
keeps its existing label/behavior, and prompt compliance is not guaranteed.

Mobile's version-1 SharedPreferences profile is keyed by stable account UID,
with owner guards around asynchronous access. It retains selected settings and
up to three latest unique human edits on this device, not a cloud profile.
Remember-edits defaults on; off excludes examples from generation and learning.
Clear memory retains manual settings. Learning occurs only on caption Next to
platforms after an edited accepted non-fallback baseline for the same owner and
source, with review cleared; jump/save/cancel/unchanged AI/fallback do not learn.
Style/examples are transmitted with the explicit AI request.

After successful backend account DELETE, Shell clears the captured owner's
style profile before sign-out, even if auth has already disappeared. Pending
store work is invalidated; other accounts' keys remain. Cleanup failure still
signs out and reports incomplete local data cleanup. Deploy API before this
mobile feature; older servers ignore style. Automated checks and the local
`089dcb52` APK build pass. Staging API source `7d568458` is Live; the new APK
remains uninstalled to preserve the open form. Native, real paid AI/style-quality
and live HTTP verification remain pending, without schema, environment or
package changes. The audit follow-up records exact-source CI and deployment.

2026-11-22 (Mobile only): a remembered edit shows a notice with Undo, which
restores the earlier profile only while the profile is still the one it reported.
The style sheet lists the examples (customer text, never translated), deletes one
at a time and explains an empty or switched-off memory. Example deletion and Clear
all save the last saved profile with new examples, so staged choices still wait
for Save or Cancel. The switch text names the external AI provider. Storage
format, learning rules and the API are unchanged; the remaining steps are in
`docs/superpowers/plans/2026-11-22-caption-style-memory.md`.

Step 2 (Mobile only) changes the learning rules above. Leaving the caption step
forward by Next or the progress bar learns, in the single-clip form, the clip-set
composer and per-channel mode (the most edited channel only). An edit must change
at least four letters, ignoring numbers, hashtags, links, contacts, spacing and
punctuation. Every example, learned, pasted or loaded, loses links, emails, chat
ids, phone numbers and hashtags before it is stored or sent. A re-edit of the same
clip replaces its example. Sellers can also paste their own example.

Step 3 (API + Mobile) keeps the style with the account. `CaptionStyleMemory` is
one row per account (cascade from `User`) holding the remember switch and up to
30 slots, each slot one account set and caption language with its own tone,
length, emoji, up to three cleaned examples and their pins. Slot writes are
optimistic on `updatedAt`, and the one-time import of a phone's version 1 copy
applies only to an account without a row. Mobile reads and writes the account
copy, caches it on the phone for offline loads, and falls back to the phone copy
when the API answers 404. The uploader loads the slot of the post's account set
and caption language before generating, opening the style sheet or learning.

The clip-first route now reuses the configured transcription provider for
spoken-language detection. Local mode uses a mock Thai transcript; production
can use ElevenLabs/OpenAI by downloading the stored clip through signed storage
access. The route still does not sample real frames. The mobile app keeps
language and market selection automatic; provider-level R2/ElevenLabs clip testing is
still required. User text can remain as optional guidance after clip selection,
not as the main sold feature. Production can use a backend AI provider such as
Gemini with:

```env
CAPTION_PROVIDER="gemini"
GEMINI_CAPTION_MODEL="gemini-2.5-flash-lite"
GEMINI_CAPTION_SMART_MODEL="gemini-3.5-flash-lite"
GEMINI_CAPTION_FALLBACK_MODEL="gemini-3.1-flash-lite"
AI_CAPTION_SMART_ENABLED="false"
GEMINI_API_KEY="..."
```

Caption tiers (2026-11-08, current): the provider factory builds a Standard and
a Smart Gemini provider that share the backup model, and a tiered wrapper picks
one by `captionTier`. Each provider runs evidence → write → slim audit on one
model; a hedge timer per stage starts the backup in parallel, the first valid
result wins and the other is aborted. The route prices Standard at 1 and Smart
at 2 credits per channel whichever model answers (the backup gets the same
Smart media), keeps all inline media under 15,000,000 bytes (frames dropped
from the end), and uses separate Standard/Smart deadlines. Every paid plan
sends up to 10 frames; Smart large clips send a 480p 1-fps preview video.
Mobile prepares this media on the device when the caption step opens (also
when a clip split or a reopened clip set lands on it, since 2026-12-04) and
uploads only after the tap. The preview decodes only keyframes when they are
at most 1.2 s apart, or, since 2026-12-04, when the clip is long enough that
keyframes at most 10 s apart still give at least 20 pictures; other clips
decode every frame. Since 2026-12-12 (owner decisions: 3 minutes, widened to
5 the same day, widened to 10 on 2026-12-15) the AI looks at the first 10
minutes of a clip at most (`aiCaptionMaxSourceSeconds`,
`caption_media_limits.dart`): the sound file and the Smart preview stop there
(`-t 600`), the stills are spread over them, and a small clip over 10 minutes
is not sent whole. A split set made from a longer clip shows the AI the start
of every part instead (`caption_source_windows.dart`,
`uploader_caption_windows.dart`): 5 minutes (`aiCaptionWindowsMaxSeconds`,
kept at 5 when the whole-clip look grew to 10) are shared out evenly, at
most 30 s a part (ten parts 30 s each, thirty parts 10 s each), a
part shorter than its share shown whole. The sound is copied up to the last
window and cut with FFmpeg's concat list (`inpoint`/`outpoint`), or, when it
cannot be copied, read window by window (`-ss`/`-t` per input) and encoded;
the Smart preview decodes the same concat list and copies that sound, or
encodes it inside the preview (16 kHz mono, 64 kbps) when the sound file is
over the preview's copy budget for the windows' length; stills spread over
the joined windows. Part ranges and still times in the request are times on
that joined media, and a preparation records its windows (`windowsKey`) so
media for other parts is never sent. A set whose parts cannot be windowed
(more than 30 parts, or a clip length the app could not read) keeps the first
10 minutes and asks opening lines only for parts that start inside them. The
clip's own AAC sound is copied as it is when it stays small
(`caption_audio_copy.dart`): up to 12 MiB for the sound file (10 minutes at up
to about 167 kbps, 5 minutes at up to 335 kbps), and inside the preview up to
`captionPreviewAudioCopyBudget` of the look, which is 8 MiB for a look up to
about 343 s and shrinks with longer looks to 4,800,000 bytes (64 kbps) at
10 minutes, as 14,000 bytes a second are kept for the pictures. FFmpeg's AAC
encoder took 6-14 s per minute on slow phones; other sound is encoded as
before. The whole-clip Smart preview also stops writing at
`aiCaptionPreviewMaxBytes` (13,200,000 bytes, FFmpeg's `-fs`, which overshoots
by about 1.5%), under the 13,500,000 bytes the uploader allows a whole clip
beside its stills, so a very busy clip shows the AI a little less than 10
minutes instead of failing; the split-set preview has no such stop, as its
parts are placed on the joined media, which is why a set keeps its 5 minutes. The keyframe probe prints a CSV listing (FFmpegKit hands
each printed piece of output to Dart, so the JSON listing took 2-5 s) and may
take 8 s; it never writes its listing with `-o`, which FFmpegKit's FFprobe
kept for later reads. Clips above 1080p take their stills one at a time on two
decoder threads, after four 4K decodes at once ran a 2 GB phone out of
memory. The phone has 60 s (Standard) or 90 s (Smart) from the
tap to prepare and upload, and the same limit starts again when the request
is sent, so slow preparation is no longer taken out of the AI's time; either
limit ends with an uncharged "try again" (one limit of 30 s / 60 s from the
tap before 2026-11-28, one of 60 s / 90 s until 2026-12-04). Older notes
below about a single model without a secondary are superseded.

The configured primary caption model retries transient failures, then falls
back directly to the existing local template; no secondary Gemini model is
attempted.

Production SEO fields should be generated in the same AI call when possible:

- `seoKeywords`
- `searchTitle`
- `captionOptions`

This keeps SEO cost low because the app avoids a second AI request just for search keywords.

## Removed Legacy AI Clip Review Route

```mermaid
sequenceDiagram
  participant M as Mobile
  participant A as API

  M->>A: POST /clip-reviews
  A-->>M: 404 Not Found
```

The active route and mobile UI have been removed. It should not be marketed as
a separate "AI audio review" package feature. Useful output ideas such as
caption angles, hooks, hashtags, and SEO keywords should move into real-clip AI
captioning (AI auto editing is retired and is not a destination for them).

Known limitations:

- The route is not mounted.
- Subscription responses keep old audio/video review fields only as
  compatibility fields, and they should remain `false`.
- The old config and internal mock/provider files have been removed.
- It does not download uploaded media, run audio extraction, sample frames,
  persist AI review usage, create review-specific SEO suggestions, or call a
  review-specific multimodal provider.

Cleanup direction:

- Keep the standalone Clip Review UI removed.
- Keep `/clip-reviews` returning 404 unless a future approved plan reintroduces
  it under a clearer product name.
- Do not put AI audio review in Starter or Pro package copy.
- Reuse useful product ideas such as hooks, hashtags, and SEO fields inside
  real-clip captioning where they help.

## AI Auto Editing With ElevenLabs + Gemini Flow (retired; history only)

This flow was retired from the product on 2026-10-05, and its API routes answer
`410 AI_EDITING_RETIRED` since 2026-10-24. Its code on both sides was
deleted 2026-11-29; this section is history only.

```mermaid
sequenceDiagram
  participant M as Mobile
  participant A as API
  participant Sub as Subscription Store
  participant W as ElevenLabs Scribe v2
  participant G as Gemini 3.5 Flash-Lite
  participant F as Mobile FFmpeg

  M->>A: POST /ai-edits/transcribe or /ai-edits/prepare
  A->>Sub: Check Pro plan and editing minutes
  alt User is Pro with minutes
    A->>W: Transcribe audio with word + segment timestamps
    W-->>A: transcript + word timing + segment timing
    alt /ai-edits/transcribe
      A-->>M: transcript + quota
    else /ai-edits/prepare
      A->>G: Plan transcript and visual proxy with structured JSON (no explicit temperature)
      G-->>A: coherent target-length story window
      A-->>M: mobile render recipe + transcript + quota
      M->>F: Render adaptive lightweight preview from original clip
      F-->>M: reviewable MP4
      M-->>M: Stay on AI review and toggle supported edits off or back on
      M->>F: Automatically re-render preview from original clip after each toggle
      alt User chooses Post
        M->>F: Render full-source-dimension export
        F-->>M: publishable MP4
        M-->>M: Open Upload/Post with full-quality result
      else User chooses more editing
        M-->>M: Open manual editor with latest result
      end
    end
  else Basic or Starter
    A-->>M: 402 PRO_REQUIRED
  end
```

Mobile preflights the current subscription before creating an AI-edit upload.
Basic/Starter users receive the Pro message locally and no `POST /uploads`, R2
transfer, or metered prepare request is started. The API Pro check remains the
authoritative security boundary for stale or modified clients.

The core Pro flow is implemented. For current audio-driven capabilities, mobile
extracts mono 16 kHz/64 kbps AAC into balanced temporary M4A chunks no longer
than 30 seconds and uploads only those files with the narrow `ai-edit-audio`
purpose. Balanced chunking avoids a very short final request while keeping every
part within the speech provider's short audio context. Backend validates ownership of every
chunk, transcribes them sequentially, and shifts local timing back onto the
source timeline. If a segment or word would need to be clipped or dropped at a
chunk boundary, the complete merged timeline becomes untrusted and cannot
authorize planning or cuts. A trusted merged transcript is metered once, and
the backend cleans
all temporary audio even after a partial failure; the untouched original video
remains local for rendering. Legacy single `audioS3Key` and `videoS3Key`
requests remain supported, and legacy videos are not automatically deleted.
`POST /ai-edits/prepare` combines the AI editing UI
capability toggles, selected style/prompt, transcript, cut plan, overlay hints,
and quota into one mobile render recipe. The API pre-checks estimated duration,
then derives `analysisOutcomes` from the actual plan, subtitle, silence, and
repeated-speech results. A pure usage policy reserves the transcribed minutes
only when at least one requested outcome succeeded; unavailable-only results do
not consume minutes, while a completed safe silence analysis succeeds even with
no candidate. The reservation remains atomic and occurs immediately before the
successful response, so concurrent requests cannot exceed the monthly limit.
Explicit empty and colour-only API requests are rejected before provider work.
Color-only edits at original duration render locally for Pro users and do not
consume AI editing minutes. After the local Pro entitlement check, the official
mobile client selects
`localRenderOnly` only when colour adjustment is the sole enabled capability and
the original duration is retained. It builds a cut-free full-duration recipe and
renders the original source without audio extraction, upload,
`/ai-edits/prepare`, or quota mutation. Colour plus a shortened target or any
audio-dependent capability remains on the normal API route, while any unknown
enabled capability fails closed before side effects. Requests from legacy
clients that omit the capability field remain metered for backward
compatibility. Mobile setup owns the optional-capability selection state: every
supported switch starts off and only explicit user selections are sent as
enabled. A no-capability request is still meaningful for target-length-only
shortening. Review summaries and local processors must gate provider detections
by the matching selected capability so data returned for one analysis cannot
silently activate another edit. Mobile caches that successful recipe and maps its
subtitle segments and source-timeline cuts into a versioned local
`SubtitleProject`. Separately, `mapAiEditTimelineEvidence()` reads repaired
`transcript.boundarySegments` for sentence alignment and builds conservative
protected-speech ranges from valid raw segments, global words, and validated
segment words. It never substitutes raw provider segments for missing boundary
evidence. Mobile renders a lightweight preview and opens result review
first. Subtitle Studio opens only from the explicit review action:
it restores an exact source/setup draft from app-owned storage, previews edits
with a Flutter overlay, and supports cue editing plus whole-clip style changes
without rerendering. Confirmation sends the corrected source-timeline cues and
style to FFmpeg; cancelling leaves the draft available and does not start a
render. Thai word timestamps that degrade into character fragments are
rebuilt from reliable segment text with `Intl.Segmenter`; their timing remains
bounded by the provider segment. Subtitle fragments below 0.7 seconds are
joined only across a nearby gap. Mobile keeps unspaced Thai phrases intact and
auto-fits the live preview rather than cutting a word or showing an ellipsis.
Before prepare, the subtitle setup uses a paused `VideoPlayerController` to show
one real frame from the selected source. Scrubbing changes only local preview
state; it creates no JPEG, is not uploaded, and is not a cover choice. Subtitle
position is stored as normalized centre X/Y and can be changed by dragging in
both setup and Subtitle Studio. Legacy top/middle/bottom drafts map to
`(.5,.12)`, `(.5,.5)`, and `(.5,.88)` only when normalized coordinates are
absent.
Review checkboxes automatically
re-render from the original clip when supported edits are removed or restored,
without another metered prepare request. The last successful preview remains
available if a new render fails. The user can then continue either to
Upload/Post or the manual editor. Mobile handles FFmpeg
subtitle burn-in, supported visual adjustments, and final MP4 export. Mobile
names an output `_subtitled.mp4` only when actual subtitle content is present;
otherwise the neutral output suffix is `_edited.mp4`. Mobile
keeps the setup's pending source separate from the accepted active source. The
active source/duration, recipe, silence verification, subtitle project,
capabilities, selected repeat occurrences, and rendered result are committed
atomically only after a render succeeds. Review, Subtitle Studio, retry, and
export read only that accepted set, so a failed render for a new source leaves
the previous result coherent and available. A local colour retry repeats only
the phone-side render and follows the same source A/source B atomicity rule.
Output codec, FPS, file size, audio peak, and A/V sync still require fresh
device-matrix evidence and are not recorded as completed renderer guarantees.

Transcript gaps are silence candidates only. The Android/iOS client confirms
each candidate against the source waveform before rendering; failed or
ambiguous verification keeps the original audio. Mobile runs FFmpeg
`silencedetect`, intersects candidates with waveform silence, applies padding,
rejects source edges and protected speech, and forwards only verified ranges to
all local render paths. Successful verification, including an empty result, is
cached by source fingerprint and timing evidence; failed probes are not cached.
Retry runs only the waveform verifier and local renderer—never transcription,
upload, `/ai-edits/prepare`, or another quota reservation. Capabilities marked
`planned` or unverified `hinted` candidates are not shown as already applied.

Two independent build-time rollback flags provide a fail-safe. Disabling
verified silence removes its effective capability, verifier, and final cuts.
Disabling automatic repeat cuts preserves detected groups as read-only evidence
but empties selected occurrence IDs and blocks structured and legacy repeat cuts
at the renderer boundary. Neither rollback changes subtitle, target-length, or
colour behavior.
The official client reports source duration as `durationSeconds` for quota
preflight and media timeline recovery. Prepare uses the longer available
client/provider duration for planning, recipe duration, and quota reservation,
while preserving provider word/segment endpoints. This is correct for the
current first-party app but is not a tamper-resistant server measurement; a
server-side M4A/MP4 duration probe and API 600-second ceiling remain public
release gates. Mobile accepts sources up to 10 minutes and sends a
slider-selected shortened result from 5 seconds up to 3 minutes (or from 1
second for a source under 5 seconds) separately as `targetDurationSeconds`;
mobile omits it when the slider is at “keep original”. The first successful prepare stores its transcript in
the current mobile editing session. A duration-only change calls the non-metered
`POST /ai-edits/plan` with that cached transcript instead of uploading and
transcribing audio again. The planner rejects known prompt leakage and low-quality
provider segments, scores seller-oriented signals such as hook, benefit, proof,
offer, and CTA, then returns one continuous target-length story window as
complementary cut ranges.
For a result shorter than the transcript, mobile creates a whole-duration visual
proxy rather than a sparse frame set: 360 px H.264 at 1 fps plus mono 16 kHz AAC.
The proxy is purpose-limited to 50 MiB, user-owned in R2, downloaded once by the
API, uploaded to Gemini Files API, and paired with timestamped transcript
segments. `gemini-3.5-flash-lite` therefore sees the full clip timeline and
audio before choosing cuts. Both transcript and visual GenerateContent requests
require structured JSON and use provider-default sampling without
`generationConfig.temperature`. The API falls back to Gemini transcript planning
if visual download, upload, processing, or generation fails; if Gemini itself is
unavailable, deterministic PostDee rules produce the final plan. The original
source remains on device and is always used for preview/full-quality rendering.
Mobile retains one local proxy for the current source so duration-only replans skip FFmpeg proxy
extraction; replacing/removing the source or leaving the screen deletes it.
Gemini and R2 copies remain request-scoped. Gemini file upload, status polling,
and deletion use the official `@google/genai` server SDK instead of maintaining
a hand-written resumable upload contract. Visual and transcript planners apply
a soft penalty to Thai
continuation-fragment openings and may nudge a suggested window to a nearby
complete transcript boundary while preserving target length.
The recipe also omits those unreliable time ranges from user-facing subtitle
lines, including clearly unexpected mixed-script recognition noise, while
retaining their speech timing for conservative silence detection.
Mobile still applies a final target cap as a compatibility safety guard.
The target guard restores nearby context only within the AI story-plan cuts.
Validated silence and repeated-speech cleanup ranges stay immutable and are
unioned after story fitting, so a removed word can never return merely to fill
the slider target. This prevents incomplete transcript timing from turning a
slider request into a near-empty clip without sacrificing confirmed cleanup. A
separate transcript-boundary guard, independent of visible subtitle state,
detects when the leading target cut lands inside a repaired spoken cue, moves
the opening just before that cue with a small pre-roll, and balances the duration
at the trailing cut so the result stays near target without opening
mid-sentence. This alignment still runs when subtitles are off and sends no
visible subtitle segment to the renderer. Missing or rejected boundary evidence
keeps the planner story-window cut unchanged and produces a review warning;
mobile does not infer a replacement boundary from raw transcript segments.
Pre-roll is limited to the real subtitle-free gap, so adjacent cues cannot leak
a 0.15-second tail from the previous sentence. If the final visible cue ends in
a dangling Thai connector, mobile preserves the opening and all internal
AI/silence cuts, then moves only the trailing boundary to the earliest complete
phrase. The allowed semantic tail is 10% of target bounded to 1–3 seconds, and
the FFmpeg hard cap uses that same allowance. If no complete phrase fits, mobile
moves the tail before the dangling cue. The separate three-second hook feature
remains unchanged.
If transcription fails, the API returns the stable
`AI_TRANSCRIPTION_PROVIDER_FAILED` code with HTTP 502 before quota reservation;
provider internals are not exposed. Mobile translates that code into a Thai
retry message and leaves the setup available for another attempt.
The seller-facing production capability allowlist includes `subtitle`,
`silence`, `filler`, and `sfx`. The internal `color` renderer and `audio`
contract stay available for compatibility with older results, but both setup
cards are hidden and restored presets are forced off so no invisible edit can
run. SFX uses a dedicated AI planner over strict transcript boundaries. The
planner sees catalog metadata rather than audio assets and can return only an
allowlisted `soundId` plus a source-timeline anchor. Atomic server validation
produces the recipe `soundEffects` list and a separate SFX analysis outcome for
fair quota decisions. Unavailable analysis never falls back to a random sound.
Auto-reframe, zoom, audio cleanup, translation, price tags, CTA cards, and the
AI-page watermark remain `planned`.

A strict mobile catalog maps the ten PostDee procedural IDs to bundled 48 kHz
stereo WAV assets. Mobile fixes volume at 25%, converts source anchors through
the final merged cut timeline, drops anchors inside removed ranges, and includes
the resulting output placements in the render-cache signature. FFmpeg copies
the assets into its private workspace, delays and mixes them after the edited
source-audio timeline, applies a limiter, and encodes AAC. Preview, review
rerenders, and full export derive placements from the same accepted recipe.
Manual selection state and the Sound Effect Studio are not part of the product.
Physical Android/iPhone listening, level, and A/V-sync evidence remains a
release gate.
The AI header independently reads the authenticated monthly quota and replaces
that value with `prepare.quota` as soon as a metered recipe succeeds. Local
preview re-renders and manual quota refreshes do not call the metered endpoint.
Review renders are disposable adaptive previews: sources longer than 60 seconds
use a maximum 540 dimension, 20 fps, and 1 Mbps; shorter sources use a maximum
720 dimension, 24 fps, and 2 Mbps. FFmpeg writes processed-time progress to a
local file because Android completion/statistics callbacks are not reliable on
all devices. Mobile polls that file and treats its exact `progress=end` marker
as a lost-callback fallback, but accepts the result only after probing a real
video stream. The progress UI labels this final 99% probe as video verification
so the user can distinguish finalization from a stalled encoder. Entitlement
preflight stops waiting after 30 seconds. FFmpeg startup is considered stalled
only when there is no processed-time, terminal session, or exact `progress=end`
signal for 30 seconds in preview or 90 seconds in full export. It supports
cancellation and timeouts, and
caches identical successful renders for the current editing session. Entering
Upload/Post triggers a separate full-source-dimension render, so preview media
is never treated as the publishable export.
The renderer copies the selected bundled Thai-safe Bai Jamjuree, Prompt, or
Anuphan font into each subtitle render workspace and passes that directory plus
verified style values (font size, text/active-word/outline/shadow colours,
outline/shadow depth, fade/pop effect, and normalized centre X/Y) to libass.
Custom positions force ASS with `\\an5\\pos(x,y)` on every dialogue. A custom
position never silently retries through SRT, because that would lose the
seller-approved placement. Complete validated cue-word timing produces escaped
ASS active-word events; legacy placement without custom coordinates may still
use the static SRT compatibility path.
Subtitle files stay on the original source timeline and are burned before video
and audio keep ranges are compacted. A diagnostic SRT may therefore extend past
the shortened MP4 without indicating a timing bug; removed-range cues never
appear in the final output.
The API can prebuild one-, three-, and five-word subtitle variants from a single
validated transcript. Mobile keeps those variants in the current editing
session and selects the requested density locally. Presentation-only changes
(font, colours, outline, and normalized position) and density changes therefore
do not invoke the transcription provider or reserve another editing minute.
Server and mobile both fail closed unless timed words reconstruct the cue with
the same case and Unicode code points after only untimed separators are
removed. Media probes retry one unavailable native result, and rotated video
metadata is converted to display-oriented width/height before one-line fitting.
For silence cuts, video frames use the
selected keep timeline while audio keep ranges are reset and concatenated, so
both streams finish together after local preview re-renders.

Pace cleanup is an end-to-end recipe input. The backend first validates that
word timings cover the transcript text and timeline, then `silencePreset`
selects their minimum gap: `natural` = 1.0 s, `balanced` = 0.6 s, and
`compact` = 0.4 s. A complete reliable segment timeline is used only when safe
word evidence is unavailable. Leading and trailing gaps are excluded. Overlapping
ranges are merged before internal gaps are calculated. Provider Thai
character-level timings remain useful for gap detection, while subtitle text
falls back to segments instead of being split
into individual characters. Thai fallback segments that are long or contain
several words are rebuilt with estimated Thai word boundaries and capped at
two estimated words per cue.
all multi-token Thai recipe paths additionally enforce no more than five
semantic words and 20 graphemes per cue before mobile rendering, including
short-cue and tail merges. An indivisible single token may exceed the grapheme
ceiling to avoid cutting a brand name or URL in half; the server isolates it in
one cue and mobile measures real width before shrinking the preview/export
font. Provider fragments are expanded with Thai word segmentation and timing
is distributed across the original span without cutting through a word.
Mobile presents each cue on one subtitle line;
legacy two-line draft styles normalize to one line when loaded. The
transcription request carries no free-form PostDee spelling prompt because
real-clip validation showed provider context leaking
into transcript text. Optional segment-level log-probability, no-speech, and
compression signals are retained for highlight and rendered-subtitle quality
gating.
Whitespace-only provider tokens do not invalidate an otherwise complete timing
stream; malformed tokens containing transcript text still fail closed.
Missing or invalid silence preset values use `balanced`. Mobile exposes local
`AI เลือกให้` and `เลือกเอง` modes, but both send `speechReductionMode: auto`
instead of a fixed filler-word allowlist so they reuse the same AI analysis.
The API builds stable repeated-speech groups and occurrence IDs only from a
complete, trusted Thai word timeline. Adjacent repeated words/phrases can be
recommended for removal; distributed frequent words are reported but retained.
This timing-evidence path is separate from subtitle fallback: it reads provider
fragments in their original order and reconstructs a word only when exact NFC
text stays inside one reliable segment with internal gaps no greater than 0.15
seconds. The output range uses the first and last proven fragments; it never
sorts, estimates, crosses an unreliable segment, or bridges a timed audio event.
Punctuation remains a sentence barrier. Negation, emphasis marks, numbers/prices,
fragments that cannot be proven exact, sentence boundaries, and unsafe timing
fail closed and retain the original speech. Legacy `fillerWords`/`fillerRanges`
semantics remain available only for older clients.
AI mode starts from the API's `defaultCutRanges`; manual mode starts from an
explicit empty selection and ignores legacy-only filler cuts. Mobile stores
subsequent keep/remove choices by occurrence ID. It fits and aligns the AI
story-plan cuts first, sanitizes the matching source-timeline subtitle words,
and then unions protected silence/repetition cleanup ranges. A cleanup range is
never resized to restore target length, and a range that cannot be removed from
an enabled subtitle safely is not cut from audio/video either. The review shows
detected groups and selected occurrences without promising the exact final
duration savings.

The opening 3-second hook has no highlight selector or timeline renderer yet.
`ENABLE_EXPERIMENTAL_AI_HOOK` defaults to `false`, so production mobile locks it
as `เร็ว ๆ นี้` and clamps the effective request to false. Internal QA may expose
the setup control, but the API still returns `planned` and no hook render hint.

Beat-sync setup is currently a safe contract/UI foundation. Mobile can keep the
original audio or pick an owned MP3/M4A/WAV file, requires the user to confirm
usage rights, and sends `recipe.music` preferences for source, beat intensity,
volume, and voice ducking. Local absolute paths stay on the device. Clients send
only an opaque catalog `trackId`; the current backend validates and passes the
reference through. A future catalog resolver must verify storage ownership and
licensing instead of trusting a client-supplied storage key. Beat analysis, catalog licensing,
audio mixing, and ducking are still planned processors and must not be reported
as applied until the renderer implements them. The compile-time
`ENABLE_EXPERIMENTAL_BEAT_SYNC` flag defaults to `false`, so production clamps
the capability off and shows `เร็ว ๆ นี้`. Setting it to `true` is limited to
internal QA of the setup UI and does not change the API contract or renderer.
Advanced capability controls use local accordion state with at most one section
open and no default expansion; this is presentation state only and is never sent
to the backend recipe.

## Analytics compatibility flow (retired 2026-11-01)

Mobile no longer opens or requests a social post analytics dashboard. Older
clients retain an authenticated endpoint with an explicit retirement response:

```mermaid
sequenceDiagram
  participant M as Older Mobile
  participant A as API

  M->>A: GET /analytics/summary
  A->>A: Authenticate
  A-->>M: 410 ANALYTICS_RETIRED
```

No plan lookup or metric aggregation runs on this route. `ANALYTICS_STORE`
and existing `PlatformPublish` metric columns remain for historical account
cleanup and publishing compatibility. Firebase app telemetry is separate from
the retired customer statistics feature.

## Auth Flow

Local development:

- `AUTH_PROVIDER=mock`
- User is read from development headers.
- If no header is sent, `MOCK_USER_ID` is used.
- Use `x-postdee-phone-verified: true` to simulate phone verification for Basic free welcome credit testing (without a phone number in the token, the grant is keyed to the account).
- Request-body subscription plan overrides and mock billing activation are
  development-only shortcuts and are rejected when `NODE_ENV=production`.
- `AUTH_PROVIDER=mock` and `BILLING_PROVIDER=mock` are rejected at startup in
  production so local shortcuts cannot be deployed accidentally.
  `BILLING_PROVIDER=store` is rejected too, because no direct App Store /
  Google Play verifier is wired into the server.

Firebase path:

- `AUTH_PROVIDER=firebase`
- Mobile signs in with Google/Firebase.
- Home lets Basic users send an SMS OTP and link/verify a phone number through Firebase Phone Auth before the Basic free welcome credits are unlocked.
- Mobile binds `Authorization: Bearer <Firebase ID token>` to the live Firebase
  UID observed in the same refresh. Upload separately checks the captured draft
  owner/session generation before and after remote boundaries; an account switch
  fails closed and stops the remaining upload/create-post flow.
- Backend verifies Firebase token issuer, audience, expiry, subject, and signature.
- Backend reads `phone_number` from the verified Firebase ID token and treats that as phone verification.
- App Check (since 2026-11-25, `APP_CHECK_MODE` off by default): the app adds
  `X-Firebase-AppCheck` (Play Integrity on Android Release, DeviceCheck on iOS
  Release, the debug provider on Staging builds) when the SDK returns a token
  within about 3 s. `authMiddleware` runs sign-in, then App Check, then the
  per-account rate limit and activity tracking; account deletion and public
  routes skip App Check. `monitor` only records results; `enforce` refuses
  missing or invalid tokens with `403 APP_NOT_VERIFIED` but lets requests
  through when Google's verifier is unreachable.

## Security Notes

- Never store social access tokens as plain text.
- Scope every user-owned query by `userId`.
- Require authentication before issuing signed upload URLs or returning template
  and queue data.
- Verify Firebase ID tokens before trusting user identity.
- Require phone verification before granting the Basic free welcome credits, and
  keep only a keyed one-way code of the phone number (`FreeWelcomeGrant`).
- Verify RevenueCat webhook authorization before changing subscription state.
- Verify Google Play notification bearer authorization before changing subscription state.
- Keep legacy store receipt and notification verification enabled only for the legacy direct-store path.
- Use signed R2/S3 URLs or a controlled upload endpoint.
- Only allow post creation from upload keys owned by the authenticated user.
- Do not allow a scheduled job to publish another user's post.
- Keep cancel/reschedule actions synchronized with the backing publish queue so
  stale jobs cannot publish at the old time. Create intentionally commits a
  durable post before enqueue and repairs it on a same-key replay. Reschedule and
  publish-now use persisted compare-and-set transitions plus conditional rollback
  when queue replacement fails.
- Owner/post maps remain process-local optimizations; the implementation
  delivered to Staging adds
  PostgreSQL admission tickets and an exclusive cleanup claim spanning upgraded
  API/worker lifetimes. Before treating deletion as production-safe or enabling
  multi-instance/separate-worker publishing, complete migration/all-process
  rollout and actual Redis/provider/Firebase, legacy upload/OAuth and device
  cleanup acceptance. Crashes and uncertain outcomes require reconciliation,
  never TTL expiry.
- Keep secret keys in environment variables, not source files.

## Testing Strategy

Backend checks:

```powershell
cd apps/api
npm.cmd run test
npm.cmd run build
$env:DATABASE_URL='postgresql://postdee:postdee_password@localhost:5432/postdee?schema=public'; npx.cmd prisma validate --schema prisma\schema.prisma
```

Mobile checks:

```powershell
cd apps/mobile
..\..\.tools\flutter\bin\flutter.bat analyze
..\..\.tools\flutter\bin\flutter.bat test
```

## Current Limits

- Social platform publishing defaults to mock. The PostPeer path is wired, but
  production must use per-user social connections and a real provider-level
  publish test before user publishing is enabled. One controlled Staging
  YouTube Shorts Private immediate E2E passed on 2026-08-10; the other
  platforms, scheduling/recovery paths, and Production remain unverified. A new
  identity is ensured in the local `User` store before its provider profile is
  saved, and the required PostPeer profile name is stable and pseudonymous.
  Phase 2 explicit settings/target/outcome persistence exists. The new TikTok
  Direct flow adds current capabilities, consent and account revision checks and
  is delivered to Staging API/Android. Provider audit/publication verification,
  iOS and other-environment rollout remain pending. Provider-draft, YouTube
  compliance/visibility, immutable-target, migration/backlog, and redaction E2E
  remain required. Shared
  `POSTPEER_*_ACCOUNT_ID` values are rejected in production. The internal
  `FACEBOOK_REELS` key requests Facebook Page Reels only through
  `platform: 'facebook'` with `platformSpecificData.contentType: 'reel'`; missing
  video fails before submission and there is no Page feed fallback. Existing
  `PUBLISH|PAGE_DRAFT`, explicit optional `isAiGenerated`, immutable target
  snapshots and unknown-outcome safeguards are preserved. Real-account E2E is
  still pending; deployment also changes existing queued/scheduled Facebook
  jobs to this route without new client fields, environment variables or migrations.
- `render.yaml` currently selects `SOCIAL_PUBLISHER=postpeer` while broader
  connected-account E2E and Production verification remain pending. Repository
  configuration cannot prove the live Render value or provider health; resolve this fail-closed policy
  mismatch before launch. The publishing-readiness change does not modify the
  Production Blueprint.
- New PostPeer profile names carry a versioned 128-bit HMAC suffix. Legacy
  40-bit profile recovery is disabled by default and can target only one
  operator-approved Firebase user/profile pair through a full HMAC fingerprint
  plus exact provider profile id. Profile pagination, uniqueness, name, and id
  must all validate before the recovered mapping is persisted. The
  `PostPeerProfile.profileId` database unique constraint is the final atomic
  ownership boundary. The first mapping remains authoritative during same-user
  races, while cross-user claims fail without returning ownership details.
- The publish worker atomically claims only `QUEUED` posts, then checks the
  durable account-deletion barrier before calling PostPeer or the
  mock publisher. Jobs for posts already `PUBLISHING`, `PUBLISHED`,
  `PARTIAL_PUBLISHED`, or `FAILED` are skipped to avoid duplicate provider
  calls. Scheduled jobs whose `runAt` no longer matches the post's current
  `scheduledAt` are skipped after reschedules, and optional R2/S3 cleanup
  failures are reported in the worker result without changing a successful post
  to `FAILED`.
- The implementation delivered to Staging additionally holds a durable operation
  ticket throughout
  worker execution and retains unknown outcomes for reconciliation. Production
  deletion and multi-instance/separate-worker publishing remain blocked on
  migration/all-process rollout and actual Redis/provider/Firebase and legacy
  upload/OAuth acceptance described above.
- Direct social OAuth/token storage is not implemented because the MVP
  production path uses PostPeer first. The native Android Custom Tab bridge is
  presentation-only and does not fall back to an embedded WebView:
  PostPeer/provider infrastructure remains the owner of the OAuth flow and
  Mobile neither sees passwords nor stores provider tokens.
- Per-platform disconnect is provider-first and user-scoped: PostPeer must
  confirm the saved integration is gone before the local connection row is
  removed. Missing integrations are idempotent; provider failures keep local
  state so later refreshes cannot silently recreate a supposedly disconnected
  account.
- Real Gemini calls require credentials and provider testing.
- Real-clip AI captioning can use the transcription provider for audio
  language detection, but still needs real R2/ElevenLabs clip testing, visual-frame
  inputs, production migration verification for the Prisma usage ledger, and
  provider-level testing.
- Legacy AI Clip Review internals have been removed; only false compatibility
  fields remain for older clients.
- AI auto editing is retired. Its retained prepare recipes and local
  review/render states are compatibility code, not a launch requirement.
- Real R2 upload requires Cloudflare credentials and integration testing.
- Redis/BullMQ scheduling needs infrastructure testing.
- The publish-draft/replay path still needs physical Android/iPhone storage,
  restart, account-switch, backup, lost-response, truthful-status, schedule, and
  cleanup testing plus controlled Staging E2E. TikTok inbox/Facebook Page draft
  and target-change paths are not yet provider-verified. Remote upload orphan
  cleanup must be verified against R2.
- The in-app Privacy Policy and Terms are working drafts. Final reviewed/hosted
  text and matching Android Data Safety, iOS App Privacy, and OS-backup
  disclosures remain release gates.
- Firebase Android Debug Staging Google auth passes end to end; Phone Auth,
  Production/iOS capability setup, and physical-device testing remain.
- RevenueCat Test Store products/entitlements/current offering and authenticated
  webhook transport are configured; purchase and true Restore/resync E2E pass on
  the Android Emulator with a Firebase UID after the Render Staging key was set.
  RevenueCat also has the Play Store app/products/entitlements/default offering
  and production Android public SDK key, and a signed AAB is ready. Play Console
  app/subscriptions, internal testing, Google service credentials, real Google
  Play purchase, lifecycle tests, and physical Android verification remain. Play
  Console requires a physical Android device for account verification and does
  not accept an Emulator. The legacy direct store verifier scaffold was removed on 2026-12-16.
- Social post analytics is retired; real platform metric fetchers are not launch work.

## Recommended Next Steps

1. Verify Play Console access with a physical Android device, then create the
   Play app/subscriptions, service credentials, and internal-testing track.
2. Upload the signed AAB and test RevenueCat purchase and restore through Google
   Play internal testing.
3. Complete the matching App Store product and platform-key setup.
4. Test RevenueCat renewal/cancel/refund webhook delivery from sandbox events.
5. Keep the legacy store notification scaffold covered, but do not make it the
   preferred production billing path.
6. Expand RevenueCat notification event coverage from sandbox evidence.
7. Verify deployed caption usage persistence and migration state in each target
   environment before selling paid AI caption quotas. `render.yaml` already
   sets `CAPTION_USAGE_STORE=prisma` and runs `prisma:migrate:deploy`; repository
   configuration alone does not confirm a target database's migration or ledger state.
8. Retired, not a next step: ~~Harden Pro ElevenLabs + Gemini job/session persistence, top-up, retry/recovery, and real-device review/export states.~~
9. Test Firebase Google Sign-In and Phone Auth on real Android/iOS devices.
10. Test the video picker, landscape posting (black-bar copy for Facebook and
    YouTube Shorts) and 4K/60 FPS/HDR preparation on real devices.
11. Connect disposable per-user PostPeer accounts and run the full controlled
    upload → publish → polled result → `GET /posts.platformResults` E2E for each
    advertised capability before enabling social publishing.
