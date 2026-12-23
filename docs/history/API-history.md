# API history

Dated change records that used to sit at the top of the root
[API.md](../../API.md), newest first. They were moved here on 2026-11-13 so
`API.md` describes only the current API contract.

- This is a history log, not the current contract. For the current contract
  read the root [API.md](../../API.md) and [AGENTS.md](../../AGENTS.md). The
  "Retired Features" table in `AGENTS.md` wins over anything recorded here.
- The record text is unchanged. Words such as "below" or "above" may refer to
  sections that are still in the root `API.md`, and paths written in backticks
  are relative to the repository root. Only link targets were re-based to this
  folder so the links still open.
- Add each new dated change record at the top, directly under this note, in
  the existing style: `## <Change> (<YYYY-MM-DD>, <status>)`. Update the
  matching endpoint section in the root `API.md` in the same change.

## A refresh confirms a missing channel before it disconnects it (2026-12-23, local candidate)

- `POST /social-connections/refresh` (`SOCIAL_PUBLISHER=postproxy`): a saved
  channel whose profile is missing from an otherwise successful profile list is
  no longer disconnected on that alone. The API asks for that one profile
  first, once per missing channel and never when nothing is missing. Only "not
  found", or an answer naming another group, disconnects it and cancels its
  waiting posts; anything else leaves both and logs
  `SOCIAL_POSTPROXY_PROFILE_NOT_LISTED` (platform and reason only).
- The lookup has 5 seconds, so a slow answer does not outlast the app's own
  20-second wait. An answer about the saved account also updates its name and
  its "reconnect needed" mark, as a listed profile does.
- Unchanged: a group confirmed gone, a disconnect the member asks for,
  disconnect webhooks, and a channel replaced by a new connection. No request
  or response shape, error code, setting or migration changes.
- A guard only: no real case of an incomplete list has been seen.

## Fixes from the full code check, server part (2026-12-23, local candidate)

- `POST /link-in-bio/publish` takes an optional `expectedUpdatedAt` and answers
  `409 LINK_IN_BIO_CHANGED_ELSEWHERE` when the page was published or hidden
  elsewhere since that copy. Before, a device holding an older copy replaced
  the newer page without a word. Checked and written in one transaction; ten
  rounds of two devices at once on real PostgreSQL let exactly one through.
- `GET /posts` takes an optional `waitingReminders=true` on the newest-posts
  read and adds `waitingReminderPosts`, so Home shows every reminder post that
  waits for the member, not only those among the 15 newest posts.
- A failed write that only changes PostDee's own data (purchase check, upload,
  Store link save, support chat, device, channel set, caption style, template)
  no longer keeps an owner ticket, so it can no longer block account deletion
  with `ACCOUNT_DELETION_NEEDS_REVIEW` two hours later. Rule and list:
  `ARCHITECTURE.md`, "Owner operation review".
- The hourly channel-group cleanup and account deletion log why PostProxy
  refused to delete a group. One Production group has been refused every hour
  since 2026-12-17 without a recorded reason; the reason shows after the next
  Production deploy.
- No migration, no new environment variable. Both request fields are optional
  and older apps keep their behavior. Deploy the API before the app and the
  website that send them.

## Reminder channels switched on in Production (2026-12-21)

- The owner approved `REMINDER_CHANNELS=on` on the Production service; deploy
  `dep-dckl6b2vcj2c73bo4nmg` (commit `57478b57`, the same API code as the Live
  `651315de`) went Live at 16:28:37 UTC. No contract change: the reminder routes
  and `reminderChannelsEnabled` documented under "Reminder channels" now answer
  as enabled. `render.yaml` pins `"on"`. Record: `docs/PRODUCTION.md`.

## First comment checks, TikTok pin and the not-posted push (2026-12-18, local candidate)

- Owner request 2026-12-18: pin the automatic first comment on TikTok and
  tell the seller when it did not go up. PostProxy posts the first comment
  itself (`first_comment` on create, rounds 2-3) and sends no result for it,
  so PostDee now checks it through PostProxy's Comments API (reference read
  2026-12-18). No PostProxy webhook subscription change and no new
  environment variable.
- When a PostProxy platform row whose settings carry `firstComment` becomes
  `PUBLISHED` (webhook `platform_post.published` or the reconciler; never a
  TikTok inbox draft, reminder, PostPeer or direct TikTok row), the same
  write starts the check: state `CHECKING`, first check 5 minutes after the
  publish time (TikTok 15). The PostProxy scheduler poll runs due checks at
  most once a minute (25 rows, 4 accounts at once, inside the owner lifetime,
  not while PostProxy calls are paused). Each due row is claimed by moving its
  check time 10 minutes ahead (compare-and-set); the result is written only
  while the row is still at that claim, and a push follows only that write.
- A check lists `GET /api/posts/:id/comments?profile_id=` (profile bound to
  the post, `per_page=50`, `from` = 10 minutes before acceptance, up to 3
  pages, replies included) and matches the first comment's text with white
  space collapsed. `published` or `synced`: `POSTED` (TikTok: then pinned with
  `POST .../comments/:id/pin`; the next look reads `platform_data.pinned`,
  true or absent `PINNED`, false pins again, at most 3 requests, then
  `PIN_FAILED`; a 4xx pin answer is `PIN_FAILED` at once). `failed`:
  `NOT_POSTED` with the `first_comment_not_posted` push, except a failed
  comment carrying PostProxy's `postproxy_note` (it may have been delivered),
  which counts as still in progress. Still in progress or not found: looked
  for again after 10, 15, 30, 60 minutes, then hourly, until 6 hours after
  publishing (TikTok 48 hours), then `UNCONFIRMED` with the
  `first_comment_unconfirmed` push. A list answer of 404, 405, 422, another
  4xx, 403 or an unreadable answer: `UNCHECKED`, no push. 401 pauses PostProxy
  calls; 429, 5xx and network failures retry at the next gap (counting toward
  the deadline); 429 ends the run.
- Assumption recorded: PostProxy's reference does not say whether its own
  first comment appears in the list as an outgoing comment (`published`,
  `failed`, ...) or only as `synced` once fetched from the platform, so both
  count; a real-account check is still owed.
- `GET /posts/:id` and `GET /posts`: a `PUBLISHED` platform result with a
  check gains additive `firstComment: { status }` (`WAITING`, `POSTED`,
  `PINNED`, `PIN_FAILED`, `NOT_POSTED`, `UNCONFIRMED`); absent otherwise and
  for `UNCHECKED`. Older apps ignore it.
- Pushes `first_comment_not_posted` and `first_comment_unconfirmed` (data
  `userId`, `type`, `postId`, `platform`), localized in Thai, English,
  Vietnamese, Filipino/Tagalog, Japanese, Spanish and Portuguese, naming only
  the platform; never the comment or a publishing service.
- Privacy: other people's comments are read only to find the member's own;
  no comment text or author is stored or logged. Only the state, the matched
  comment's PostProxy id and the check times are kept on the platform row
  (deleted with it, so account deletion needs nothing new).
- Client: `PostProxyClient.listPostComments` and `pinComment`, parsed
  defensively (a comment without an id is skipped; only id, text, status,
  `platform_data.pinned` and whether `error_details.postproxy_note` exists
  are read). The test fake records each created post's `first_comment` as an
  outgoing comment with a configurable status (`published`, `failed`,
  `pending`, ... or `absent`) and supports list, pages, `from` and pin.
- Migration `20261218120000_first_comment_checks` (additive): on
  `PlatformPublish` nullable `firstCommentState`, `firstCommentCheckAt`,
  `firstCommentProviderId`, `firstCommentUpdatedAt`, `firstCommentChecks`
  (default 0) and an index on `firstCommentCheckAt`. No backfill (rows
  published before it are never checked); older API builds ignore the
  columns, so a code rollback needs no data change. Deploy order: this API
  (the migration runs with the deploy: Production in `preDeployCommand`,
  Staging at the start of `startCommand`) before app builds that read
  `firstComment.status`.

## Automatic first comment on TikTok, YouTube Shorts and Threads (2026-12-17, local candidate)

- Round 3 of the first comment: the post's one optional first comment also
  goes to TikTok (`TIKTOK`), YouTube Shorts (`YOUTUBE_SHORTS`) and Threads
  (`THREADS`) through PostProxy's `first_comment` (PostProxy reference
  checked 2026-12-17). Pinning the TikTok comment is not part of it (a later
  step through the comments API).
- `POST /posts`: `platformSettings.TIKTOK`, `YOUTUBE_SHORTS` and `THREADS`
  accept optional `firstComment` with the round-2 rules (a string, trimmed;
  empty after trimming is accepted and not stored; `null` or another type is
  `400 INVALID_PLATFORM_SETTINGS`; stored settings read back at any length
  and with any choices; replays, send groups and submission recovery compare
  it). New requests are held to each platform's limit in UTF-16 units after
  trimming: TikTok 150, Threads 500, YouTube 2,196 (PostDee's own; YouTube
  takes 10,000). Also `400 INVALID_PLATFORM_SETTINGS`: a TikTok first comment
  on an inbox draft, on a Direct Post with `disableComment: true` or on a
  Direct Post whose `privacyLevel` is not `PUBLIC_TO_EVERYONE` (TikTok adds it
  only once the video is public, so never on the Only me posts of
  `POSTPROXY_TIKTOK_PRIVATE_ONLY`), and a YouTube first comment with
  `madeForKids: true` (comments are off). The note to self stays
  reminder-only.
- `409 FIRST_COMMENT_NOT_AVAILABLE` now also covers TikTok, YouTube and
  Threads first comments when PostProxy would not publish the post, and a
  TikTok first comment whose TikTok row PostDee's own TikTok runner would
  deliver (`TIKTOK_PUBLISHER=direct` with a direct TikTok account), checked
  right after the account lookup and before anything is stored, charged or
  queued.
- PostProxy publishing: TikTok Direct Post, YouTube and Threads parameters add
  `first_comment` when the stored settings carry it; a TikTok inbox draft
  never does. TikTok adds it after moderation once the video is public
  (minutes to hours), YouTube after processing, Threads right after
  publishing (a failed comment leaves the post published). PostProxy reports
  no failed comment. TikTok takes it only for profiles connected on or after
  2026-09-30 (`422` otherwise); every PostDee PostProxy TikTok profile is
  newer, because PostDee moved to PostProxy in late 2026-11. Caption edits
  and new times send no TikTok or Threads parameters, so PostProxy keeps the
  comment; YouTube's parameters (sent for its title) leave `first_comment`
  out, because PostProxy merges update parameters into the stored ones (its
  Update post reference) and answers `422` to most platform parameters on a
  published post, so resending it would only add risk; publish now creates
  the post again with it. The test fake PostProxy client now merges each
  platform's parameters on an update as PostProxy does, and refuses a TikTok
  one over 150 characters, on a draft or without `disable_comment: false`, a
  Threads one over 500 and a YouTube one over 10,000.
- `GET /social-connections` (and every response that returns the connection
  lists): `TIKTOK`, `YOUTUBE_SHORTS` and `THREADS` entries also carry
  `firstCommentEnabled`, `true` exactly where the member posts them through
  PostProxy; the `TIKTOK` entry is also `false` with direct TikTok
  (`TIKTOK_PUBLISHER=direct`) or `POSTPROXY_TIKTOK_PRIVATE_ONLY=true`.
  Clients treat a missing field as `false`.
- `PATCH /posts/:id/caption` is unchanged: `firstComment` and `note` edit
  reminder platforms only; automatic first comments are kept.
- No migration (the text lives in the `Post.platformSettings` JSON). Deploy
  order: this API before app builds that send these first comments. Rollback:
  an older API build (round 2 or earlier) cannot read stored posts whose
  `TIKTOK`, `YOUTUBE_SHORTS` or `THREADS` settings hold `firstComment` (it
  treats them as invalid settings), so a rollback must remove that key from
  those stored settings first.

## Automatic first comment on Instagram professional and Facebook Pages (2026-12-17, local candidate)

- Round 2 of the first comment: the post's one optional first comment now
  also goes to the automatic Instagram professional channel
  (`INSTAGRAM_REELS`) and Facebook Page (`FACEBOOK_REELS`). PostProxy posts it
  as a comment right after the Reel is published. TikTok, YouTube and Threads
  are unchanged (round 3); the note to self stays reminder-only.
- `POST /posts`: `platformSettings.INSTAGRAM_REELS` and `FACEBOOK_REELS`
  accept optional `firstComment`: a string, trimmed; empty after trimming is
  accepted and not stored; longer than 2,196 UTF-16 units after trimming,
  `null` or any other type is `400 INVALID_PLATFORM_SETTINGS`. Stored
  settings read it back at any length. Idempotent replays, send groups and
  submission recovery compare it. `TIKTOK`, `YOUTUBE_SHORTS` and `THREADS`
  still refuse the key, and `note` stays refused on automatic platforms.
- New `409 FIRST_COMMENT_NOT_AVAILABLE` ("Automatic first comments are not
  available for this account yet. Remove the first comment and try again."):
  a post whose Instagram or Facebook settings carry `firstComment` but which
  would not be published by PostProxy (`SOCIAL_PUBLISHER` other than
  `postproxy`, or a member on the free plan's PostPeer path with
  `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`). Refused before anything is stored,
  charged or queued, so the comment is never dropped silently.
- PostProxy publishing: Instagram Reel and Facebook Reel parameters add
  `first_comment` when the stored settings carry it (PostProxy reference
  checked 2026-12-17: optional strings, Instagram reel format up to 2,196
  characters; no webhook reports a failed comment). Caption edits and new
  times send no Instagram or Facebook parameters, so PostProxy keeps the
  comment; publish now creates the post again from the stored settings with
  it. The test fake PostProxy client records it and refuses a non-string or
  an Instagram one over 2,196 characters, as PostProxy does.
- `GET /social-connections` (and every response that returns the connection
  lists): `INSTAGRAM_REELS` and `FACEBOOK_REELS` entries carry
  `firstCommentEnabled: true` exactly when the member posts them through
  PostProxy (the rule behind `facebookLoginAvailable`), else `false`. Clients
  treat a missing field as `false`.
- `PATCH /posts/:id/caption` keeps its meaning: `firstComment` and `note`
  edit reminder platforms only. An automatic first comment cannot be edited
  after the post is created in this round; every edit, new time and publish
  now keeps it.
- The first comment limit on reminder platforms drops from 2,200 to 2,196
  UTF-16 units for new requests and `PATCH /posts/:id/caption`; stored texts
  still read at any length. The note stays at 1,000.
- No migration (the text lives in the `Post.platformSettings` JSON). Deploy
  order: this API before app builds that send the automatic first comment.
  An older API build cannot read stored posts whose `INSTAGRAM_REELS` or
  `FACEBOOK_REELS` settings hold `firstComment` (it treats them as invalid
  settings), so a rollback must remove that key from stored settings first.

## First comment and note to self on reminder channels (2026-12-17, local candidate)

- Round 1 of reminder-posting extras: a post to reminder platforms
  (`INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`) may carry one
  optional first comment (text the member pastes under the post by hand) and
  one optional note to self (private, never posted). Automatic platforms get
  neither. Nothing goes to PostProxy or PostPeer: reminder posts never reach
  them.
- `POST /posts`: a reminder platform's `platformSettings` entry may hold
  `firstComment` (at most 2,200 UTF-16 units after trimming) and `note` (at
  most 1,000) beside the optional `caption`. Both are trimmed; empty after
  trimming is accepted and not stored; longer, `null`, a non-string or any
  other key stays `400 INVALID_PLATFORM_SETTINGS`. The app writes the same
  values into every reminder platform of the post. Installed apps that send
  `{}` or `{ caption }` are unchanged, and their stored settings read back
  byte for byte.
- Stored settings read back with both fields; a stored text is read at any
  length, so a later, tighter limit never makes a queued post unreadable.
  Idempotent replays, send groups and submission recovery compare both texts
  of every reminder platform.
- `GET /posts/:id/reminders` (and the `reminder` of
  `POST /posts/:id/reminders/:platform/result`): each channel adds
  `firstComment` and `note` when that platform's settings hold them.
- `PATCH /posts/:id/caption`: optional `firstComment` and `note`, each a
  string or `null`, written to every reminder platform of the post (`null` or
  empty after trimming removes it; omitted keeps it). Errors
  `400 INVALID_FIRST_COMMENT` and `400 INVALID_REMINDER_NOTE` (not a string
  or `null`, too long, or the post has no reminder platform). They count as a
  settings edit; the edit window and conflict rules are the caption's.
- No migration (the texts live in the `Post.platformSettings` JSON). Deploy
  order: API first, then a Mobile build that sends the texts; an older API
  refuses the new keys with `400 INVALID_PLATFORM_SETTINGS`. Rolling the API
  back while stored posts hold the texts makes those posts' settings
  unreadable to the older build, so roll back only before such posts exist or
  together with the app.

## Several Instagram and Facebook kinds per account set (2026-12-18, local candidate)

- Owner decision 2026-12-17: one account set holds an automatic Instagram
  (professional) and an Instagram personal account at once, and a Facebook
  Page, a Facebook profile and a Facebook group at once; one of each kind per
  set, the same in every set. TikTok, YouTube and Threads are unchanged. Plan:
  `docs/superpowers/plans/2026-12-17-ig-fb-kinds-per-account-set.md` (design B).
- Each reminder kind is now a `Platform` value of its own:
  `INSTAGRAM_PERSONAL` (`accountKind` `PERSONAL`), `FACEBOOK_PROFILE`
  (`PROFILE`) and `FACEBOOK_GROUP` (`GROUP`). The existing one account per
  platform per set rule gives one of each kind per set; a second add of a kind
  answers `409 SOCIAL_SLOT_OCCUPIED`.
- Header rules: an app lists, adds and posts to a reminder platform only when
  it names it in `X-PostDee-Platforms`. The 2026-12-16 token `REMINDER` is
  retired: Staging builds that send it (12342, 10342) and every Play build see
  only the original platforms (plus `THREADS` when named), and their reminder
  route on `INSTAGRAM_REELS` / `FACEBOOK_REELS` answers
  `409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED`. Readiness never lists more than
  the original platforms (plus `THREADS` when named) to them.
- `POST /social-connections/:platform/reminder`: `:platform` is a reminder
  platform; `accountKind` is optional and must match the platform. A
  `POST` into a set that already has that kind answers `409
  SOCIAL_SLOT_OCCUPIED` (it no longer renames). `PATCH` renames only:
  `displayName` is required (`400 REMINDER_CHANNEL_CHANGE_EMPTY` without it)
  and the kind never changes. `POST /social-connections/:platform/connect`
  refuses a reminder platform with `400`.
- `POST /posts`: routing is by platform. A reminder platform not named in the
  header answers `409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED`; a mix of reminder
  and automatic platforms `409 REMINDER_CHANNEL_SEPARATE_POST`; the switch off
  `409 REMINDER_CHANNELS_DISABLED`. A Facebook profile and group in one post
  are one post with two rows and one push that names Facebook once. A
  reminder platform's settings are `{}` or `{ caption }`; the Facebook Page
  draft refusal no longer applies to reminders. Quota (Pro and Business
  unit-free; Basic and Starter one unit per platform), daily-limit exemption,
  no refund for `NOT_POSTED` or expiry and the refunds for undeliverable
  reminders are unchanged. Basic may use every reminder platform; the
  automatic Instagram and Facebook stay plan-locked on Basic.
- Push: `platforms` holds reminder platform values; the "update PostDee" body
  now goes to devices without the capability `reminder_platforms` (the
  2026-12-16 capability `reminders` no longer counts).
- Channel presets accept the three reminder platforms with `settings: {}`
  (up to 8 channels). The AI caption API keeps its five automatic platforms,
  and the billing `platformDailyPostLimits` keep their five keys.
- Admin console: member search and the posts filter offer the three reminder
  kinds; system health leaves reminder rows out of deliveries and failure
  reasons (a member's "not posted" is not a delivery failure).
- Migrations, in order, run by the API deploy:
  `20261218100000_reminder_platform_values` (`ALTER TYPE "Platform" ADD VALUE
  IF NOT EXISTS` for the three values; additive) and
  `20261218100100_reminder_platform_backfill` (a separate migration because a
  new enum value cannot be used in the transaction that adds it). The backfill
  moves reminder rows still on `INSTAGRAM_REELS` / `FACEBOOK_REELS` (only
  Staging has them) to the new platforms with every column that names a
  platform: `SocialConnection.platform` and `accountKind`,
  `Post.selectedPlatforms`, `refundedPlatforms`, the keys of
  `platformTargets`, `platformVideoS3Keys` and `platformSettings` (reduced to
  the caption), `PlatformPublish.platform` and
  `MonthlyPostUnitReturn.platform`. A Facebook reminder becomes
  `FACEBOOK_GROUP` when its bound channel is a group, else `FACEBOOK_PROFILE`.
  It is idempotent and a no-op on Production. Channel presets and app drafts
  keep old entries.
- Deploy order: API first (both migrations run on deploy; `REMINDER_CHANNELS`
  as it is), then the Mobile build that names the reminder platforms and
  registers `reminder_platforms`. Between the two, installed Staging builds
  see no reminder channels and cannot add or post to them (by design).
- Rollback: `REMINDER_CHANNELS=off` stops new reminder channels and posts.
  Rolling the API back to a build older than 2026-12-18 needs
  `apps/api/prisma/rollback/20261218_reminder_platform_values_reverse.sql`
  first (`psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f ...`, one transaction),
  because an older build's database client fails on any row holding a new
  value. It moves every reminder row back to `INSTAGRAM_REELS` /
  `FACEBOOK_REELS` with the older settings shapes (`shareToFeed: true`,
  `publishMode: PUBLISH`, caption kept) and removes what the older build
  cannot hold: the group part of a post with both a profile and a group (the
  member keeps that unit), an Instagram personal channel in a set with an
  automatic Instagram, a profile or group in a set with a Facebook Page, and
  the group where a set has both. It aborts without changes if any new value
  remains. The enum values stay. An older build's `prisma migrate deploy`
  accepts the two newer applied migrations (checked on a disposable database:
  "No pending migrations to apply").

## Reminder channels (2026-12-16, local candidate)

- Meta's APIs cannot post to an Instagram personal account, a Facebook
  personal profile or a Facebook group. A reminder channel is such an account,
  added by name only; at the post's time PostDee pushes a reminder instead of
  posting, and the member posts by hand and then marks the result. See
  "Reminder channels" in the root `API.md`.
- New switch `REMINDER_CHANNELS` (`off` by default, pinned `off` in both
  Blueprints; `on` needs `PUBLISH_QUEUE=memory`). While off, new reminder
  channels and posts to them answer `409 REMINDER_CHANNELS_DISABLED`; reminders
  already scheduled still fire.
- New routes: `POST` and `PATCH /social-connections/:platform/reminder`,
  `GET /posts/:id/reminders`, `POST /posts/:id/reminders/:platform/result`.
  `DELETE /social-connections/:platform` removes a reminder channel without a
  provider call.
- New `X-PostDee-Platforms` token `REMINDER`. Without it a reminder channel
  lists as not connected and `POST /posts` to one answers
  `409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED`. With it statuses add
  `deliveryMode`/`accountKind` and the connection payload adds
  `reminderChannelsEnabled`.
- `POST /posts`: `409 REMINDER_CHANNEL_SEPARATE_POST` for posts that mix
  reminder and automatic accounts; reminder posts are stored with
  `publishProvider = 'REMINDER'`, open to every plan, unit-free on Pro and
  Business (`Post.unitFree`), and exempt from the daily per-platform limits.
- Post answers add `deliveryMode` and, per platform result, `memberAction`,
  `memberNotifiedAt` and `memberConfirmedAt`. New result codes
  `REMINDER_NOT_POSTED` and `REMINDER_EXPIRED` (unit kept),
  `REMINDER_CHANNEL_REMOVED` and `REMINDER_NOT_SENT` (unit returned).
- `POST /devices` accepts optional `capabilities` (`400
  DEVICE_CAPABILITIES_INVALID`); new push type `post_reminder` (Android high
  priority).
- Additive migration `20261216120000_reminder_channels`:
  `SocialConnection.accountKind`, `Post.unitFree`,
  `PlatformPublish.memberNotifiedAt`/`memberConfirmedAt`/`memberResult`,
  `DeviceToken.capabilities`. Deploy order: API first with the switch off,
  then Mobile, then the switch (owner).
- Real PostgreSQL: `src/modules/reminders/reminderChannels.database.test.ts`
  (fixture `POSTDEE_TEST_DATABASE_URL`) covers the reminder slot, unit-free
  posts and their monthly count, the push claim compare-and-set, member
  results, the settle sweep, finalization, the refund statement, the
  posting workers' claims and reads that must skip reminder posts, and
  device capabilities.

## Instagram through Facebook sign-in, per attempt and as a default (2026-12-16, local candidate)

- On 2026-12-16 a POCO M6 Pro test showed why Instagram connects stall on
  phones: after the seller signs in on instagram.com, Chrome hands the
  `www.instagram.com` page to the Instagram app (a verified Android App Link),
  the app swallows the sign-in, and the connection page never returns.
  Competitors (Buffer, Metricool, Sprout and others) offer both Instagram's own
  sign-in and a Facebook Page route.
- `POSTPROXY_INSTAGRAM_ONBOARDING` (`instagram` or `facebook`, unset by
  default) sets the default PostProxy `onboarding` for Instagram connects;
  unset leaves the choice to PostProxy as before.
- The connect body's new `instagramLogin` picks the sign-in for one attempt
  and wins over that default. `400 SOCIAL_CONNECTION_LOGIN_INVALID` for other
  values; `409 SOCIAL_CONNECTION_LOGIN_NOT_AVAILABLE` for `facebook` where the
  member connects through PostPeer.
- The connection list's `INSTAGRAM_REELS` entries carry
  `facebookLoginAvailable`, so the app offers "connect through Facebook" only
  where it works. Older builds ignore the field and never send `instagramLogin`.
- No schema change. The Facebook route has not been tried against real
  PostProxy yet; it needs a Staging test with an Instagram account linked to a
  Facebook Page.

## Post stats sync finds a post deleted at PostProxy instead of skipping its batch (2026-12-16, local candidate)

- On 2026-12-15 (18:25 UTC) the Staging stats sync reported
  `postStats.sync.getPostStats` with `bad_response` (Sentry
  `POSTDEE-API-H`) and skipped a batch of 2 rows: the two YouTube test posts
  of the real PR #689 test, deleted in the PostProxy dashboard about 80
  minutes earlier and kept by PostDee as published history. PostProxy's
  answer for them failed the whole stats call, so every later turn would fail
  and report again for 30 days, and any other post in the same batch of up to
  50 would lose its refresh too.
- A stats call that fails with anything but a PostProxy-wide failure is now
  halved until the post behind it stands alone; the other posts still get
  their numbers, and every call counts against the 20 calls per run (what the
  bound leaves is skipped until its next turn, without a report). A post that
  fails on its own is checked with `GET /api/posts/:id`: `404` means PostProxy
  no longer has it, so its row is checked as of the end of its 30-day read
  window, never asked again, and logged as `POST_STATS_SYNC_POST_GONE`
  (counts only) without a report. A post PostProxy still has is skipped and
  reported as before. The hourly log line gains `gone`.
- No route, response, schema or configuration change. Production had no
  skipped batch from 2026-12-12 to 2026-12-15.

## A log line for every PostProxy create retry (2026-12-16, local candidate)

- In the real Staging test of PR #689 (2026-12-15), the second part of a
  scheduled split set reached PostProxy about two minutes after PostDee took
  it, while the first went within seconds. PostProxy logged no error, and the
  server retried silently, so the reason (kept only in the database row) could
  not be read.
- The outbox now logs a warning `PostProxy create retry` for every create
  retry: `platform`, `attempt`, `reason` (`api_<kind>_<status>`,
  `request_timeout`, `request_network` or `local_<what>`) and
  `retryInSeconds`. Codes and seconds only, never an owner, a post or
  PostProxy's text. No route, response, timing or configuration change.

## A push when a platform drops a connected channel (2026-12-15, local candidate)

- Owner request 2026-12-15: a member whose connected channel lost its sign-in
  at the platform found out only when a post failed. `POST /webhooks/postproxy`
  now handles `profile.disconnected` (only `origin: "automated"`) and
  `profile.connected`; details in `API.md`.
- New push type `social_connection_disconnected` (`platform`, `setNumber`),
  seven languages, sent once per disconnect.
- `GET /social-connections` (and every response with the connection list):
  such an account reads `reconnectRequired: true` with
  `reconnectReason: "disconnected"` until it is connected again. Additive;
  installed builds already show their reconnect action for it.
- `POST /social-connections/refresh` keeps the state in step with the
  profile status the group already lists (no extra provider calls).
- Migration `20261215120000_social_connection_provider_disconnected`: nullable
  `SocialConnection.providerDisconnectedAt`, no backfill.
- Deploy order: API (migration first) on both environments, then subscribe both
  PostProxy webhooks to `profile.disconnected` and `profile.connected`. Mobile
  builds with the Connect channels tap can follow at any time.

## Channel caption guards (2026-12-15, local candidate)

A read-only audit of the per-channel AI captions (`platformCaptions`) found the prompts sound and the hard limits enforced, but four rules rested on the prompt alone. Code now enforces them in `apps/api/src/modules/captions/` (`realClipCaptionHashtags.ts`, `captionService.ts`, `realClipCaptionProvider.ts`).

- One unusable hashtag in a channel's list (empty, not text, several words) used to fail the whole set, so the seller got the uncharged template. It is now dropped. A missing caption, a `hashtags` field that is not a list, or a delivered text past a channel limit still fails the set.
- The Threads list was cut to one entry before unusable entries were filtered, so a bad first entry lost a good second one. It is now filtered first, and an entry longer than the 50 characters Threads takes as a topic is dropped.
- Hashtags typed inside a channel caption were not counted, so the caption and its list could together hold more than five (more than one on Threads). They now count first: the list fills what is left, the fill-up to three counts them, and typed hashtags past the limit are removed at the end of the caption or keep their word without `#` inside a sentence.
- A first-draft channel caption far past the length guard (180 / 360 visible characters) passed when the audit did not shorten it. It is now replaced by a shared option or the main caption that fits and that the channel can take, preferring one no other channel uses; with no such text it stays as written.
- No request or response field, price, number of AI calls, environment variable or database change. `API.md` also corrects two earlier notes that still described 1–4 channels and one credit per channel.

## Standard downloads its clip in url mode (2026-12-12, local candidate)

On Staging (`AI_CAPTION_MEDIA_INPUT=url`) Standard's `gemini-2.5-flash-lite` reported no tokens for the linked clip, and its evidence stage took 8–10 s on a 60-second clip and passed the 31 s stage limit on a 4-minute one, so the pricier `gemini-3.1-flash-lite` backup started at the 8 s hedge almost every time. A live probe (owner approved, one 12.6 s public clip) settled it: 2.5 fetches and reads the link (it described the clip correctly, and a link to a missing file answered `400 Cannot fetch content from the provided URL`) but took 9.8 s against 3.0 s for the same clip inline, and reported no tokens for it even in `totalTokenCount`; 3.1 by link took 5.5 s and counted 1,134 video tokens.

- In url mode the clip goes as a link only for a tier whose primary model is outside the Gemini 1 and 2 families (`apps/api/src/modules/captions/captionClipLinks.ts`, read from `GEMINI_CAPTION_MODEL` and `GEMINI_CAPTION_SMART_MODEL`). With the default models Smart keeps the link and Standard downloads the clip as in inline mode; the hedge backup gets the same media as the primary. The trace's `mediaInput` says what each request did.
- No request, response, charge, environment variable or database change. Standard requests in url mode hold their clip again, which the memory-based slot count already assumes. Inline mode (Production) is unchanged.

## Token counts and cost in the caption trace (2026-12-12, local candidate)

The owner could only estimate what one AI caption costs (Standard about 0.15-0.4 THB, Smart about 0.7-2.3 THB for clips up to 3 minutes) because thinking tokens and backup runs were unknown: the token counts every Gemini response carries were read nowhere.

- Each `requests` entry of the `AI caption trace` line now carries `tokens` (input with its modality split, output, thinking, cached) whenever the response body was read, for every model including the backup and for an `empty` answer.
- The line adds `tokenUsage`: totals for the caption, `audioSeconds` from the evidence stage's audio tokens, `clipSeconds` on a request with `parts`, an `estimatedUsd` from a small price table in `apps/api/src/modules/captions/captionTokenUsage.ts` (Google's paid-tier Standard prices read on 2026-12-12), a per-model breakdown, and `unmeteredRequests` for calls that were sent but reported no counts.
- Log only: no request or response field, price, environment variable or database change. Nothing a seller sees changes.

## Part openings on overlapping parts of different channels (2026-12-11, local candidate)

A Staging run of a 25-minute clip split as TikTok 3 parts and Instagram 2 parts answered openings for the three TikTok parts only. An Instagram part covers the same minutes as TikTok parts, so it got the same line, and the final check dropped it as a repeat although each channel's viewers see only their own parts.

- The final check now drops an opening as a repeat only when an earlier part with that line does not overlap it. Parts that overlap belong to different channels and may share a line; parts that only touch at a boundary do not overlap.
- When the request's parts overlap, the writing prompt says overlapping parts go to different channels and may share an opening, while parts that do not overlap must differ. A request whose parts do not overlap keeps the earlier wording.
- The caption trace line adds `openingChecks` (`written`, `withoutNotes`, `rejected`, `repeats` per model), counts only, so a missing opening can be explained from the log.

## Part openings for split clip sets (2026-12-10, local candidate)

Owner request 2026-12-10: when a seller splits one long clip into parts, the app already starts each part's caption with its number (`(ตอน 1/3) `); the AI should also write one short opening sentence per part from what happens in that part, so the parts no longer start the same way. The shared caption stays one set for every part, and the price does not change.

- `POST /captions/generate-from-clip` accepts optional `parts` (2-30 `{ id, startSeconds, endSeconds }`, `id` like `p1`, `0 <= start < end <= 21600`; invalid shape is `400` with a message naming `parts`, no code) and optional `selectedFrameSeconds` (read only with `parts`: one second per `selectedFrameKeys` entry; invalid is `400 AI_CAPTION_FRAME_INVALID`).
- The evidence stage is told each part's range (m:ss) and returns up to 3 notes per part (`partNotes`, never counted as enough evidence); with frame seconds each frame is labelled with its minute. The writing stage writes `partOpenings` from each part's notes only; the grounding audit checks them and may correct one part at a time (`""` removes one, no new openings).
- After the audit an opening is dropped, never repaired, when its notes are empty, it is empty, past 80 visible characters, holds `#`, `<` or `>`, has a part number that cannot be stripped cleanly, is in the wrong script, or repeats an earlier opening; emoji are removed when the seller chose none. Openings never fail or refund a caption.
- The response adds `partOpenings` (possibly `{}`) only for a request with `parts`; fallbacks answer `{}`. The trace line adds the counts `parts` and `partOpenings`, never text.
- Requests without `parts` keep their prompts and answers. No migration, environment variable or price change. Deploy order: API first, then Mobile; an app on an older API gets no `partOpenings` and treats that as none.

## Refresh without a nonce completes a lost connect (2026-12-10, local candidate)

An outside review (2026-12-10, item 2) found that a social account connect is lost when Android stops PostDee while the seller authorizes in the browser: the connect nonce lived only in the stopped Connections screen, and only `POST /social-connections/refresh` with that nonce saved the account. The owner chose a server-only fix so installed builds benefit without a new Play build.

- `POST /social-connections/refresh` without a nonce now also reads the caller's own unexpired connect attempts (at most one per platform) of the provider the refresh uses and completes one only on a clean success. PostPeer: the attempt is bound to the caller's current profile and exactly one integration of its platform is outside its baseline. PostProxy: the attempt's group is still its set's group and its platform profile is `active`, not already saved by the member (a re-authorization waits for its nonce) and has a `platform_id`; Facebook needs a finished Page sync with exactly one Page. The account saves into the attempt's set through the existing compare-and-set completion, which consumes the attempt.
- Every other outcome leaves the attempt untouched for its nonce and answers exactly as before: nothing new yet, several new integrations, a Facebook Page choice, syncing Pages, an account another member holds (no transfer offer, and no Page noted on the attempt), PostProxy's `account_is_already_connected` (Staging and Production share one PostProxy account), reported failures, expired attempts and direct TikTok attempts. Provider or store errors during the completion are reported to error monitoring and the refresh continues as before.
- No response shape or error code changes; a refresh without a nonce still carries no `connectAttemptConsumed`. The trace log adds the outcome `completed_without_nonce` with `platform` (the first) and `completedWithoutNonce` (a count).
- Store: new optional `listLiveConnectAttempts` (in-memory; Prisma through `socialConnectAttempt.findMany` on `userId` and `expiresAt > now`). No migration, no environment variable, no app change. Deploy: API only.
- Known limits: builds up to 2021 send a refresh without a nonce only from the Connections screen's refresh button (opening the screen reads `GET /social-connections`, which completes nothing, and connecting again replaces the attempt as before). A refresh without a nonce from another device or screen can complete the attempt before the initiating screen's nonce refresh, which then answers `409 SOCIAL_CONNECTION_ATTEMPT_EXPIRED` although the account is connected.

## Release review fixes: renewal grace, returned units by month, welcome posts, extra-set lowering, helper notices (2026-12-10, local candidate)

A read-only review before Play build 2021 (owner: "แก้เลย", then "รวมทั้งสองข้อ") found these and the owner approved fixing them.

- Scheduled-publish plan and extra-set checks (in-process scheduler, BullMQ worker, PostProxy outbox and schedule guard, direct TikTok) count a stored paid period still `ACTIVE` (extra sets: `ACTIVE` and renewing) for 24 hours past its end, so a guard sweep before RevenueCat's late `RENEWAL` no longer cancels a paying member's schedule. Any other status ends it at once; every other plan read keeps the stored end.
- PostProxy rows accepted more than 30 minutes ahead get one result read 10 minutes after acceptance; a still-waiting row goes back to due + 15 minutes. Unknown-post webhooks are still acknowledged unchanged.
- The in-process scheduler settles a post at once when the last platform's publish call ends after the background check finished the others.
- New table `MonthlyPostUnitReturn` (migration `20261210120000_post_unit_returns_free_welcome`, additive): a monthly unit returned in a later UTC month counts in the month it was returned. New `Post.freeWelcome` (default false): posts paid by the free welcome grant leave a paid plan's monthly count. `usedPostsThisMonth` follows both; earlier rows keep today's counting.
- `GET /billing/extra-account-sets` lists lower quantities for `AT_MAXIMUM` members with an active extra-set subscription (1..min(buying cap, bought sets)); `POST /billing/purchase-readiness` with `EXTRA_ACCOUNT_SETS` is ready only with an offered quantity and checks an optional `productId` (`409 EXTRA_ACCOUNT_SETS_PRODUCT_UNAVAILABLE`).
- The support helper's fixed notices follow the member's push language (7 languages); phone numbers in any country's format are masked before the AI provider sees the chat.

## Schedule-ahead days 10 / 15 / 30 and `maxScheduleAheadDays` (2026-12-09, local candidate)

Owner decision 2026-12-09: Starter may schedule up to 10 days ahead (was 14),
Pro 15 days (was 30), Business stays 30 and Basic cannot schedule.

- `maxScheduleAheadDaysByPlan` is BASIC 0, STARTER 10, PRO 15, BUSINESS 30.
  Accepted queue entries keep their time; only new schedules and reschedules
  (`POST /posts`, `PATCH /posts/:id`) use the new window.
- The billing status answer adds `maxScheduleAheadDays` (0 on Basic), and every
  `SCHEDULE_LIMIT_EXCEEDED` body adds `maxScheduleAheadDays` next to the
  unchanged message. Older apps ignore both.
- Terms of Service 1.4 (effective 10 December 2026, the day it reached
  Production; Thai and English) states
  the new days in section 11. No migration or environment variable.

## Support helper named น้องดี / Dee and the support bot trace log (2026-12-09, local candidate)

Owner decision 2026-12-09: the AI support helper's member-facing name is
น้องดี in Thai and Dee in every other language ("Dot" reads as "dốt", stupid,
in Vietnamese without tone marks, and the new name matches the brand and the
น้องดี stickers). "Dot" stays the name in code and configuration.

- The prompt names the helper น้องดี / Dee (only in the first reply or when
  asked who is answering) and tells the model that older messages may call it
  Dot. The fixed notices name น้องดี (Thai) or Dee (English).
- New stdout line `Support bot trace` per answer attempt: provider, outcome
  (`answered`, `handed_off`, `empty_reply`, `failed`, `daily_limit`), language,
  handoff, reply length, total time, whether the reply was stored, and each
  Gemini request with its model, result and time. No member id or text.
  `SupportBotProvider.answer` takes an optional `onRequest` callback for it.
- Admin console labels say น้องดี (card, switches, chat bubbles, history).
- Privacy Policy 1.2 (effective 9 December 2026, Thai and English) names the
  helper น้องดี / Dee; nothing else changed. No route, field, migration or
  environment variable changed.

## Support chat for paid plans and Dot on Gemini (2026-12-09, local candidate)

Branch `claude/dot-gemini`. Owner decisions 2026-12-09.

- Writing in the support chat is for paid plans (Starter, Pro, Business, by
  purchase or admin trial; the stored plan only). The free plan (Basic) still
  reads its conversation, but `POST /support/chat/messages`, `/images`,
  `/typing` and `/handoff` answer `403 SUPPORT_CHAT_PAID_PLAN_REQUIRED` with a
  Thai `message` naming `postdee.support@gmail.com`, so app builds from before
  this change show a clear reason. A plan that cannot be read does not lock the
  member out (`modules/supportChat/supportChatAccess.ts`).
- `GET /support/chat` adds `access: { canSend, supportEmail, reason? }`;
  without it the app treats the chat as open.
- `SUPPORT_BOT_PROVIDER=gemini` (`modules/supportBot/geminiSupportBotProvider.ts`)
  runs Dot on the existing `GEMINI_API_KEY`: `GEMINI_SUPPORT_BOT_MODEL`
  (default `gemini-3.5-flash-lite`) with one try on
  `GEMINI_SUPPORT_BOT_FALLBACK_MODEL` (default `gemini-3.1-flash-lite`,
  `none` = off) inside the same 20-second limit. JSON schema output, the key
  in a header, turns in a row joined for Gemini.
- Dot's prompt now asks for the tone of a friendly person on the team (short
  plain sentences, no lists or emoji, one question when unclear) and forbids
  claiming to be a person; asked, it says it is the AI helper and offers the
  team. Its facts add that the chat is for paid plans and free members email.
