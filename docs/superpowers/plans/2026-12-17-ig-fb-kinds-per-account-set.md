# Plan: several Instagram and Facebook kinds in one account set (2026-12-17)

Owner request 2026-12-17: in every account set, Instagram may hold one professional
account (automatic) AND one personal account (reminder); Facebook one Page (automatic),
one personal profile (reminder) and one group (reminder). One of each kind per set; an
added kind cannot be added again; every set the same. TikTok, YouTube Shorts, Threads
stay one per set. Read-only design by an Opus Plan agent on main 7ce21e1a
(worktree E:/PostDeeWork/reminder-app). Line numbers refer to that commit.

## Decision: design B, new Platform values

Add `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP` to `enum Platform`.
`INSTAGRAM_REELS` = automatic professional only (own sign-in or "through Facebook");
`FACEBOOK_REELS` = automatic Page only.

Why: `SocialConnection @@unique([userId, platform, setNumber])` (schema.prisma:859)
then enforces "one of each kind per set" unchanged; `PlatformPublish
@@unique([postId, platform])` (682), `selectedPlatforms`, `refundedPlatforms`, post
JSON maps, `MonthlyPostUnitReturn.platform`, presets, drafts, composer selection,
per-channel captions/schedules and quotas all stay keyed by platform. FB profile +
group = one reminder post with two rows. Cost is breadth (per-platform tables,
~20 exhaustive Dart switches, 32 `== instagramReels/facebookReels` checks), mostly
found by the compilers. Design A (slot column in the key) was rejected: ~15 set
lookups need a slot filter, old app parsers keep one entry per platform
(api_social.dart:211, 469-476; readiness throws on duplicates,
postdee_api_client.dart:984-1001), FB profile+group collides with the PlatformPublish
key and platform-keyed JSON (platformTargets.ts:91-97), and the 11,223-line uploader
would need a new channel-key type. Estimate A 15-20 engineer-days vs B 8-11.

Assumption kept: one send may tick several kinds of one platform; each kind = one
channel for credits and "x channels" (units = platforms.length, postUsage.ts:27-28).
Automatic + reminder kinds go as separate posts in one send group (splitForReminder).
Clip sets still cannot mix automatic and reminder (`_reminderMixBlocked`,
uploader_reminder_channels.dart:61-62).

## Data model and migrations

- Append the three values after THREADS (schema.prisma:10-19), update comments 838-846.
  Keep `accountKind`, written from the platform, read only as fallback. No new index.
- Enum rules (add to `.agents/skills/postdee-api-schema-change/SKILL.md`): only
  `ALTER TYPE "Platform" ADD VALUE IF NOT EXISTS` (as 20261201110000_threads_platform);
  never rename/remove; a new value cannot be used in the transaction that added it,
  so the backfill is a second migration folder; idempotent, WHERE-limited (no-op on
  Production, which has no REMINDER rows); check only on a disposable database.
- Migration 1 `20261218100000_reminder_platform_values`: three ADD VALUE lines.
- Migration 2 `20261218100100_reminder_platform_backfill`:
  - Reminder posts (`Post.publishProvider = 'REMINDER'`): INSTAGRAM_REELS ->
    INSTAGRAM_PERSONAL; FACEBOOK_REELS -> FACEBOOK_GROUP when the bound connection
    (platformTargets->'FACEBOOK_REELS'->>'accountId' = SocialConnection.postPeerAccountId)
    has accountKind GROUP, else FACEBOOK_PROFILE. Rewrite together: selectedPlatforms,
    refundedPlatforms (array_replace ::"Platform"), keys of platformTargets and
    platformVideoS3Keys, platformSettings key (value reduced to {caption}),
    PlatformPublish.platform where deliveryProvider = 'REMINDER',
    MonthlyPostUnitReturn.platform by postId.
  - Connections with provider REMINDER: same mapping.
  - Leave ChannelPreset JSON and device drafts (a stale preset entry reads
    "account unavailable", channel_presets.dart:316-317).
  - Prepare a reverse SQL script (not a migration) for rollback; describe it in
    API-history.

## API contract (API.md "Reminder channels" 4087-4244, errors 973-981, 1037)

- Header: the app names the reminder platforms it shows in `X-PostDee-Platforms`
  (e.g. `THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP`). Reminder
  platforms are listed (connections, refresh, connect-return, transfer, account sets,
  readiness) only when named, after the originals and Threads. The old `REMINDER`
  token is retired (an app sending only it counts as not knowing reminders).
  `reminderChannelsEnabled` when at least one is named.
- Status entries for reminder platforms: deliveryMode REMINDER, accountKind, never
  planLocked, never reconnectRequired.
