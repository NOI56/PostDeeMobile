# Reminder channels ("notification publishing") for Instagram and Facebook

> Update 2026-12-18: reminder channels no longer live on `INSTAGRAM_REELS` and `FACEBOOK_REELS`. Each kind is its own platform (`INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`), so an account set holds one of each kind beside its automatic accounts. See `2026-12-17-ig-fb-kinds-per-account-set.md`; where the two plans differ, that one wins.

Status: planned 2026-12-16, not built. Owner request after trying a competitor's
"notify me" publishing: "ทำระบบ IG กับเฟซ". Shopee Video, Lemon8, Lazada Video and
LINE VOOM come later; keep adding another app cheap.

## Why

Meta's APIs cannot post to an Instagram personal account, a Facebook personal
profile or a Facebook group, so no posting provider can. A reminder channel needs
no sign-in: at the scheduled time PostDee sends a push, the member taps it, PostDee
hands the clip to the Instagram or Facebook app with the caption on the clipboard,
and the member finishes the post there and marks it "posted". It also rescues
members whose Instagram or Threads connect fails (2026-12-16: Instagram blocks
first-time web sign-in on phones and its app grabs the connect page).

## Owner decisions (2026-12-16)

- Plans: every plan, the free plan included (today's Basic plan lock on Instagram
  and Facebook must not apply to reminder rows).
- Quota: Pro and Business do not count reminder posts toward the monthly post
  quota; Basic and Starter count them like any post. Store the decision on the post
  at creation (`Post.unitFree`), so a plan change never rewrites past months.
- No refund when the member never confirms (`NOT_POSTED` or expiry). A reminder
  that PostDee itself could not deliver (owner inactive, channel removed, set
  locked) is refunded under the "failed post = credit back" rule.

## Customer flow

1. Connect channels. Instagram asks for the account type: professional (automatic
   connect, unchanged), personal (reminder), or through Facebook (automatic).
   Facebook: Page (automatic), personal profile or group (reminder). A reminder
   channel only needs a name. Mockups: `artifacts/connect-type-picker-2026-12-16`,
   prototype `apps/mobile/test/connect_type_picker_preview_test.dart`.
2. Create post as today; reminder channels have no platform settings sheet.
3. At the due time the server pushes "time to post to Instagram". The tap opens a
   PostDee screen with one button per reminder channel: "copy caption and open
   Instagram" shares the clip into the app (fallback: save to gallery, copy
   caption, open the app).
4. The member taps "posted" or "didn't post". Nothing says published before that.
5. The website cannot hand files to phone apps: it says to finish on the phone.

## Design (from the 2026-12-16 code survey of main facf1bb1)

### Connections
- No new `Platform` values. A reminder Instagram is an `INSTAGRAM_REELS`
  `SocialConnection` with `provider = 'REMINDER'`, `postPeerAccountId =
  'reminder:<uuid>'`, `externalAccountId = null`, `displayName` = the member's
  name, new nullable `accountKind` (`PERSONAL | PROFILE | GROUP`). Same pattern as
  direct TikTok (`isTikTokDirectAccountId`); add `isReminderAccountId()`.
- Trade-off: one set holds one Instagram (automatic or reminder), same for
  Facebook. A second account set is the workaround.
- Fix the provider mappings that turn unknown providers into POSTPEER:
  `prismaSocialConnectionRepository.ts` (~347), `socialConnectionStore.ts` (~586),
  `isSocialConnectionProvider`, the `SocialConnectionProvider` type, and
  `createSocialProviderRules.isActive` (else rows read "reconnect required").
- Old builds: new `X-PostDee-Platforms` token `REMINDER` read by
  `readClientListsReminders` (beside `readClientListsThreads` in
  `socialPlatformListing.ts`). Without it, reminder rows list as not connected and
  `POST /posts` to one answers 409 `REMINDER_CHANNEL_APP_UPDATE_REQUIRED`. With it,
  statuses gain `deliveryMode: 'REMINDER'`, `accountKind`, and the payload gains
  `reminderChannelsEnabled`.