- Admin console: the Dot card names the configured AI and explains the paid
  chat rule. Terms of Service 1.3 (both languages) say the same.
- No database migration. Staging: set `SUPPORT_BOT_PROVIDER=gemini` and switch
  Dot on in `/admin`. Production needs the owner's approval for the deploy and
  the variable; installed app builds show the Thai 403 message until the new
  build with the email panel reaches them.

## Business monthly post limit and extra account set caps (2026-12-09, local candidate)

Branch `claude/business-700-and-extra-set-caps`. Owner decision 2026-12-09.

- `monthlyPostUnitLimits.BUSINESS` is 700 (was `null`, unlimited, since
  2026-11-24). The billing status keeps its shape: Business now answers
  `unlimitedPosts: false`, `monthlyPostLimit: 700`, `baseMonthlyPostLimit:
  700` and a numeric `remainingPostsThisMonth`; Business posts get the
  monthly-quota refusal and use leftover add-on credits like Starter and Pro.
- New `maxExtraAccountSetsByPlan = { BASIC: 0, STARTER: 0, PRO: 1, BUSINESS: 5
  }`. Bought sets count up to the plan's cap; the buying cap is the lower of
  the effective plan's and the purchased plan's cap (an admin trial never
  raises it).
- Billing status adds `extraAccountSetsByPlan` only while extra sets are on.
- `GET /billing/extra-account-sets` (and the refresh answer): new
  `ineligibleReason` `PLAN_LIMIT` (order `DISABLED`, `BASIC_PLAN`,
  `TRIAL_ONLY`, `PLAN_LIMIT`, `SALES_CLOSED`, `AT_MAXIMUM`); `maxSets` =
  1 + cap and `maxBoughtSets` = cap (were always 10 and 9); new
  `maxBoughtSetsByPlan`; `products` list only quantities up to the buying cap;
  `boughtSets` = min(`paidSets`, cap). `extraSetsPurchasable` in the
  connections answer is false on Starter; `accountSetMax` stays 10.
- Products `postdee_extra_sets_6_monthly` ... `_9_monthly` are no longer
  offered; `productIds` still lists the whole catalog.
- Older apps map the unknown `PLAN_LIMIT` reason to "cannot buy right now".
- No database migration and no new environment variable. Production needs an
  owner-approved API deploy; installed app builds already read the server's
  numbers for quotas, and a new app build is needed to show the new plan lines.

## Post send groups (2026-12-08, local candidate)

Branch `claude/post-send-group`. Owner decision 2026-12-08: a send that the
app splits into one post per channel (a clip trimmed for some channels, or
channels with their own times) shows as one row in post lists when the
channels go at the same time.

- `POST /posts` accepts optional `sendGroupId` (same characters as
  `clientRequestId`, 1-128). The post keeps it in the new nullable
  `Post.sendGroupId` column and every post read returns it. It is display
  only and not part of the publishing intent: a replay with another or no
  group answers with the accepted post and its own group.
- New error `400 INVALID_SEND_GROUP_ID` for a malformed value; nothing is
  created. `null` or a missing field means no group.
- Migration `20261208180000_post_send_group` adds one nullable `TEXT` column.
  Existing posts keep `NULL` and read without the field; nothing is
  backfilled, so posts sent before this change stay separate rows.
- Compatibility and deploy order: API first, then the app. Older apps never
  send the field and ignore it in responses. A new app talking to an older API
  sends the field, which the older API ignores, so lists simply show separate
  rows as before.

## Free-plan refusal alerts, TikTok draft push, scheduled media URLs, Store link page fixes and English service notices (2026-12-08, local candidate)

Pre-launch audit group B, items B16-B22, on branch `claude/launch-audit-group-b2`.

- B16: a PostPeer `401` in the in-process scheduler is a provider refusal
  (`PUBLISH_PROVIDER_UNAUTHORIZED`, 10-minute pause) instead of failing every
  free post. Administrators get a `team_publishing_paused` push
  (`publisher: FREE_PLAN | ALL`) when free-plan refusals stop posts: at once for
  used-up credits or a refused key, after 30 minutes for `503`/`429`, at most
  once per reason per hour (`workers/providerRefusalAlerts.ts`). Concurrency (4,
  `PUBLISH_MAX_CONCURRENT`) unchanged.
- B19: a scheduled PostProxy row's signed video URL and Instagram `cover_url`
  live until its time plus 24 hours, capped at 7 days, as a safety net in case
  PostProxy reads media late. Posts sent now keep 1 hour. A real post scheduled
  hours or days ahead is still untested (owner-only).
- B20: a `PUBLISHED` or `PARTIAL_PUBLISHED` push for a TikTok inbox draft tells
  the member the video is in TikTok as a draft and to open TikTok to post it.
- B18: Store link slugs with capitals answer `301` to the lowercase address;
  missing pages are a styled `text/html` 404 in the visitor's language; published
  pages carry Open Graph and Twitter preview tags (`og:url`/`og:image` only with
  `PUBLIC_STORE_LINK_BASE_URL`). Store link browser checks: see the PR.
- B22: `ServiceIncident` gains nullable `titleEn` and `messageEn` (migration
  `20261208103000_service_incident_english`, both or neither); the admin form
  takes them, `GET /support/status` returns them only as a pair, and the app
  shows them to members whose app language is not Thai.
- No new environment variable or route. Deploy the API (migration) before any
  app build that reads the new fields; installed builds keep working.

## postdee.link front page, legal page header, Store link footer and support helper facts (2026-12-08, local candidate)

Pre-launch audit polish (group C) on branch `claude/launch-audit-group-c`.

- C19: on the short-link host, `GET /` and `HEAD /` now answer `301` to
  `https://postdee.app/` (`Cache-Control: public, max-age=3600`) instead of the
  older Thai-only page (`apps/api/src/modules/legal/officialWebsite.ts`). Store
  pages, the legal pages and `/account-deletion` are unchanged there. The
  legal pages get a header whose "PostDee" name links to postdee.app and a
  "back to the PostDee home page" link. The Store link page footer line
  ("Create your Store link with PostDee", seven languages) links to
  postdee.app in a new tab; the Store link browser checks passed (910).
- C1: customer text on the server says "ลิงก์ร้าน" / "Store link": the account
  deletion page, the Store link page footer and not-found text, the
  `LINK_IN_BIO_UNAVAILABLE` message ("ระบบลิงก์ร้านยังไม่พร้อม…") and the
  admin console's account-deletion summary. The Privacy Policy and Terms
  changed only the feature name, so they stay version 1.1, effective
  8 December 2026; `legalDocuments.generated.ts` was regenerated.
- C22: the support helper's knowledge (Dot, still off by default) now says
  paid plans are monthly only, Threads is the fifth channel on paid plans
  (500-character captions, videos up to 5 minutes), extra credits are not
  sold, and the free plan posts to TikTok and YouTube Shorts only.
- No migration, no new environment variable, no new route or error code.

## Free-plan posts no longer stuck "sending" or wrongly failed (2026-12-08, local candidate)

Pre-launch audit fixes B2 and B3 on branch `claude/launch-audit-group-b`.
Free (Basic) members post through PostPeer in the in-process scheduler. A
restart in the middle of a publish left the post `PUBLISHING` forever with no
push (B2), and a platform PostPeer was still processing after the two-minute
poll was failed as "could not be confirmed" even though it usually went out a
little later (B3).

- PostPeer's post id is saved (`PlatformPublish` `PUBLISHING` row with
  `providerPostId`) before the poll. A poll that runs out leaves the platform
  and the post `PUBLISHING`; a background check reads PostPeer's status with
  `GET` only (1 minute after, then every minute for 15 minutes, every 5 minutes
  until 2 hours, every 10 minutes after) and records the usual result; no
  final status within 24 hours ends as "could not be confirmed" with the unit
  kept. One push per post when every platform is final.
- A free post still `PUBLISHING` more than 15 minutes after its claim is
  finished at startup and on the same pass: platforms without a saved id end
  as "could not be confirmed" (unit kept), the rest follow the check. A post
  claimed 24 hours or more earlier ends without a push.
- `502` and `504` from PostPeer's create call are unknown outcomes (unit kept,
  never resent) instead of sure failures.
- The result push of a post with "could not be confirmed" destinations is
  titled "Post not confirmed" and asks the member to check those apps before
  posting again, in all seven push languages, instead of saying the post
  failed.
- No migration; existing columns and indexes are reused. PostProxy and the
  BullMQ worker are unchanged. Checked with tests and mocks only; no real
  PostPeer account was used.

## Paid plan kept through the store grace period after a failed renewal (2026-12-08, local candidate)

Pre-launch audit fix on branch `claude/launch-audit-group-a`. When a paid
member's Google Play renewal payment failed, Google kept the subscription
active for the base plan's 7-day grace period, but `POST
/billing/revenuecat/webhooks` answered RevenueCat's `BILLING_ISSUE` with
`202 REVENUECAT_EVENT_NOT_ACTIONABLE`. Once the stored `currentPeriodEnd`
passed, the member read as Basic, and the PostProxy schedule guard cancelled
their scheduled posts (`PAID_PLAN_REQUIRED`) although Google still gave
access; a later `RENEWAL` brought the plan back but not the cancelled posts.

- **New behaviour.** The handler reads `grace_period_expiration_at_ms`. A
  main-plan `BILLING_ISSUE` whose grace end is still in the future is
  actionable (event `id`, `event_timestamp_ms`, environment, store, owner lock
  and member checks as for other actionable events). With a subscriber lookup
  configured it reconciles from a fresh snapshot (its access end includes the
  grace period); without one (`REVENUECAT_REST_API_V1_KEY` unset) the event
  only moves the period end of the plan the member already holds from
  `revenuecat:<uid>` out to the grace end. The fallback is a new
  `onlyExtendStoredPeriod` option of `SubscriptionStore.applyRevenueCatEvent`
  (memory store and Prisma repository): it checks, in the same transaction as
  the per-user RevenueCat event order, that the row is `ACTIVE`, on the same
  plan and billing id, with a known earlier period end; otherwise it writes
  nothing and does not move the event order. So a billing issue never gives,
  upgrades or revives a plan, never shortens access, and a late one cannot undo
  a newer `EXPIRATION`, refund or cancellation result. Business follows the
  same path (the snapshot with a lookup, the guarded fallback without one), so
  a lower-plan billing issue for a Business member changes nothing and is not
  answered `502`.
- **Unchanged.** A `BILLING_ISSUE` without a grace end, with `null`, or with a
  past one is still `202 REVENUECAT_EVENT_NOT_ACTIONABLE`. `EXPIRATION` at the
  grace end still ends the plan, and `RENEWAL` restores it as before. Extra
  account set `BILLING_ISSUE` events still go to their own handler before the
  plan branch and never touch the plan's event order. Response shapes are
  unchanged.
- **Not changed (left for a decision).** No tolerance after the stored period
  end was added: `getPlan` still drops an `ACTIVE` row to Basic at exactly its
  `currentPeriodEnd`, which `businessEntitlements.test.ts` pins, so a
  `RENEWAL` or `BILLING_ISSUE` webhook that lands minutes after the period end
  still leaves a short window as Basic.
- **Compatibility and deploy.** No migration and no new environment variable.
  No Mobile change; installed builds keep reading `GET /billing/subscription`.

## Capacity alert push mode, and a stand-in body for stickers and pictures (2026-12-07, local candidate)

Two side effects of the 2026-12-05 Production deploy of `e725e2ea`, fixed
after the owner's "เริ่มไล่แก้ไขเลย":

- **Capacity alert pushes could not be turned down.** New owner-only
  `POST /admin/api/capacity/alert-push` with exactly `{ mode }` (`ALL`,
  `PROBLEM_ONLY` or `OFF`), and `alertPush: { mode, updatedAt }` in
  `POST /admin/api/capacity/report`. The alert monitor reads the mode once per
  run: `OFF` sends nothing, `PROBLEM_ONLY` skips WATCH checks before they are
  recorded as pushed, and a run whose mode cannot be read sends nothing. Only
  the phone push changes; the capacity and health pages show every level. A
  change is logged with the existing `CAPACITY_SETTINGS_SAVE` kind (id
  `capacity-alert-push:v<n>`, one change `alertPush.mode`, no `version`).
- **Storage and migration.** The mode is a second `AdminCapacitySetting` row
  (id `alertPush`), not a key of the `global` row, because code from before
  this change checks the `global` row strictly and would read the starting
  values (every plan on sale) after a rollback. Migration
  `20261207110000_admin_capacity_alert_push_row` widens the table's id check
  to `global` and `alertPush`; it changes no data. Deploy order: the
  migration runs before the API starts, as usual; older API code keeps working
  with it. The opt-in suite `capacity.database.test.ts` failed on the new row
  before the migration and passes after it (fixture on port 55491).
- **Stickers and pictures showed as an empty bubble in app builds from before
  PR #470** (Play builds up to 2014), when the same member had sent them from a
  newer app or the website. Only members send stickers and pictures; the admin
  console sends text only. The member view (`GET /support/chat` and the two
  send routes) now carries a short emoji stand-in as `body` for `STICKER` and
  `IMAGE` messages. Apps that read `kind` ignore it, so no app change and no
  client header is needed, and Play build 2015 is unaffected. The stored body
  stays empty; the admin view, thread previews and the retry check are
  unchanged.
- **App (next store build after 2015).** A tap on a `team_capacity_alert` push,
  from the system tray or the in-app list, opens `<API base URL>/admin` in the
  phone's browser. No new text.

## Free plan welcome credits replace Basic's monthly posts (2026-12-07, local candidate)

Owner decision 2026-12-07: Basic (the free plan) no longer gets 3 post units
every UTC month. After phone verification a Basic member gets, once, 5 post
units and 5 AI caption credits for 30 days; one grant per phone number (also
after account deletion) and one per account. The contract is in `API.md`,
"Free plan welcome credits (2026-12-07)".

- **Billing.** `GET /billing/subscription` adds `subscription.freeWelcome` for
  every plan (`postUnits`, `aiCaptions`, `days`, `status`
  `NOT_APPLICABLE | PHONE_REQUIRED | ACTIVE | EXPIRED | PHONE_ALREADY_USED`,
  `startedAt`, `expiresAt`, `remainingPostUnits`, `remainingAiCaptions`). For
  Basic, `monthlyPostLimit`, `baseMonthlyPostLimit`, `monthlyAiCaptionLimit`,
  `remainingPostsThisMonth`, `availablePostUnits`, `canUseFreePostQuota` and
  `canUseAiCaptions` follow the grant (5 or the remainder while `ACTIVE`, else
  0); `usedPostsThisMonth` counts the grant's window. Paid plans are unchanged.
  A grant read failure is reported and answered as `NOT_APPLICABLE` with
  nothing usable; the route never fails on it.
- **Posts.** Basic's `POST /posts` allowance is the grant, counted over posts
  created inside `[startedAt, expiresAt)` (a new `quotaWindow` on the post
  store's count and create, both stores, same atomic check); `402
  POST_LIMIT_REACHED` adds `freeWelcomeStatus` and no longer says "per month".
  New `503 FREE_WELCOME_UNAVAILABLE` when the grant cannot be read.
- **Captions.** `POST /captions/generate-from-clip` and the cancel-before-sending
  charge accept Basic with an `ACTIVE` grant (`AUDIO_WITH_FRAMES`, Standard 1 /
  Smart 2, `monthKey` `"free-welcome"`, never add-on credits; the welcome
  reservation also takes the active-owner lock). Other Basic members get the
  existing `402 PAID_PLAN_REQUIRED` plus `freeWelcomeStatus`. `GET
  /captions/quota` reports the welcome pool for Basic (`addonRemaining: 0`,
  `quota.expiresAt` while active) and adds `freeWelcome`. `POST
  /captions/generate` stays paid-only.
- **Admin and Dot.** The admin member detail counts AI caption usage by time in
  the UTC month instead of `monthKey`, so welcome credits show. Dot's product
  facts describe the welcome grant instead of Basic's monthly numbers.
- **Data.** Migration `20261207100000_free_welcome_grant` adds the
  `FreeWelcomeGrant` table (`phoneHash` primary key, `userId` unique and
  nullable with `onDelete: SetNull`, `startedAt`, `expiresAt`,
  `postUnitsGranted`, `aiCaptionsGranted`, `createdAt`). Additive; existing
  members have no row and claim on first sight. The phone code is an HMAC
  keyed by an HKDF subkey of `REVENUECAT_WEBHOOK_AUTH_TOKEN`; no new
  environment variable. The memory store keeps the row and drops its owner on
  account deletion.
- **Compatibility and deploy order.** API first (the migration runs before the
  new code), then Mobile. Installed builds read the legacy fields and see 5
  free units (then the remainder) instead of 3 a month, and 0 once the grant
  ends; they already handle `POST_LIMIT_REACHED` and `PAID_PLAN_REQUIRED`.
  Existing Basic tests that asserted 3 a month now assert the welcome grant.
- **Not verified.** No PostgreSQL run of the new repository (unit tests use a
  fake delegate); no real Firebase phone token; no device check.

## AI caption ceiling raised to 64 (2026-12-07, local candidate)

Owner request: upgrading the Render API instance should raise how many AI
captions run at once with no code change. The memory-based sizing from
2026-11-28 stopped at 16, so the 2 GB and 4 GB instances both got 16.

- `captionSlotsMax` is now 64: unset `AI_CAPTION_MAX_CONCURRENT` gives
  3 on 512 MB (unchanged, what Production and Staging run today), 22 on 2 GB,
  48 on 4 GB and 64 from about 5.4 GB. The setting itself accepts 1–64.
- Why 64: Google AI Studio (read 2026-12-07) shows the Production Gemini
  project on Tier 1 with 4,000 requests and 4 M input tokens per minute for
  each caption model (Standard, Smart and the backup model have separate
  quotas). The 28-day peak was 5–9 requests and 34K–42K tokens per minute,
  about 5,000–8,500 tokens per request. If every caption were a 10 s
  Standard one, 64 slots would send about 384 requests a minute, about 80% of
  what 4 M tokens carry at the high end.
- No route, field or error code changed. Instances keep 3 slots until their
  memory grows.

## Social connection trace keeps what PostProxy said (2026-12-06, local candidate)

Owner report: connecting YouTube Shorts with a Google account that has no
YouTube channel ends with nothing saved, and neither connection provider
documents an answer for it (the app now tells the seller to create a
channel, PR #513). To learn which answer PostProxy gives:

- The `return` trace line adds `providerErrorCode`, the return URL's
  `error_code` when it is not one PostDee knows (`providerError` is then
  `unknown`); before, only `unknown` was logged.
- A `refresh` line that ends `pending`, `provider_failed` on an inactive
  profile with a reason, or `no_new_integration` while the group holds a
  profile for the platform adds `providerProfileStatus` and
  `providerInactiveReason`.
- Both codes are logged only when they look like a code (at most 64
  letters, digits, `_`, `.` or `-`), otherwise as `unreadable`; the return
  route is public. Nothing is stored and no response changes.
- Files: `socialConnectionTrace.ts` (`traceProviderCode`),
  `postProxyConnectionFlow.ts`, `socialConnectionRoutes.ts`, the fake
  PostProxy client's `inactiveReason`, and four tests in
  `postProxyConnections.test.ts`.

## Post-result pushes name the failed channels (2026-12-06, local candidate)

The owner's case: a free-plan post where TikTok went out and YouTube Shorts
failed got a push that said only "some channels".

- A `PARTIAL_PUBLISHED` or `FAILED` publish-result push now names one to
  three failed destinations in its text, in all seven push languages, for
  example "YouTube Shorts ส่งไม่สำเร็จ แตะเพื่อดูรายละเอียด"; titles are
  unchanged.
- The in-process and BullMQ worker passes the platforms whose result is
  `FAILED`; the PostProxy settler passes its `FAILED` rows, except when every
  failure is `PAID_PLAN_REQUIRED`. A scheduled post whose plan ended, a thrown
  publish error and four or more failed destinations keep the generic text.
- `data` (`type`, `outcome`, `postId`, `userId`) is unchanged. No route,
  schema, env or app change. The reference is in `API.md`, under the
  publish-result push paragraph.

## Paid posts: a platform that reports a failure gets its post credit back (2026-12-06, local candidate)

The owner asked whether paid plans also return the credit of a failed post,
heard the answer (only failures before the platform got the post, plus a
YouTube upload limit), and approved ("แก้เลย") returning it when the
platform itself reports the failure.

- PostProxy `platform_post.failed`, and a `failed` result read back by the
  reconciler, now mark the row `refundable` on every platform, so the settler
  returns the unit once (before: only a YouTube upload limit, decision
  2026-11-28). The YouTube upload-limit message is unchanged.
- TikTok direct (`TIKTOK_PUBLISHER=direct`, not switched on anywhere): a
  `FAILED` publish status from TikTok returns the unit too.
- Still kept: `deleted` and `pending_deletion` read back by the reconciler
  (the post may have been live) and any result unconfirmed after 72 hours.
- Side effect, by design: such a failed platform no longer makes its post a
  delivery record, so a post whose other platforms still wait can be
  cancelled whole, and the failed platform can be removed.
- No schema, route, env or app change. Posts that failed earlier are not
  corrected. The reference is in `API.md`, "Post units for platforms that were
  never sent".

## Failed platforms of free-plan posts get their post credit back (2026-12-06, local candidate)

Owner report 2026-12-06: a free (`BASIC`) post to TikTok and YouTube Shorts
published on TikTok and failed on YouTube (the provider's shared YouTube quota),
yet both post units stayed spent. Free posts go through the in-process
publisher (PostPeer, `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`), which never
returned a unit; only PostProxy posts did. Owner rule: a post credit is spent
only on a post that went out.

- The in-process scheduler and the BullMQ worker now return the unit of every
  platform that failed for sure, using the PostProxy refund step
  (`refundProviderPlatform`, `Post.refundedPlatforms`): a provider or local
  failure, a provider refusal that ended the post, a scheduled post failed with
  `PAID_PLAN_REQUIRED` (before: "not refunded"), and a post that ends before any
  provider call. An unknown outcome and a failure after a provider call keep
  their units, since the post may be live.
- The platform result shows `refunded: true`, so the app already says the
  credit was returned; the monthly count, `usedPostsThisMonth`, the daily
  per-platform limit and the admin console's `refundedPostUnits` follow.
- No schema, route or app change. Posts that failed before this change are not
  corrected.
- The reference text is in `API.md`, "Post units of failed platforms".

## AI caption on-screen language: English as the default, not as the rule (2026-12-04, local candidate)

The change below was measured on Staging too (4 runs). English text on
screen came back in English twice out of two, but the Tagalog text came back
in English twice out of two: Standard obeys a named language and ignores the
exception. The new `languages` trace field showed the same for all four
requests: `onScreen: "en"`, `rule: "on_screen_english"`, `written: "en"`.
So the evidence stage still labels the Tagalog text English, and the choice
has to be made by the writing stage without a named language.

- The writing and audit stages get the first instruction back (use the
  language of the sentences on screen; another language with English words
  mixed in keeps that language), which gave Tagalog twice out of two.
- What made that version write English text in Thai was the default of the
  writing prompts: the app language, plus a caution against choosing
  English because of brand names. For a clip without speech whose on-screen
  text is labelled `en`, the default is now English and the caution is left
  out. Every other clip keeps the app language and the caution.

No request or response field, price or number of AI calls changes. Tests in
`captionQualityGuards.test.ts`. Reference: `API.md`, "Caption quality guards
(2026-12-04)", "On-screen text labelled English".

## AI caption on-screen language: English named with an exception (2026-12-04, local candidate)

The change below was measured on Staging the same evening (5 runs, emulator
build 12315). Tagalog text on screen came back in Tagalog twice out of two,
but a clip with only English text on screen was refused twice out of two
(uncharged template, trace result `grounding_failed`). Before the change it
got English captions. The instruction "use the language of the text on
screen" does not name a language, so the writing stage's general rule won
(the app language unless sure of another, and never English because of
brand-like words), Standard wrote Thai, and the new script guard refused it.

- For a clip without speech whose on-screen text is labelled `en`, the
  writing and audit stages are now told the language is English, with one
  exception: sentences in another Latin-script language with English words
  only mixed in keep that language. The script guard is unchanged.
- The `AI caption trace` line gains `languages`: per model, the language
  codes the evidence stage reported (`spoken`, `onScreen`), the `rule` that
  fixed the caption language and the language the writing stage declared
  (`written`). Codes only; the earlier checks could not tell which rule
  applied to a request.

`POST /captions/generate-from-clip` keeps its request and response shape,
its prices and its three AI calls. Tests in `captionQualityGuards.test.ts`
and `captionTrace.test.ts`. Reference: `API.md`, "Caption quality guards
(2026-12-04)" and "Caption trace log".

## AI caption re-run fixes: on-screen language and the clip's look (2026-12-04, local candidate)

The quality guards and the search wording below were measured again in the
Staging app (emulator build 12315, the same 15 clips, 39 Staging credits, 31
saved results). Most items improved, and two things got worse or appeared.
`POST /captions/generate-from-clip` keeps its request and response shape, its
prices and its three AI calls.

- Tagalog text on screen came back as English captions three times out of
  three (before the guards it was Tagalog). The evidence stage labels a
  Tagalog sentence with English words in it `en`, and the new on-screen
  language rule then forced English. For a clip without speech whose
  on-screen text is labelled `en`, code now fixes only the script: the
  writing and audit stages choose the language of the sentences on screen
  and declare it, and a text in another script is still refused. Every other
  label fixes its language as before. The evidence prompt asks for the
  sentence's own language code when English words are mixed in.
- One Standard caption ended with a description of the frame ("dark text on
  a light background"). The writing rules now forbid describing how the clip
  looks.

Measured and unchanged by this record: Standard still misreads one Thai word
on screen ("เดรสลินิน" as "เดรสสลิม", three of three; Smart reads it
correctly), Smart still returns one to three hashtags for some clips, and a
"longer" caption with soft selling is still about 275 characters. The backup
model of Standard started on 22 of 23 requests before the guards and 21 of
23 after, so the guards did not add model calls; the first stage of Standard
takes longer than the 8-second backup timer for these clips either way.

Tests in `captionQualityGuards.test.ts`. No schema, environment or app
change. Reference: `API.md`, "Caption quality guards (2026-12-04)",
"On-screen text labelled English".

## AI caption search wording and hashtags (2026-12-04, local candidate)

The owner then asked about search (SEO) in the captions the phone app writes.
Reading the same 32 live captions for search showed a sound base: the topic
word sits in the first sentence, hashtags are on topic, in the caption
language and follow local habits, and there are at most five (Instagram has
capped a post at five since December 2025). It also showed four weaknesses,
and the owner approved fixing them on Staging. `POST
/captions/generate-from-clip` keeps its request and response shape, its
prices and its three AI calls.

- Standard wrote hashtags nobody searches for ("#ของถูกและไม่ดี",
  "#เผ็ดระดับ3"): the writing rules now ask for 3–5 hashtags that are real
  search terms (product type, content category, brand or model, place),
  specific before broad, never a sentence, opinion or made-up phrase.
- Smart returned one or two hashtags for some clips, and channel captions one
  or two each: the rule above asks for at least three, each channel follows
  it too (Threads keeps one topic tag), and code fills a channel that still
  has fewer than three from the shared `hashtags` list.
- The two tiers spelled one product word differently: the rules ask for the
  spelling people commonly search, the same in every field; brand names,
  model names and on-screen text keep the clip's spelling.
- The main search word must be in the first sentence of every text.

New file `apps/api/src/modules/captions/realClipCaptionHashtags.ts`; tests in
`captionQualityGuards.test.ts`. No schema, environment or app change. The
effect on real captions is not measured yet: the re-run of the 15 test clips
waits for the phone. Reference: `API.md`, "Caption quality guards
(2026-12-04)", "Search wording".

## AI caption quality guards (2026-12-04, local candidate)

After the split-set caption fix the owner asked whether AI captions follow
sound caption-writing principles for many kinds of clips and countries. A
live check in the Staging app on a phone (build 10320, 32 captions over 15
synthetic clips in 10 languages, both tiers, 39 Staging credits) found the
core rules working: facts and prices match the clip, an instruction planted
in the clip is ignored, a blank clip is refused without a charge, and a
chosen output language was right five times out of five. It also found seven
weaknesses, six of them in Standard, and the owner approved fixing them
("งั้นแก้เลย"). `POST /captions/generate-from-clip` keeps its request and
response shape, its prices and its three AI calls.

- A main `caption` past the length guard becomes the longest option that
  fits (Standard wrote 226 characters of English against the 150 limit); the
  audit is told which texts are past the guard and how long they are; the
  writing rules gain a word budget for languages that space their words.
- Every text keeps the clip's main drawback, and no praise or value judgement
  the clip did not state is added ("game-changer", "ราคาแค่").
- The evidence stage copies on-screen text letter by letter (Standard read
  "เดรสลินิน" as "เดรสสลิม" twice) and reports the language of the text the
  creator added. A clip without speech now gets that language by a rule in
  code instead of by chance (Vietnamese, Tagalog, Spanish and Arabic text had
  given that language; Japanese, Portuguese, Indonesian and English text had
  given Thai, the app language).
- Automatic mode checks the script for every catalog language, not only Thai
  and English: a Thai caption labelled `ja`, `vi` or `ar` is refused.
- A hashtag or keyword with letters of a third script is dropped (`#สกิน케어`),
  and a brand hashtag that joins the words the clip shows apart is kept
  (`#NovaSoundPro` for "NovaSound Pro").