- POST /social-connections/:platform/reminder: :platform must be a reminder platform;
  body {displayName, setNumber?, accountKind?} (accountKind must match, else 400
  REMINDER_CHANNEL_KIND_INVALID); kind already in the set -> 409 SOCIAL_SLOT_OCCUPIED
  (was rename); INSTAGRAM_REELS/FACEBOOK_REELS or platform not named in the header ->
  409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED; other platforms 400
  REMINDER_CHANNEL_PLATFORM_UNSUPPORTED. PATCH = rename only.
- Connect, refresh, transfer, Facebook-Page routes refuse reminder platforms (400).
  DELETE works; deleting INSTAGRAM_REELS no longer touches the personal channel.
- POST /posts: reminder post exactly when every platform is a reminder platform;
  mixed 409 REMINDER_CHANNEL_SEPARATE_POST; not named 409 ..._APP_UPDATE_REQUIRED;
  switch off 409 REMINDER_CHANNELS_DISABLED; settings {} or {caption}; caption limits
  IG 2200, FB 63206; drop the Page-draft step (reminderPostRouting.ts:129-133).
- /posts/:id/reminders/:platform/result: new values only. GET /posts not filtered.
- Push: platforms carry new values; labels de-duplicated ("Facebook" once); device
  capability `reminder_platforms` (devices with only `reminders` get "update" text).
- Presets accept the three with settings {}. AI captions API unchanged (app maps to
  brand). No new error codes or env vars.

## API files

- reminders/: reminderChannels.ts:43-63 (ReminderPlatform = new values,
  reminderKindByPlatform, reminderBrandPlatform, AutomaticPlatform/isAutomaticPlatform,
  capability, retire reminderClientToken); reminderPostRouting.ts:102-135;
  reminderRoutes.ts:160-168; reminderPublishing.ts unchanged.
- socialConnections/: socialPlatformListing.ts:31-56 (readClientReminderPlatforms);
  socialConnectionStore.ts:17-30, 654-686, 819-831 (create mode: occupied);
  prismaSocialConnectionRepository.ts 591-607, 339-367, 719, 889;
  reminderConnectionRoutes.ts:151-274; socialAccountTargets.ts:115-130 (keep 96, 143
  guards); socialConnectionRoutes.ts 797-809, 505-509, 557-561;
  publishingReadinessRoutes.ts 50-56, 242-260; memberPostingProvider.ts:37-38;
  postProxyConnectionFlow.ts:72, postPeerConnectClient.ts:35, 58 (AutomaticPlatform).
- posts/: postStore.ts:26-34; platformSettings.ts 58-76, 124-157, ~363, ~460;
  platformCaptionValidation.ts:44-56 (by brand); platformDailyPostLimits.ts 12-18,
  51-57 (exempt).
- Other tables: postProxy/postProxyPostMapping.ts:22, postProxyPublishing.ts:110,
  postStats/postStatsMetrics.ts:33, notifications/publishNotifier.ts:42,
  socialConnectionDisconnectedNotifier.ts:22, socialConnectionMovedNotifier.ts:13,
  reminderNotifier.ts 12-15, 35-38, 96, channelPresets/channelPresetStore.ts:11-19,
  channelPresetValidation.ts ~96-108, 232; captions/captionService.ts:202 unchanged.
- Admin labels: adminDataSource.ts:10, adminDirectory.ts:17, 152, adminRoutes.ts:159,
  supportTeamNotifier.ts:219, admin/web/admin.js:4, 13, 225, admin-directory.js:20-21,
  admin-history.js:20, admin-growth.js:24 ("IG ส่วนตัว (แจ้งเตือน)"); keep
  adminHealth.ts:26, capacityAlerts.ts:11, serviceIncident.ts:7 automatic only;
  docs/ADMIN_CONSOLE.md.

## App files

- social_platform.dart:7-78: instagramPersonal, facebookProfile, facebookGroup after
  their brand (enum order = display order; `.index` only sorts,
  platform_schedule_plan.dart:210); brand colour; English label fallback.
- New social_platform_kinds.dart: isReminder, brand, kindsOf, reminderKind,
  7-language localizedLabel (reuse reminderKindLabel), composerChannelOrder.
- api_posts.dart:644-656 codes; postDeeListedPlatforms -> new header (flip in PR-3).
  api_reminders.dart:78-101.
- Exhaustive switches: social_platform_logo.dart:48-63,
  platform_publish_preflight.dart:197-221 (+252-391), platform_publish_settings.dart,
  publish_review_screen.dart, uploader_platform_settings.dart,
  uploader_reminder_channels.dart:113-129, uploader_screen.dart (3),
  connect_guide_sheet.dart, connections_screen.dart, connections_web_layout.dart,
  platform_publish_defaults_store.dart, publish_post_preview.dart,
  publish_video_plan.dart:1205-1212, uploader_clip_group_composer.dart,
  web_platform_settings_sheet.dart. Reminder kinds take the brand's media, duration
  and caption rules; no settings sheet.