- Routes in `socialConnections/reminderConnectionRoutes.ts`:
  `POST /social-connections/:platform/reminder` `{displayName, accountKind,
  setNumber}` (Instagram, Facebook only; set lock checks; 409
  `SOCIAL_SLOT_OCCUPIED` when the slot holds a non-reminder account), `PATCH` to
  rename, and a REMINDER branch in `DELETE /social-connections/:platform`.

### Posting
- A post whose targets are all reminder accounts gets `publishProvider =
  'REMINDER'`, rows `deliveryProvider = 'REMINDER'`. Mixed targets answer 409
  `REMINDER_CHANNEL_SEPARATE_POST`; the app sends reminder channels as their own
  post in the same `sendGroupId` (one row in the post list, shared upload).
- Patches: `prismaPostRepository.ts` mapPost/create (~262/293/346) and
  `PostPublishProvider` (`postStore.ts` ~94, memory store checks ~648/714/773);
  `finalizeProviderPublish` (~1113) `IN ('POSTPROXY','REMINDER')`;
  `listOverdueOutbox` (`prismaPlatformPublishRepository.ts` ~279) must exclude
  REMINDER rows with an explicit `OR` (Prisma `not` drops NULLs);
  `ProviderDeliveryProvider` (`platformPublishStore.ts` ~113). Check the bullmq
  worker's `claimForPublish` too.
- Runner `modules/reminders/reminderPublishing.ts`, modelled on
  `tikTok/tikTokPublishing.ts`, wired next to `tikTokRun` in `app.ts`: at due
  time check owner active, plan, set lock and that the bound connection still
  exists (else FAILED + refundable); then one compare-and-set sets
  `memberNotifiedAt`, `providerNextAttemptAt` = now + 7 days, post QUEUED ->
  PUBLISHING, and only then push once. Expiry -> FAILED, `memberResult 'EXPIRED'`,
  not refundable. Settle once every row is final, with no result push.
- Push: `notifications/reminderNotifier.ts`, seven languages, no provider names,
  data `{type: 'post_reminder', postId, userId, platforms}`, Android high priority.
  Staging pins `PUSH_SENDER=mock`: a real push test needs the owner's OK.
- Member answer, `modules/reminders/reminderRoutes.ts`:
  `GET /posts/:id/reminders` (per channel: effective caption, fresh signed video
  URL, name, kind, target app, state) and `POST /posts/:id/reminders/:platform/result`
  `{result: 'POSTED' | 'NOT_POSTED'}` (owner-scoped compare-and-set; POSTED ->
  PUBLISHED, `publishedAt` now; NOT_POSTED -> FAILED, not refundable; 409
  `REMINDER_NOT_DUE`, `REMINDER_ALREADY_FINISHED`; same answer twice = 200).
- No new status enum values. Old builds see QUEUED, then PUBLISHING ("sending")
  while waiting, then PUBLISHED only after the member's mark. New builds read
  additive `platformResults[].memberAction` (`WAITING | DUE | POSTED | NOT_POSTED |
  EXPIRED`), `memberNotifiedAt`, `memberConfirmedAt` (`toPublicPlatformResult`).
- `DeviceToken.capabilities String[]` via `POST /devices` so phones without the
  capability get an "update PostDee" push body.
- Quota: `Post.unitFree` set at creation from the plan (Pro, Business); skip it in
  `countMonthlyUnits` and the memory store. Reminder rows are exempt from
  `platformDailyPostLimits.ts`.

### Media
- The retention sweep only deletes finished posts' files 7 days after finishing,
  so a waiting reminder keeps its file (worst case about 7 + 7 days after due).
- The app downloads the clip from the signed URL into a kept-work folder
  (`createKeptWorkDirectory(folder: 'reminder_clips', staleAfter: 8 days)`) and
  removes it after a result. Keeping the local file is a later optimisation.