New file `apps/api/src/modules/captions/realClipCaptionScripts.ts`; tests in
`captionQualityGuards.test.ts`. No schema, environment or app change.
Reference: `API.md`, "Caption quality guards (2026-12-04)".

## Plan sales limits on the member API (2026-12-04, local candidate)

`GET /billing/subscription` gains `businessPlanOffered` (the Business
environment gate that `businessPlanAvailable` used to be) and `planSales`:
for each of `STARTER`, `PRO`, `BUSINESS` and `EXTRA_ACCOUNT_SETS`,
`{ open, reason }` with `reason` `null`, `CLOSED` or `FULL`, worked out for
the caller's purchased plan (a plan the member already pays for, or a lower
one, is always open; caps and counts are never sent).
`businessPlanAvailable` is now `businessPlanOffered` and
`planSales.BUSINESS.open`, and `extraAccountSetsAvailable` follows the
extra-sets switch. `POST /billing/purchase-readiness` accepts `plan`
(`STARTER`, `PRO`, `BUSINESS` or `EXTRA_ACCOUNT_SETS`, echoed on success)
and `salesProtocol: 1`, and adds `400 PURCHASE_PLAN_INVALID`,
`409 PLAN_SALES_CLOSED` and `409 PLAN_SALES_FULL` (both carry `plan`).
Installed builds keep `409 BUSINESS_PLAN_UNAVAILABLE` for Business, and a
request without `plan` from a member who pays for nothing is refused with
`PLAN_SALES_CLOSED` (`plan: null`) only when neither Starter nor Pro is
open. The extra-sets `ineligibleReason` gains `SALES_CLOSED` (installed
builds show it as "cannot buy right now"); the refresh answer and the social
connections' `extraSetsPurchasable` follow it. The webhook, restore and
resync routes never read sales limits, so a purchase the store already
charged is never refused. New table `AdminCapacitySetting` (one row, id
`global`; additive migration `20261204100000_admin_capacity_settings`)
holds the owner's sales switches and capacity alert levels. No row means the
defaults: every plan and extra sets are open, so every request gets the
answer it got before. If the settings or counts cannot be read, members see
every product open and the error is reported to monitoring. The admin
"capacity and sales" routes come in a later change. No environment variable.
Deploy the API first; installed app builds keep working. The contract is in
the root `API.md` under "Error Code Reference",
`POST /billing/purchase-readiness`, `GET /billing/subscription` and
`GET /billing/extra-account-sets`.

## Spanish and Portuguese app languages (2026-12-03, Staging)

`APP_LANGUAGES` gains `es` and `pt`, so `POST /devices` keeps `es`/`pt` (and
reduces `es-MX`, `pt-BR` and other region tags to them) instead of storing
`en`. Pushes (publish results, support replies, the support team alert,
publishing paused, account-set cleanup and moved-account notices) have
Spanish and Portuguese text; the ones Mobile re-words match the app
catalogs (`spanishPortuguesePush.test.ts`). The public store page and its
404 answer in Spanish or Portuguese when the visitor's browser names them;
a `*` wildcard still falls back to the earlier four languages. Automatic
captions use Spanish or Portuguese as the final UI-language fallback. No
schema, migration or environment change. Deploy the API before any
Production build that offers these languages.

## Support chat stickers, pictures and typing dots (2026-12-03, local candidate)

Support messages gain `kind` (`TEXT`, `STICKER`, `IMAGE`), `sticker` and
`image { id, width, height, expired }`, and the member's thread gains
`teamTyping`. New member routes: `POST /support/chat/messages` with
`sticker` instead of `body`, `POST /support/chat/images?id=` (raw JPEG, PNG or
WebP up to 1 MB, checked by its own bytes and stripped of EXIF/GPS, XMP and
text chunks; 20 per member per 24 hours), `GET /support/chat/images/:imageId`
and `POST /support/chat/typing` (30 per minute). Pictures live under the
member's `uploads/<owner>/` prefix, are deleted by an hourly sweeper after 30
days (`expired: true` afterwards) and go at once with account deletion. Admin
console: `POST /admin/api/support/thread-state` (3-second check that also
carries the team's typing signal), `GET /admin/api/support/images/:imageId`
and `GET /admin/stickers/:id.svg`; the thread response adds `kind`,
`sticker`, `image` and `thread.memberTyping`. New error codes
`SUPPORT_STICKER_INVALID`, `SUPPORT_IMAGE_INVALID`, `SUPPORT_IMAGE_TOO_LARGE`,
`SUPPORT_IMAGE_LIMIT`, `SUPPORT_IMAGE_NOT_FOUND`, `SUPPORT_IMAGE_EXPIRED`,
`SUPPORT_IMAGES_UNAVAILABLE`, `ADMIN_SUPPORT_IMAGE_NOT_FOUND` and
`ADMIN_SUPPORT_IMAGE_EXPIRED`. Migration `20261203130000_support_chat_media`
is additive apart from relaxing the body check for sticker and picture rows;
older app builds read the same fields and only the member's own stickers or
pictures sent from a newer build show as an empty bubble there. No new
environment variable.

## Unused uploads (2026-12-03, local candidate)

- New rule "Unused uploads": a `COMPLETED` managed upload that no post of
  its owner names is recorded in `ReleasedPostMedia` 7 days after it
  completed and deleted by the released-file cleanup about a day later; a
  later post naming it gets `409 UPLOAD_MEDIA_EXPIRED`. No request or
  response shape changed. The `UPLOAD_MEDIA_EXPIRED` message is now generic
  ("The uploaded file expired and was deleted. Upload the clip again.");
  clients key on the code. Mobile drops the draft's upload receipt on that
  code. Migration `20261203120000_managed_upload_session_completed_index`.

## Audit run-4 rounds 2 to 4 (2026-12-03, merged in PR #465, on Staging and Production)

Merged in PR #465 (`79d414e1`). `DELETE /posts/:id` of a PostProxy post one
platform already received (`PUBLISHED`, or `FAILED` with its unit kept) no
longer removes it (ก7): the delivered results and their units stay, platforms
still waiting are cancelled with their units returned, and the answer is the
new `409 POST_ALREADY_PUBLISHED` with `cancelledPlatforms` and the latest
`post`; the Prisma store refuses such a removal inside its transaction for
every caller, transfers included. The scheduler starts the PostProxy work next
to the due-post loop with its own single flight, so slow PostPeer publishes of
free members never delay paid posts (ก2). A PostProxy `403` never pauses
anyone; the refused post fails as reconnect required only after five `403`s
and once another group's post went through after its first `403`, so an
account-wide refusal fails nobody before the 24-hour give-up (config item 7). A Threads `topicTag`
loses every leading `#`, not one (ต2).
Publishing readiness reports a ready Facebook row whose saved Page left its
profile as `reconnect_required` / `PROVIDER_INTEGRATION_MISSING` (ต8). Unpaged
`GET /posts` and `GET /posts?scheduled=true` return at most the 2000 newest
posts, the scheduled list still earliest first (ต13). The expired-plan
schedule guard runs one batch of 50 owners per poll, 30 seconds apart, through
a cycle started every 10 minutes (ต15). Connecting logs, as counts only, how
many listed profiles named another group (set aside, as before) and how many
had no group id (still used, since PostProxy sending the field is not
confirmed live); no contract change (config item 8). Post creation also
retries raw-query serialization conflicts
(`P2010` with `40001`/`40P01`). Sentry operations `postproxy.forbidden` and
`postproxy.sync.keepSettle` were added. A free member's post that fails before
any provider call and is retried by the in-process scheduler no longer pushes
"failed" before a retry that publishes, and pushes `FAILED` once instead of up
to four times when every attempt fails (ต14). A waiting post of the other
publishers that the database store keeps because a platform already received
it answers `409 POST_ALREADY_PUBLISHED` (empty `cancelledPlatforms`, a message
without the cancelled sentence) instead of `404`. No schema change, no migration and no
environment variable. Deploy the API first; installed app builds keep working,
because they treat a refused delete by reading the post again. The contract is
in the root `API.md` under "Error Code Reference", `GET /posts`,
`DELETE /posts/:id`, "PostProxy connections" and "PostProxy publishing".

## Account deletion review for stale owner operations (2026-12-03, merged in PR #463)

Audit run-4 finding ส2: a retained owner operation ticket could keep account
deletion failing forever. `GET /account/deletion-readiness`, `DELETE /account`
and operator deletion (`POST /admin/api/account-deletions`) now answer
`409 ACCOUNT_DELETION_NEEDS_REVIEW` when the owner holds a ticket older than
120 minutes, before any consent or `DELETING` write; a failed check answers
`503 ACCOUNT_WRITE_DRAIN_FAILED` without sealing. Mutating GET/HEAD reads
(`/auth/me`, `/social-connections`, `/billing/subscription`, `/uploads/:id`)
always release their ticket, and `SOCIAL_CONNECTION_FAILED` joins the codes
that release one. Operators list and release stale tickets with
`npm run owner-operations -- list|release --owner <id> --confirm` from a local
checkout; nothing releases them automatically. Client note (audit ก1, no server
change): the app's upload PUTs now time out on 60 seconds without progress
instead of a fixed 180-second whole-request deadline. Additive: no schema
change, no migration and no environment variable. Deploy the API first; an
older app shows its generic deletion error for the new `409`. The contract is
in the root `API.md` under `GET /account/deletion-readiness`, `DELETE /account`
and the client timeout notes.

## Admin member search, member notes, unified history and the admin action log (2026-12-03, merged in PR #462)

Admin console batch 3. New owner and viewer routes, all installed through the
`AdminApiExtension` mechanism: `POST /admin/api/directory/search` (filters on
plan, trial, last activity, channels, posts, payment problems, notes and
sign-up days; keyset pages of 50, a total capped at 10,000);
`POST /admin/api/directory/export` (owner with a recent sign-in; the whole
filtered set as CSV up to 50,000 members, refused above that after one capped
count with `409 ADMIN_EXPORT_TOO_LARGE`, and sent only after a `MEMBER_EXPORT`
row is written to the admin action log); `POST /admin/api/notes/list`, `/add`
and `/delete` (internal member notes, 1-1,000 characters, 100 per member; a
viewer deletes only their own notes); and `POST /admin/api/history/list`
(trial audits, account deletion records and the action log merged newest
first). The built-in store page takedown, incident, Dot switch and cost
settings routes now also write the new `AdminActionLog` table, best effort; a
note and its log row are written in one transaction. New error codes
`ADMIN_EXPORT_TOO_LARGE`, `ADMIN_DIRECTORY_UNAVAILABLE`, `ADMIN_NOTE_INVALID`,
`ADMIN_NOTE_LIMIT`, `ADMIN_NOTE_NOT_FOUND`, `ADMIN_NOTE_FORBIDDEN`,
`ADMIN_NOTES_UNAVAILABLE` and `ADMIN_HISTORY_UNAVAILABLE`. Additive migration
`20261203100000_admin_notes_action_log` (the `User(createdAt, id)` index, the
`AdminMemberNote` and `AdminActionLog` tables, both cascading with the member,
and a backfill of past notices, the last Dot switch and the last cost settings
save) runs before the API starts; no environment variable and no Mobile
change. The contract is in the root `API.md` under "Admin Console".

## Admin revenue, growth and system health routes (2026-12-03, local candidate)

Three read-only routes back three new admin console pages, all installed
through the `AdminApiExtension` mechanism. `POST /admin/api/revenue/report`
(owner only, any JSON object, no filters) returns the estimated monthly revenue
of the plans in force and the extra account sets at Thailand reference prices,
revenue by plan, renewals due within 7 and 30 days, plans that ended in the
last 30 days without coming back, and admin trial conversion; it prices with
the cost and profit settings, which the cost and revenue routes now share.
`POST /admin/api/growth/report` (owners and viewers, `{}` or `{ days: 30 | 90 }`)
returns counts only: member totals, sign-up and activity windows, a daily
series, the onboarding steps, 8 sign-up weeks, plans, channels, devices and
languages. `POST /admin/api/health/report` (owners and viewers, exactly `{}`)
returns ten checks with levels `OK`, `WATCH` or `PROBLEM`, delivery results by
platform over 24 hours and 7 days, the most common failure reasons and three
info lines, read only from PostDee's own database. New error codes
`503 ADMIN_REVENUE_UNAVAILABLE`, `503 ADMIN_GROWTH_UNAVAILABLE` and
`503 ADMIN_HEALTH_UNAVAILABLE`; a bad body is `400 ADMIN_FILTER_INVALID` and a
viewer calling the revenue route gets `403 ADMIN_OWNER_REQUIRED`. Additive; no
migration and no environment variable. The contract is in the root `API.md`
under "Admin Console".

## Post stats 90-day range (2026-12-02, local candidate)

`GET /post-stats/summary` and `GET /post-stats/posts` accept `range=90d` besides
`7d` and `30d` (owner request). The comparison period is the 90 days before.
The summary answer gains `ranges` (`["7d", "30d", "90d"]`), so the app shows
the 90-day button only for a server that answers it; an older server sends no
list and the app keeps 7 and 30 days. The invalid-range message is now
`range must be one of 7d, 30d, 90d`. Reads still stop 30 days after a post is
published, because PostProxy stops refreshing its numbers then; a 90-day range
therefore sums each post's first-month gains. Threads now sorts after Facebook
in `platforms` (it sorted first before). Additive, no migration; deploy the
API before the app.

## Admin cost and profit routes and admin extensions (2026-12-02, local candidate)

Two owner-only routes back the new admin console page "ต้นทุนและกำไร":
`POST /admin/api/costs/report` (`{ month? }`, `YYYY-MM` from `2026-01` to the
current UTC month) returns the month's estimated cost, net revenue, profit,
per-plan figures, cost lines, posting-provider capacity, break-even and the 20
members with the highest usage cost; `POST /admin/api/costs/settings`
(`{ expectedVersion, settings }`) saves the owner-typed amounts with an
optimistic version. New error codes `400 ADMIN_COSTS_INVALID`,
`409 ADMIN_COSTS_CHANGED` and `503 ADMIN_COSTS_UNAVAILABLE`; a bad month is
`400 ADMIN_FILTER_INVALID` and a viewer gets `403 ADMIN_OWNER_REQUIRED`. Both
routes are installed through the new `AdminApiExtension` mechanism, after every
built-in `/admin/api` route. `GET /admin/assets/:name` now serves any
`admin(-[a-z]+)?.(js|css)` file that exists (for example `admin-costs.js`).
Additive migration `20261202120000_admin_cost_settings` (`AdminCostSetting`, one
row); no environment variable, and `ADMIN_COST_RATES_JSON` is unchanged. The
contract is in the root `API.md` under "Admin Console".

## Post stats top posts link their server still (2026-12-02, local candidate)

Each post in `GET /post-stats/posts` may carry `thumbnailUrl`, a short-lived
signed link to the post's server still (`Post.thumbnailS3Key`), signed the
same best-effort way as `GET /posts?includeMedia=true`: only a key in the
caller's own upload folder, a 1.5 s limit, and any failure leaves the field
out without dropping the post. The cover and the video are never linked. The
signer moved from `postRoutes.ts` into
`apps/api/src/modules/posts/optionalPreviewUrl.ts` and is shared by both
routes with unchanged behaviour. Additive; no migration (the column exists
since the server thumbnails). The app's stats screen shows the still beside
each top post and opens the post's details on a tap.

## Post stats of one account set (2026-12-02, local candidate)

`GET /post-stats/summary` and `GET /post-stats/posts` accept an optional
`accountSet` (1..10) and then count only that account set's posts; both
answers echo `accountSet`, and each ranked post carries its stored
`accountSet` when it has one. A post stored without a set counts in the
member's current primary set. A bad value is
`400 INVALID_POST_STATS_ACCOUNT_SET`. Without `accountSet` the answers are
unchanged apart from the per-post `accountSet`. No migration: the filter reads
the existing `Post.accountSet` (`20261127180000_post_account_set`). The app's
stats screen uses it for its "ทุกบัญชี / บัญชี N" choice; Home's card still
counts every set.

## Readiness note without the watermark (2026-12-02, local candidate)

The `GET /publishing/readiness` section no longer says mobile clients call it
before watermarking: the app's watermark renderer was deleted, so clients call
it before preparing the video or calling `POST /uploads`. No route, field,
error code or migration changes.

## Support chat message order (2026-12-02, local candidate)

Every support chat message (member, team or Dot) is now stamped at least 1 ms
after the newest message already in that conversation, in both the PostgreSQL
and the memory store. Message times keep milliseconds and ties sort by the
random message id, so before this a reply stored in the same millisecond as
the question (Dot with the mock provider often was) sorted before it half of
the time, and a `GET /support/chat?after=` poll whose cursor already passed
the question skipped the reply until the chat was reopened. No route, field,
error code or migration changes; the PostgreSQL store reads the thread's
`lastMessageAt` inside the existing owner-locked write transaction. Deploy
order: API only.

## Threads as a fifth destination (2026-12-01, local candidate)

New platform value `THREADS` (owner decision 2026-12-01, paid plans), posted
only through PostProxy (`SOCIAL_PUBLISHER=postproxy`, slug `threads`). Additive
migration `20261201110000_threads_platform` adds the enum value. With any other
publisher `POST /posts`, `POST /posts/daily-limit-check` and
`POST /social-connections/THREADS/connect` answer `409 PLATFORM_NOT_AVAILABLE`
(`Threads is not available yet`), and the PostPeer publisher fails a Threads
row before any provider call. `platformSettings.THREADS` is `{}` or
`{ topicTag }` (trimmed, one leading `#` removed, 1-50 characters without `.`
or `&`, else `400 THREADS_TOPIC_INVALID`) plus the usual `caption` override;
PostProxy gets `platforms.threads.topic_tag` and no cover. Captions are capped
at 500 UTF-16 units (`PLATFORM_CAPTION_INVALID`, reason
`THREADS_CAPTION_TOO_LONG`), the daily limit is 15 per account as for the other
platforms, AI captions accept `THREADS` (at most one hashtag, 1-5 platforms),
and channel presets accept `THREADS` with `settings: {}`. Connection lists and
publishing readiness show `THREADS` (last) only to a client that sends
`X-PostDee-Platforms: THREADS`, so installed builds keep their four entries.
Videos up to 5 minutes are enforced by the app; Threads reuses the Instagram
Reels file through `platformVideoS3Keys`. Deploy order: API with the migration,
then the Mobile build that sends the header and `THREADS`. Not yet verified
with a real Threads account (needs the owner's approval).
## Post stats on Home for paid plans (2026-12-01, local candidate)

Social post analytics (retired 2026-11-01) is restored as post stats for
Starter, Pro and Business (purchase or admin trial), behind the new
`POST_STATS_SYNC` (`off` default, `on`; `on` requires
`SOCIAL_PUBLISHER=postproxy`, else startup fails). Not set on any service.

- New `GET /post-stats/summary?range=7d|30d` and `GET /post-stats/posts?range=`
  (owner-scoped; `200 { available: false, reason: 'NOT_ENABLED' }` while off,
  `'PAID_PLAN_REQUIRED'` for Basic; `400 INVALID_POST_STATS_RANGE`).
- `GET /posts/:id`: additive `stats` per platform entry when on and included.
- `GET /billing/subscription`: additive `subscription.postStats { enabled, included }`.
- `GET /analytics/summary` stays `410 ANALYTICS_RETIRED`; `canUseAnalytics`
  stays `false`.
- Hourly in-process sync reads PostProxy `GET /api/posts/stats` (50 ids per
  call, at most 20 calls per run) by PostProxy's refresh rhythm (2 h to 48 h,
  6 h to 7 days, daily to 30 days, first read after one hour), keeps the last
  snapshot of each UTC day and never reads direct TikTok or PostPeer rows.
  Provider-wide failures stop the run; other errors skip the batch.
- Migration `20261201100000_post_stats` (additive): `PlatformPublish.comments`,
  `shares`, `statsUpdatedAt`, `statsCheckedAt`, index `(status, publishedAt)`,
  and table `PlatformPublishStatsDay` (cascades with its platform row).
- Deploy order: API with the migration (switch off), Mobile, then
  `POST_STATS_SYNC=on` on Staging with the owner's approval.
## Free plan on PostPeer, API foundation (2026-12-01, local candidate)

New `SOCIAL_FREE_PLAN_PUBLISHER` (`off` by default, not set anywhere) and
optional `POSTPEER_TIKTOK_APP_ID` (not set anywhere). With
`SOCIAL_FREE_PLAN_PUBLISHER=postpeer` (only with `SOCIAL_PUBLISHER=postproxy`
and `POSTPEER_API_KEY`; not with `TIKTOK_PUBLISHER=direct`) Basic members
connect and post through PostPeer, to TikTok and YouTube Shorts only, and paid
members (and the grace after a paid plan) through PostProxy. Connect, refresh,
transfer, disconnect, readiness and TikTok options follow the member's or the
attempt's provider; Basic Instagram and Facebook connects and posts answer
`403 PLAN_PLATFORM_NOT_INCLUDED`; the connection lists add `planLocked` and
`reconnectReason: "plan_changed"`; `GET /billing/subscription` adds
`subscription.freePlanPlatforms`. The scheduler runs the due-post loop and the
PostProxy work together, the outbox no longer fails PostPeer posts, group
cleanup uses the `every_set` scope, and account deletion requires PostPeer
cleanup. PostPeer TikTok connect URLs carry `appId` when
`POSTPEER_TIKTOK_APP_ID` is set. Off keeps every answer unchanged. No
migration. See "Free plan on PostPeer" in the root `API.md`.

## PostProxy empty groups deleted soon (2026-12-01, local candidate)

PostProxy support said a profile group is billed for its whole lifetime, also
while it holds no profile. Group cleanup rule 5 therefore deletes a group with
no profile whose set has no saved PostProxy account (an abandoned connect, or
every account disconnected) as soon as a later run confirms it empty, without
a warning or a push, instead of after 14 days. Sets that still have a saved
account keep the 14 days. Only with `SOCIAL_GROUP_CLEANUP=on`; `dry_run` logs
it. No response change, no migration. PostProxy also said that cycles made
only to avoid charges are pricing abuse, so nothing else is deleted early.

## PostProxy TikTok "Only me" switch (2026-11-30, local candidate)

New `POSTPROXY_TIKTOK_PRIVATE_ONLY` (default `false`, not set anywhere). For
PostDee's own TikTok app saved at PostProxy (BYOK) before TikTok audits it:
TikTok then accepts only private posts, so with the switch on TikTok entries
carry `directPostPublicOnly: false`, publishing-options offers only
`SELF_ONLY`, `POST /posts` refuses other privacy levels with
`409 TIKTOK_DIRECT_SETTINGS_INVALID`, and the outbox sends
`privacy_status: 'SELF_ONLY'`. Off keeps every answer unchanged. No migration.

## Publish-result outcome and default push sound (2026-11-28, local candidate)

`publish_result` push data now also carries `outcome`: `PUBLISHED`,
`PARTIAL_PUBLISHED` or `FAILED` (the existing publish outcome, as a string), so
an open app can play its success or needs-attention sound without fetching the
post. The other data keys (`postId`, `type`, `userId`) are unchanged. Every
push, of every type, now asks for the device's default notification sound
(`android: { notification: { sound: "default" } }` and
`apns: { payload: { aps: { sound: "default" } } }`). Before this the FCM
message carried only `notification: { title, body }` and `data`, so an iPhone
showed it silently. The phone's silent and Do Not Disturb modes still apply.

- **Compatibility:** additive. Older app builds ignore the new `outcome` key;
  the app treats a missing or unknown `outcome` from an older server as no
  outcome. Delivery, dead-token cleanup, error reporting and the sender's
  return contract are unchanged.
- **Deployment:** no new environment variable, no route change and no
  migration; deployment order between the API and the app does not matter.

## Bounded upcoming list for Home's next-post card (2026-11-28, local candidate)

`GET /posts?scheduled=true&upcoming=true` returns only the caller's waiting
(`QUEUED`) posts scheduled at or after server time minus 2 minutes, earliest
`scheduledAt` first, at most 10 (an explicit `limit` of 1-50 changes the cap).
Home used to download the owner's whole scheduled history, finished posts
included, each time it became visible, to show one card. Each post keeps the
same fields as in the full list. The handler also reads platform results and
the account-set lookup together instead of one after the other.

- **Compatibility:** requests without `upcoming=true` are unchanged. An older
  server ignores the parameter and returns the full scheduled list, which the
  app still filters by status and time, so the app sends no `limit` with it.
  `upcoming=true` with `pageSize` or `cursor` answers `400 INVALID_POST_PAGE`.
- **Deployment:** no migration and no new index; either deploy order works,
  and the saving starts once this API is deployed.

## iPhone return targets for connecting a channel (2026-11-28, local candidate)

`POST /social-connections/:platform/connect` now also accepts
`returnTarget: "ios"` and `"ios-staging"`, mapped to the same fixed app return
URLs as the Android targets (`postdee://social-connect/return` and
`postdee-staging://social-connect/return`). The PostPeer `redirectUri`, the
PostProxy return route's `302` and the direct TikTok callback's `302` use the
mapping unchanged. The iPhone app opens the connect link in the system's
in-app sign-in sheet, which closes when the page reaches that scheme; the
refresh through the authenticated API still decides what was connected.

- **Compatibility:** Android targets and requests without a target are
  unchanged. Any other value still answers
  `400 SOCIAL_CONNECTION_RETURN_TARGET_INVALID` (now also listed in the Error
  Code Reference); only its message names the new values. The trace log may
  show the iOS targets.
- **Migration:** none. `SocialConnectAttempt.returnTarget` is text; a stored
  value the running build does not know reads as no target.
- **Deploy order:** API first, then the iOS app. An iOS build against an older
  API gets the `400`, asks once more without a target and opens the external
  browser as before.
- **Not verified:** a real iPhone (sheet, return, cold start), and real-account
  connects through PostProxy or TikTok.

## Post account set for the per-account calendar (2026-11-27, local candidate)

The owner wants the Calendar split per account set ("account 1 / 2 / 3"), so
posts of different sets are never mixed. The set number was not stored on a
post, only the account snapshot (`platformTargets`). Now:

- **Storage:** new nullable `Post.accountSet` (1..10). Every post creation path
  (`POST /posts` in PostPeer and PostProxy mode; both go through
  `createWithinMonthlyLimit`, and the PostProxy outbox rows are written in the
  same transaction) stores the requested `accountSet`, else the set of the
  accounts the targets resolved to (the primary set). Posts without an account
  snapshot store nothing. Caption edits, new times, publish now, platform
  removal and cancels never change it. It is not part of the publishing intent:
  an idempotent replay answers with the accepted post's set.
- **Answers:** every public post answer adds optional `accountSet`: the stored
  value, else for a row with an account snapshot the set that holds its bound
  account now (one connection read per request, only when a post needs it),
  else the key is left out. A failed connection read leaves it out.
- **Why not in the snapshot:** `readTarget` refuses unknown keys, so an older
  API build after a rollback would refuse the targets and fail publishing.
- **Compatibility:** purely additive; no request shape or error code changes.
  Rows written by an older build after a rollback (column null) are covered by
  the derived value.
- **Migration:** `20261127180000_post_account_set`:
  `ALTER TABLE "Post" ADD COLUMN "accountSet" INTEGER;` (no backfill, no index).
- **Deploy order:** API (with its migration) first, then the Mobile build that
  filters the Calendar by set.

## AI YouTube title (2026-11-27, local candidate)

When the seller leaves the YouTube title empty, the app made one from the
caption's first line cut at 100 characters, and Thai captions (no sentence
marks) were cut mid-word. `POST /captions/generate-from-clip` now also asks the
writing stage for `youtubeTitle`, a YouTube Shorts title from the same clip
evidence (ideally at most 60 characters, never over 100, no hashtags, emoji,
`<` `>`, or prices, promotions and claims not in the clip, not a copy of the
caption's first line), for shared and per-channel requests alike. The grounding
audit sees it in the draft and may correct it; an audit that leaves it out
keeps the draft's title.

- **Compatibility:** one new optional response field. It is present only when
  valid after trimming and collapsing whitespace (not empty, at most 100
  Unicode code points, no `<` `>`, no hashtags after a leading or trailing
  hashtag list is stripped, no emoji, the caption's script rules). An invalid
  title is omitted, never `null` or `""`, and never fails the caption or
  changes its price. The uncharged template fallback never has it.
  `searchTitle` still mirrors `caption`. The request shape is unchanged; older
  apps ignore the field, and Mobile uses its first-line suggestion when it is
  missing.
- **Migration:** none.
- **Deploy order:** API first, then Mobile.

## Where a refused PostProxy account already is (2026-11-25, local candidate)

On the 2026-11-24 Staging test, PostProxy refused a TikTok account that sat in
another PostProxy group (`account_is_already_connected`), and the app said it
was linked to another PostDee account, which was not the cause. With the
PostProxy publisher that refresh answer (`409 SOCIAL_ACCOUNT_ALREADY_LINKED`,
`transferAvailable: false`) now adds `linkedTo`: `OWN_SET` with `setNumber`
when the return URL's `platform_id` matches one of the caller's own PostProxy
accounts on that platform, else `ELSEWHERE`. The id is compared only with the
caller's own accounts, so a forged id changes only the caller's own wording,
and no transfer is offered as before. Answers without `linkedTo` keep their
old meaning. Mobile names the set ("already in your Account 2") or says the
account is still connected somewhere else, with support as the last resort,
and after any failed connect attempt it now keeps the channels on screen with
the reason above them instead of hiding them until "Try again". The Account
tab also reads the plan again when Connect channels closes. No migration;
older apps keep the old message.

## Old PostPeer accounts show as needing a reconnect (2026-11-24, local candidate)

After Staging switched to `SOCIAL_PUBLISHER=postproxy`, Connect channels still
showed accounts saved through PostPeer as connected, although PostProxy cannot
post with them (only publishing readiness said `reconnect_required`). With the
PostProxy publisher, every connections list (`GET /social-connections`,
refresh, transfer) now adds `reconnectRequired: true` to such a connected
status, in the legacy list and in its account set. Reconnecting is the normal
connect for that platform and set; the PostProxy connect replaces the old
account in the same slot. Other modes and PostProxy accounts answer exactly as
before. Mobile shows the row as "reconnect before posting" with a Reconnect
button and leaves it out of the connected count. No migration.

## TikTok Direct Post through PostProxy (2026-11-23, local candidate)

With `SOCIAL_PUBLISHER=postproxy` and `TIKTOK_DIRECT_POST_ENABLED=true`,
members can choose TikTok Direct Post again. A live test through PostProxy's
dashboard (a TikTok account connected after 2026-09-30, so through TikTok's
Business API) showed that `privacy_status: "PUBLIC_TO_EVERYONE"` is the only
privacy PostProxy offers for these accounts and publishes within about a
minute with the caption and hashtags, and that `upload_as_draft: true` drops
every other parameter, the caption included. PostProxy has no creator-info
endpoint.

- `GET /social-connections/TIKTOK/publishing-options` no longer answers `503
  TIKTOK_PUBLISHING_OPTIONS_UNAVAILABLE` in postproxy mode. It keeps every
  check and answers fixed options from the saved PostProxy connection
  (`PUBLIC_TO_EVERYONE` only, every interaction allowed, 600 seconds, name
  from `displayName`, empty avatar); a PostPeer-saved account answers `409
  SOCIAL_ACCOUNT_RECONNECT_REQUIRED`. PostPeer is never called.
- `POST /posts` accepts a member-chosen Direct Post in postproxy mode while
  the switch is on and checks it against those options; the private default
  of very old apps is still refused.
- The outbox sends `privacy_status`, `disable_comment`, `disable_duet`,
  `disable_stitch` (always sent: PostProxy defaults them to `true`),
  `made_with_ai` and the brand toggles, with the caption as `body`, after the
  switch, the caption limit and the options are checked again. Inbox drafts
  still send only `upload_as_draft: true`.
- The schedule guard deletes and fails waiting Direct Posts while the switch
  is off (also without a plan reader), returning their units. It reads the
  plan and set limit only after that pass, so a failed plan read cannot keep
  a switched-off Direct Post waiting, and one post that cannot be stopped at
  PostProxy no longer skips the owner's other posts (the first error is still
  reported).
- `TIKTOK` connection statuses gain `directPostPublicOnly: true` and
  `inboxDraftCaptionIncluded: false`, only in postproxy mode; other modes
  answer exactly as before, and `directPostEnabled` now follows the switch in
  postproxy mode too.
- Compatibility: no migration. Installed apps that ignore the new fields still
  post correctly (their sheet lists "Everyone" only and asks for the music
  tick). Deploy the API first, then the Mobile build that shows the fixed
  audience, the "By posting, you agree" music line and the inbox-draft
  caption note.

## Paid extra account sets (2026-11-24, local candidate)

Step 5 of the PostProxy switch; design
`docs/superpowers/plans/2026-11-23-paid-extra-account-sets.md`. Branch
`claude/extra-account-sets` from main d3f7cf4b. Current contract: `API.md`,
"Paid extra account sets", `GET /billing/extra-account-sets`, `POST
/billing/extra-account-sets/refresh` and the RevenueCat webhook and resync
sections.

- **Plan paths first (A1, on whatever the switch).** Plan webhooks, restore and
  transfer ignore the extra-sets entitlement and products before their "not
  mapped" checks: a plan expiry while extra sets stay active gives BASIC
  (before: `502 REVENUECAT_SUBSCRIPTION_RECONCILIATION_FAILED` on every retry),
  restore answers 200 (before: `409 REVENUECAT_ENTITLEMENT_NOT_MAPPED`) and a
  transfer reconciles (before: 502). No test purchase before this is deployed.
- **Behind `SOCIAL_EXTRA_SETS_ENABLED`** (default `false`; needs multi-account,
  RevenueCat billing and the REST key): the set limit counts bought sets (up to
  10 in total) at every call site, `GET /social-connections` and `GET
  /billing/subscription` add their extra fields, set numbers up to 10 are valid,
  and the two new routes sell. While off, answers are as before (tests compare
  key lists) and nothing new is read.
- **Webhook.** Extra-sets events are routed after `TRANSFER`, before the add-on
  and plan branches, recorded whatever the switch, settled from a fresh
  RevenueCat read under their own marker (new codes `503
  REVENUECAT_EXTRA_SETS_NOT_CONFIGURED`, `502
  REVENUECAT_EXTRA_SETS_RECONCILIATION_FAILED`). The subscriber snapshot gains
  an optional `subscriptions` list (expiry with grace, renewal, billing issue,
  refund, store, sandbox); unreadable entries are flagged, never fatal for plan
  paths. Resync and transfer reconcile extra sets from the same read; resync
  answers `extraAccountSets` only while the switch is on.
- **Cleanup rule 4** `EXTRA_SET_ENDED` (app code `extra_set_ended`, push copy in
  th/en/vi/tl, admin label): bought sets that are not renewed lose their groups
  at the access end, warned 3 days ahead, or no sooner than 48 hours after the
  warning for a drop seen afterwards; for 7 days after the end, then rule 2.
  Kept sets include bought sets the store still counts (also while the switch is
  off). Older API builds read the new stored reason as "no warning".
- **Review fixes (same day).** Cleanup never acts on the stored row alone: a
  member who bought sets is re-read from RevenueCat (written through the
  store) before any set-limit or inactivity warning or deletion and whenever
  the row shows an access end that passed without an event; a failed or
  unconfigured read skips the member that run. Two active extra-sets products:
  `continuingSets` keeps the sets the second one still pays for. A billing
  problem the member did not cancel (billing retry, account hold) gets 7 days
  after the access end; a confirmed cancel keeps the delete-at-period-end
  rule. Every set the store still bills is kept on any plan (also BASIC),
  and rule 3 leaves such a member alone. A null `periodEnd` keeps counting and
  is logged. The never-deployed migration gains `billingIssue` and
  `continuingSets`. Rollback note: set `SOCIAL_GROUP_CLEANUP=dry_run` before
  rolling the API back to an older build once anyone has bought sets.
- **Deviations from the design**: the webhook branch records extra-sets events
  even while the switch is off (so switching on later counts existing
  purchases); cleanup keeps paid bought sets while the switch is off (never
  deletes a set a member still pays for, on any plan); sets chosen as active are ranked and
  listed even above max(3, limit), so the primary set is the same at every call
  site; a missing REST key answers an extra-sets webhook `503` (retryable).
- **Migration** `20261124090000_extra_account_sets` (additive table
  `ExtraAccountSetSubscription`, cascades from `User`). **Deploy order:** API
  with the switch off, then the RevenueCat Test Store products/entitlement/
  offering, then Mobile, then the owner-approved switch on Staging.
- **Verified locally:** typecheck, build, Prisma validate and generate, the new
  unit and route tests, the full suite (known Sentry load flakes only), the
  real-PostgreSQL suites on fixtures 55441 (`extraAccountSets.database.test.ts`
  and every other suite of that fixture) and 55483 (cleanup with a rule-4 case,
  PostProxy publishing). Not verified: real RevenueCat Test Store purchases and
  quantity changes, Staging deploy.

## PostProxy group cleanup review fixes (2026-11-23, local candidate)

Fixes from the independent review of the group cleanup below, before
`SOCIAL_GROUP_CLEANUP` is ever switched on. Same branch and the same
(never deployed) migration.

- Rule 3 never counts paid time: after paid access ends (a bought plan,
  also on hold such as `PAST_DUE` or with a late renewal webhook, or an admin
  trial) its clock starts no earlier than 7 days after that end. One day of
  slack on `lastActiveAt` (it keeps the first request of the day).
- Rule 5 counts any `active` PostProxy profile as healthy, saved locally or
  not, and a group is left alone while the member has a live connect attempt
  into it (checked again right before the delete).
- Only PostProxy unavailable, rate limiting, refusing the key, timeouts and
  network errors stop the run; any other PostProxy error skips that group and
  the run goes on (`SOCIAL_GROUP_CLEANUP_GROUP_SKIPPED`).
- An empty read counts only when a later run (30 minutes or more on) reads the
  group empty again; a list `404` is confirmed with
  `GET /api/profile_groups/:id`; a delete `404` removes local rows only after
  that lookup also answers `404`. A warned group keeps its 48 hours even if it
  reads empty.
- Warnings are a compare-and-set stored before the push, with the earliest
  deletion time; `GET /social-connections` returns them as `cleanupWarnings`
  (only with `SOCIAL_GROUP_CLEANUP=on`) and Mobile shows them on Connect
  channels in th/en/vi/tl, so members without notifications still see them.
- Each warning and removal is recorded (`SocialGroupCleanupEvent`) and listed
  on the admin member detail as `groupCleanupEvents`. The sweep cursor is
  stored (`BackgroundJobCursor`), so a deploy does not restart at the first
  owner.
- The group is still deleted before the waiting posts are failed (the design
  listed the posts first): a PostProxy failure then never leaves failed posts
  while the set stays connected, and every step repeats on the next run.
- Migration `20261123100000_postproxy_group_cleanup` gains nullable
  `emptySeenAt` and `cleanupDeleteAfter` and the two new tables (additive).

## PostProxy group cleanup (2026-11-23, local candidate)

Fourth step of the PostPeer-to-PostProxy switch: automatic deletion of the
PostProxy groups of members who stopped using PostDee, so we do not pay for
them (owner-approved rules of 2026-11-22). Behind `SOCIAL_GROUP_CLEANUP` (`off`
by default, `dry_run`, `on`), only with `SOCIAL_PUBLISHER=postproxy`; no route
or response shape changes.

- Rules: 1 account deletion (unchanged, all groups at once); 2 a set locked by
  the plan's account-set limit for 7 days (only sets above the new limit; the
  main set then follows rule 3; `paidPlanEndCleanupScope = 'every_set'` would
  delete every set after a paid plan ends); 3 a `BASIC` member with no
  activity (latest of `lastActiveAt`, else `updatedAt`, and the newest post)
  for 30 days, every group; 4 bought extra sets come with step 5; 5 no active
  saved profile in the group for more than 14 days.