- AI captions: caption_ai_target_memory_store.dart:46/69 + request builder ask
  brands only (deduplicated), copy to each kind.
- Composer: `_isReminderChannel` -> platform.isReminder; move `_subLabels`
  (uploader_screen.dart:9638-9646) into the part file; web_composer_screen.dart
  416, 1117, 1194, 1607, 1659 iterate composerChannelOrder; 1266, 1758 static check.
- Brand grouping: calendar_screen.dart:1933, home_activity_section.dart:457,
  profile_screen.dart:485, web/web_home_page.dart:395 count by brand; localized
  labels in post detail/list, post_send_group_sheet.dart, reminder screens.
- Reminder screens map target app by brand: reminder_finish_screen.dart:162, 217,
  429-431, reminder_home_card.dart:119-121, reminder_channel_name_sheet.dart:66-68.
  Device capability reminder_platforms.
- Connections UI (PR-3): connections_screen.dart is 2944/3000 -> move-only commit of
  _buildAction/_buildRow (1838-2121) to connections_platform_row.dart, then new part
  connections_kind_groups.dart. connectablePlatforms (292-298) stays 5 brands;
  _connectedCount/_reportedConnectedCount (910-924) by brand.
  connections_connect_choice.dart:13-35 passes added kinds;
  connect_account_type_sheet.dart addedPlatforms (82-101), _instagramGroups
  (314-384), _facebookGroups (408-466); connect_account_type_rows.dart:22-47
  added/addedName; connections_reminder_channels.dart (409 -> reload + "already
  added"); connections_web_layout.dart:74, 363, 546. Japanese catalog 4991/5200.

## UX

- Connections, per set: Instagram group = header row with "เพิ่ม" while a kind is
  free; one row per added kind ("มืออาชีพ · @shop" disconnect/reconnect; "ส่วนตัว ·
  name" แจ้งเตือนให้โพสต์เอง, rename/remove). Nothing added = today's single row with
  "เชื่อมต่อ". Facebook the same with เพจ / โปรไฟล์ส่วนตัว / กลุ่ม. All added = no Add.
- Type sheet: added kind shows a check "เพิ่มแล้ว · name", not tappable; IG
  "มืออาชีพ" and "ผ่าน Facebook" share one slot. Footnote "แต่ละบัญชีเพิ่มได้อย่างละ
  1 ใช้บัญชี 2 สำหรับอีกบัญชี". Free plan: automatic kinds locked -> plans.
- Home/Profile "เชื่อมแล้ว x/5" counted by brand.
- Composer: one row per added kind, ticked separately; caption tab per ticked row;
  AI caption once per brand copied to each kind; durations follow the brand (IG
  personal 3 s-15 min, FB kinds 3-90 s). Website shows the same rows.

## Credits, limits, plan locks

| Kind | Posts | Plans | Basic/Starter | Pro/Business | Daily limit |
|---|---|---|---|---|---|
| INSTAGRAM_REELS (pro) | automatic | paid only | 1 | 1 | 15/24 h |
| INSTAGRAM_PERSONAL | reminder | all | 1 | 0 (unitFree) | exempt |
| FACEBOOK_REELS (Page) | automatic | paid only | 1 | 1 | 15/24 h |
| FACEBOOK_PROFILE | reminder | all | 1 | 0 | exempt |
| FACEBOOK_GROUP | reminder | all | 1 | 0 | exempt |

No refund for NOT_POSTED/expiry; refund when PostDee could not deliver the reminder.
Set locks apply to every kind. Basic still cannot schedule.

## Compatibility

| Client | Header | After the change |
|---|---|---|
| Play 2027 / AAB 2028 | THREADS | never listed/posted; a reminder post made elsewhere shows a raw code; Production switch off, no rows |
| Staging APK 12342 / 10342 | THREADS,REMINDER | treated as not knowing reminders; test IG personal moves to INSTAGRAM_PERSONAL and disappears; add -> 409 update-required. Do not install 10342 |
| Staging website | its build | like 12342 until re-uploaded from the new main |
| New build + new API | new header | full feature |
| New build + older API | new header | older API hides reminder rows (no REMINDER token); type sheet as before |

## Tests

- API unit: listing matrix (old header / REMINDER only / new header = 5/5/8;
  readiness never > 5 to old apps); reminder routes (IG pro + personal coexist; FB
  Page + profile + group coexist; set 2 independent; second add 409; legacy route 409;
  kind mismatch 400; Basic allowed; locked set 409); connect refuses reminder
  platforms; POST /posts profile+group one post two rows (2 units Basic, unitFree
  Pro), mixed 409, not named 409; daily limits; captions by brand; settings parsing;
  notifier labels once + capability; presets; PostProxy/PostPeer workers never get
  reminder platforms.
- Real Postgres (POSTDEE_TEST_DATABASE_URL 127.0.0.1:55441/postdee_addon_test): extend
  reminderChannels.database.test.ts (unique per kind, add race, two rows in a post,
  refunds); new reminderPlatformBackfill.database.test.ts (legacy rows incl. an
  automatic IG that must not move). Also social-linking (55482), PostProxy (55483,
  --no-file-parallelism), admin (55439) if admin files change.
- Flutter: connect_account_type_sheet_test (added states), reminder_connect_test
  (brand groups, Add hidden when full, set 2), reminder_composer_test (IG pro +
  personal -> two posts; profile + group one post), web composer, finish screen (both
  FB kinds open Facebook), calendar brand filter, reminder_api_client_test (8
  entries), ja/es/pt copy, file_size_budget, full analyze + test.

## Rollout (Staging only) and PR split

0. Land the reminder wording PR first (same six app files).
1. PR-1 API (3-3.5 days): schema, two migrations, contract, admin labels, tests,
   API.md, API-history, ARCHITECTURE.md:509, skill note. Merge, deploy Staging (switch
   already on; moves the test IG personal out of 12342). render.staging.yaml:121
   still pins REMINDER_CHANNELS off: a Blueprint sync would switch Staging off.
2. PR-2 app foundation (2-3 days): enum values, helpers, switches, caption mapping,
   composer + web composer, calendar/home/posts; header unchanged.
3. PR-3 app connections (2-3 days): move-only commit, brand groups, type sheet,
   reminder screens, 7-language copy, header flip, device capability. Then Staging
   APK + Staging website.
4. PR-4 docs/legal (0.5 day): TERMS_OF_SERVICE.md:99, 129 + .en.md, AGENTS.md line
   19, README, ROADMAP, reminder plan doc.
5. Owner test: account 1 IG pro + IG personal + FB Page + profile + group; same in
   account 2; one post to all.
Production later, separate owner decision (API with switch off, Play build, switch on).

## Risks

- API rollback after rows use the new values: older builds fail reading them
  (verify on a disposable DB). Run the reverse script first; prefer a forward fix.
  Switch off does not hide rows. Check `migrate deploy` of an older build tolerates
  unknown migrations.
- Silent spots: 32 `==` checks, `default:` branches, connectablePlatforms loops.
- AI captions fail if the app sends new values to the caption API.
- Push text "Facebook และ Facebook" without label de-duplication.
- Old builds show raw codes for reminder posts (only once Production is on).
- File ceilings: connections_screen.dart 2944/3000, uploader_screen.dart
  11223/11500, Japanese catalog 4991/5200.
- Conflicts with the wording PR.

## Decided by me (not asked)

- "เชื่อมแล้ว x/5" counts by brand.
- FB profile and group keep the Page's 90-second limit for now (can be relaxed
  later; sharing into the Facebook app may accept longer videos).
- One AI caption per brand, copied to each kind, editable per channel.
- Staging test APK 12342 loses reminder channels until the new build; acceptable.

## PR-1 API notes (2026-12-18, for PR-2 and PR-3)

- Header: name each reminder platform the app shows in `X-PostDee-Platforms`;
  order in the answer is always automatic platforms, `THREADS`, then
  `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`. A reminder entry
  carries `deliveryMode: "REMINDER"` and `accountKind` even when not connected.
- `POST .../reminder` answers `201` or `409 SOCIAL_SLOT_OCCUPIED` (never a
  rename); `accountKind` is optional. `PATCH .../reminder` needs `displayName`
  (`400 REMINDER_CHANNEL_CHANGE_EMPTY` without it) and never changes the kind.
- Route check order: unknown platform 400 (no code); `INSTAGRAM_REELS` /
  `FACEBOOK_REELS` 409 `REMINDER_CHANNEL_APP_UPDATE_REQUIRED`; TikTok, YouTube,
  Threads 400 `REMINDER_CHANNEL_PLATFORM_UNSUPPORTED`; unnamed reminder platform
  409 `..._APP_UPDATE_REQUIRED`; switch off 409 `REMINDER_CHANNELS_DISABLED`.
- `POST /posts`: unnamed reminder platform 409 `..._APP_UPDATE_REQUIRED`, then
  mixed 409 `REMINDER_CHANNEL_SEPARATE_POST`, then switch off; a reminder
  platform's settings are `{}` or `{ caption }`.
- Device capability `reminder_platforms` (the old `reminders` no longer counts).
- Admin health also leaves reminder rows out of the failure reasons (a member's
  "not posted" is no delivery failure).