### Mobile
- Parse `deliveryMode`, `accountKind`, `reminderChannelsEnabled`
  (`api_social.dart`); add `REMINDER` to `postDeeListedPlatforms`
  (`api_posts.dart`); API calls in a new part `api_client/api_reminders.dart`.
- Connect: `features/platforms/connect_account_type_sheet.dart` from the
  prototype, `reminder_channel_name_sheet.dart`. `connections_screen.dart` is at
  2966/3000 lines: move a block out first. Web: `connections_web_layout.dart`.
- Composer: part file `uploader_reminder_channels.dart` hides Instagram/Facebook
  settings for reminder rows and forces the separate-post split; web
  `web_platform_settings_sheet.dart`.
- Push routing: `push_notification.dart` (`postReminderPushType`),
  `firebase_push_messaging_gateway.dart` (~491, before the generic postId branch),
  `notifications_screen.dart`; `postdee_shell.dart` is at 2973/3000 lines: move
  the push wiring (~280-330) to `shell_push_wiring.dart` first.
- Status: `post_status.dart` branches for "waiting for you" and "you posted";
  `PostPlatformResult.fromJson` gains `memberAction`.
- New `features/reminders/`: `reminder_finish_screen.dart`,
  `reminder_post_card.dart` (one line in `post_detail_screen.dart`),
  `reminder_home_card.dart` (backstop when notifications are off),
  `reminder_clip_downloader.dart`, `reminder_share_channel.dart` (web: finish on
  phone). Copy in `core/localization/postdee_copy_reminders.dart` plus ja/es/pt
  (Japanese catalog is near its ceiling).
- Android: `ReminderShare.kt` registered in `MainActivity.kt`: `canShareTo`,
  `shareVideo` (`ACTION_SEND video/*`, `setPackage`, FileProvider URI, read grant),
  `saveToGallery` (MediaStore, API 29+), `openApp`. Manifest: FileProvider
  `${applicationId}.reminder_share` + `res/xml/reminder_share_paths.xml`;
  `<queries>` for `com.instagram.android`, `com.facebook.katana`,
  `com.facebook.lite`. Caption via Flutter `Clipboard`. iOS later.

### Flags and env
- `REMINDER_CHANNELS` (off by default; gates creating reminder connections and
  posts; posts already created still fire). Add to `env.ts`, `.env.example`,
  `docs/RENDER_ENVIRONMENT_KEYS.md`, `render.yaml` / `render.staging.yaml` pinned
  off, and their config tests.

## Delivery steps

1. Account-type picker (app only): ship the picker with the personal row leading to
   the existing professional-account steps; the reminder choice is added when the
   system is ready (no entry point for something that does not work yet).
2. API connect side (schema + additive migration, provider mappings, routes,
   listing, readiness, flag).
3. API delivery side (post routing, runner, notifier, member routes, devices,
   quota).
4. Android native share + mobile data/routing, then mobile UI and copy.
5. Docs and legal (API.md, ARCHITECTURE/ROADMAP/README + history files, AGENTS.md
   goals, PRIVACY_POLICY and TERMS_OF_SERVICE th + en, PLAY_STORE_LISTING).

Deploy: Staging API with the flag off -> owner OK to switch Staging on (and real
push) -> Staging APK on a phone (sharing to a real account is the owner's own
action) -> Production API with the flag off -> Play build -> owner OK to switch
Production on. Server always before app. Turn the flag off before any rollback.

## Open risks

- Share intents unverified on real phones: Instagram's own Feed/Reels/Story
  chooser after `ACTION_SEND`; Facebook composer and groups; Facebook Lite.
- FileProvider path mapping and `androidx.core` presence unverified.
- Several phones: every token gets the push; compare-and-set keeps one answer.
- Notifications blocked: Home and post-detail cards are the backstop; ask for
  permission when a reminder channel is connected.