- A warning push 3 days before the deadline; deletion only after the deadline
  and a warning at least 48 hours old (a group with no profile at all needs no
  warning). The warning is withdrawn when its condition stops.
- Deleting: PostProxy `DELETE /api/profile_groups/:id` first, then the set's
  waiting PostProxy posts fail as for an account that left, then the group
  record, the set's PostProxy connections and pending connect attempt (one
  owner-fenced write), then one removal push. A PostProxy failure stops the
  run with nothing local changed.
- Hourly in-process sweeper (`modules/postProxy/postProxyGroupCleanup.ts`), up
  to 100 groups per run with a cursor, one owner at a time inside its owner
  lifetime; owners being deleted are skipped. `dry_run` logs
  `SOCIAL_GROUP_CLEANUP_DRY_RUN` lines (hashed owner, set, rule, days) and
  changes nothing but the condition times. Startup prints the mode.
- New push `type: "social_account_set_cleanup"` with `userId`, `setNumber`,
  `stage` (`warning` | `removed`) and `reason`; Mobile opens Connect channels
  on a tap and ignores another owner's push.
- Migration `20261123100000_postproxy_group_cleanup` (additive): nullable
  `lockedSince`, `unhealthySince`, `cleanupWarnedAt`, `cleanupWarnReason` on
  `PostProxyProfileGroup`. `UserStore.readActivity` reads `lastActiveAt` and
  `updatedAt`.

## PostProxy publishing (2026-11-22, local candidate)

Third step of the PostPeer-to-PostProxy switch, part A: with
`SOCIAL_PUBLISHER=postproxy`, posts are handed to PostProxy, which holds the
schedule, and results arrive by signed webhook.

- `POST /posts` keeps its checks, quota transaction and response (`201`,
  `QUEUED`); in the same transaction it writes `Post.publishProvider =
  POSTPROXY` (internal) and one `PENDING` `PlatformPublish` row per platform.
  New codes in this mode: `400 FACEBOOK_PAGE_DRAFT_UNAVAILABLE`, `409
  SOCIAL_ACCOUNT_RECONNECT_REQUIRED` (an account saved through PostPeer). TikTok
  Direct Post stays `403 TIKTOK_DIRECT_POST_DISABLED` (also for the private
  default of apps that send no settings); TikTok goes as an inbox draft.
- The in-process scheduler no longer sends posts in this mode: its poll runs an
  outbox that creates one PostProxy post per platform row (stable
  `Idempotency-Key pd:<postId>:<PLATFORM>:g<generation>`, retries 30 s to 10
  minutes for 24 hours after the post time, a 10-minute pause on a refused API
  key). Webhook handlers for `platform_post.published` (reads the permalink),
  `platform_post.failed`, `platform_post.failed_waiting_for_retry` and
  `media.failed` finish rows with compare-and-set writes; the post status and
  the one push follow when every platform is final. A reconciler reads rows 15
  minutes past their time every 5 minutes. Processed webhook deliveries older
  than 30 days are purged daily. Details in `API.md` ("PostProxy publishing").
- Config: production now accepts `SOCIAL_PUBLISHER=postproxy` and requires
  `POSTPROXY_WEBHOOK_SECRET` (plus the key and `PUBLIC_API_BASE_URL`, as in
  every environment); the mode requires `PUBLISH_QUEUE=memory`. Startup logs
  `mode=enabled; publisher=postproxy`.
- Migration: `20261122190000_postproxy_publishing` (additive: nullable
  `Post.publishProvider`; `PlatformPublish.providerAttempts` default 0,
  nullable `providerNextAttemptAt`, `providerAcceptedAt`, `providerLastError`,
  `providerGeneration` default 0; indexes on `(status, providerNextAttemptAt)`
  and `providerPostId`). Older API builds never read or write the new columns.
- Cutover: posts queued for PostPeer before the switch are never sent through
  PostProxy; when due they fail with `SOCIAL_ACCOUNT_RECONNECT_REQUIRED` and
  the usual push. Drain them first (`SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG` with
  `postpeer`) where that matters. After a rollback to `postpeer`, PostProxy
  posts are never sent by the in-process scheduler (they stay queued).
- Deploy order: API (with its migration) first, then the Mobile build that
  translates the new codes and messages, then the Staging environment change
  (owner approval) and the PostProxy webhook registration.
- Part B (same local candidate): caption edit and reschedule close 6 minutes
  before the time (`409 POST_EDIT_WINDOW_CLOSED` with `minutesBefore: 6`, also
  for PostProxy `422`) and update accepted platforms at PostProxy before the
  local change; publish now (more than 5 minutes ahead) deletes accepted
  platforms at PostProxy and has the outbox create them again without a time,
  and answers `200` unchanged within 5 minutes; cancel closes 5 minutes before
  once PostProxy holds a platform (`409 POST_CANCEL_WINDOW_CLOSED`) and
  deletes at PostProxy before the local delete. PostProxy outages answer `503
  PUBLISH_QUEUE_UNAVAILABLE` with nothing changed and without keeping the
  owner's operation ticket. Outbox-only platforms change locally and move to
  the next generation, so an in-flight create with old values is deleted.
  Disconnect, a slot saved with another account and a profile gone from its
  group fail the account's waiting platforms (today's message); transfer
  removes or trims as today after deleting at PostProxy; account deletion
  deletes waiting posts at PostProxy before the groups (best effort). A
  schedule guard (every 10 minutes, and per owner after a RevenueCat event)
  fails waiting future platforms with `PAID_PLAN_REQUIRED` after the paid plan
  ended and `SOCIAL_ACCOUNT_LOCKED` for a locked account set.
  `GET /social-connections` `FACEBOOK_REELS` entries carry `pageDraftEnabled`
  (`false` with the PostProxy publisher). No schema change.
- To verify in the PostProxy sandbox or on Staging: whether a replayed
  `Idempotency-Key` also replays a `5xx` answer, the `platform_post.*` payload
  fields, TikTok draft `platform_id`, Instagram `thumb_offset` as a string, and
  the `GET /api/posts/:id` platform status values.

## PostProxy connections (2026-11-22, local candidate)

Second step of the PostPeer-to-PostProxy switch: social account connections
can run on PostProxy. Posting through PostProxy is not built yet.

- New `SOCIAL_PUBLISHER=postproxy`. Connect, refresh, transfer, disconnect,
  publishing readiness and account deletion use PostProxy; posting answers
  exactly like `disabled` (`503 SOCIAL_PUBLISHING_UNAVAILABLE`, disabled
  publisher, no TikTok Direct Post). Production startup refuses the mode until
  PostProxy publishing ships. It requires `POSTPROXY_API_KEY` and the new
  `PUBLIC_API_BASE_URL` (bare origin of this API, https in production) and
  refuses `POSTPEER_*_ACCOUNT_ID`. `postpeer`, `mock` and `disabled` behave as
  before.
- One PostProxy profile group per account set. New public
  `GET /social-connections/postproxy/return` (PostProxy's redirect target) and
  `POST /social-connections/FACEBOOK/page` (Facebook Page choice).
- New codes: `409 SOCIAL_CONNECTION_PENDING` (`retryAfterSeconds`), `409
  SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED` (`pages`), `409
  SOCIAL_FACEBOOK_PAGE_MISSING`, `400 SOCIAL_FACEBOOK_PAGE_INVALID`, `503
  TIKTOK_PUBLISHING_OPTIONS_UNAVAILABLE`. Details in `API.md` ("PostProxy
  connections").
- A transfer is offered only when the caller's own PostProxy group holds the
  account; the return URL's `platform_id` alone never offers one (anyone with
  the URL can edit it).
- Migration: `20261122180000_postproxy_connections` (additive:
  `SocialConnection.provider` default `POSTPEER` and nullable
  `providerPlacementId`; on `SocialConnectAttempt` `provider` default
  `POSTPEER`, nullable unique `returnTokenHash`, nullable `returnTarget` and
  `providerResult` JSON; new `PostProxyProfileGroup` table with a cascade to
  `User`). `postPeerAccountId` keeps its name and holds PostProxy profile ids
  for PostProxy rows; the rename waits for the PostPeer removal.
- Compatibility: nothing changes while `SOCIAL_PUBLISHER` is not `postproxy`,
  except that a PostPeer refresh leaves PostProxy rows alone and account
  deletion also deletes any stored PostProxy groups (with a PostProxy key; a
  member with groups and no key gets `503 ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE`).
  In postproxy mode older app builds show their generic error for the new
  codes, and their connect URL check refuses the PostProxy host.
- Review fixes (same local candidate, no schema change): account deletion
  deletes PostProxy groups before the PostPeer cleanup, so a failed group
  delete is retried; profiles listed with another group's id are ignored; a
  group is replaced only when PostProxy confirms it is gone; a single Facebook
  Page is auto-picked only after the Page sync finished (`syncing` or null
  answers `409 SOCIAL_CONNECTION_PENDING`; `failed` is final); a Facebook
  transfer moves only the Page it was offered for (noted in the attempt's
  `providerResult` as `chosenPageId`); a profile without `platform_id` answers
  `409 SOCIAL_CONNECTION_PENDING`; the return route limit is 300 per 10
  minutes per address; group names and idempotency keys use an HKDF subkey of
  the PostProxy key (existing groups keep their names). Disconnecting a
  PostPeer row in postproxy mode also deletes its PostPeer integration when a
  PostPeer key is set (best effort). After a rollback to `postpeer`, PostProxy
  rows need a reconnect (posts, worker, readiness, TikTok publishing options),
  and disconnect or transfer
  deletes their PostProxy profile only through a kept PostProxy key, never at
  PostPeer. Mobile: the automatic wait says "Finishing the connection..." for
  platforms other than Facebook.
- Deploy order: API (with its migration) first, then the Mobile build that
  trusts the PostProxy connect host and handles the new codes, then the
  Staging environment change (owner approval).
- To verify on Staging: PostProxy's return query (`id`, `platform_id`, error
  codes, whether it keeps our `?attempt=` query; a second `?` is read as `&`),
  the connect URL host, whether PostProxy accepts one account in two groups
  (transfer), placement sync timing, and `refresh_connection` behaviour.

## Files of deleted posts are deleted from storage (2026-11-22, local candidate)

`DELETE /posts/:id` removed only the database row, so a cancelled post's
video, `platformVideoS3Keys` copies, cover and thumbnail stayed in storage
until account deletion; post media retention only finds files through posts
that still exist.

- `DELETE /posts/:id`: same request and `{ "status": "ok" }` / `404`. The
  post's files are now released in the same owner-locked transaction that
  deletes the row (new table `ReleasedPostMedia`, migration
  `20261122170000_released_post_media`). The route never calls storage. New
  possible answer: `409 ACCOUNT_DELETION_IN_PROGRESS` when the account started
  deletion between the route's first check and the delete.
- The post media retention sweep deletes a released file 24 hours after
  release when no post of the owner, in any status, names it; otherwise the
  release is dropped and the naming post owns the file. Claimed files are
  retried until recorded.
- `POST /posts`: `409 UPLOAD_MEDIA_EXPIRED` also answers a new post naming a
  released file whose deletion started as its video, cover or platform copy;
  a released `thumbnailS3Key` gets `409 POST_THUMBNAIL_INVALID`, which the
  app already answers by sending the post again without it.
- Compatibility: additive table, no change to existing rows; posts deleted
  before the deploy left no record and keep their files. No Mobile change.
  Deploy order: API only.

## Caption style memory sync (2026-11-22, local candidate)

- New authenticated, user-scoped routes keep the member's AI-caption writing
  style on the server: `GET /caption-style-memory`,
  `PUT /caption-style-memory/slots/:accountSet/:captionLanguage`,
  `PUT /caption-style-memory/settings` and `POST /caption-style-memory/import`
  (see "Caption Style Memory" in the root `API.md`). One copy per account is
  split into slots by account set (1 to 10) and caption language, with at most
  30 slots and 3 examples of up to 500 characters per slot. New error codes:
  `400 CAPTION_STYLE_INVALID` and `409 CAPTION_STYLE_SLOT_LIMIT`.
- Examples are cleaned server-side before they are stored: links, emails, LINE
  ids, `@handles`, bare domains, phone numbers and hashtags are removed with
  the same rules Mobile uses. Pinned examples are kept only when they match a
  cleaned example.
- Slot writes change one slot and keep the others. The Prisma store writes
  optimistically on `updatedAt` and retries a lost race, and the one-time
  import is race-safe (exactly one of two concurrent imports wins).
- Migration `20261122160000_caption_style_memory` adds one table,
  `CaptionStyleMemory` (`userId` primary key, `rememberEdits`, JSON `slots`),
  that cascades from `User`, so account deletion removes it. Additive only; no
  existing table changes. Persistence follows `TEMPLATE_STORE`; no new
  environment variable.
- Compatibility and deploy order: API first, then Mobile. Older Mobile builds
  never call these routes and keep their phone-only copy.

## PostProxy foundation (2026-11-22, local candidate)

First step of the planned switch from PostPeer to PostProxy. Nothing connects
or publishes through PostProxy yet: `SOCIAL_PUBLISHER` keeps its values
(`mock | disabled | postpeer`) and every new piece is inert until its
environment variables are set.

- Config: optional `POSTPROXY_API_KEY`, `POSTPROXY_API_BASE_URL` (default
  `https://api.postproxy.dev`, a bare origin, https in production) and
  `POSTPROXY_WEBHOOK_SECRET`. None is set on any service yet.
- New typed PostProxy client (`apps/api/src/modules/postProxy/`) with a
  deterministic fake for tests. No route or worker uses it yet.
- New public `POST /webhooks/postproxy`: verifies `X-Postproxy-Signature`
  (HMAC-SHA256 of `<t>.<raw body>`, 6 h back / 5 min ahead), de-duplicates on
  the signed body `id`, and only records and acknowledges deliveries because no
  handlers are registered. Without `POSTPROXY_WEBHOOK_SECRET` it answers
  `503 POSTPROXY_WEBHOOK_NOT_CONFIGURED`. New codes are listed in `API.md`.
- `User.lastActiveAt` is written at most once per UTC day after a signed-in
  response finishes (never blocks or fails the request, never creates a user
  row). No response field changes.
- Compatibility: no Mobile change and no change to any existing route or
  response.
- Migration: `20261122150000_postproxy_foundation` (additive: nullable
  `User.lastActiveAt` with an index, new `ProviderWebhookEvent` table).
- Deploy order: API only (migration runs before the new code serves). Mobile
  is unchanged.

## Any-orientation posting: per-platform video files (2026-11-22, local candidate)

The owner asked that members can post any clip, landscape or vertical, and
that a clip is reduced only as far as a platform requires. The app prepares
the files; the server never transcodes. This replaces the reverted
`portraitVideoS3Key` approach with a general map.

- `POST /uploads`: generic video uploads (`video/mp4`, `video/quicktime`)
  accept any positive `width`/`height`. Generic images keep the 9:16 rule and
  its unchanged `400` message. `ai-caption-video` and `post-thumbnail` are
  unchanged.
- `POST /posts` and `POST /posts/submissions/recover`: optional
  `platformVideoS3Keys`, an object from a selected platform to an upload key
  (at most one entry per platform; one key may serve several platforms).
  Values pass the same ownership, `COMPLETED` and media-retention checks as
  `videoS3Key` and must differ from `videoS3Key` and `coverImageS3Key`. New
  code `400 INVALID_PLATFORM_VIDEO_KEYS`. `null` and `{}` mean no map. The map
  is part of the idempotent intent (exact keys, or only the platforms when
  both sides carry matching `mediaContentFingerprint` values). The response
  echoes it.
- Publishing: the worker sends `platformVideoS3Keys[platform] ?? videoS3Key`,
  reading the map from the claimed post (BullMQ jobs and scheduled posts
  alike). Media retention, its shared-file checks and the opt-in post-publish
  cleanup cover every key in the map. Server thumbnails still use
  `videoS3Key`.
- Support bot facts no longer say only 9:16 videos can be posted.
- Compatibility: requests without the field behave exactly as before, and
  existing rows (null column) send `videoS3Key` everywhere. The unused
  `portraitVideoS3Key` column and its migration stay untouched.
- Migration: `20261122120000_post_platform_video_keys` adds the nullable
  `Post.platformVideoS3Keys` `JSONB` column; safe on populated tables.
- Deploy order: API with the migration (and any separate worker) first, then
  the Mobile build that sends the field and uploads landscape clips.

## Landscape video publishing removed (2026-11-22, reverted)

The owner asked to remove the landscape publishing change (PR #249) and its
preview label fix (PR #252). Both were reverted. Generic video uploads again
accept only vertical 9:16 dimensions, and `POST /posts` and
`POST /posts/submissions/recover` no longer read `portraitVideoS3Key`; an
older app that still sends it is ignored, and the worker uses `videoS3Key` for
every destination. The nullable `Post.portraitVideoS3Key` column and migration
`20261118180000_post_portrait_video` stay because Staging already applied the
migration. No code reads or writes the column. No new migration is needed.

## Landscape video publishing (2026-11-18, reverted 2026-11-22)

Generic video uploads accept landscape dimensions. `POST /posts` and
`POST /posts/submissions/recover` accept an optional `portraitVideoS3Key`.
The publish worker uses the padded version for YouTube Shorts and Facebook
Page Reels. Apply `20261118180000_post_portrait_video` and deploy the API and
any separate worker before releasing the Mobile update.

## Heavy-use limits: caption slot wait, shared addresses, store caching (2026-11-18, local candidate)

- Problems (found in the heavy-use review):
  - A clip caption that found both AI media slots busy got
    `503 AI_MEDIA_BUSY` at once, and the server deleted the audio the phone had
    just uploaded. The app has no special handling for it.
  - The global limit of 300 requests per minute was counted per address before
    sign-in, so customers behind one mobile-network address shared it, store
    visitors included.
  - Store pages, their images and the owner's membership were read from the
    database (and images from object storage) on every visit, with
    `Cache-Control: no-store`.
- Changes:
  - A clip caption waits up to 10 s for a media slot, first come first served
    (at most 50 waiting), inside its own time budget, and answers
    `AI_MEDIA_BUSY` only if none frees. Waiting holds no media or credits.
  - The global limit counts three groups per address: anonymous requests
    (`RATE_LIMIT_MAX_REQUESTS`, 300), requests carrying a sign-in token, and
    store visitors (both the new `RATE_LIMIT_ADDRESS_MAX_REQUESTS`, 3,000).
    Every signed-in request also counts per account (bucket `account`, 300),
    so one account keeps the same limit as before.
  - Store pages: the page lookup by slug and the owner's membership answer
    are kept for 10 s, and public image bytes for 10 min (at most 64);
    publish, unpublish and account deletion through the store clear the page
    cache at once, and a failed membership lookup is not kept. Public images
    answer `private, max-age=300` with an `ETag` (a hash of the storage key)
    and `304` for a matching `If-None-Match`. Page HTML stays no-store.
- Not changed: `AI_CAPTION_MAX_CONCURRENT` stays 2; the 300 limit per account;
  every fixed route bucket.
- Compatibility: no schema or Mobile change, and no environment variable has
  to be set. A service that set `RATE_LIMIT_MAX_REQUESTS` above 3,000 keeps
  starting, because the new ceiling defaults to at least that value.

## Post thumbnails kept after media retention (2026-11-18, local candidate)

- Problem: since 2026-11-17 media retention deletes a finished post's video
  and cover 7 days after it finished, and `GET /posts` then returns no preview
  link. A phone that never showed the post before (for example a new phone)
  could only show a placeholder on Home, Post details and the Calendar.
- Owner decision 2026-11-18: keep a small thumbnail on the server.
- Change: nullable `Post.thumbnailS3Key` (migration
  `20261118090000_post_thumbnail`, additive). `POST /uploads` accepts
  `purpose: "post-thumbnail"` (`.jpg` `image/jpeg`, at most 256 KiB; else `400
  UPLOAD_POST_THUMBNAIL_INVALID`). `POST /posts` accepts optional
  `thumbnailS3Key` with the cover's owner/prefix rule, refuses the video or
  cover key, checks a managed upload is a finished small JPEG, and answers any
  problem with `POST_THUMBNAIL_INVALID` (400/403/409) before storing or
  charging anything. The thumbnail is not part of the publishing intent, so
  replays and submission recovery ignore it. `GET /posts` and `GET
  /posts/:id` with `includeMedia=true` return a signed `thumbnailUrl`,
  including after `mediaDeletedAt`. Retention never lists or deletes it;
  account deletion removes it with the owner's `uploads/<owner>/` files. The
  queue job and the platform publisher never see it.
- Mobile: when a post is sent, the app uploads the 288x512 still it already
  makes (`PostThumbnailStore`) in the background and adds its key to every post
  request of that clip (one per channel shares one upload), waiting at most 5
  seconds; on `POST_THUMBNAIL_INVALID` it sends the same post again without
  it. Tiles prefer the phone still, then `thumbnailUrl`, then the cover, then a
  clip frame. When `mediaDeletedAt` is set, Post details shows a notice that
  the video and cover were removed (kept 7 days after the post finished) and
  where to watch it (the posted channels, or the original clip on the phone),
  and under Post again that the original clip is picked from the phone again;
  for a failed or partly sent post whose files are still kept it says until
  about when (`updatedAt` + 7 days, no new field). Help has a matching FAQ.
  Privacy summary (4 languages) and `docs/PRIVACY_POLICY*.md` / terms describe
  the kept still.
- Compatibility: older apps send no thumbnail and are unchanged; an older API
  ignores the field and the upload purpose. Deploy order: API first (the
  migration runs at start), then the app. Posts whose files were deleted
  before this change cannot get a thumbnail back.

## Provider refusals no longer fail posts (2026-11-18, local candidate)

- Problem (found in the heavy-use review): every non-OK PostPeer create answer
  failed the platform at once, with no retry. On 2026-11-18 the PostPeer
  project had 20 monthly credits and no purchased credits, so once they ran out
  (or PostPeer throttled a burst) every customer's post would fail while still
  using the customer's post units.
- PostPeer documents `402 Not enough credits` and `503 Publishing or
  scheduling unavailable` for `POST /v1/posts`; `429` is the standard refusal.
  None creates a post, so trying again cannot duplicate it.
- Change: the PostPeer adapter raises `ProviderRefusedPublishError`
  (`NO_CREDITS`, `RATE_LIMITED`, `UNAVAILABLE`, optional `Retry-After`) for
  those statuses (TikTok Direct Post keeps every `5xx` as an unknown outcome).
  The worker retries `429`/`503` in place (bounded by 15 s per wait) but not
  `402`. With `deferProviderRefusals`, used only by the in-process scheduler, a
  post whose every platform was refused returns `DEFERRED`: nothing recorded,
  the post back to `QUEUED` with its schedule unchanged, no notification. The
  scheduler then pauses new publishes (10 min / 1 min / Retry-After within
  30 s–10 min), logs `Social publishing paused` with a
  `PUBLISH_PROVIDER_*` code and reports used-up credits to error monitoring.
  After 24 hours past its due time a refused post fails as before. A post with
  any accepted platform is never deferred.
- Not changed: post units are still charged on acceptance and not refunded
  when a post fails (owner decision pending). BullMQ worker unchanged.
- Compatibility: no API, schema or Mobile change.

## Post media retention: race and partial-deletion fixes (2026-11-17, local candidate)

- Found by the other assistant's code review after the Staging deploy; no
  lost customer file was seen, and Production never ran the sweep.
- Race: `POST /posts` checked for a given-up file before its insert
  transaction, so a sweep claim landing between the check and the insert let
  a new post point at a file about to be deleted. The post store now checks
  again inside the owner-locked insert (`createWithinMonthlyLimit` returns
  `reason: 'UPLOAD_MEDIA_EXPIRED'`, answered as `409`). On local PostgreSQL a
  claim and a new post raced 20 times: before the fix both went through in 17
  rounds, after it in none.
- Partial deletion: a failed file deletion used to clear the claim, so a post
  whose clip was deleted but whose cover was not looked whole again until the
  next run. The claim is now never cleared. Migration
  `20261117160000_post_media_purge_tracking` adds nullable
  `Post.mediaPurgedAt` and the `Post (mediaPurgedAt, mediaDeletedAt, id)`
  index; each run first retries marked posts without `mediaPurgedAt` (paged,
  oldest mark first), then claims new ones, and stops claiming after a failed
  deletion. Posts marked before this change are retried once (deleting an
  already deleted object succeeds) and then recorded.
- Compatibility: no response change; `mediaPurgedAt` is internal. Deploy
  order: API only.

## Post media retention follow-ups and database connection limit (2026-11-17, local candidate)

- Post media retention reached Staging (`dep-dbu6ltmk1f9s73afj8ug`, main
  81c65d49); its first run there removed the files of 15 finished posts.
- Mobile: `UPLOAD_MEDIA_EXPIRED` now has its own Thai and English message
  (the clip's file was deleted because its earlier post finished more than
  7 days ago; upload it again) instead of the generic send error.
- Privacy: the in-app policy (Thai and English) and `docs/PRIVACY_POLICY*.md`
  state that a post's video and cover are deleted about 7 days after the post
  finishes, replacing "deletion is not guaranteed".
- New optional `DATABASE_CONNECTION_LIMIT` (1–100): the API and the publish
  worker add it to `DATABASE_URL` as `connection_limit` (a value already in
  the URL wins), so the Render-managed connection string never has to be
  copied. Unset keeps Prisma's default. Checked on local PostgreSQL: ten
  1-second queries took 5.1 s with 2, 2.1 s with 5 and 1.1 s unset.
  Recommended `20` before the Production launch; not set on any service.
- Compatibility: no API contract change.

## Post media retention: delete finished posts' files after 7 days (2026-11-17, local candidate)

- Problem: published and failed posts never had their video or cover deleted
  from R2 (`deleteVideoAfterPublish` is false on purpose, and no bucket
  lifecycle rule deletes completed objects), so storage grew every month until
  the account was deleted. Deleting a post did not remove its file either.
- Owner decision: keep files 7 days after the post finished.
- Change: migration `20261117120000_post_media_retention` adds nullable
  `Post.mediaDeletedAt` and the `Post (mediaDeletedAt, updatedAt)` index. A
  sweep in the API process (every 30 minutes, at most 500 posts per run)
  claims each expired post under the owner lock and then deletes its files; a
  file still used by a waiting, sending or recently finished post of the same
  owner is kept, owners being deleted are skipped, and store-link images are
  never touched. `GET /posts` and `GET /posts/:id` return optional
  `mediaDeletedAt` and no preview links for deleted files. `POST /posts`
  answers a new post that points at a deleted file with
  `409 UPLOAD_MEDIA_EXPIRED` before using quota; replays are unchanged.
- Compatibility: additive field and a new error code only. Installed apps
  ignore the field and show a generic error for the new code, which normal use
  does not reach: a new request always uploads again, and a lost-reply retry is
  answered as a replay. The in-app privacy text still says deletion after
  posting is not guaranteed; it is not changed here.
- Migration: one nullable column (no table rewrite) and one index; 15 s on a
  1,000,000-post test database. Deploy order: API only.
- Tests: sweep, store and route tests; opt-in
  `postMediaRetention.database.test.ts` checks the SQL on real PostgreSQL
  (`POSTDEE_TEST_DATABASE_URL`), including shared files, recent sharers and
  owners being deleted.

## Due-post poll index and configurable publish/caption concurrency (2026-11-17, local candidate)

- Problem, measured in a local load test on main d087a1ab (API capped to 0.5
  CPU and PostgreSQL to 0.1 CPU like the Render plans, 20,000 synthetic
  members, 1,000,000 posts): the scheduler's due-post read
  (`status = QUEUED AND (scheduledAt IS NULL OR scheduledAt <= now) ORDER BY id
  LIMIT 50`) walked the primary key and filtered every finished post. It took
  8.3 s per poll with nothing due (about 1 s per 100,000 posts), the poll then
  ran back to back, and ordinary app reads fell to 5 requests per second with
  `500` errors. The publish and AI caption concurrency limits (4 and 2) were
  fixed in code.
- Change: migration `20261117090000_post_due_poll_index` adds
  `Post (status, scheduledAt, id)`. `PostStore.listDue` now reads post-now posts
  (no `scheduledAt`) by id, then due scheduled posts by (`scheduledAt`, `id`),
  each a range of that index; its cursor is the last post tried
  (`after: { id, scheduledAt? }`, was `afterId`). Both reads are written as
  `ORDER BY "scheduledAt", "id"`: PostgreSQL does not treat `IS NULL` as fixing
  the index's middle column, so `ORDER BY "id"` alone on the post-now read went
  back to walking the primary key (50 s in the first re-test). On the same
  data each read takes under 0.12 ms. The in-memory store keeps insertion
  order.
  `PUBLISH_MAX_CONCURRENT` (1–32, default 4) and `AI_CAPTION_MAX_CONCURRENT`
  (1–16, default 2) make the two limits configurable; startup fails outside
  the ranges.
- Compatibility: no route, request, response or error code changes. Mobile is
  unaffected. Defaults keep today's behavior until a value is set.
- Migration: index only, no row is read or changed. `CREATE INDEX` (not
  `CONCURRENTLY`) blocks writes to `Post` while it builds: instant on today's
  Staging and Production data; on a much larger table build it in a quiet
  window. Deploy order: API only; Render runs `prisma migrate deploy` before the
  new code serves.
- Tests: unit tests for the read, cursor, config and wiring; opt-in
  `duePostRead.database.test.ts` checks the order and resume on real
  PostgreSQL (`POSTDEE_TEST_DATABASE_URL`).

## Refused store-link publishes release their image references (2026-11-16, API code)

- Bug: `POST /link-in-bio/publish` places a `publication_<uuid>` reference on
  each image it uses and removed it only after an accepted write. Every failed
  publish, most often `409 LINK_IN_BIO_SLUG_TAKEN`, left its reference behind
  for good. After 32 failed attempts with the same image, publishing with it
  answered `400 LINK_IN_BIO_IMAGE_INVALID` even with a free name, and an image
  holding any leftover reference was never pruned and kept one of the owner's
  20 image slots.
- Change: a refusal (any `LinkInBioError` with a 4xx status, which is always
  raised before the write or inside a rolled-back transaction) now removes that
  publish's own reference at once. Inside the owner image lock, every accepted
  publish clears all of the owner's leftover publication references. An image
  already at the 32-reference cap has its leftover publication references
  cleared when a publish next uses it, so it can publish again; below the cap,
  leftovers wait for the next accepted publish. Only references in the exact
  server format are removed; device draft references stay. An uncertain write
  (a non-4xx failure) still keeps its reference until an accepted publish. See
  "Profile images" in the root `API.md`.
- Compatibility: no route, body, response, environment variable or migration
  change. A locked-out image recovers at the next publish that uses it: a free
  name succeeds at once, and a repeated taken name answers `409` instead of
  `400`. Other leftovers, including on images the page no longer uses, are
  cleared at the next accepted publish, after which normal pruning applies. An
  image whose 32 references are all device drafts is still refused, as before.
- Not done: the Mobile app still learns that a name is taken only by
  publishing. The owner image lock is per API process, so with more than one
  instance a cleanup could remove the reference of a publish that is still in
  flight on another instance.

## Failed upload completions can be retried or cancelled (2026-11-16, API code)

- Bug: when the object store failed the multipart completion, the managed
  upload session stayed `COMPLETING` for good. A later complete only checked
  for the finished object and otherwise answered `409
  UPLOAD_COMPLETION_IN_PROGRESS`, `DELETE /uploads/:uploadId` answered the same,
  and the expiry sweep never retired the session or its uploaded parts.
- Change: the R2 client reports a 4xx completion answer other than 408 and 429
  (for example `InvalidPart`, `EntityTooSmall`, `NoSuchUpload`) as a typed
  rejection. After any completion failure the API first checks for the object
  with its exact size and completes the session when it is there. A rejection
  without the object returns the session to `UPLOADING` and answers `409
  UPLOAD_COMPLETION_FAILED`. Any other failure keeps the session `COMPLETING`
  until two minutes after the completion started; after that a session whose
  object still does not exist goes back to `UPLOADING` on the next complete,
  delete or sweep. The sweep settles such sessions before it retires expired
  ones. A completion still running in the same API process is never reopened.
  See `POST /uploads/:uploadId/complete` in the root `API.md`.
- Compatibility: the only new answer is `409 UPLOAD_COMPLETION_FAILED`.
  Installed Mobile builds treat it like any other completion failure: they call
  `DELETE /uploads/:uploadId`, which now succeeds, and report the failure. No
  response shape, environment variable or migration changes.
- Not done: the Mobile app still re-uploads after a failed completion instead
  of completing again. An object that the store finishes creating more than two
  minutes after a failed call would be left unreferenced.

## Short store links on postdee.link (2026-11-16, local candidate)

- New optional `PUBLIC_STORE_LINK_BASE_URL` (off by default, validated at
  boot as a bare `https` origin with a domain name). When it is set:
  `/link-in-bio` responses add `publicUrl` (`<origin>/<slug>`, `null` when
  unpublished), and requests whose `Host` is that domain serve `/<slug>` as the
  store page, pass the page assets and `/health` through, and answer `404` for
  everything else. See "Short store links" in the root `API.md`.
- Compatibility: `publicPath` keeps its exact `/p/<slug>` value, because
  installed Mobile builds reject anything else; they ignore `publicUrl` and keep
  showing the API-host link, which keeps working. Unset, every response and
  route is unchanged (`publicUrl` absent).
- `health` joins the reserved store names, because `/health` keeps answering on
  the short-link host. Existing holders keep it.
- Mobile shows `publicUrl` only on its trusted host (`PUBLIC_STORE_LINK_HOST`,
  default `postdee.link`) or the API host, for the exact slug; any other value
  falls back to the API-host link.
- No migration, no new error code. Deploy order: API, then attach the domain
  and set the variable (owner approval), then Mobile.

## Refunds end Starter and Pro access at once (2026-11-16, API code)

- Bug: RevenueCat reports a store refund of a subscription as `CANCELLATION`,
  the same type as turning off renewal, and the webhook ignored that event for
  Starter and Pro (`202 REVENUECAT_EVENT_NOT_ACTIONABLE`). A refunded member
  kept the plan until the stored period end, up to a year on a yearly product.
  Business refunds were already settled from the subscriber snapshot.
- Changed: `CANCELLATION`, `REFUND` and `REFUND_REVERSED` are settled only
  from a fresh subscriber snapshot. No eligible entitlement left removes paid
  access at once (the refund case); an entitlement still listed keeps the plan
  with the snapshot's period end (an ordinary cancellation); a reversed refund
  restores it. A failed lookup or a snapshot older than the event answers
  `502 REVENUECAT_SUBSCRIPTION_RECONCILIATION_FAILED` so RevenueCat retries.
  The environment and store checks now cover these events, so a sandbox
  refund cannot cancel a production plan. `SUBSCRIPTION_PAUSED` and
  `BILLING_ISSUE` are unchanged.
- Unchanged: every route, request body, response body and environment
  variable; no migration. The fix needs `REVENUECAT_REST_API_V1_KEY`; without
  it, or without the event `id` / `event_timestamp_ms`, these events are
  acknowledged with `ignored: true` as before. Installed mobile builds are
  unaffected.
- Not done: no real store sandbox refund was run. How RevenueCat's subscriber
  API reports a refunded entitlement was not observed; the handler relies on
  the entitlement no longer being active in the snapshot, the same rule
  Business revocation and Restore already use.

## Trusted hop count set to 2 (2026-11-15, API code)

- Measured on Staging (deploy `dep-dbsu5im7bikc73cggr50`, main `1180d525`)
  with the `Proxy chain shape` log line. A normal request showed
  `forwardedEntries` 2, both entries public, a private socket peer, `resolved`
  1 and `cf-connecting-ip`/`true-client-ip` at position 2. One forged
  `X-Forwarded-For` entry gave 3 entries and two gave 4; `resolved` stayed 1
  and the edge-reported client stayed at position 2 every time.
- So Render's load balancer is the socket peer, the edge network adds one
  entry, and the caller's own address is always second from the right; forged
  entries land further left. With `trust proxy = 1`, `request.ip` was the
  edge's address, which changes between requests, so every address-keyed limit
  was shared by customers.
- Changed: `trust proxy` 1 -> 2. The API-wide, `/auth`, `/ai-edits` and
  `/admin/api/*` limits now count per caller address. Signed-in limits are
  unchanged and still count per account.
- Unchanged: every route, request body, response body and environment
  variable; no migration. Installed mobile builds are unaffected.
- Not done: Production is suspended and was not measured. Its first deploy
  must show `resolved` equal to the `cf-connecting-ip` position in
  `Proxy chain shape`. Callers behind one shared public address (for example a
  carrier NAT) still share the address-keyed limits.

## Rate limits per account (2026-11-15, API code)

- Measured on Staging (main `d467a8af`) with 15 read-only requests to
  `GET /support/status`: one client whose public address stayed the same landed
  in at least two limiter buckets (`RateLimit-Remaining` read 298, 297, 299,
  296, 295, 294, 298, 293), and a forged `X-Forwarded-For` did not move it to
  another bucket. With `trust proxy = 1` on Render, `request.ip` is therefore
  an intermediary's address, so every address-keyed limit was shared by
  customers behind the same intermediary. Render keeps no request logs for the
  API service, so a `429` left no record.
- The limits were also smaller than normal app use: one AI caption with frames
  sends up to 33 `/uploads` requests against a limit of 60 per hour.
- Signed-in limits now count per account, after the token check and before the
  account lock:

  | Scope | Before (per client address) | Now (per account) |
  | --- | --- | --- |
  | `/uploads/*` | 60 per hour, shared with store-link images | 1,200 per hour |
  | Store-link images | shared the upload bucket | 60 per hour, own bucket |
  | AI captions | 60 per hour for every `/captions/*` request | 60 generation requests per hour; `GET /captions/quota` not counted |
  | `/social-connections/*` | 20 per 10 minutes | 30 writes and 120 reads per 10 minutes |
  | `POST /billing/revenuecat/resync` | 10 per 10 minutes | 10 per 10 minutes |
  | Support chat send and handoff | 20 per minute | 20 per minute |

- Unchanged: the API-wide limit, `/auth`, `/ai-edits` and `/admin/api/*` stay
  keyed by address and remain shared until the hop count is corrected; the
  `429 RATE_LIMITED` body and headers; every route, request body, response body
  and environment variable. Installed mobile builds are unaffected. A request
  without a valid token to the routes above is answered `401` before any
  per-account limit, so only the API-wide limit covers it.
- New operations log lines without account ids, addresses or header values:
  `Rate limit trace` (first refusal per key and window) and `Proxy chain shape`
  (once per distinct forwarding chain shape). Both are described under "Rate
  Limits" in the root `API.md`.
- Not done: correcting `trust proxy`. It needs the `Proxy chain shape` lines
  from Staging first.

## Channel presets: 3 per account, Meta AI labels (2026-11-15, merged as main `c09afb4d` via PR #179, API Live on Staging)

- Owner decisions: the saved channel preset limit is now 3 per account on
  every plan (was 5), and the Instagram and Facebook AI labels
  (`isAiGenerated`) may be remembered in a preset like the YouTube AI-content
  answer since PR #173. A check of Meta's developer policies found nothing
  against pre-filling the label while the member sees it in the review screen
  and confirms before posting.
- Limit: `GET /channel-presets` returns `limit: 3`, and `POST` answers
  `409 CHANNEL_PRESET_LIMIT_REACHED` ("You can keep up to 3 channel presets.")
  once the caller already has 3 or more. Accounts that saved more under the
  earlier limit (Staging has one with 5) keep all of them: no stored row is
  deleted or hidden, the list still returns them within its 20-row cap, and
  they can still be updated and deleted. Only creating a new one is refused
  until the account holds fewer than 3. The error code is unchanged.
- Settings: `INSTAGRAM_REELS` accepts exactly `shareToFeed` or exactly
  `shareToFeed` and `isAiGenerated`; `FACEBOOK_REELS` accepts exactly `mode` or
  exactly `mode` and `isAiGenerated`. `isAiGenerated` is `true`, `false` or
  `null` (not chosen); any other value, or any other extra key, is
  `400 CHANNEL_PRESET_INVALID`. Stored rows are read with the same rule and
  echoed with exactly the keys they were saved with. TikTok stays exactly
  `mode`: every TikTok per-clip item (privacy level, comments, Duet, Stitch,
  branded content, `isAigc`, confirmations) is still rejected, because TikTok's
  Content Sharing Guidelines require the creator to choose them for every post.
  YouTube is unchanged (two or three keys).
- Compatibility: installed older app builds keep working. They save the
  one-key Instagram and Facebook shapes, which are stored and returned
  unchanged; the label is never added to a row that lacks it, because those
  builds read Instagram and Facebook preset settings only with exactly one key.
  Every app build gets every stored preset in the list, even when the account
  holds more than `limit`; how an older build displays such an account was not
  checked in this API change. No new error code and no new environment
  variable.
- Migration: none (`ChannelPreset.channels` is JSON and the limit is code).
- Deploy order: API first, then Mobile. A new app build may save two-key
  Instagram and Facebook settings, which the API currently deployed rejects
  with `400 CHANNEL_PRESET_INVALID`.
- Reference: "Channel Presets" and the "Channel presets (mobile app)" rows of
  the error code reference in the root `API.md`.

## YouTube certification removed, AI answer remembered (2026-11-15, merged as main `982f6a5c` via PR #173, API Live on Staging)

- Owner decision: the YouTube "I confirm this video follows YouTube's
  Community Guidelines" checkbox is removed. It was PostDee's own rule; YouTube
  does not require it and the API never sent it to PostPeer. The YouTube
  AI-content answer (`containsSyntheticMedia`) may now be remembered in saved
  channel presets, because the member sees it in the review screen and can
  change it before every post.
- `POST /posts` and `POST /posts/submissions/recover`: the explicit
  `platformSettings.YOUTUBE_SHORTS` shape is now `title`, `visibility`,
  `madeForKids` and `containsSyntheticMedia`. `communityGuidelinesCertified` is
  optional: when present it must still be exactly `true` (anything else stays
  `400 INVALID_PLATFORM_SETTINGS`), and it is dropped from the normalized
  settings, the response, the queue snapshot and the idempotent intent. Any
  other extra key is still rejected, and the legacy private shapes are
  unchanged. The worker now recognizes the explicit shape by
  `containsSyntheticMedia`, so `madeForKids` and `containsSyntheticMedia` still
  reach PostPeer for posts from both app generations.
- Channel presets: YouTube `settings` accepts either exactly `visibility` and
  `madeForKids` or exactly those plus `containsSyntheticMedia` (`true`,
  `false` or `null`). Stored rows are read with the same rule and echoed with
  exactly the keys they were saved with. All other per-clip items, including
  any `communityGuidelinesCertified`, are still rejected.
- Compatibility: installed older apps keep working. They still send
  `communityGuidelinesCertified: true`, which is accepted, and they save
  two-key YouTube presets, which are stored and returned unchanged (they read
  YouTube preset settings only with exactly two keys). A retry or recovery
  from an older app of a post sent by a newer app, or the other way round,
  matches when the answers are the same. Posts stored earlier with the key stay
  readable; the key is dropped the next time their settings are written. No
  new error code and no new environment variable.
- Migration: none (`platformSettings` and `ChannelPreset.channels` are JSON).
- Deploy order: API first, then Mobile. A new app build omits the key, which
  the API currently deployed would reject with `400 INVALID_PLATFORM_SETTINGS`,
  and it may save three-key YouTube presets, which that API would reject with
  `400 CHANNEL_PRESET_INVALID`.
- Reference: "Per-platform settings" under `POST /posts` and "Channel
  Presets" in the root `API.md`.

## Account sets replace accounts per platform (2026-11-14, branch claude/account-sets)

After seeing PR #155 on a device the owner asked for numbered account sets
instead ("account 1/2/3", renamable), each with its own TikTok, YouTube,
Instagram and Facebook, and one set per post. The per-platform contract of
PR #155 (`accounts`, `canAddAccount`, `accountLimit`,
`PUT /social-connections/:platform/active-accounts`, `reconnectConnectionId`,
`SOCIAL_ACCOUNT_LIMIT_REACHED`, `platformAccounts`, readiness `accounts`,
`socialAccountsPerPlatform(ByPlan)`) is removed; it was only on Staging and in
APK 12166. New: `accountSets`, `accountSetLimit`, `accountSetMax` on the
connections body; connect `setNumber`; `PUT /social-connections/account-sets/active`;
`PATCH /social-connections/account-sets/:setNumber`; readiness `accountSets`;
`POST /posts` `accountSet`; billing `socialAccountSets(ByPlan)`; error codes
`SOCIAL_ACCOUNT_SET_INVALID`, `SOCIAL_ACCOUNT_SET_LOCKED`,
`SOCIAL_ACCOUNT_SETS_INVALID`, `SOCIAL_ACCOUNT_SET_NAME_INVALID`,
`ACCOUNT_SET_INVALID`. Migration `20261114170000_social_account_sets`. The
contract is in the root `API.md` under "Account sets".
## Channel presets (2026-11-14, merged as main `36d02e3d` via PR #163, API Live on Staging)

- New member-owned "saved channel setups" for the create-post flow, stored on
  the account so they survive a phone change: `GET /channel-presets`,
  `POST /channel-presets`, `PUT /channel-presets/:id` and
  `DELETE /channel-presets/:id`. Up to 5 presets per account on every plan.
- A preset stores a name (1 to 40 code points), 1 to 4 channels (one per
  platform: TikTok, YouTube Shorts, Instagram Reels, Facebook Page Reels), an
  optional opaque `connectionId` per channel, and an exact allowlist of
  reusable settings. Per-clip choices (TikTok audience and interaction,
  AI-content declarations, titles, confirmations) are rejected by design.
- New error codes `CHANNEL_PRESET_INVALID` (400),
  `CHANNEL_PRESET_LIMIT_REACHED` (409) and `CHANNEL_PRESET_NOT_FOUND` (404).
- Compatibility: purely additive. No existing route, field or code changes;
  installed app builds never call these routes. Persistence follows the
  existing `TEMPLATE_STORE` switch (Staging and Production already use
  `prisma`); no new environment variable. Account deletion removes presets
  (User cascade, plus memory-store cleanup); there is no data export route to
  extend.
- Migration `20261114160000_add_channel_presets`: one new table
  `ChannelPreset` (JSONB `channels`), an index on `("userId", "createdAt")` and
  a cascading foreign key to `User`. Applied with every earlier migration to a
  throwaway PostgreSQL 18 cluster; `prisma migrate diff` against the schema
  showed no drift.
- Deploy order: API first (the migration runs before the new code serves),
  then Mobile.
- Reference: "Channel Presets" and "Error Code Reference" in the root `API.md`.

## Yearly billing option (2026-11-14, merged as main `e9b84b52` via PR #158, API Live on Staging)

- Owner decision: Starter, Pro and Business each get a yearly product next to
  the monthly one; Basic stays free. Yearly reference price = 10 × monthly
  (Thailand: 1,990 / 2,990 / 3,990 THB a year); real prices come from the
  stores. Quotas stay monthly (UTC calendar month) and add-on credits never
  expire.
- New optional keys `REVENUECAT_STARTER_YEARLY_PRODUCT_ID`,
  `REVENUECAT_PRO_YEARLY_PRODUCT_ID` and `REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID`
  (defaults `postdee_starter_yearly`, `postdee_pro_yearly`,
  `postdee_business_yearly`) map to the existing `starter` / `pro` /
  `business` entitlements. Startup rejects a yearly id that equals a monthly
  or add-on id or maps to two plans. Google Play `<subscription_id>:<base_plan_id>`
  ids match by the part before `:`; product id still wins over entitlements.
- With `REVENUECAT_REST_API_V1_KEY`, the webhook resolves `PRODUCT_CHANGE`,
  `EXPIRATION` and events whose plan differs from the current purchased paid
  plan from a fresh subscriber snapshot, so a late event for a replaced
  monthly product cannot cancel or relabel its yearly replacement. Without the
  key Starter/Pro behaviour is unchanged; Business rules are unchanged.
- No route, response field, error code or schema change:
  `GET /billing/subscription` is unchanged and the billing period is not
  stored. `POST /billing/store/verify` stays monthly-only.
- Reference: "Plans And Entitlements", "Subscription products and billing
  periods", `POST /billing/revenuecat/webhooks` and "Environment Variables" in
  the root `API.md`. Delivery (pull request, commit and Staging deploy) is
  recorded below.

Delivered: PR #158 merged as main `e9b84b52` (tree identical to PR head `0db6de59`, CI run 43583470745 green); API deploy `dep-dbs3hqrrjlhs73d2i5j0` Live on Staging 2026-11-14 10:34:35 UTC, no migration. No APK built yet; store products not created yet. Details in `docs/STAGING.md`.

## Several accounts per platform (2026-11-14, branch claude/multi-account-per-platform)

Owner decision: Basic and Starter connect 1 account per platform, Pro 2,
Business 3; one post goes to one chosen account per platform; accounts over
the limit after a downgrade stay connected but locked. Additive and behind
`SOCIAL_MULTI_ACCOUNT_ENABLED` (default `false`, so every plan keeps one
account). New: `accounts`, `canAddAccount`, `accountLimit` and
`multiAccountEnabled` on the connections body; `409 SOCIAL_ACCOUNT_LIMIT_REACHED`
on connect; `DELETE /social-connections/:platform?connectionId=`;
`PUT /social-connections/:platform/active-accounts`; `accounts` in publishing
readiness; `connectionId` on TikTok publishing options; `platformAccounts` and
`platformAccountNames` on `POST /posts`; the platform result code
`SOCIAL_ACCOUNT_LOCKED`; `socialAccountsPerPlatform(ByPlan)` in the billing
status. Migration `20261114120000_social_connection_multi_account`. The
contract is in the root `API.md` under "Several accounts per platform".

## Late RevenueCat expiration for a deleted user (2026-11-14, merged as main c3b33edb, Live on Staging)

- `POST /billing/revenuecat/webhooks` now checks that the PostDee user exists
  before applying an `EXPIRATION`, as it already did for active events, and
  answers `202 ignored` with `REVENUECAT_USER_NOT_FOUND` otherwise. Before,
  the event reached the subscription store, whose owner transaction wrote an
  `ACTIVE` `ManagedUploadOwner` row for any UID; after the deletion evidence
  of a deleted account is pruned (1,092 days), a store subscription the member
  never cancelled could therefore put the deleted UID back for good.
- No new error code, field, environment variable or schema change; existing
  users' expirations are applied exactly as before.

## One upload shared by several posts (2026-11-14, merged as main 0c0df424)

No route, field, error code or schema change. The `POST /posts` reference now
states existing behavior as contract: the same completed `videoS3Key` and
`coverImageS3Key` may be used by more than one post of the same user, and each
post needs its own `clientRequestId`. Mobile's per-channel schedule relies on
this, creating one post per platform with `<draft request id>:<PLATFORM>`.
`apps/api/src/modules/posts/postSharedUploadPosts.test.ts` adds a regression
test for it.

## Age confirmation record (2026-11-13, merged as main 19ff902f)

The Terms draft limits PostDee to adults (age of majority where the member
lives, and at least 18), and the Mobile app gains a one-time self-declaration
screen without a date of birth. The server keeps when an account made the
declaration so the account is not asked again on another device and the
provider has evidence of it.

- **Schema:** nullable `User.ageConfirmedAt`, migration
  `20261113120000_user_age_confirmation` (`ALTER TABLE "User" ADD COLUMN
  "ageConfirmedAt" TIMESTAMP(3);`). No backfill, default or index; existing
  rows stay `NULL` (not confirmed). Account deletion removes it with the
  `User` row; nothing else needs clearing.
- **Routes:** `GET /account/age-confirmation` reads it without creating a user
  row. `POST /account/age-confirmation` with exactly `{ "confirmed": true }`
  ensures the user row, stores the server time only while the column is empty
  (first confirmation wins, repeats return the stored time) and returns it.
  Other bodies answer `400 INVALID_AGE_CONFIRMATION`; store failures answer
  `503 AGE_CONFIRMATION_UNAVAILABLE`, which the owner-operation boundary
  treats as finished work. Both send `Cache-Control: private, no-store`.
- **Account deletion:** the `POST` uses the account-aware write boundary, so
  an account being deleted or already deleted gets the existing
  `409 ACCOUNT_DELETION_IN_PROGRESS` and no row is recreated.
- **Compatibility:** additive. Older Mobile builds never call the routes. No
  other route, gate or environment variable changes.
- **Deploy order:** API and its migration first, then the Mobile build that
  reads it. A Mobile build talking to an older API falls back to remembering
  the confirmation on the device only.

## Accept-Language quality whitespace (2026-11-13, merged as main fae242ff)

The first hosted language smoke exposed a valid header shape emitted by .NET:
`vi; q=0.0, *; q=1.0, en; q=0.8, th; q=0.7`. The existing negotiation library
ignored quality parameters with leading whitespace, so English could win over
an allowed higher-quality language. Normalize only quality-parameter whitespace
on a request-header clone before using the same language negotiator. Original
request headers, language aliases, explicit exclusions, owner content and
CSP/cache behavior are retained. No dependency, migration or environment change.
See the [work record](../superpowers/plans/2026-11-13-store-language-header-whitespace.md).

## Vietnamese and Filipino locale contracts (2026-11-13, merged as main 0cf48616)

`POST /devices.language` and clip-caption `appLanguage` additionally accept `vi`
and `tl`, including regional forms and `fil` aliases. Missing device language
keeps the legacy Thai push default, and unsupported values retain English.
Public page chrome/404s negotiate the same four languages; alias/region/whitespace
exclusions cannot be bypassed through a wildcard. Explicit AI output and clip
evidence retain priority over the final UI-language fallback. No schema/data
migration, backfill, new environment variable or provider activation. Deploy API
before Mobile. Current endpoint references are updated in `API.md`; evidence and
remaining limits are in the [work record](../superpowers/plans/2026-11-13-vietnamese-filipino-ui.md).

## TikTok Direct Post server switch (2026-11-13, merged as main c04635f8)

The publishing provider's TikTok audit is not approved yet, so member-chosen
TikTok Direct Post must be possible to keep off. A new boolean
`TIKTOK_DIRECT_POST_ENABLED` (code default `false`; `render.yaml` Production
`"false"`, `render.staging.yaml` `"true"`) controls only the explicit Direct Post
shape (`publishMode: "DIRECT_POST"` with `musicUsageConfirmed`,
`creatorInfoRevision` and the other member choices).

- **Off:** `GET /social-connections/TIKTOK/publishing-options` and a new
  `POST /posts` with explicit Direct Post settings answer `403
  TIKTOK_DIRECT_POST_DISABLED` (`TikTok Direct Post is not available. Send the
  video to TikTok as a draft instead.`) before any provider call, store write,
  quota or queue work. An idempotent replay of an already accepted post still
  answers as before.
- **Worker:** a queued or scheduled explicit Direct Post fails for TikTok
  before any provider call and is not retried; it is never turned into an
  Inbox draft and its privacy level is never changed. The public result is
  `TikTok Direct Post is not available right now. No video was sent to TikTok.
  Send it to TikTok as a draft instead.`
- **Connections list:** the `TIKTOK` entry always carries
  `directPostEnabled: true|false`; other platforms do not.
- **Unchanged:** `INBOX_DRAFT`, the legacy two-field
  `{ "publishMode": "DIRECT_POST", "privacyLevel": "SELF_ONLY" }` default and
  `PATCH /posts/:id/caption`.
- **Deployment order:** deploy the API before shipping a mobile build that
  reads `directPostEnabled`. Older mobile builds still show the Direct Post
  choice; with the switch off they now receive the `403` above instead of
  posting directly.

## Social account transfer (2026-11-12, local candidate)

One social account (TikTok, YouTube Shorts, Instagram Reels or Facebook Page
Reels) still belongs to one PostDee member at a time
(`@@unique([platform, externalAccountId])`). On 2026-11-12 the owner decided that
a member who completes OAuth for an account another member holds may **move it to
their own account after confirming in the app**. The previous holder's scheduled
posts for that platform are cancelled and the holder is notified. The plan is
[2026-11-12-social-account-transfer](../superpowers/plans/2026-11-12-social-account-transfer.md).

- **Offer:** `POST /social-connections/refresh` with a nonce still answers
  `409 SOCIAL_ACCOUNT_ALREADY_LINKED` with the same message, so old clients are
  unchanged. It adds `"transferAvailable": true` and `"platform"` only when:
  exactly one new integration exists; it has a `platformUserId`; another member
  whose account is active holds that `(platform, externalAccountId)`; and the
  holder's provider integration id differs. A reused provider integration id
  stays blocked without the flag. The attempt stays pending. The body never
  identifies the holder.
- **Confirm:** `POST /social-connections/transfer` with `{ "nonce" }` checks the
  attempt again (owner, profile, platform, expiry) and lists the caller's PostPeer
  integrations again. It then calls the store's `transferConnection`. In one
  Serializable transaction that locks both owners in a stable order, it consumes
  the nonce, removes the expected holder's connection and pending attempt for
  that platform, saves the caller's connection and inserts a
  `SocialConnectionTransfer` row. A changed holder writes nothing. Answers:
  - `200 { connections, connectAttemptConsumed: true }`
  - `400 SOCIAL_CONNECTION_ATTEMPT_INVALID`
  - `409 SOCIAL_CONNECTION_ATTEMPT_EXPIRED`
  - `409 SOCIAL_CONNECTION_TRANSFER_CHANGED`: more or fewer new integrations, or
    the holder changed
  - `409 SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE`: still held, but not movable, for
    example because the holder's account is being deleted
  - `409 SOCIAL_ACCOUNT_ALREADY_LINKED`: another member claims the provider
    integration id; the whole move rolls back

  If the holder disconnected before the caller confirmed, the route finishes as
  an ordinary connect.
- **After commit (best effort, never fails the response):**
  - The previous holder's PostPeer integration is deleted.
  - Their queued posts for that platform are cancelled. A single-platform post is
    removed like `DELETE /posts/:id`, including the queue job. A multi-platform
    post drops that platform from `selectedPlatforms`, `platformSettings` and
    `platformTargets` and keeps its schedule. Posts already publishing or
    finished are untouched.
  - The holder gets a localized push (`type: social_connection_moved`) that
    never names the new owner.
  - The previous holder's PostDee row is already gone, so publish-time target
    revalidation stops their old posts even if a cleanup step fails.
- **Credits:** removing a whole post frees its units as a user cancel does.
  Removing one platform from a multi-platform post refunds one unit: an add-on
  unit first (`addonPostUnits - 1`, never below 0), because add-on units are
  allocated after the monthly allowance. Otherwise the refund comes from the
  monthly count, which is computed from `selectedPlatforms`.
- **Notice:** `GET /social-connections`, refresh and transfer responses add an
  optional `movedAway: { movedAt, displayName? }` to a platform status that is
  not connected, when that platform's account moved away in the last 30 days.
- **Trace:** `Social connection trace` adds `action: "transfer"` and these
  outcomes:
  - `transfer_available`, `transferred`, `transfer_changed`,
    `transfer_unavailable`
  - with `holderCleanup` / `postCancel` (`ok` | `failed` | `skipped`) and
    `removedPosts` / `trimmedPosts` counts. No identifiers.
- **Migration:** `20261112100000_social_connection_transfer` creates the
  `SocialConnectionTransfer` table. It has `fromUser` with `onDelete: Cascade`
  and `toUser` with `onDelete: SetNull`; account deletion also clears or detaches
  rows explicitly. No existing row changes.
- **Deploy order:** API with the migration first, then Mobile. Old Mobile keeps
  showing the "disconnect it from the original account first" guidance.
- **Not verified:**
  - Whether deleting the previous holder's PostPeer integration leaves the new
    owner's provider token working. This needs a real-account Staging check.
  - No live provider flow was run for this change.

## Mobile integration follow-up (2026-11-12)

The Mobile performance/UI/error/post-again follow-up uses existing endpoints and
response shapes. Post-credit shortages retain `402 POST_LIMIT_REACHED`; the
client adds localized guidance and a fresh pre-upload balance check. Retrying an
already uploaded/accepted intent retains its original idempotency and receipt
recovery. An explicit post-again action instead creates a new intent, preserves
editable channel text/settings and requires fresh consent. No API or Prisma
migration is introduced. PR #84's Mobile/API CI is green and Staging APK 12141
has passed native UI, cancelled post-again and local 4K split checks; the API
code still matches Live Staging
`4fd447c8`, so this follow-up requires no API deploy. Source integration does not
claim real-account publishing acceptance or the native post-acceptance notification
prompt: this test account has no connected channels. See the
[integration record](../superpowers/plans/2026-11-12-pending-mobile-integration.md)
and [delivery evidence](../STAGING.md).

## Caption generation pricing (2026-11-11, Staging main 4fd447c8)

Standard costs 1 AI credit per generation and Smart costs 2, independent of the
number of requested platforms. `GET /captions/quota` adds
`captionPricingModel: "per_generation"` and `creditsPerGeneration` in each
`captionTiers` entry.
Legacy `creditsPerChannel` values remain for installed-client compatibility.

`POST /captions/generate-from-clip` accepts optional `pricingModel: "per_generation"`;
with this model, `expectedCredits` must equal the tier's 1/2-credit cost. Legacy
requests without a model may supply the exact historical per-channel quote or
the new cost; both charge the new lower cost. Invalid models or mismatched
quotes return `409 AI_CAPTION_COST_CONFIRMATION_REQUIRED` before reservation.
Legacy Standard requests may continue omitting the quote. Existing response
credit fields report the actual 1/2-credit cost. Monthly/add-on allocation,
atomic reserve/refund, owner isolation and paid-plan checks remain in force.

Deploy API before Mobile. New Mobile blocks multi-channel generation until the
server advertises the new model; older Mobile can display its old higher quote
until updated but the new API charges 1/2 only. No Prisma migration is required.
See [the plan](../superpowers/plans/2026-11-11-unified-caption-wizard.md) for
verification and rollout limits; the exact Live deployment is recorded in [docs/STAGING.md](../STAGING.md).

Mobile's restored channel/part caption categories use the existing per-draft
platform-caption fields. They do not change this generation request or add an
API field; per-generation pricing still applies to the selected target set.

Mobile's restricted-target split journals use local version 2. This does not
change the API or Prisma schema. Do not downgrade Mobile while these journals
exist: older parsers reject v2, but legacy recovery can restore a v1 backup or
expose unrecognized members as ordinary drafts. The new reader validates both
versions and rejects malformed selection metadata.

API contract for PostDee. Keep contracts country-neutral: send timestamps as
ISO-8601 (stored in UTC), preserve provider-neutral plan ids (`BASIC`, `STARTER`,
`PRO`, `BUSINESS`), and avoid Thailand-only fields or formats. Dated headings
record their original scope; see "Current status snapshot" in `ROADMAP.md`
and exact delivery evidence in `docs/STAGING.md`.

## Mobile uploader caption scopes (2026-11-06, Staging APK 12118)

The current local Mobile follow-up places prepared-set caption editing on the
actual parent uploader's Caption step. All/Full/Part selection is local UI
state. Full means a real prepared member, never the retained source backup;
planned per-member destinations remain immutable. Shared text and existing
per-clip/per-platform draft fields retain overrides, including explicit blank
platform values rather than substituting fallback text.

No new endpoint, request/response field, batch-post contract, provider setting,
entitlement, quota or database migration is introduced. The whole AI section
starts collapsed and generation still requires its existing explicit action.
Local scope selection, planning and saves do not consume post units or trigger
AI/upload/publishing. Later group review retains per-member schedules, consent,
stable request identities, accepted checkpoints and unresolved-request recovery.

Final runtime `37b182ef` adds a footer destination-count display correction;
full Mobile analysis is clean and the fresh complete suite passes 5,607 tests /
13 opt-in skips, zero failures, in 12m23s. Matching guarded Staging APK 12118
retains Staging API/Firebase auth-on/mock-off and RevenueCat Test Store
configuration; all 171 current private files are unchanged by installation.
The exact APK 12117 native split/override/save/reopen checks remain historical
evidence for `e7fa4a57`. Fresh 12118 native acceptance is tracked separately in the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md).
The API runtime and contracts are unchanged; no API deploy, database migration,
main merge or push occurred for this revision. No live AI, real store purchase
or social publishing is claimed. APK 12116 evidence below belongs to the earlier
caption route.

## Prior Mobile main-style group caption route (2026-11-05, Staging APK 12116)

The Mobile follow-up changes prepared-group caption chrome and exposes a compact
read-only ranges sheet. Shared/per-clip edits, individual posting times and
final confirmation still use the existing group journal and per-item publishing
pipeline. Keeping the actual shared editor alive across sheet/Next/Back does not
change any route, request/response field, schema, entitlement, quota, environment
variable or migration. AI generation remains explicit; opening this UI does not
generate captions, upload or publish. Existing API contracts remain unchanged.
Mobile verification passed on Staging APK 12116; this does not deploy any API
change. Exact source, artifact and limits are recorded in the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## App-language pushes and automatic captions (2026-11-05, local candidate)

`POST /devices` accepts optional `language`. Both this field and optional
`appLanguage` on `POST /captions/generate-from-clip` normalize region tags
(`en-US` → `en`), keep `th`/`en`, and use English for unsupported values.
Missing/null values preserve legacy behavior. Device registration stores
`language: th | en | null`; re-registering a token updates it, including clearing
it to null when an old client omits the field. Owner scoping and unregister
behavior are unchanged.

Migration `20261105010000_device_token_language` adds nullable
`DeviceToken.language` without a default or backfill. Publish-result, support
reply and support-team pushes send one message per user's language group:
English for `en`, Thai for `th`/null. Payload keys are unchanged; send failures
and invalid-token cleanup are isolated per group. Support pushes contain no
chat content or customer identity. Mobile re-registers the current session's
registered token when its app language changes and displays known publish and
support-reply templates in either interface language.

For Automatic clip captions, evidence remains ordered as spoken language → main
readable on-screen text → seller guidance → app language. Missing `appLanguage`
retains the exact legacy Thai prompt/fallback. Explicit `captionLanguage` still
wins; the 109-language catalog, grounding, channel outputs, response and credit
reservation/refund rules are unchanged. Mobile always sends its app language,
including Automatic. The unused Mobile keyword-caption endpoint remains
unchanged and retains its legacy Thai behavior.

Rollout: **migration and API first, then Mobile**. Old Mobile builds keep Thai
pushes and the Thai caption fallback. No environment variables, feature flags
or dependencies change. This is a local candidate, not a hosted deployment;
verification is recorded in the [work record](../superpowers/plans/2026-11-05-multi-country-push-caption-language.md).

## Manual split source ranges (2026-11-05)

Per-part start/end choices are local planning inputs, not posting dates or
times. They feed the existing native segment request and local group interval
fields; no API field, endpoint, migration, configuration or deployment is
required. Local range editing, preview and preparation consume no credits or
post units. Each resulting member keeps the existing single-post validation,
consent, idempotency and quota contract; provider duration policy is unchanged.

## Clip editor rendering fix (2026-11-05, Staging APK 12111)

This Mobile-only route-shell fix adds no API request, schema, entitlement or
credit-rule change. Opening Caption / AI continues to load the local draft and
read current access; generation/upload still requires its separate explicit
action. No API deploy or database migration is required.

## Mobile posting clarity follow-up (2026-11-05, Staging APK 12110 checked)

No route, payload, database, quota or entitlement change. Reopening valid cached
AI choices is a local presentation action; fresh generation retains the existing
request cost, reservation/refund and usage response. Closing a successful preview
does not undo its generation charge. Local draft preparation/saves consume no
post units. Accepted group receipts are not proof of platform publication; actual
status and TikTok follow-up use the existing post-detail contract. Recovery keeps
the original per-item request identities and never treats an unresolved receipt
as permission to charge/create a replacement post.
Source `3e52737a` passed the full Mobile suite and guarded emulator checks;
this UI-only delivery requires no API deploy or database migration. Real provider
generation and publishing were not exercised during this follow-up.

## Expanded caption languages (2026-11-04, local candidate)

`POST /captions/generate-from-clip` extends the existing optional
`captionLanguage` choices to the 109 text-language entries in
[`shared/caption-languages.json`](../../shared/caption-languages.json), plus `auto`.
All previous 17 codes keep their meanings. Omission/`auto` keep the existing
media-based selection. Request aliases `iw` (Hebrew), `tl` (Filipino/Tagalog)
and `mni` (Manipuri in Meitei Mayek) canonicalize to `he`, `fil` and `mni-Mtei`.
The `mni-Mtei` script tag is retained through writing and audit rather than
discarded as a region suffix. Unknown/malformed choices still fail before
media downloads, provider calls or credit reservation.

The shared versioned catalog generates the API allowlist/script metadata and
Mobile language data; CI checks that both generated files match. Explicit
choices apply to shared/per-platform captions, alternatives, hooks, hashtags
and search metadata. Original media evidence and detected speech stay separate.
Script checks permit the catalog's legitimate writing systems and remain a
sanity check; semantic language and factual fidelity still depend on the audit.

The catalog snapshots Google's general-use **text** language list, not an
exhaustive speech-language guarantee or measured quality on the configured
`gemini-2.5-flash-lite`. No model/provider, quota, environment or schema change.
**Roll out API before Mobile**: older APIs reject the new codes, while older
clients continue sending their existing codes or Automatic. No migration.
See the [work record](../superpowers/plans/2026-11-04-expanded-caption-languages.md).

## Shared-caption-first clip sets (2026-11-05, Staging APK 12109 checked)

The approved inline clip-splitting flow adds no route, request/response field,
database migration, entitlement or environment variable. Planning, encoding
and saving parts operate on device-local files and drafts; they call neither
the publishing API nor an AI provider and reserve no credits.

The Mobile group review saves shared/per-clip captions and independently chosen
dates/times locally, then requires a final explicit confirmation. Each member
uses the existing upload and `POST /posts` contract with its own stable
`clientRequestId`, fresh readiness/consent and server quota checks. No batch-post
endpoint or interval scheduling contract is introduced. Existing post creation
charges one unit per destination; split estimates and local group saves reserve
no quota. Identical intervals may share a draft with multiple destinations.

The selected variant opens the shared caption and existing AI controls inline.
Only an explicit AI action uses the existing caption/upload contract and its
current credits, style, undo and fallback behavior. Shared generation reads the
full retained original (`group.sourceDraftId`), while the source backup remains
unchanged. Optional local `captionContext` stores guidance and canonical output
language (`auto` plus the existing 109 choices); it adds no API field or provider
change. Shared updates preserve custom captions and accepted/unknown request
intents; per-member editing and independent schedules remain available.

An owner-bound local journal checkpoints each accepted post before member-draft
deletion. A partial run retains accepted results and resumes remaining members.
An unknown result first uses the existing read-only submission recovery. Only
explicit Not Found permits a freshly reviewed retry with the same original
request ID and upload receipt; a failed lookup or an expired unknown schedule
does not authorize a new POST. Facebook remains `platform: 'facebook'` with
`platformSpecificData.contentType: 'reel'`, preserving `PUBLISH|PAGE_DRAFT` and
optional `isAiGenerated`, with no Page-feed fallback.

Source `54b222638` builds on `cffe7191` and verified `main` `8a340638` without
API/schema/environment/dependency changes or migration. Final analysis, full Mobile
suite and guarded Staging APK 12109 build/install passed; API health returned HTTP
200 with the same Firebase auth/Test Store configuration. Native shared/override
caption and language-context restart checks passed without changing the source
backup. No live AI, credit spend or social post was made. Detailed current proof
is in the work record. Earlier APK 12108 grouped
review and APK 12104/12105 splitting results remain separate historical proof.
No live AI/real-publishing claim, API deployment, bootstrap change, merge or push
is included. See the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## Clip duration guide (2026-11-04, Mobile-only candidate)

The uploader's read-only TikTok capability lookup reuses the existing
`GET /social-connections/TIKTOK/publishing-options` endpoint and its connection
ID/revision checks. It adds no API fields or endpoints and grants no Direct Post
consent. Facebook/Instagram/Shorts duration guidance is enforced by the Mobile
create-post preflight, not a new server media probe. TikTok Direct Post retains
its existing fresh creator-limit validation on the server. See the Mobile README
for the separate inbox-transfer and Direct Post limits.

PostDee backend API reference.

## Caption output language (2026-11-04, local candidate)

`POST /captions/generate-from-clip` accepts optional `captionLanguage`:
`auto`, `th`, `en`, `zh`, `ja`, `ko`, `vi`, `id`, `ms`, `lo`, `km`, `my`,
`es`, `fr`, `de`, `pt`, `ar`, or `hi`. Omission and `auto` retain the existing
speech-first language choice. These are product output choices, not a certified
list of audio input languages. Invalid values fail request validation before
media download, provider calls or credit reservation.

An explicit choice applies to the caption, alternatives, hooks, search title,
SEO keywords, hashtags and every requested platform caption. Evidence remains
in its original language; `context.detectedSpokenLanguage` still describes the
clip, while `context.selectedCaptionLanguage` describes the requested output.
The generation and audit passes receive the same output preference. Translated
captions must preserve the clip's facts, negation and uncertainty.

Existing evidence checks, platform validation, credit/refund rules and media
cleanup remain in place. Local fallbacks do not claim successful translation;
Mobile retains the seller's existing text on a fallback.

No database migration or new environment variable. **Deploy API first, then
Mobile**: older APIs can ignore an unknown request field, so the new selector
must not be released against an API that lacks this implementation. Old clients
continue to omit the field. See the [work record](../superpowers/plans/2026-11-04-caption-output-language.md).

## Package Test Store activation (2026-11-04, Staging)

Owner-approved Staging overrides enable Business, add-ons and replacement tiers
and set add-on verification to `SANDBOX`. The initial 02:37 Thai-time activation
used API source `2893dabd` with the existing contracts and 30 migrations;
code defaults remain off. Test Store products and the Business entitlement now
exist. Native APK 12101 confirmed
Business through `GET /billing/subscription`; top-ups passed exact receipt/grant
confirmation and catalog balance readback through 360 post units / 200 AI credits.
The later APK 12103 check against Staging API `927a3020` read 550/300 after a
distinct additional Large purchase. Webhook evidence confirms delayed Business
renewal and subsequent final expiry; Basic after expiry retains top-up credits.
This is not raw database inspection, quota enforcement or refund proof.
Production is unchanged.
See the [delivery record](../STAGING.md#package-test-store-activation-2026-11-04).
Earlier dated setup requirements describe their original state.

## Edit scheduled post caption (2026-11-03; Staging 2026-11-04)

`PATCH /posts/:id/caption` edits an owned `QUEUED` post scheduled more than
60 seconds in the future. Request: `{ caption: string, platformCaptions?:
{ <PLATFORM>: string | null }, youtubeTitle?: string, expectedUpdatedAt?: string }`.
Caption overrides apply only to the post's existing destinations; `null` removes
an override and restores the shared caption. YouTube's explicit empty description
and title-from-caption behavior retain their existing validation rules.
The response is `{ status: 'ok', post }`. Post responses add optional `updatedAt`
for optimistic concurrency; new clients return that value when saving.

Mobile recognizes a stored YouTube title matching the composer's suggestion
from the saved effective YouTube caption as automatic. It follows caption edits;
a different custom title is retained. This inference adds no API field or rule.

Only `Post.caption`, nested platform `caption` values and the YouTube `title`
can change. Other settings, consent, destination/account snapshots, video, cover
and schedule remain intact. Existing length and character validation is reused.
This manual edit neither reserves post units nor spends AI caption credits and
does not recheck plan admission for an already accepted post. Publishing and
active-owner guards still apply.

Errors: `404` for an absent or other owner's post; `409 POST_NOT_EDITABLE`
outside `QUEUED`; `409 POST_CAPTION_EDIT_WINDOW_CLOSED` at or below 60 seconds;
`409 POST_CAPTION_CONFLICT` for a changed version/schedule or a lost atomic
write race. Invalid captions use the existing `400` validation codes. Mobile
handles an older API without this route as unavailable and offers recovery.
Malformed fields use `INVALID_CAPTION`, `INVALID_PLATFORM_CAPTIONS`,
`INVALID_YOUTUBE_TITLE` or `INVALID_EXPECTED_UPDATED_AT`; existing channel
validation retains `PLATFORM_CAPTION_INVALID` and `TIKTOK_CAPTION_TOO_LONG`.

Memory and Prisma stores compare owner, status, schedule and the loaded update
version at the write boundary. Both memory polling and BullMQ publishing read
the authoritative caption/settings after a successful publish claim instead of
trusting the enqueue-time copy. Retries, recovery and provider delivery rules
remain in place, including Facebook Page Reels (never a Page feed fallback).

The existing `PATCH /posts/:id` reschedule contract remains compatible with old
clients. **No Prisma migration. Deploy API first, then compatible Mobile.**
Rollback must retain the persisted-settings reader for legacy YouTube posts
with `{ visibility: 'private', title: ... }` and no newly invented consent fields.
Older strict readers may reject this shape after a caption/title edit. Keep the
latest-content-after-claim worker for edited queued jobs and the catalog-5 reader;
do not clear saved posts or designs to roll back.
See the [work record](../superpowers/plans/2026-11-03-edit-scheduled-caption.md)
and the separately owner-authorized [Staging delivery record](../STAGING.md).
Real-account publishing acceptance remains a separate check.

## Store-link theme access (2026-11-03, local candidate)

`GET /billing/subscription` adds `subscription.canUsePremiumProfileThemes`.
It reflects the active effective Starter/Pro/Business plan: a purchase or,
since 2026-11-12, an active admin trial. Purchased credit balances and
development plan headers never enable it. `purchasedPlan` still reports the
purchase separately. The same rule guards `POST /link-in-bio/publish` and the
public `/p/:slug` rendering. New Mobile treats an
absent field or failed lookup as unavailable premium access; deploy API first.
Existing post/caption/link-count entitlements and billing behavior are unchanged.

Only catalog category `minimal` is free. Every other category, including 3D,
Cartoon, other classic categories and future categories, requires membership;
legacy non-minimal themes are covered too. New or changed premium styling on
`POST /link-in-bio/publish` is rejected with
`403 LINK_IN_BIO_PREMIUM_THEME_REQUIRED` without access. Omitted appearance,
legacy catalog replay and content-only edits can retain an existing premium
style; they must not silently replace it with the displayed fallback. Existing
appearance-conflict and link-limit checks retain their contracts.
An unavailable membership lookup returns
`503 LINK_IN_BIO_ENTITLEMENTS_UNAVAILABLE` for a new premium style. Retaining an
existing style is checked against the current row at the atomic write boundary;
a concurrent style change returns `409 LINK_IN_BIO_APPEARANCE_CONFLICT`.

Authenticated profile reads retain authored appearance. Public rendering checks
the profile owner's membership, never the visitor's headers or membership.
Without access or when entitlement lookup fails, it renders a copied Simple
appearance while preserving text, links and user images. It never writes that
fallback to storage, and page responses cannot cache a past entitlement.
Restored membership re-enables the retained design on the next read/render.
Static public decoration assets remain readable for public paid pages.

No Prisma schema migration or data rewrite. API/readers precede compatible
Mobile. Older clients may still preview premium designs locally, but cannot
publish a new premium style without membership, and public output remains
authoritative. Deployment, app installation and remote publication are excluded.

## Combined Staging delivery (2026-11-03, Staging Live)

Owner-approved PR #56 Business and PR #50 posting-readiness UX are on `main`.
Staging is Live at `bd096ea3`, preserving package/top-up behavior and catalog-4
3D/Cartoon compatibility from `6c7ff068`. The Business migration applied before
the compatible API started; Staging now has all 30 migrations. APK 12096 uses
the same source and was installed after the API rollout. The two new sales
switches retain default-off code and no environment values were changed;
actual Dashboard values could not be read. Store setup, native sandbox billing
acceptance and sales activation remain pending. Production is unchanged.
See [delivery evidence](../STAGING.md#ux-การโพสต์และแพ็กเกจ-business--3-พฤศจิกายน-2026).

## Premium storefront category (2026-11-03, local candidate)

The shared profile-template catalog is version 5 and appends category
`premium` with twenty `premium-*` templates marked `"since": 5`; the first 140
entries are byte-identical. `X-PostDee-Profile-Catalog: 5` sees every template.
Header `4` keeps cartoon, `3` both 3D sets, `2` the first 3D set, and missing,
malformed or other values (now including `6`) see classic templates only.
Premium templates are serialized to those clients as `templateId: null` with
their editable appearance on authenticated GET/POST/DELETE; storage and
`/p/:slug` keep the real design, and the exact-replay /
`409 LINK_IN_BIO_APPEARANCE_CONFLICT` rules are unchanged. Published pages
carry `data-template-category="premium"`; `/profile-decorations/` serves the
twenty new PNGs from the catalog-derived allowlist. Premium designs need the
same active Starter/Pro/Business membership (purchase or, since 2026-11-12,
admin trial) as every non-Simple category. No route, schema, entitlement or environment change. **Delivery
order: API before Mobile.** See the [premium plan](../superpowers/plans/2026-11-03-premium-storefront-templates.md).

## Cartoon storefront category (2026-11-02, second set 2026-11-03, local candidate)

The shared profile-template catalog is version 4 and appends category
`cartoon` with twenty `cartoon-*` templates marked `"since": 4`; the first 120
entries are byte-identical. `X-PostDee-Profile-Catalog: 4` sees every template.
Header `3` keeps both 3D sets, `2` the first 3D set, and missing, malformed or
other values (now including `5`) see classic templates only. Cartoon templates
are serialized to those clients as `templateId: null` with their editable
appearance on authenticated GET/POST/DELETE; storage and `/p/:slug` keep the
real design, and the exact-replay / `409 LINK_IN_BIO_APPEARANCE_CONFLICT` rules
are unchanged. Published pages carry `data-template-category="cartoon"`;
`/profile-decorations/` serves the twenty new PNGs from the catalog-derived
allowlist. No route, schema, entitlement or environment change. **Delivery
order: PR #51, then API before Mobile.** See the
[cartoon plan](../superpowers/plans/2026-11-02-cartoon-storefront-templates.md).

## Fourth monthly subscription (2026-11-02, local candidate)

Add the provisional `BUSINESS` plan without renaming Basic, Starter or Pro:
400 post units/month, 220 AI caption credits/month and 50 profile links.
Post and AI allowances reset at UTC calendar month boundaries, independently
of the subscription renewal date. Publishing to N channels uses N post units;
caption consumption retains the existing shared/per-platform accounting.
Links are persistent capacity for the account's single Link-in-Bio profile,
with no monthly reset. Publish validates enabled links; Mobile's Add action
counts all draft rows, including disabled ones. A downgrade preserves an
already stored profile, while subsequent publishing enforces the lower cap.

`GET /billing/subscription` adds `subscription.businessPlanAvailable`, default
false when omitted by an older API, and requires the RevenueCat provider. It is
an offer flag independent of the
effective or purchased plan. `POST /billing/purchase-readiness` accepts optional
`plan: "BUSINESS"`; a compatible enabled API must echo that exact plan before
the new client opens a Business checkout. Disabled offers return
`BUSINESS_PLAN_UNAVAILABLE`; legacy readiness callers retain their contract.
RevenueCat restore and provider reconciliation remain valid when this sale gate
is off. Real Business purchase requires the RevenueCat SDK path; direct Store
verification bypass is explicitly unavailable for Business. Local mock fixtures
are not a real checkout capability. Business inherits Pro's scheduling/visual-caption
capabilities, can use existing separate non-expiring top-up banks, and never
changes a historical top-up's frozen quantities.

Configuration: `BILLING_BUSINESS_ENABLED=false`,
`STORE_BUSINESS_MONTHLY_PRODUCT_ID=postdee_business_monthly`,
`REVENUECAT_BUSINESS_PRODUCT_ID=postdee_business_monthly`, and
`REVENUECAT_BUSINESS_ENTITLEMENT_ID=business`. These identifiers are proposed,
unpublished setup requirements. RevenueCat subscriber snapshots select Business
before Pro and Starter; expiration/refund reconciliation retains a still-active
lower entitlement rather than blindly assigning Basic. Existing Starter/Pro
direct-store handling keeps its single stored subscription and original behavior;
it does not enumerate independent lower subscriptions. Business direct bypass
requires separate authoritative current-status/grace/refund work before support.
Store checkout prices remain metadata, not a hardcoded THB charge.

Business checkout requires fresh RevenueCat SDK ownership evidence on the
client. A fresh purchase must have no active Store subscription; an upgrade
must identify one purchased Starter/Pro subscription in the current Store.
Stale API state, cross-store/family-shared or ambiguous memberships require
restore/reconciliation before payment. Android sends the old product with
`chargeProratedPrice` replacement: immediate access, the existing billing date
and a Store-computed difference. iOS requires the main plans to share an App
Store subscription group. Store replacement failures never fall back to a new
parallel purchase. Active purchased Business cannot start a lower-plan checkout
in the app; manage/cancel it in the original Store and wait for verified expiry
or reconciliation before buying a lower plan. These rules do not change
the existing Starter/Pro checkout paths.

Apply `20261102020000_business_subscription_plan` before the new API/Prisma
client. It adds the enum value and extends the existing paid-trial constraint;
existing subscription, trial and top-up rows are preserved. Upgrade all API/worker
readers, then release compatible
Mobile, configure/test store mappings and separately approve the sale flag.
Old installed clients may map Business to Basic or reject >20-link profiles;
this additive server change cannot retrofit those clients. Do not offer the
plan or grant Business trials until compatible builds are available, and do not
revert to readers that
cannot understand Business after such subscriptions exist. The combined Staging
migration/API delivery is now owner-authorized, with execution and readback
pending; store setup, native sandbox billing acceptance and activation remain
separate gates.

## Replacement top-up catalog and immutable grants (2026-11-02, consolidated draft)

The consolidated paywall presents the product list in Add-ons and subscriptions
in Main plans. Per-item sale flags are authoritative for the new list; legacy
scalar flags remain solely for old-client compatibility. Category navigation
does not change confirmation, purchase recovery or quota-consumption contracts.

`GET /billing/addons` keeps the installed-client scalar fields for the legacy
100-post / 50-caption SKU, reference `priceThb: 49`, and non-expiring
`policyVersion: 2`. It adds `catalogVersion: 3` and `products`, with per-item
`id`, `productId`, `postUnits`, `aiCaptions`, `priceThb`, `enabled` and `eligible`:

| ID | Store product ID | Post units | Caption credits | THB reference |
| --- | --- | ---: | ---: | ---: |
| small | `postdee_post40_caption25` | 40 | 25 | 49 |
| medium | `postdee_post90_caption50` | 90 | 50 | 99 |
| large | `postdee_post190_caption100` | 190 | 100 | 199 |

The reference price is not the checkout quote; Mobile uses the exact matching
store product's localized `price`. The legacy `postdee_post100_caption50` and
configured historical alias remain 100 / 50. `purchasedPacks` counts valid ledger
transactions, rather than dividing accumulated credits by 100. New Mobile falls
back to the legacy single pack when an older API omits the product list.

The legacy scalar offer keeps its existing sale gate for installed old clients;
the new product list presents only the three replacements. Retiring new sales
of the legacy store product is a separate rollout decision. It must not delete
its receipt history, disable fulfillment, or change its 100/50 grant.

`POST /billing/addons/confirm` retains its request shape. The server selects the
grant from the verified SKU and stores it once per canonical transaction.
Confirmed responses include `productId` and that transaction's stored
`postUnits` / `aiCaptions`; duplicates, restored receipts and refunds cannot
rewrite them. Old clients may ignore the added product field. Verification and
pending recovery remain available when sales are off or membership has expired.
Unknown products cannot create new grants. Existing stored historical receipts
retain their original grant and exact owner, environment and receipt namespace
checks. Post and caption balances/consumption stay separate, monthly quota is
used first, and purchased-credit deficits after refunds remain charged.

`BILLING_ADDON_TIERS_ENABLED=false` is the additional default-off gate for the
three replacements. It requires the existing add-on sale/provider readiness
gate as well. It does not activate store products or alter old subscription
rights. The additive migration `20261102010000_addon_grant_snapshots` adds frozen
per-purchase quantities, with 100 / 50 defaults for every historical row and
late legacy writer. Deploy migration and compatible API readers to **all**
instances, then Mobile, then separately authorized store setup/sandbox checks
and sales activation. Once a different-sized SKU has a ledger row, do not roll
back to the former purchase-count × 100 / 50 reader. See the
[verification and rollout record](../superpowers/plans/2026-11-02-multi-sku-topups.md).

## Second 3D storefront set (2026-11-02, local candidate)

The shared profile-template catalog is version 3 and adds ten `dimensional-*`
templates marked `"since": 3`; the first 110 entries are byte-identical.
`X-PostDee-Profile-Catalog` is now read as an exact release number: `3` sees
every template, `2` sees the classic and first ten 3D templates, and missing,
malformed or other values (including `4`) see classic templates only. A
template a client cannot see is serialized as `templateId: null` with its
editable appearance on authenticated GET/POST/DELETE; storage and `/p/:slug`
keep the real design. A null-template `minimal` snapshot from such a client is
an exact replay (styling preserved) or `409 LINK_IN_BIO_APPEARANCE_CONFLICT`,
as for catalog 1. `/profile-decorations/` serves the ten new PNGs from the same
catalog-derived allowlist. No route, schema, entitlement or environment change.
**Delivery order: API before Mobile** (an older API rejects the new IDs and
treats header `3` as a legacy client). See the
[second-set plan](../superpowers/plans/2026-11-02-3d-storefront-second-set.md).

## Caption evidence and bounded generation (2026-11-01, Staging API delivered)

`POST /captions/generate-from-clip` retains the existing request, response fields,
per-channel `expectedCredits` and atomic monthly/purchased-credit accounting.
The Gemini provider reads actual media into evidence, writes from those facts,
then audits/repairs the draft against the same evidence. These three bounded
provider calls still cost the same number of user caption credits; only the
first sends media. The later calls send request-local text, with no extra storage.

- Insufficient evidence returns the existing `200` fallback shape with optional
  `fallbackReason: "INSUFFICIENT_EVIDENCE"`, `isFallback: true` and zero charged
  credits. Provider failure may add `fallbackReason: "PROVIDER_UNAVAILABLE"`.
  Local fallback text is an editable placeholder with no fabricated clip facts.
- The request has a finite lifetime; timeout returns `504
  CAPTION_GENERATION_TIMEOUT` after refunding its reservation. Disconnects cancel
  pending media/provider work and release the request's media slot.
- Generated platform text, including appended hashtags, must pass the same
  constraints as publishing before it counts as a successful generation.
- All additional fields are optional. Existing installed clients retain their
  generic fallback behavior; the new Mobile candidate explains the reason and
  preserves manual text. Media ownership and paid-plan checks are unchanged.

Deploy API first, then Mobile. No database migration, destructive cleanup,
dependency upgrade or new environment variable is required. Live/native limits
and validation are in the [verification
record](../superpowers/plans/2026-11-01-caption-quality-reliability.md).
Staging is Live at `604ecad7` after exact-commit CI; no environment value or
migration changed. English real-provider quality and hosted end-to-end acceptance
remain pending. See [delivery evidence](../STAGING.md). Production is unchanged.

## Readability and push diagnostic follow-up (2026-11-01, Staging API delivered)

Public storefront HTML improves Thai avatar initials, telephone wrapping,
heading spacing and odd final grid tiles, preserving escaped content, CSP,
all 3D templates and catalog 2 compatibility. No route or JSON shape changes.
Push monitoring adds only fixed allowlisted `push_error` categories; raw
Firebase messages, tokens, recipients and notification contents stay excluded.
Dead-token cleanup, best-effort delivery and existing failure contracts remain.
Mobile's separate permission budget and native-app-first OAuth add no backend
contract. No schema/migration, entitlement, dependency or environment change.
The API is Live on Staging at `449b4657`; the Mobile update is not installed.
Native acceptance remains pending. See the
[integration record](../superpowers/plans/2026-11-01-pending-work-integration.md).

## 3D storefront catalog compatibility (2026-11-01, local candidate)

The shared profile-template catalog is version 2 with ten new `dimensional-*`
IDs, alongside the unchanged 100 previous entries. The appearance JSON remains
version 1 and retains the existing seven fallback theme IDs; no Prisma schema
change or migration is needed. The package limits remain Basic 2, Starter 7 and
Pro 20 active links, with no paid-only template gate.

New Mobile requests send exactly `X-PostDee-Profile-Catalog: 2` on authenticated
`GET /link-in-bio`, `POST /link-in-bio/publish` and
`DELETE /link-in-bio/publish`. Those responses include the actual dimensional
template ID. A missing or different header receives the same colors, images
and content with `appearance.templateId: null` and the existing fallback theme.
This is response serialization only: reads do not rewrite the saved selection,
and the public `/p/:slug` page still renders the actual 3D design. Classic
template responses remain unchanged. Profile responses retain `Cache-Control:
no-store` and vary on the catalog header.

If an older app republishes its exact current fallback appearance, the atomic
write keeps the stored 3D selection, including a styling update after the
compatibility read. If a legacy or unrecognized-catalog client instead sends
a `minimal`/null-template fallback that differs from the current saved 3D
fallback, publishing returns `409 LINK_IN_BIO_APPEARANCE_CONFLICT`. This covers
both edited fallbacks and stale snapshots read before a newer design was saved;
the API cannot distinguish their intent. It changes no profile/name, validates
no images and runs no publication/image cleanup. Reload current page data or
update the app before retrying.

Known classic-template IDs and distinct legacy theme IDs remain explicit
replacements. A version 2 client can explicitly clear its template with null.
Omitting appearance continues to preserve the current stored appearance.

Published public links remain readable without authentication. The new header
does not grant ownership or change authenticated management/image-owner guards.
Artwork filenames are fixed catalog IDs served through the same-origin PNG
allowlist; no user-supplied asset URL or script is added, and CSP stays intact.

Deliver the compatible API before the new Mobile build: the old API rejects
unknown template IDs. No merge, push or deployment has been authorized for this
feature. See the [implementation and verification checklist](../superpowers/plans/2026-11-01-3d-storefront-templates.md).

## Social post analytics retirement (2026-11-01, local candidate)

Social post analytics was retired on 2026-11-01. The authenticated legacy
summary endpoint returns `410 ANALYTICS_RETIRED`, and the compatibility
subscription field `canUseAnalytics` is always `false`. Publishing status,
historical data cleanup and Firebase app telemetry remain separate.

Deploy API before Mobile. Older clients receive the explicit retirement error;
the compatibility subscription field and historical stores remain available.
No schema migration, new feature flag or destructive cleanup is required.

## Dot, the AI support helper (2026-10-28, phase 3 local candidate)

Dot answers most support chat messages (the team may be one person) when
both switches are on: the
server's `SUPPORT_BOT_PROVIDER` (`off` default, `mock` for local only and
refused in production, or `openai`, which reuses `OPENAI_API_KEY` and
`OPENAI_SUPPORT_BOT_MODEL`, default `gpt-4o-mini`) and an owner's global
switch in the admin console (no saved setting = off).

- `GET /support/chat` adds `bot: { available }`, `thread.botEnabled` and
  `thread.teamRequested`. Messages may now have `sender: "BOT"`; clients
  must accept it.
- `POST /support/chat/messages` is unchanged; Dot's reply is written after
  the response and arrives through polling. Dot answers only the newest
  member message and sets `WAITING_MEMBER`. When Dot needs a person it sets
  `teamRequested`, and the thread then stays `WAITING_TEAM` through Dot's
  later replies; Dot keeps answering.
- `POST /support/chat/handoff` (signed-in member, no body) asks the team to
  look: `200 { status, thread: { status: "WAITING_TEAM", botEnabled: true,
  teamRequested: true } }`, `404 SUPPORT_THREAD_NOT_FOUND` before the first
  message. Dot keeps helping meanwhile.
- A team reply clears `teamRequested` and leaves Dot on; only the admin
  per-thread switch turns Dot off. Closing clears the flag and turns Dot on.
- Sentry signals (optional): with `SENTRY_SIGNALS_TOKEN` (a Sentry auth token
  with `event:read`) next to the existing `SENTRY_DSN`/`SENTRY_ENVIRONMENT`,
  the API runs one `GET /api/0/organizations/{org}/issues/` search per area
  (TikTok/YouTube/Instagram/Facebook publishing, scheduler, uploads, AI
  captions, general 5xx) for unresolved issues seen in the last
  `SENTRY_SIGNALS_WINDOW_MINUTES` (default 30), cached for 2 minutes. The
  organization, region and project come from the DSN;
  `SENTRY_SIGNALS_PROJECT_IDS` can add projects. Dot gets only the fixed
  Thai area label and last-seen time, never issue titles. `view:
  "incidents"` adds `signals: { configured, checkedAt, failed, signals[] }`
  with titles and links for administrators.
- Admin: `view: "support"` adds `bot: { provider, enabled, updatedAt }`;
  `POST /admin/api/support/bot-settings {enabled}` is owner-only (`409
  ADMIN_SUPPORT_BOT_UNCONFIGURED` when the provider is `off`);
  `POST /admin/api/support/thread-bot {userId, enabled}` is for owners and
  viewers.
- Limits: 20 Dot replies per member per 24 hours, 500 output tokens, 20 s
  timeout; any failure becomes a fixed handoff message, and reaching the
  daily limit posts one fixed message. Dot receives only open notices,
  Sentry area labels, plan facts, the plan and the last five posts' statuses with
  translated failure reasons, plus the last 20 messages with emails, phone
  numbers and long digit runs removed.

Deployment: migration `20261028030000_support_bot` (additive). Update the
privacy policy before an owner turns Dot on. See the [Dot plan](../superpowers/plans/2026-10-28-support-bot-dot.md).

## Support chat (2026-10-28, phase 2 local candidate)

One continuous conversation per member, answered by administrators in the
admin console. The optional Dot helper is described above.

### `GET /support/chat`

Signed-in member only, `Cache-Control: private, no-store`. Without `after` it
returns the latest 100 messages; with `after=<cursor>` only newer ones (up to
100), which is what Mobile polls every 5 seconds while the chat is open.

```json
{
  "status": "ok",
  "thread": { "status": "WAITING_MEMBER", "lastMessageAt": "2026-10-28T09:20:00.000Z" },
  "messages": [
    { "id": "7d1f9c3a-2b4e-4c8a-9f10-000000000001", "sender": "MEMBER", "body": "โพสต์ไม่ขึ้น", "createdAt": "2026-10-28T09:12:00.000Z" },
    { "id": "7d1f9c3a-2b4e-4c8a-9f10-000000000002", "sender": "TEAM", "body": "ทีมงานกำลังดูให้", "createdAt": "2026-10-28T09:20:00.000Z" }
  ],
  "cursor": "opaque"
}
```

`thread` is `null` before the first message. `cursor` echoes the request when
nothing is new. Team replies never carry the administrator's identity.
`400 SUPPORT_CURSOR_INVALID` for a malformed cursor.

### `POST /support/chat/messages`

Body `{ "id": "<UUID>", "body": "..." }`; returns `201 { status, message }`.
The app makes the UUID once per message and reuses it on retry, so a retry
after a lost response returns the stored message instead of a duplicate.
`body` is 1–1000 characters after trimming; newlines are kept, other control
characters are rejected. The thread becomes `WAITING_TEAM` (a closed thread
reopens). Errors: `400 SUPPORT_MESSAGE_INVALID`, `409
SUPPORT_MESSAGE_CONFLICT` (id reused with other content), `429
SUPPORT_MESSAGE_LIMIT` (100 member messages per rolling 24 hours), the global
and a per-client limit of 20 sends per minute, and the usual account-deletion
`409 ACCOUNT_DELETION_IN_PROGRESS`.

The 2026-10-29 admin alert candidate preserves this response contract. A
best-effort administrator push is sent after the response only when a newly
stored member message moves the conversation into `WAITING_TEAM` (a new
conversation, or one that was `WAITING_MEMBER` or `CLOSED`). Follow-ups while it
already waits, retries with the same message id, and messages the in-app bot
will answer (bot available and on for that thread) send no push.
Recipients are the deduplicated configured owner and viewer UIDs with
registered Mobile devices. The generic payload has
`{ userId: "<recipient administrator UID>", type: "support_new_message" }`
and contains no member identity or message text. It uses the existing
`PUSH_SENDER=firebase` configuration. A handoff request without a new member
message updates the pending count but sends no additional push.

### `GET /admin/api/support/pending-count` (2026-10-29 candidate)

Owners and viewers only, with the existing Firebase admin authentication and
rate limit. Returns `{ "count": 3, "checkedAt": "2026-10-29T00:00:00.000Z" }`
with `Cache-Control: private, no-store` and no member data. `count` is the
number of conversations whose status is `WAITING_TEAM`, across all pages and
inbox filters. It is not an unread-message count: opening a conversation does
not clear it; replies, closes and Dot's existing status transitions determine
whether the conversation remains counted. This read-only GET does not need
the write-only Origin/header checks.

The admin navigation badge reads this endpoint on login/resume and every 30
seconds while visible, pauses when hidden and retains the last count with a
stale indicator if a read fails. It displays `99+` above 99 and does not reload
the open conversation or a reply draft. No new environment key or migration.

### Administrator commands (owners and viewers)

| Route | Contract |
| --- | --- |
| `POST /admin/api/view` | `view: "support"`; optional `status` (`WAITING_TEAM`/`WAITING_MEMBER`/`CLOSED`), `query` (email or name), opaque `cursor`; newest conversation first, 50 per page, no CSV |
| `POST /admin/api/support/thread` | `{userId}`; thread, latest 200 messages (`byYou` marks the caller's own replies), `hasEarlier`, member email/name/purchased plan |
| `POST /admin/api/support/reply` | `{userId, id (UUID), body}`; runs inside the member's owner lifetime, sets `WAITING_MEMBER`, and sends one push (`type: support_reply`, generic text) the first time the reply is stored |
| `POST /admin/api/support/close` | `{userId, lastMessageId}`; closes only if no newer message arrived (`409 ADMIN_SUPPORT_THREAD_CHANGED` otherwise) |

Other errors: `404 ADMIN_SUPPORT_THREAD_NOT_FOUND`, `409
ADMIN_SUPPORT_MEMBER_DELETING`, `503 ADMIN_SUPPORT_UNAVAILABLE`.

Deployment: migration `20261028020000_support_chat` adds `SupportThread` and
`SupportMessage` (additive, cascade from `User`, so account deletion removes the
conversation). No environment flag. Replies notify through the existing
`PUSH_SENDER`; with the mock sender they are saved but no push is sent. The
Mobile entry ("แชทกับทีมงาน" under Account help) needs a new build. See the
[support chat plan](../superpowers/plans/2026-10-28-support-chat-room.md).

## Service status notices (2026-10-28, local candidate)

Administrators publish customer-facing notices while the app has a problem;
the Mobile Home shows open ones as a banner. This is phase 1 of the support
chat plan; the chat room and AI support bot are later phases.

### `GET /support/status`

Public on purpose (no sign-in), so the notice still reaches people while login
itself is failing; it is covered by the global rate limit and sent with
`Cache-Control: public, max-age=30`.

```json
{
  "status": "ok",
  "incidents": [
    {
      "id": "0f7c2a51-3b8d-4e7a-9c1f-5d2e6b8a9c01",
      "title": "TikTok ส่งคลิปช้ากว่าปกติ",
      "message": "โพสต์ที่ตั้งเวลาไว้จะส่งต่ออัตโนมัติ ไม่ต้องส่งซ้ำ",
      "platforms": ["TIKTOK"],
      "stage": "IDENTIFIED",
      "startedAt": "2026-10-28T07:00:00.000Z",
      "updatedAt": "2026-10-28T07:30:00.000Z"
    }
  ],
  "checkedAt": "2026-10-28T08:00:00.000Z"
}
```

Only open notices are listed (newest first, at most 5 can be open). `stage` is
`INVESTIGATING`, `IDENTIFIED` or `MONITORING`; an empty `platforms` list means
the whole app. Administrator ids are never included. A store failure returns
`503 SERVICE_STATUS_UNAVAILABLE` with `no-store`; Mobile then keeps its last
known notices and shows no error.

### Administrator commands

`POST /admin/api/view` with `view: "incidents"` lists every notice (open and
closed, newest first, opaque `cursor`, no CSV) for owners and viewers.
`POST /admin/api/incidents` is owner-only and needs no recent re-login, so an
owner can post during an outage:

| Field | Rule |
| --- | --- |
| `action` | `CREATE` or `UPDATE` |
| `id` | UUID; for `CREATE` the browser makes it once and reuses it on retry |
| `expectedVersion` | `UPDATE` only; the version the owner reviewed (optimistic lock) |
| `title` | 3–80 characters, one line |
| `message` | 3–500 characters, newlines allowed |
| `platforms` | Subset of TikTok/YouTube Shorts/Instagram Reels/Facebook Reels |
| `stage` | `CREATE`: an open stage; `UPDATE` may also send `RESOLVED`, which closes it for good |

A retried `CREATE` or `UPDATE` that already landed returns the stored notice.
Errors: `400 ADMIN_INCIDENT_INVALID`, `409 ADMIN_REQUEST_CONFLICT` (id reused
with other content), `409 ADMIN_INCIDENT_LIMIT` (5 open), `409
ADMIN_INCIDENT_CHANGED` (someone else updated it), `409
ADMIN_INCIDENT_RESOLVED`, `404 ADMIN_INCIDENT_NOT_FOUND`, `503
ADMIN_INCIDENT_UNAVAILABLE`.

Deployment order: apply migration `20261028010000_service_incidents` (one new
table, additive) with the API deploy; no environment flag is needed. The admin
tab ships with the API. The Home banner needs a new Mobile build; older apps
simply never call the route. See the
[service status plan](../superpowers/plans/2026-10-28-service-status-notices.md).

## Caption cost confirmation (2026-10-25, implementation candidate)

`POST /captions/generate-from-clip` derives its cost from validated `platforms`:
1–4 distinct destinations cost 1–4 credits. Omitting `platforms` costs one
credit for shared-caption generation; `POST /captions/generate` also remains
one credit. Starter/Pro monthly limits (50/120), add-on packs and prices are
unchanged. One provider generation operation still produces the selected set.

The new Mobile sends `expectedCredits` equal to its displayed cost. When
supplied it must match the server-derived cost; multi-platform requests must
include it. Missing/mismatched confirmation returns `409` with code
`AI_CAPTION_COST_CONFIRMATION_REQUIRED` before quota reservation or provider
work. Its error `quota` contains `requiredCredits` and `chargedCredits: 0`.
Legacy shared/one-platform requests may omit it. Invalid platform values remain
`400`; the API never accepts a client price as authoritative.

The complete cost is reserved atomically, included monthly quota first and then
the nonexpiring add-on bank. Insufficient combined balance returns `429
AI_CAPTION_QUOTA_REACHED` with actual remaining quota and `quota.requiredCredits`,
without partial debit or provider work. A failed/fallback/incomplete result
releases the entire batch. Quota metadata adds `requestedCredits` and
`chargedCredits`; the latter equals the cost when charged or zero after a
successful full refund. The existing `charged` boolean remains optional: it is
reported for fallback results, and omission on normal success means `true`.
Rejecting a successfully generated preview does not refund the generation.

Coordinate API and Mobile rollout. Older multi-platform clients must update
instead of silently being charged more than their fixed one-credit display.
New Mobile against the older API can quote multiple credits while that API
still charges one. No schema, migration, provider or environment flag change is
required. This is not a deployment receipt; see the
[credit-per-channel plan](../superpowers/plans/2026-10-25-caption-credit-per-channel.md).

## Caption quota read (2026-10-25, implementation candidate)

### `GET /captions/quota`

Returns the authenticated user's effective plan and current AI caption quota
with `Cache-Control: no-store`. This read does not generate captions, upload
media, reserve usage, consume purchased credits or accept caller-selected
user/plan/month overrides. Missing authentication returns `401`.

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
  }
}
```

Monthly limits remain Basic `0`, Starter `50` and Pro `120`. The usage ledger
and current UTC month are the same as caption generation; the route uses the
existing server clock. `remainingThisMonth` is `max(limit - usedThisMonth, 0)`,
retaining recorded use after a downgrade. `addonRemaining` is the existing
nonexpiring purchased bank after add-on usage. Paid `availableGenerations`
combines monthly remainder and that bank even when new add-on purchases are
disabled. Basic can read a retained bank but has `availableGenerations: 0`;
the read does not unlock paid AI access.

The Mobile visibility follow-up renders this validated snapshot for all plans
in both shared and advanced caption modes. Basic shows its actual `0` monthly
limit/remainder and any retained `usedThisMonth`, plus a small paid-eligibility
hint; its purchased bank must not be shown as spendable. Display units are
credits. This is a Mobile presentation change using the existing response;
Basic still cannot generate AI captions. Loading/failed reads remain retryable
unknown states rather than fabricated zero balances. An updated Mobile build
must be installed to see the follow-up; no API/schema or pricing change is needed.

Deploy this additive API before distributing the quota-strip Mobile build.
An older API returning `404` leaves the strip unavailable with a retry action,
not an invented zero balance. The quota-read addition itself does not alter
generation/fallback/refund, trial or selection rules; current credit spending
follows the cost-confirmation contract above. No schema, migration,
environment flag or provider change is required. This record does not claim a
deployment; scope and verification are tracked in the
[quota-strip plan](../superpowers/plans/2026-10-25-caption-quota-strip.md).
## Mobile per-channel duration checks (2026-10-25, local candidate)

This Mobile-only candidate adds early duration warnings after video pick,
prefill and draft restoration. Connected channel rows report incompatibility;
unselected incompatible rows cannot be added, selected ones remain removable,
and Next/final confirmation stay blocked until selected errors are resolved.
Select all adds only compatible channels without deleting existing selections.

Local limits are Facebook Page Reels 3–90 seconds, YouTube Shorts at most 180,
Instagram Reels 3–900, TikTok Inbox at most 600, and TikTok Direct at most
min(600 seconds, the fresh connected creator limit). These are client checks,
not new trusted server media validation or a guarantee of provider acceptance.
Unknown source hints do not establish compatibility. Actual outgoing-file
validation and TikTok preparation/Direct guards remain required.

No request field, backend route, schema, migration, quota or feature flag changes.
Accepted idempotent recovery remains before new submission guards; cached receipts
and original request IDs are retained. No already queued schedule is rewritten.
Mobile tests, analysis and Staging APK12052 build/package/signature checks pass;
installation and native runtime are still unverified.
Primary source review on 2026-10-25 is recorded in the [preflight plan](../superpowers/plans/2026-10-15-platform-publish-preflight.md#per-channel-duration-alerts--2026-10-25-local-candidate);
real-account PostPeer publication remains unverified.
## Social linking security Batch 2 (2026-10-23, review candidate)

New links require an authenticated, single-use connect attempt. The updated
connect and refresh contracts below supersede the earlier profile-only polling
flow. Existing saved connections can still be listed and reconciled, but a
legacy refresh without a nonce cannot import or replace an account.

This candidate adds one Prisma migration. Run the read-only
[`social-linking-preflight.sql`](../../apps/api/prisma/social-linking-preflight.sql)
against each target database before rollout; both result sets must be empty.
The migration also locks/checks the table and aborts on duplicates without
deleting or reassigning connections. Apply the migration and API before updated
Mobile. Old Mobile cannot finish a new connection after this API change until
it is updated; saved connections and publishing retain their existing contracts.
Hosted duplicate counts and real PostPeer completion are **not verified**.
Staging external database access is blocked and Production is suspended; no
access settings were changed. See the
[Batch 2 validation and rollout record](../superpowers/plans/2026-10-23-social-linking-security-batch2.md).

## Mobile AI caption selection (2026-10-23, Staging Live)

The advanced composer can request captions for an explicitly chosen subset of
the four supported channels. The initial AI selection is empty; requesting
generation requires 1–4 selections. These are generation targets, independent
of destinations selected for publishing. The client sends only their existing
API enum values in `POST /captions/generate-from-clip`'s optional `platforms`
array. The then-deployed contract already supported this subset; the original
Mobile selection follow-up required no backend runtime or deployment change.

The original release used one credit per set; that rule is superseded by the
2026-10-25 cost-confirmation contract above. Missing/malformed output retains
whole-request fallback and refunds the entire reserved batch;
`quota.charged` reflects whether release succeeded.
The client previews/applies/undoes only the requested captions and preserves all
unselected text. The four manual editors remain available regardless of the
generation selection.

`aiCaptionPlatforms` is optional local-draft metadata, defaults to an empty set
for historical drafts, and is never added to post creation/recovery requests
or reusable account/channel defaults. This work changes no publish settings
contract, database schema, migration or environment variable. Checks
pass 2,504 API tests, typecheck/build, Prisma validation/helper typecheck and
the Mobile checks recorded below. Feature `dab94fb` is merged/pushed and its
Backend/Mobile CI passes. The user-authorized Staging synchronization deploy
is Live on that exact source, with unchanged runtime settings, 22 migrations
and none pending. Health/readiness and unauthenticated-route barriers pass.
APK **12043** is installed; emulator selector/draft smoke passes without any
AI request, quota spend or post. iOS no-codesign CI also passes; actual
provider acceptance remains unverified. Track results in the
[selection work record](../superpowers/plans/2026-10-23-caption-target-selection.md).

## Per-platform caption contract (2026-10-23, Staging Live)

The optional `caption` string in each `platformSettings.<platform>` object
overrides the shared post caption for that destination. TikTok, Instagram and
Facebook overrides must be nonempty after trimming. YouTube accepts `""` or
whitespace, normalized to an explicit empty description; it does not fall back
to shared text. All required settings for that destination remain required,
including YouTube's title; a caption-only object does not replace those
settings. Absence means use the shared `caption`, preserving existing clients
and historical posts.
The top-level post `caption` remains part of the existing request and immutable
intent. Mobile supplies a compatibility summary from the selected effective
captions in advanced mode, while retaining the original shared text locally.

New-post validation, TikTok Direct validation, immutable replay/recovery,
JSON persistence, queued execution and provider mapping retain and use the
effective per-destination text. A changed override conflicts with the original
accepted submission intent. The optional field does not change visibility,
disclosures, destination ownership, scheduling, quotas or posting modes.
`FACEBOOK_REELS` retains its existing key; the 2026-10-24 contract below routes
it to Facebook Page Reels only. Real-account E2E remains pending.

The existing `POST /captions/generate-from-clip` additionally accepts optional
`platforms` and can return `platformCaptions`; its detailed contract is below.
Both additions use existing JSON/storage paths and require no database
migration. Deploy the updated API before Mobile sends these fields; old API
parsers can reject the new settings. Staging serves the contract at `a391bc4`,
with APK 12042 installed after API deployment. Final CI, health/readiness,
authentication barriers and three authenticated installed-client subscription
reads passed. This does not establish actual multi-caption provider quality or
real destination publication. See the
[feature work record](../superpowers/plans/2026-10-23-platform-captions.md).

## Opt-in Sentry reporting (2026-10-23, Staging Live)

The candidate adds internal error monitoring without changing public routes,
request/response shapes, authentication, status codes, provider retry rules,
quotas or database schema. `@sentry/node` is pinned to `11.8.0`. The API and
its in-process publisher use the reporter; the optional BullMQ worker initializes
the same boundary when run separately.

| Environment variable | Default / requirement |
| --- | --- |
| `SENTRY_DSN` | Empty disables reporting. Use the API project's HTTPS ingest DSN only in the target environment's untracked configuration. |
| `SENTRY_ENVIRONMENT` | Set explicitly when a DSN is enabled: `development`, `staging` or `production`. Do not derive Staging from `NODE_ENV=production`. |
| `SENTRY_RELEASE` | Optional safe build identifier, for example `postdee-api@<commit-sha>`; no customer details, URL/query or credentials. |

Malformed enabled server configuration is rejected at startup. SDK/transport
failure is contained and does not change API responses or publishing safeguards;
shutdown flush is bounded. Expected 4xx responses are not reported. Unexpected
5xx responses and unhandled request errors use safe method/route-template/status
labels, and handled provider, publisher, scheduler and worker failures use
allowlisted operation/platform labels. These reports do not retry or resend a
post, repair its history or consume quota.

The only automatic fatal integration is the SDK's
`onUncaughtExceptionIntegration`. Node's default unhandled-rejection path is
preserved, including fatal exit for rejected named errors; a separate Sentry
rejection handler is not installed. Real child-process regressions cover this
fatal behavior. That targeted result does not replace final full-suite checks.

The final outbound sanitizer and transport rebuild error events/envelopes using
allowlisted error types, repository-relative stack frames and bounded labels.
They remove raw exception
messages, provider payloads, request bodies/headers/cookies/URLs, customer
captions/media keys, user/account identifiers and credentials. No tracing,
performance spans, breadcrumbs, logs, Replay or attachments are enabled. There
is no public test-error endpoint, DSN discovery route or Sentry authentication
token in the repository. Default-off configuration preserves existing deployments.

No Prisma migration or API-first compatibility rollout is needed for this
internal reporter. Each cloud API/worker still needs an explicitly authorized
deployment and its own runtime DSN/environment. The final local API checks pass
on Node `22.23.3`: 2,422 tests pass with 25 skips, plus typecheck/build and Prisma
validation/helper compilation. A synthetic local Express 500 reached
`POSTDEE-API-1` in Staging without real social publication or purchases. Sentry's
inferred coarse geography prompted project-level IP storage prevention and
an advanced removal rule using source `$user.**` on both projects; the initial
source `user` did not provide the intended result. A subsequent API event was
accepted and the latest API/Mobile dashboard events show no geography. Outbound
allowlist tests cover the absence of customer URL/body/user fields. The cloud API
release is authorized by the user's 2026-10-23 `main/push/deploy` request.
Feature `b486ca3` and lockfile-only fix `35512aa` are on `main`/GitHub. Merging
only the three Sentry environment keys into `My Workspace`'s
`postdee-api-staging` triggered an initial build despite auto-deploy being off;
it failed `npm ci` with lockfile `EUSAGE`, leaving live source `8c957ab` running.
The Node 22/npm 10 lockfile compatibility fix changes no runtime package manifest
or API source. That repair deployed `35512aa`; later cloud inspection exposed
an empty-stack processing warning. The minimal sanitizer correction
`12e05895755b16d21f7eabb90a75d1824dac0b1e` is on `main`/GitHub and was Live in
`dep-dbdcvlmi0phs739c9m20`, finished 2026-10-23 10:10:35 Thailand time.
Post-Live `/health` and `/ready` return HTTP 200 with database/queue healthy.
Startup confirms 22 migrations found/none pending and no monitoring-init or
fatal startup failure. For that `12e0589` deployment, only the Sentry release key
changed; its value was
`postdee-api@12e05895755b16d21f7eabb90a75d1824dac0b1e` in `staging`.
Prior-source CI `39890752750` passes Backend/Mobile; new-source CI `39893356044`
also passes Backend and Flutter Mobile. The repeated cloud test accepts a
generic deployed-module event as `POSTDEE-API-2` / `7807957893`,
event `1d062ef96a624d039d6f87ccdfa0dc0f`,
matching the deployed source, Staging environment and full release above. An
isolated Node process in the authenticated Render Web Shell imports only the
deployed monitoring config/reporter and SDK event/close accessors; flush/close
succeed, and health/readiness remain 200. It does not load the app/server/worker,
use the database or force an HTTP failure, so this proves deployed
module/configuration/network ingestion rather than an Express-main-process error
path. The earlier SSH probe stopped at host trust without changes; this Web Shell
check requires no SSH key/trust change. Full status is tracked in the
[work record](../superpowers/plans/2026-10-22-sentry-monitoring.md).
The initial `35512aa` event `08fa034ea34e49ffa5afb5a8c7bcd090` was accepted
with `Discarded invalid value` at `exception.values.0.stacktrace.frames`.
The fix omits the stacktrace when no safe frames remain, retaining nonempty safe
stacks and the privacy allowlist. Targeted 30 tests and the full API/static
checks pass. The latest `12e0589` event has no `Processing Error` or
`Discarded invalid value` in the dashboard's full accessibility tree and visual
inspection; its generic message/release/environment match and geography is absent.
The API source/results are unchanged by the later Mobile-only native Crashlytics
preservation fix. Final-3 Mobile tests/analysis and APK12041 build/source checks
pass. Exact APK12041 startup, enabled native Crashlytics collection and a generic
production-reporter Sentry event are verified; no actual native crash was forced.
The APK12040 event remains intermediate evidence, superseded by APK12041.

The user's later main-process drill runs source
`a0540a3589bd8760343191993140c92e607af67f`, whose API tree is identical to
CI-tested `12e0589`. A temporary Staging-only preload and private OS signal
request call the actual main process's existing SIGTERM drain, then cause one
uncaught `RangeError` after shutdown completes. Main PID `146` emits matching
Sentry event `fc21ccb5e45c4c32924a15473b098931` as Fatal/Unhandled and exits 1;
Render restarts it as PID `128`. The captured event is generic and has no
geography or processing error. Gateway health samples observe roughly 33
seconds of 502s before recovery. All queued/publishing/platform counts are zero.

Cleanup removes only temporary `NODE_OPTIONS`, restores the original 57-key
set and retains release
`postdee-api@a0540a3589bd8760343191993140c92e607af67f`. Normal deploy
`dep-dbdddq3rjlhs73ct61hg` is Live on exact `a0540a3`; final health/readiness
are 200 with database/queue healthy, and clean runtime confirms no
`NODE_OPTIONS`, no armed marker, matching source/release and zero publish
counts. No repository runtime code, endpoint, inspector, port, database write
or real post/purchase is added by the drill. This proves a real main-process
fatal after drain and restart, not a crash during active publishing or a forced
HTTP-500 middleware error. Full chronology/evidence is in the work record.

## Local remembered settings boundary (2026-10-20, YouTube native restart verified)

Remembered channel settings are Mobile-only local preferences. No new endpoint,
request field or migration is introduced. Mobile resolves editable reusable
choices into the existing per-post `platformSettings` contract; clip-specific
declarations, TikTok creator capabilities and fresh confirmation retain their
existing server validation. There is no server-side or cross-device preference
sync. Mobile tests, analysis and the local Staging build pass. Native YouTube
Save and restart restore reusable choices while preserving fresh clip
declarations; Cancel/reopen also passes. Meta coverage remains automated
fixtures. Source is integrated into `main` on 2026-10-20 with smooth progress;
no API deployment is required or performed for these Mobile-only changes.
See the [work record](../superpowers/plans/2026-10-18-remember-platform-defaults.md).

The local same-sheet TikTok consent follow-up changes only Mobile editing state:
viewer/interaction/AI edits retain the user's explicit checkmark until Save,
while commercial context changes invalidate it. The final settings, creator
revision and confirmations use the same API payload and validation. No backend
deployment or database migration is needed; see the
[consent work record](../superpowers/plans/2026-10-20-platform-settings-consent.md).

## Optional Meta media disclosure (2026-10-18, Staging delivered)

`platformSettings.INSTAGRAM_REELS` accepts `{shareToFeed: boolean,
isAiGenerated?: boolean}`; `FACEBOOK_REELS` accepts `{publishMode:
"PUBLISH" | "PAGE_DRAFT", isAiGenerated?: boolean}`. The Facebook internal key
now targets Page Reels using `contentType: 'reel'`; these existing delivery and
disclosure choices are preserved. A present disclosure must be a boolean; null,
strings, numbers and unknown fields are rejected. Absence preserves the old exact shape,
including persisted snapshots, queue messages, accepted request replay and
read-only submission recovery. Absent, false and true are distinct immutable
intents; changing a declaration cannot reuse an accepted request ID.

The worker forwards `platformSpecificData.isAiGenerated` only when explicitly
present, including false. No inferred value comes from AI-written captions.
Backend regression tests pass 127 files / 2,207 tests, plus typecheck/build and
Prisma checks. Source `866f0e3` is merged/pushed to main and Live on Staging
`dep-dba2oieq1p3s73a3g6qg`; exact-source Backend/Flutter CI `39089186176` passes.
Health/readiness return HTTP 200. A read-only probe of the deployed compiled
parser preserves missing/false/true for both Meta platforms, rejects invalid
types and distinguishes immutable intents, without writes or provider calls.
Staging's publisher runs in the API process with a memory queue and no separate
worker. Other environments must deploy the
API and every publishing worker before the new Mobile controls. No schema
migration, dependency or environment change is needed. Android **12024** is now
installed after the separate emulator storage recovery; the API remains on
source `866f0e3` and does not need another deployment for this installer/tool
follow-up. The later administrator API deployment described below supersedes
that server source without changing the unified publishing contracts.
Native Home/account/drafts/video reads pass after the update and cold boot;
this is not a new publishing HTTP POST or provider publication test.
Connected-account Meta publication and platform labeling remain unverified.
Evidence:
[implementation record](../superpowers/plans/2026-10-18-unified-platform-settings.md).

## Private administrator API (2026-10-18, disabled by default)

Source `50fba5e` is Live on Staging in `dep-dba5im61egvs739eoteg`. Both additive
migrations applied earlier; health/readiness, `/admin`, assets and public config
return HTTP 200. The read-only Firebase credential is installed and administrator/
trial flags are enabled. Unauthenticated `/admin/api/session` returns 401.
Manual Google owner sign-in and all seven authenticated read-only views pass.
Member search/detail, post status/platform/UTC-date filters and the unsaved trial
review flow were exercised against live data. Real trial mutations, nonempty
CSV and live ordinary-user denial remain unverified; no member trial was granted.
Post-deploy API/Flutter CI `39100690775` passed. Health/readiness and exact admin
JS/CSS release hashes pass; the existing owner session verified Thai overview and
draft/legacy-unknown channel results. Fresh owner login into the new UI remains
unverified in this deploy receipt; member actions/empty states passed local QA.

`ADMIN_CONSOLE_ENABLED=true` registers `/admin`, its static assets and public
Firebase Web configuration. No data endpoint is public: `/admin/api/*` requires
revocation-checked Firebase authentication and an explicit Owner/Viewer UID.
All responses use private/no-store. Every POST requires exact configured `Origin`,
`Content-Type: application/json` and `X-PostDee-Admin: 1`.

| Route | Contract |
| --- | --- |
| `GET /admin/api/session` | Role, email, environment; owner lists are never exposed |
| `GET /admin/api/support/pending-count` | Owners and viewers; `{count, checkedAt}` for all `WAITING_TEAM` conversations, independent of inbox filters/pages (2026-10-29 candidate) |
| `POST /admin/api/view` | `view`: overview/members/posts/trials/channels/reports/audit/deletions, and since 2026-10-28 incidents and support (`deletions` searches by exact Firebase UID); optional `query`, opaque `cursor`; posts accept `status`, `platform`; posts/reports accept `from`, `through` (inclusive UTC dates); reports accept `reportScope: ALL_ACCOUNTS` or `LATEST_TRIAL` (legacy API default); the new console explicitly starts with all accounts |
| `POST /admin/api/member` | `userId`; existing member details, purchased plan, separate trial, current UTC-month usage |
| `POST /admin/api/trials` | Owner only, auth_time within 15 minutes; command below |
| `POST /admin/api/account-deletions` | Owner only, auth_time within 15 minutes; deletes a member on their verified request (see below) |
| `POST /admin/api/incidents` | Owner only; creates/updates customer-facing service notices (2026-10-28, see Service status notices) |
| `POST /admin/api/support/thread`, `/support/reply`, `/support/close` | Owners and viewers; support chat (2026-10-28, see Support chat) |

`POST /admin/api/account-deletions` takes `{requestId (UUID), userId,
expectedEmail, reason}`. `expectedEmail` must match the member's current email
(empty for phone-only members); `reason` is 3–500 characters with no control
characters and no `@`, because the record is retained after deletion and must
not hold the member's address. Owner/Viewer UIDs return `409
ADMIN_DELETE_PROTECTED`. The first call stores a PENDING `AdminAccountDeletion`
row (request id, actor UID, target UID, reason, intent hash; no User foreign
key, no email) and then runs the exact `DELETE /account` saga for that UID
without the member's recent sign-in requirement; every other gate, drain,
provider/media/database cleanup and Firebase identity deletion is unchanged,
including `FIREBASE_AUTH_DELETE_ENABLED`. Saga errors return the saga's status
and `code` (for example `503 ACCOUNT_DELETION_UNAVAILABLE` while disabled) and
are stored as `lastErrorCode`; retrying the same request id continues even if
the member row is already gone. A completed request replays `200` without
running cleanup again, and a reused id with another intent returns `409
ADMIN_REQUEST_CONFLICT`. Success returns `{status: "ok", deletion}`. The route
does not run inside the target's owner lifetime, so the saga's drain cannot
wait on its own request. Apply migration `20261026010000_admin_account_deletions`
before deploying this API.

View responses contain `rows`, optional `total`, `nextCursor`, `note`, and `checkedAt`.
The usage-accuracy update adds `asOf` (one observation time per read snapshot),
report `window: {from: string|null, until: string, timezone: "UTC"}`, `reportScope`
and `summary`. `checkedAt` is response completion, not a provider verification.
Trial rows may also return `trialStatus: NOT_STARTED` when their start is in the
future; the console displays “ยังไม่เริ่ม” rather than active/expired.
Member details add an explicit `quotaPostUnits` alias for legacy monthly `postUnits`
and a UTC `window`; existing fields keep their meanings. Related database reads
share one bounded, read-only RepeatableRead transaction per request. Separate
requests/page loads may observe later writes; pagination is not a frozen export.
Pages contain at most 50 rows. Posts/audit sort newest first with stable tie-breaks.
`view=reports,csv=true` exports the current page only with spreadsheet-formula-safe
CSV. Search text stays in POST bodies rather than URLs. The new console starts by
explicitly requesting all registered accounts, including accounts with no trial
or usage. Existing clients that omit `reportScope` retain latest-trial reports
and the legacy CSV filename. Latest-trial
scope intersects the requested range with each latest trial's start and earliest
expiry/revocation/observation time. Missing `from` includes all retained history;
`until` is exclusive and capped at `asOf`. The UI initially chooses the current
UTC month. Results for empty/intersected-out ranges are zero, not omitted accounts.

Report `summary` covers all search-matching accounts before the cursor, with
`memberCount`, `captionRequests`, `editMinutes`, `quotaPostUnits`, `postUnits`,
`livePostUnits`, `draftPostUnits`, `otherDeliveredPostUnits`, `failedPostUnits`,
`pendingPostUnits`, and nullable `estimatedUsd`. Rows contain the same usage fields
plus `userId`, `email`, `purchasedPlanNow`, nullable latest-trial fields and
`usageFrom`/`usageUntil`. Report `postUnits` remains the number of recorded
PlatformPublish rows by their creation date. `quotaPostUnits` sums selected
platforms on Post rows by Post creation date, preserving current quota rules.
Live/draft/other count only successful deliveries; other includes private,
unlisted and unknown visibility. Failed and pending/publishing remain separate.
These are current stored outcomes for records created in the selected range,
not counts of state-transition events during the range. AI usage includes
reserved/consumed records, not only successful results. Costs use recorded
delivery rows and configured rates, remain null without rates, and are not
invoices or proof of paid conversion. CSV still exports only the displayed page;
CSV reads a fresh snapshot using the displayed page's applied filters/cursor;
its numbers can change after the screen was loaded. The all-account filename is `postdee-usage-report.csv`, latest-trial filename stays
`postdee-trial-report.csv`. Source `fc457b2` is merged/pushed to main and Live on
Staging deploy `dep-dba64iqjnfac73egt8i0` at 13:10:11 Bangkok on 18 October 2026.
Health/readiness, exact source assets, fresh Firebase owner login and real
all-account/empty-trial report reads pass. Omitted-scope/legacy CSV compatibility
is covered by local route/compiled checks; it is not yet claimed as a separate
live legacy-client request. No schema, flag, worker contract or Mobile change
is required. Exact verification and limits are in the
[usage accuracy receipt](../superpowers/plans/2026-10-18-admin-usage-accuracy.md).

Staging admin UX follow-up (`50fba5e`): overview `label`, post `channels` and
`failureReason` are Thai presentation strings. Post `status` and status/platform
filter enum values retain their existing contract. Successful delivery may be a
draft: `DRAFT` explicitly means not yet published; `PRIVATE`/`UNLISTED` keep their
visibility labels; missing delivery outcome does not imply publication. These
strings describe stored results, not a fresh provider visibility check. Member
inspection uses the existing read endpoint; only explicit final confirmation
submits the unchanged owner-only trial command.

Trial commands contain a UUID `requestId`, `userId`, reviewed `expectedEmail`,
`action` (`GRANT`/`EXTEND`/`REVOKE`), `plan` (`STARTER`/`PRO`), `days` (7/14/30),
`expectedVersion` (0 for no prior trial) and a 3–500-character `reason`. The server
sets actor UID, validates the target identity again inside the transaction, locks
the active target owner, and commits trial plus audit together. Exact request replay
returns the original result; altered intent or stale version returns 409. Extensions
preserve the trial plan and are limited to 90 days ahead. Success returns
`{status:"ok",trial:{userId,plan,startsAt,expiresAt,revokedAt,version}}`.
Errors expose a safe `code`, including `ADMIN_OWNER_REQUIRED` (403),
`ADMIN_REAUTH_REQUIRED` (401), `ADMIN_TRIAL_CHANGED` (409),
`ADMIN_MEMBER_NOT_FOUND` (404), and `ADMIN_TRIAL_UNAVAILABLE` (503, retry same UUID).

When `TRIAL_ACCESS_ENABLED=true`, normal billing/subscription and capability gates
return the higher valid paid/trial `plan`, with a separate `purchasedPlan` for
purchase confirmation. RevenueCat resync retains its legacy paid `plan`, adds
`effectivePlan` for access and `purchasedPlan` when trials are enabled; its
`subscription` remains the purchased RevenueCat result. Mobile AI recovery reloads
current access, while billing confirmation polls the purchased plan. A trial is
never accepted as evidence of a store purchase. Purchase readiness retains its
`preparationProtocol:1` acknowledgement; clients must send
`purchaseConfirmationProtocol:2` before buying when effective access exceeds paid
access. Older clients receive `PURCHASE_READINESS_UNSUPPORTED` (409) before payment.
Paid receipts and usage counters are not rewritten by trial grants. See
[deployment and data boundaries](../ADMIN_CONSOLE.md).

## Channel publishing preflight (2026-10-15, Staging delivered)

`GET /social-connections/publishing-readiness` requires authentication and returns
`Cache-Control: private, no-store`. It reads only the caller's existing local
connections and stored PostPeer profile ID, then lists that profile's integrations.
It never creates/finds a profile remotely, synchronizes accounts, repairs stored
connections or sends a provider POST. Query parameters cannot select another
owner/profile/account. Owner activity, profile binding and connection revisions
are checked around the bounded provider GET; a read-only failure completes the
owner lifetime normally so it cannot retain an ambiguous-write deletion blocker.

```json
{
  "status": "ok",
  "checkedAt": "2026-10-15T10:00:00.000Z",
  "connections": [
    {
      "platform": "INSTAGRAM_REELS",
      "connectionId": "<local connection id>",
      "connectionRevision": "<opaque 64-character SHA-256 revision>",
      "state": "ready"
    }
  ]
}
```

All four supported platforms are returned. `connectionId`/`connectionRevision`
are optional for disconnected entries; revisions cover every platform and never
expose provider IDs. States are `ready`, `connected`, `reconnect_required`,
`permission_missing`, `not_connected`, or `unavailable`. Only explicit boolean
`platformMetadata.capabilities.publish: true` can produce `ready`, provided no
explicit `tokenStatus.reconnectRequired: true` is present. Explicit false publish
capability produces `permission_missing`; a reconnect flag or missing stored
integration produces `reconnect_required`. Unknown capability metadata remains
`connected` with `PUBLISH_CAPABILITY_UNCONFIRMED`, not an invented permission.
Other safe reason codes are `NOT_CONNECTED`, `PROVIDER_PROFILE_MISSING`,
`PROVIDER_INTEGRATION_MISSING`, `PROVIDER_RECONNECT_REQUIRED`, and
`PUBLISH_PERMISSION_MISSING`. Provider reasons, credentials and external IDs are
never returned. Unconfigured/failed provider lookup returns safe HTTP 503
`PUBLISHING_READINESS_UNAVAILABLE`; a connection/profile replacement during the
lookup returns HTTP 409 `SOCIAL_CONNECTIONS_CHANGED`.
Ordinary `GET /social-connections` listings now include that same opaque
`connectionRevision` for YouTube, Instagram and Facebook as well as TikTok, so
clients can compare identities across separate list/readiness requests. No
provider integration ID is added to the public connection DTO.

This response is a snapshot at `checkedAt`, not a guarantee of future provider
permissions or actual publication. Existing APIs without the route produce 404;
new Mobile uses only that absence as its compatibility fallback. A 503 is an
error and blocks a new submission. Unknown, successfully read capabilities remain
usable with an unverified label; this check does not add provider lookups to old
accepted requests or scheduled worker jobs.

New post captions are checked before upload-readiness/provider lookup, plan/quota
work or post creation: YouTube descriptions allow at most 5,000 UTF-8 bytes and no
`<`/`>`; Instagram uses a conservative 2,200 UTF-16-unit cap; Facebook uses a
conservative 63,206 UTF-16-unit cap, matching Mobile. No user text is truncated.
HTTP 400 `PLATFORM_CAPTION_INVALID` contains a safe `platform`, `reason`, `message`
and optional `maxLength`/`unit` (`utf8_bytes` or `utf16_units`). Reasons are
`YOUTUBE_DESCRIPTION_TOO_LONG`, `YOUTUBE_DESCRIPTION_INVALID_CHARACTERS`,
`INSTAGRAM_CAPTION_TOO_LONG`, or `FACEBOOK_CAPTION_TOO_LONG`. The publisher repeats
the guard before account/media/provider work. Matching already accepted
idempotent requests recover the original intent before new-request validation;
TikTok's existing Direct-only caption rule and Inbox behavior are unchanged.
Since 2026-10-24 (security Batch 5) new posts also reject any shared or
per-platform caption longer than 63,206 UTF-16 units, the largest supported
platform cap, with reason `CAPTION_TOO_LONG`. This bounds TikTok Inbox captions,
which had no ceiling below the 1 MiB body limit. The check runs only when a post
is created; already queued posts are not re-checked by the publisher.

`POST /posts/submissions/recover` is an authenticated, strictly read-only lookup;
POST keeps the private caption and original intent out of URLs/access logs. Send
the original `clientRequestId`, `caption`, `videoS3Key`, `platforms` and any original
`platformSettings`, `scheduledAt`, `coverImageS3Key`, `coverFrameTimeMs`, or
`mediaContentFingerprint`. Stored legacy settings are accepted for comparison.
Only this recovery route may fill an omitted Facebook entry with the known
historical `PUBLISH` default when the other selected platform entries are present
and valid. It never infers a current choice or matches an accepted `PAGE_DRAFT`;
malformed/other missing entries remain invalid and new `POST /posts` stays strict.
The server resolves only the authenticated owner's request and verifies the same
immutable intent comparison used by creation. Owner activity is checked before
and after lookup under the durable owner lifetime. Errors are caught inside that
lifetime; the outer router exempts only this exact read-only POST path from
500-response remote-write uncertainty retention, without weakening other routes.

A match returns HTTP 200 `{status: "ok", post, idempotentReplay: true, recovered:
true}` with the ordinary public post shape and no internal target/fingerprint.
The stored status is unchanged, including `FAILED`; recovery never means a failed
post was published. Missing owner-scoped requests return HTTP 404
`POST_SUBMISSION_NOT_FOUND`; changed intent returns HTTP 409
`IDEMPOTENCY_KEY_REUSED`; malformed input returns HTTP 400
`INVALID_POST_SUBMISSION_RECOVERY`; unavailable lookup returns safe HTTP 503
`POST_SUBMISSION_RECOVERY_UNAVAILABLE`. There is no create, plan/quota/media/provider
check, queue enqueue or queue repair. Mobile can recover a previously accepted
receipt before applying new submission guards, retaining failed/unverified drafts
and unknown request IDs rather than uploading or publishing them again.

Media/codec/duration preflight is performed by Mobile on the actual outgoing file.
It is not a new server-verified media assertion or API field. No database/schema,
dependency or environment change is required. Source `2e86634` is on main and
Live on Staging deploy `dep-db8focbrjlhs73bs5s90`, followed by the data-preserving
Android **12023** update. Exact-source Backend/Flutter CI `38766556966` and unsigned
iOS build `38766556987` pass. Public health returns HTTP 200; unauthenticated
readiness and recovery requests return HTTP 401. The logged-in real Mobile
client against Staging reads connections/readiness with matching TikTok/YouTube
revisions and unknown capabilities labeled `connected`, not `ready`.
Instagram/Facebook remain disconnected; no real publication was attempted.
Local suites, native diagnostic results and delivery evidence are recorded in
[the implementation record](../superpowers/plans/2026-10-15-platform-publish-preflight.md).

## TikTok Direct Post contract (2026-10-15, Staging delivered)

`GET /social-connections/TIKTOK/publishing-options` is authenticated and returns
`Cache-Control: private, no-store`. The server resolves only the caller's stored
TikTok connection; callers cannot select a provider account ID. It checks the
owner's active state and account revision around the bounded provider request.
The response is `{ status: "ok", connectionId, creatorInfoRevision, creatorInfo }`.
`creatorInfo` contains `creatorAvatarUrl`, `creatorUsername`, `creatorNickname`,
`privacyLevelOptions`, `commentDisabled`, `duetDisabled`, `stitchDisabled`, and
`maxVideoPostDurationSec`. An unavailable/malformed response disables Direct
instead of supplying default permissions. Connection listings expose an optional
local `connectionId` and opaque `connectionRevision`, never the provider ID.

New explicit TikTok Direct settings contain all of these fields:

```json
{
  "publishMode": "DIRECT_POST",
  "creatorInfoRevision": "<64 lowercase hexadecimal characters from publishing-options>",
  "privacyLevel": "PUBLIC_TO_EVERYONE",
  "disableComment": true,
  "disableDuet": true,
  "disableStitch": true,
  "brandContentToggle": false,
  "brandOrganicToggle": false,
  "isAigc": false,
  "videoDurationSeconds": 30,
  "musicUsageConfirmed": true,
  "brandedContentPolicyConfirmed": false
}
```

This example is not a default selection. Privacy must be explicitly chosen from
the latest creator response: `PUBLIC_TO_EVERYONE`, `MUTUAL_FOLLOW_FRIENDS`,
`FOLLOWER_OF_CREATOR`, or `SELF_ONLY`. Interactions cannot override account
restrictions. Branded third-party content requires policy confirmation and cannot
use `SELF_ONLY`. The clip duration must fit both the creator's current limit and
the API upload limit of 600 seconds; Mobile uses prepared media metadata.
Direct video captions are limited to 2,200 UTF-16 code units. An oversized caption
returns `400 TIKTOK_CAPTION_TOO_LONG` before creator lookup, quota or enqueue;
Mobile stops before draft save/upload and the worker repeats the same guard.

The API rechecks current options and the account revision before any new post,
quota reservation or enqueue, and the worker checks again before CREATE,
including scheduled posts. It never changes the requested privacy or converts
Direct to Inbox automatically. Complete settings participate in idempotent intent
comparison. Consent/revision data stays in the internal settings snapshot; only
documented TikTok flags are forwarded to PostPeer.

Inbox retains `{ "publishMode": "INBOX_DRAFT" }`. Legacy missing settings and
persisted two-field `DIRECT_POST`/`SELF_ONLY` remain compatible. New Direct
publication requires final selected TikTok status and a valid Direct video
reference/receipt; a messages URL or Inbox receipt cannot prove it. Ambiguous
accepted responses use bounded GET reconciliation and never replay CREATE.
Final Direct receipts support the documented `v_pub_file~v2-1.<digits>` form as
well as the observed v2 receipt family; neither is fabricated into a public URL.
`PRIVATE` means `SELF_ONLY`; `LIVE` means published to the selected audience,
including friends/followers, and does not by itself mean public visibility.

No database migration or historical post repair is added. Source `5681602` is
Live on Staging deploy `dep-db8ep7brjlhs73e46qc0`, with health/readiness HTTP 200
and unauthenticated publishing-options HTTP 401. Installed Android Staging 12022
successfully fetched account-bound options through the new route without an
upload or publication. Other environments must deploy API first; older APIs
without publishing-options leave Direct unavailable in new Mobile. Provider
audit/public approval and real Direct publication remain unverified.
Validation/release evidence is maintained in
[the feature record](../superpowers/plans/2026-10-15-tiktok-direct-post.md).

## TikTok Inbox CREATE confirmation (2026-10-15, Staging delivered)

No client request/response shape changes. PostPeer's documented CREATE
example lacks the selected-platform status and Inbox ID available from canonical
GET. A later local failure reproduces with that injected shape; its original raw
CREATE response is unavailable, so the incident explanation remains an inference.
The adapter follow-up uses only a genuine CREATE PostPeer ID for bounded GET
confirmation of requested INBOX_DRAFT when the successful selected summary lacks
status/ID. DRAFT still requires the strict selected
TikTok receipt; parent/URL success alone, another platform's result or a mismatched
GET post ID cannot confirm it. No POST retry, quota/mode/schema change or automatic
historical repair is introduced. After 21 regression-first failures, all 102
publisher tests and all 1,981 API tests pass, with typecheck/build, Prisma checks,
two compiled smokes and no blocking review finding. Source `e191ed7` is on main
and Live on Staging deploy `dep-db8dr449v7es738gr9vg`; CI `38747979249` passes
Backend/Mobile. Health/readiness, 18 migrations/no pending and the empty-backlog
guard pass. A separate guarded repair corrects only the matched parent/receipt
to PUBLISHED/DRAFT with its original handoff time and no live URL/error.
Independent readback and APK12021 Calendar/detail confirm `ส่งเป็นร่างแล้ว`.
The five unresolved operation markers remain untouched; no resend or new APK is
included. User-side Inbox/public publication is unverified. The earlier repair
stays separate. Receipt:
`docs/superpowers/plans/2026-10-15-tiktok-inbox-create-confirmation.md`.

## TikTok Inbox completion mapping (2026-10-15, Staging delivered)

No request/response shape changes. For requested TikTok INBOX_DRAFT, a completed
selected-platform result with a strict `v_inbox_url~v2.<digits>` or
`v_inbox_file~v2.<digits>` receipt and a genuine PostPeer post ID confirms the
existing `PUBLISHED` platform status with `deliveryOutcome: DRAFT`. It does not
confirm a public TikTok video. The messages URL is not exposed as a live-post
reference. Failure/pending checks and explicit draft compatibility remain.
Inbox receipts cannot confirm Direct Post/private/live delivery. A messages URL
alone, ordinary video ID or missing provider ID is insufficient. Historical
FAILED records are not rewritten by deploying this mapper. All 1,947 API tests,
typecheck/build, Prisma checks and compiled worker smoke pass. Source `7a55fe8`
is on main and Live on Staging deploy `dep-db8d6gss728c7391ajp0` after exact-head
CI `38741265826` passes Backend API (119 files / 1,947 tests) and Mobile
(2,252 tests/analysis). Health/readiness return HTTP200; all 18 existing
migrations are applied and the empty-backlog guard passes. No request/schema,
environment/configuration, Production or APK12021 change is included. A separate
guarded repair corrects only the matched historical parent/receipt to
`PUBLISHED` with DRAFT delivery, retaining its provider ID and original handoff
time, with no live reference/error or provider resend. Independent readback and
Calendar/detail confirm `ส่งเป็นร่างแล้ว`; all five unresolved operation markers
remain untouched. This does not confirm user-side Inbox completion or public
publication. Evidence:
`docs/superpowers/plans/2026-10-15-tiktok-inbox-delivery-status.md`.

## TikTok native completion correction (2026-10-15, local Mobile app updated)

The mobile correction for lost FFprobe/FFmpeg completion events changes neither
requests nor response contracts. Native preparation still completes and validates
media before any remote upload, including normalized 360–4096-pixel dimensions.
The client-local v2 preparation receipt prevents reuse of older unvalidated media;
the existing explicit-new-attempt guard preserves legacy receipts and IDs.
Existing request IDs, owner guards, platform results, and Calendar `GET /posts`
remain intact. This mobile correction requires no migration or provider
configuration; its source is included in the combined main/Staging delivery
above. Mobile analysis and all 2,252 tests pass;
APK 12021 is installed locally with the account/draft retained. These native
checks do not prove provider delivery; the later user-created Inbox result and
repaired history are recorded above. The earlier account check showed Free 0/3
and an unverified phone, which blocks the free allowance under existing rules.
Verification and APK status:
`docs/superpowers/plans/2026-10-15-tiktok-native-session-completion.md`.

## Calendar activity and TikTok validation (2026-10-15, Staging delivered)

Calendar uses the existing authenticated `GET /posts` without `scheduled=true`,
`includeMedia`, or a preview limit. This returns the owner's complete post list,
including immediate activity with a missing/null `scheduledAt`. The new Mobile
Calendar DTO permits that optional schedule; `GET /posts?scheduled=true`, the
strict scheduled DTO, and scheduled mutation routes remain unchanged. Calendar
shows finished activity at `publishedAt`, falling back to its real schedule or
creation time; queued activity uses its real schedule or creation time. Queue
mutations still require `QUEUED` plus an actual schedule.

No response field or migration is added for TikTok media validation. For the
allowlisted TikTok `frame_rate_check_failed` terminal provider rejection, the
existing platform-result `errorMessage` now carries a fixed safe explanation.
Other errors retain the existing generic message and secret-free logging. Old
historical generic errors are not relabelled. New Mobile builds localize the
fixed message and prepare/validate TikTok media before calling upload routes.
An older Mobile build can display the fixed English string safely. Prefer API
delivery before the updated APK; Calendar's unfiltered route already exists.
Source `0f2941b` is on main and Live on Staging deployment
`dep-db8bdj2vcj2c738t2ke0`, after exact-head CI `38725833299` passes Backend and
Mobile. Health/readiness return HTTP200; all 18 existing migrations are applied.
The retained postpeer/memory configuration passes its empty-backlog startup
guard. Historical posts are neither rewritten nor retried during delivery.
See `docs/superpowers/plans/2026-10-14-tiktok-media-and-calendar-activity.md` for
verification and delivery status; older dated scheduled-only UI notes below
describe their original releases.

## Main integration boundary (2026-10-13, completed)

Verified main is fast-forwarded and pushed to feature head
`be7732f6a14f9f91e6eda4a39179b30c385427ab` after exact-head CI `38386971185`
passed Backend and Mobile. Integration adds no API/schema/config/dependency
patch beyond that verified branch. Runtime matches Staging Live `7b0c51d`;
post-push health/readiness return HTTP200 with database/queueok. No new migration
run or Production deployment; Production API/database remain user-suspended and
Staging auto-deploy disabled. Preserve prior8016 and Oct12 delivery receipts;
“no main merge” was true at those historical deliveries. Plan:
`docs/superpowers/plans/2026-10-13-main-motion-audit-integration.md`.

## Mobile motion audit boundary (2026-10-12, Staging delivered)

The cross-screen audit changes presentation guards and thumbnail lifecycle only.
Keep API requests/owner scope, AI/save/publish triggers, entitlement/scheduling,
billing and persistence contracts unchanged. Public-preview entrance settles
when interrupted without replay; requested ambient effects may resume. No new
endpoint, quota rule, provider/configuration/dependency, schema or migration.
Final source passes 2,058 Flutter tests and analysis (No issues, 8.6 s); exact
Staging x64 4016/8016 build/install and safe native navigation preserve data.
Native AI, Save, OAuth, purchase and publication were not invoked; positive
business paths use fixtures. Diagnostic debug frames do not certify production
FPS or prove a before/after speedup. Combined source
`7b0c51d71090e5c080182daa8630d5b90e6d3d49` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38249605630` passed Backend
and Mobile/2,058 tests/analysis14.2 s. CI APK build/upload was skipped; local8016
remains installed. Render `dep-db6d96vavr4c73b21o2g` is Live at 19:39:44 GMT+7
with 16 existing migrations/no pending and health/readiness HTTP200. Publishing
stays disabled/queue memory; post-Live safe navigation retains account/shop data.
No new API/schema/config/dependency or migration, no main merge and no second
source deployment for the docs-only receipt. Keep initial8015 proof separate. Plan:
`docs/superpowers/plans/2026-10-12-mobile-motion-smoothness-audit.md`.

## Bottom navigation presentation boundary (2026-10-12, Staging delivered)

Dock icon selection/press feedback changes presentation only. Existing tab
callbacks, guarded `/create-post` navigation, owner/request scope and all API/
billing/publishing contracts retain their triggers. No new request, persistence,
quota, provider, schema/config/dependency or migration. Initial dock-only source
passed 1,979 Flutter tests and analysis, including 13 new cases; APK4015/8015 was
installed then with native navigation/composer open-close preserving data.
Guard/accessibility paths use fixtures, with no real mutations. Combined source
`7b0c51d` passed CI `38249605630` and is Live through
`dep-db6d96vavr4c73b21o2g`; current installed8016 has the separate 2,058-test audit
receipt. API contracts remain unchanged; no new migration or main merge.
Plan:
`docs/superpowers/plans/2026-10-12-bottom-nav-ui-motion.md`.

## Account mobile motion boundary (2026-10-12, Staging delivered)

The approved Account-only presentation follow-up adds finite entrance/press
feedback, without a new request, persistence trigger, quota, price or entitlement
rule. Profile/request ownership, existing subscription refresh, phone/email
verification and account/billing callbacks retain their contracts and guards.
Native QA browsed and dismissed only; positive mutations use controlled
fixtures. Final source passes 1,966 Flutter tests and analysis, including 29 new
Account cases. Exact Staging x64 APK 4014/8014 is built/installed with the retained
account. Native read/browse/dismiss/tab-return checks retain account/settings/
scroll; no verification, OAuth, purchase, delete or sign-out action was performed.
No API/schema/config/dependency change or new migration. Combined source
`904a3f89c3601a1fac28eedfaf8781434b19bd49` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38205149761` passed both jobs
with 1,966 Mobile tests. Render `dep-db66eh8473hc73dabfcg` is Live at 11:53:11
GMT+7; 16 existing migrations/no pending and health/readiness HTTP 200 with
database/queue ready. Publishing stays disabled/queue memory; installed 8014
and post-Live account/shop data are retained. No main merge. Plan:
`docs/superpowers/plans/2026-10-12-account-ui-motion.md`.

## Shop-link mobile motion boundary (2026-10-12, Staging delivered)

The approved manager/theme motion follow-up changes presentation only. Existing
owner-scoped local autosave/image protection and explicit publish/update/
unpublish/confirmed-URL requests retain their triggers and contracts. Section,
category, press and drag feedback add no request, persistence trigger, quota,
provider mapping, schema/config/dependency change or migration. Public page
motion and the 100-template catalog remain unchanged. The earlier Shop-only source passed
1,937 Flutter tests and analysis, including 22 new motion cases; exact Staging
x64 APK 4013/8013 was installed at that Shop release with the account/shop data retained. Native read/
browse/cancel/navigation checks pass; mutation/Save/Apply/publication paths use
controlled fixtures. No new backend suite or migration execution was required by
local UI verification. Combined source `904a3f8` passed CI `38205149761` and is
Live via `dep-db66eh8473hc73dabfcg`; installed 8014 is retained. Post-Live Shop
remains published/saved clean with its two original links/confirmed URL. Plan:
`docs/superpowers/plans/2026-10-12-shop-link-ui-motion.md`.

## Calendar compact composition (2026-10-12, Staging delivered)

The implemented Calendar UI keeps `GET /posts?scheduled=true` and the existing
owner-scoped post mutation/detail routes. Week/month/day counts and platform
filters are mobile projections; each matching post counts once, even with
multiple destinations. Selected-date handoff is local composer input, not a
new API field or automatic post. Existing future-only RFC 3339 conversion,
Starter 14-day/Pro 30-day limits, subscription checks, publishing kill switch and
queue-only reschedule/cancel rules remain authoritative. No backend contract,
schema or migration is required by this revision. Composer relative-date labels
share its injected local clock; the default remains `DateTime.now`.
Authorized SHA `3368f4d` is pushed. Exact-source CI `38187776818` passes 1,883
Flutter tests and 1,781 Backend tests/109 files, generator checks, build, Prisma
validation and the high-severity production audit threshold (four moderate,
zero high findings). API source is unchanged. Local APK 4007/8007 installs with
retained data/session and a post-deploy Home cold-launch smoke; full native Calendar/composer
checks belong to the preceding 8006 revision. Positive queue/partial/mutations
remain fixtures for the empty real account. Render deploy
`dep-db62jdvlot8c738l37q0` is Live with this exact source at 07:30:34 GMT+7 on
2026-10-12; 16 existing migrations have none pending and `/health` plus `/ready`
return HTTP 200. No new migration is added; Staging social publishing remains
disabled. Source identity is verified in Render checkout/UI, not the health
response. Evidence:
`docs/superpowers/plans/2026-10-11-calendar-ux.md`.

### Calendar motion follow-up (2026-10-12, Staging delivered)

The press, selection, week/month-size, current-day entrance and initial-loading
skeleton effects are mobile-only presentation. They add no request, endpoint,
response field, entitlement change, dependency, environment setting or database
migration. Silent refresh retains confirmed content; current owner/mutation
guards, selected-date handoff and scheduling validation remain authoritative.
Reduced motion, inactive tabs and background state stop effects. Authorized
source `df8df1d` is pushed; exact-source CI `38189859822` rechecks the unchanged
API with 1,781 tests/109 files, 22 generator checks, build, Prisma validation and
the high-severity production audit threshold (four moderate findings remain).
Flutter checks pass 1,891 tests and analysis. Render deploy
`dep-db6327ajnfac73c7vr90` is Live at 08:02:20 GMT+7; 16 existing migrations
have none pending and health/readiness return HTTP 200. Source identity comes
from checkout/Render UI, not the health response. At that Calendar release,
local Staging APK 4008/8008 was installed; post-Live native refresh preserved
the selected date/filter and account state. The later guided revision updates
the local APK. These checks are a separate receipt in the Calendar plan;
the preceding Staging/health receipt does not verify this follow-up.

## Home read composition (2026-10-11, Staging delivered)

The Home revision composes existing authenticated subscription, social
connection, scheduled-post and profile-link reads. Recent previews retain
`GET /posts?includeMedia=true&limit=3`; saved publish drafts come from the
current stable UID's device-local draft store rather than an API endpoint.
Mobile selects the earliest future `QUEUED` scheduled post and does not derive
an all-post count from the recent-three response. A failed connection lookup
is unknown, not zero connections; a connected flag is not token-health or
publishing-readiness evidence. The profile shortcut requires the server's
`isPublished` and confirmed `publicUrl` to report a published page.
Existing subscription entitlement/quota behavior and partial/unknown delivery
outcomes remain authoritative. No route, response field, schema, provider,
analytics call or package contract is added; `apps/api` source remains unchanged.
Local API regression checks pass: 1,781 tests across 109 files, build, Prisma
validation against a dummy local connection string and helper type-check on
the unchanged API source. The base Staging mobile version 8003 reads the existing subscription,
connections and published-profile state and opens the empty native Calendar.
Positive future-queue and partial/unknown outcomes are covered by automated
fixtures; no real post was created for this check. No database migration or
API contract change is required. These are pre-delivery local receipts.
Feature source `ce89a0e464517f87f5902dd8ab32c764f2e67a72` is pushed, passes
exact-source CI `38125004499` and is Live on Staging through Render deploy
`dep-db5kk4h42hec739a7gg0`. CI rechecks the unchanged API: 1,781 tests/109 files,
22/22 generator checks, build, Prisma and high-severity production audit pass.
Render reports all 16 existing migrations applied with none pending;
post-Live `/health` and `/ready` return 200, with database/queue ready and
readiness marked `no-store`. Detailed
mobile build/native evidence:
`docs/superpowers/plans/2026-10-11-home-ux.md`.

The subsequent cover/motion/pull-to-refresh follow-up is mobile-only and passes
the final 1,863-test Flutter suite. Its step hint is computed from existing saved-draft
fields, not a new persisted current-step field or API response. Cover fallback
reads a muted paused local first video frame with a five-second initialization
limit and a compact 120 logical-pixel cropped presentation; it creates no upload,
thumbnail file or FFmpeg job. Refresh awaits the
same authenticated plan/posts/connections/queue/profile reads plus owner-local
drafts, coalesces same-owner requests and preserves previously loaded content,
including known empty results. No new endpoint, statistics request or API schema
is needed. A failed section retains its error/retry state
rather than an all-sections success claim; owner changes invalidate late results.
Intermediate native version 8004 reads the existing live plan/connection/profile
state. Frozen-source version 8005 is built/installed; analysis and native
notification/pull-refresh/create-and-close checks pass without saving. The
final local full mobile suite passed in 2m54s; exact-source CI also passes all
1,863 Mobile tests and analysis. This rollout changes no API contract or
provider mode. Post-Live native version 8005 refreshes the same Free 0/3 and
connections 0/4 without writes; positive draft/cover cases remain fixture-only.
CI intentionally skips APK build/upload; the verified local Staging debug/Test
Store APK remains installed. Main and Production remain unchanged.

## Audit-fix rollout (2026-10-09, Staging)

- `POST /posts` accepts optional `mediaContentFingerprint`, a lowercase 64-digit
  SHA-256 identity computed from source clip, watermark mode and rendered cover.
  Matching identities permit the same draft request to replay across upload-key
  changes; differing identities return `409 IDEMPOTENCY_KEY_REUSED`.
  If either side lacks an identity, video and cover keys must match exactly.
- `DELETE /devices` accepts JSON `{ "token": "..." }`, requires authentication
  and removes that token only when it still belongs to the caller. It is
  idempotent. Push payload data now includes owner `userId` and `postId`.
- `PUT /link-in-bio/draft-images` accepts `{ "draftId": "...", "keys": [],
  "mode": "add" }` or `mode: "replace"`. At most three owned image keys are
  accepted. New mobile clients send a 32-hex device base plus `_revision` as
  `draftId`, persisting its increasing safe-integer revision before requests.
  Delayed `replace` only removes that base's references at the request revision
  or earlier; it cannot release newer or other-device references. Add new
  protections before committing a local draft, then replace its old references.
  `POST /link-in-bio/images` accepts that optional `draftId`; older clients that
  omit it upload retained legacy images. Claimed/deleted images cannot be pinned.
- Provider failures on either caption endpoint return an explicit
  `isFallback: true` with `quota.charged: false` after releasing the exact usage
  reservation. If release fails or a custom adapter lacks release support,
  `charged: true` reports the remaining charge rather than promising a refund.
  If recount fails after a committed refund, `quota.usageRefreshPending: true`
  accompanies the last known conservative count; the next subscription refresh
  reads the authoritative ledger. Legacy transcription errors also release
  their exact reservation while preserving the existing error response.
  Successful provider/local-scaffold paths retain their prior quota behavior.

Staging API `9f0b729` is Live on 2026-10-09 with all 16 migrations applied and none
pending, including both additive audit migrations. For other environments,
apply migrations and regenerate Prisma before API and then mobile.
No provider or billing configuration is activated by this patch. Direct live
route/readiness checks remain unverified because browser access is blocked.
See `docs/superpowers/plans/2026-10-09-system-audit-fixes.md` for legacy recovery
and delivery limits.

This document describes the current Express + TypeScript API in `apps/api`.
Implemented adapters remain mock-safe for local development, while production
readiness for social publishing, Cloudflare R2, real-clip AI
captioning, Firebase, Apple App Store, and
Google Play still depends on the provider/device release gates listed below.

The 2026-10-08 pending-work integration adds `/ready`, optional bounded media
URLs on `GET /posts`, and guard coverage for mutating reads within the existing
account mutation barrier. Main already prepares relational users in its routes
after their validation/quota gates; this integration does not add a generic
duplicate preparation step. No migration or provider activation is required.
Source `36dbaccb1d23ee46f9c970f2fdd8fff3d32b01d0` is pushed/on main; exact-source
CI `37754460435` passed both API/Mobile jobs. Staging deploy
`dep-db3m2g59fdbs73ecbib0` became Live on 2026-10-08 at source
`9baa18c3483b2abd9b6f0ac619e74c00e15cbec6`, with the same API/runtime code.
Current source verification and delivery are recorded in
`docs/superpowers/plans/2026-10-08-integrate-pending-main-work.md`.

Health/readiness, authenticated empty-owner contracts and separate R2 fixture
delivery/range/cleanup pass. The owner has zero posts, so actual nonempty
Home media and two-authorized-owner isolation remain unverified; full results
and unchanged publishing/Production limits are in the integration plan above.

