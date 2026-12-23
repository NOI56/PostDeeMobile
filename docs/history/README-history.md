# README history

Dated delivery records that used to sit at the top of the root
[README.md](../../README.md), newest first. They were moved here on 2026-11-12
so the README describes only the current state.

- This is a history log, not the current state. For the current state read the
  root README and [AGENTS.md](../../AGENTS.md). The "Retired Features" table in
  `AGENTS.md` wins over anything recorded here.
- The record text is unchanged. Words such as "below", "under Mobile" and
  "under Backend" refer to sections that are still in the root README, and
  paths written in backticks are relative to the repository root. Only link
  targets were re-based to this folder so the links still open.
- Add each new dated delivery record at the top, directly under this note, in
  the existing style: `## <Feature> (<YYYY-MM-DD>, <status>)`.

## Terms and Privacy Policy 1.5: every post is public (2026-12-23, local candidate)

- The legal texts still offered private, unlisted and draft posts, which the app
  dropped on 2026-12-15 (PR #690). Terms section 7, Privacy sections 2 and 6
  (Thai and English) and the in-app summaries in all seven languages now match
  the app: public everywhere, the free plan chooses a TikTok post's audience, and
  a TikTok draft is sent only while Direct Post is closed. Stored-data text still
  covers older installed apps. Both documents are version 1.5, effective
  24 December 2026: correct that date before Production if it goes out later.
- `/account-deletion` said the deletion evidence is kept on without an end; it now
  says at most 3 years, as Privacy Policy section 8 does. Legal pages regenerated.

## Four smaller faults from the full code check (2026-12-23, local candidate)

- Home's "waiting" after a long absence, the clip editor's second play, the
  website bell that asked for a permission it cannot use, and moving a
  scheduled post on the wide website. See `apps/mobile/README.md`.

## Fixes from the full code check, app and website part (2026-12-23, local candidate)

- Owner: "แก้เลย". Free AI credits after the first caption, the time of the last
  channel left, sign-in on an iPhone's browser, an old Store link copy over a
  newer page, a website clip posted twice after a lost answer, what
  disconnecting does, and reminder posts that were hard to reach or counted as
  paid. See `apps/mobile/README.md`; the server part is in
  [API-history.md](API-history.md).

## Instagram "ส่วนตัว" changes the page in the same sheet (2026-12-21, local candidate)

- Owner: tapping "ส่วนตัว" slid a second sheet up. The switching steps now show inside the account type sheet, like Facebook's personal profile; Back returns to where it came from. Rows that cannot post automatically now say what the seller can do (use a Page, or with reminders on, a reminder to post). See `apps/mobile/README.md`.

## First comment checks, TikTok pin and the not-posted push (2026-12-18, local candidate)

- Owner 2026-12-18 ("ทำอันนี้เลย"): pin the first comment on TikTok and tell
  the seller when it did not go up.
- The API checks PostProxy's comment list under each published post that
  carries an automatic first comment (growing gaps, up to 6 hours, 48 hours
  on TikTok), pins it on TikTok, and pushes the member when PostProxy marks
  it failed ("did not go up") or it was never found ("check your first
  comment"). No webhook subscription change and no new setting.
- Post detail shows the first comment with a copy button and one result line
  per channel (waiting, up, up and pinned, pin failed, did not go up, not
  found). Tapping either push opens the post.
- Privacy policy (th + en): other people's comments are read only to find
  the member's own and are never stored.
- Not checked: real posts on any channel and a device walk.

## Automatic first comment on TikTok, YouTube Shorts and Threads (2026-12-17, local candidate)

- Owner 2026-12-17: build round 3 before the real-post test, then test every
  channel together.
- PostProxy now takes `first_comment` on TikTok, YouTube and Threads too, so
  the post's one first comment goes to them where the member posts through
  PostProxy: TikTok only as a public Direct Post with comments allowed (at
  most 150 characters; TikTok adds it after its moderation, which the app
  notes), YouTube Shorts unless made for kids, Threads (at most 500). The
  caption step, review and website composer use the smallest limit of the
  chosen channels and block a longer text with a message. Pinning on TikTok
  and reporting a failed comment are not built.
- Not checked: real posts on any channel and a device walk.

## Automatic first comment on Instagram professional and Facebook Pages (2026-12-17, local candidate)

- Owner go-ahead 2026-12-17 ("เริ่มรอบ 2") for round 2 of
  `docs/superpowers/plans/2026-12-17-first-comment-and-note.md`.
- The post's one first comment (now at most 2,196 characters everywhere,
  PostProxy's Instagram limit) also goes to the automatic Instagram
  professional and Facebook Page channels where the member posts through
  PostProxy (paid plans): the API sends it as PostProxy's `first_comment` and
  PostProxy comments right after the Reel goes up. `GET /social-connections`
  marks those connections `firstCommentEnabled`; the caption step, the review
  (single post and split set) and the website composer show the first comment
  box for them, with its own helper line, and the note to self stays
  reminder-only. A post that would go through another provider is refused
  (`409 FIRST_COMMENT_NOT_AVAILABLE`), never sent without the comment. The
  comment is part of the sent intent, so submission recovery matches it. It
  cannot be edited after the post is created, and PostProxy reports no result
  for it. Privacy policy (th + en) and Play data safety notes updated.
- Not checked: a real Instagram or Facebook post (needs the owner's go-ahead
  for a public test post on Staging), and a device walk.

## First comment and note to self on reminder channels (2026-12-17)

- Owner go-ahead 2026-12-17 ("เริ่มรอบ 1 เลย") for round 1 of
  `docs/superpowers/plans/2026-12-17-first-comment-and-note.md`, after the
  owner compared Buffer's Instagram "notify me" composer. Product tags were
  left out on purpose: Instagram personal accounts cannot tag products.
- PR #731 (main `5c6278e0`): a reminder post (Instagram personal, Facebook
  profile or group) may carry an optional first comment (up to 2,200
  characters) and a note to self (up to 1,000), one of each per post. The
  caption step asks for them while a reminder channel is chosen
  (`uploader_reminder_post_texts.dart`, `reminder_post_texts_card.dart`),
  drafts keep them, the review lists them once under the channels, every
  reminder post of the draft carries them (one post, the per-channel split of
  a mixed choice, each clip-set part), and the website composer has the same
  fields. The finish screen shows the note (once when shared, else per
  channel) and offers "copy first comment" after the clip step
  (`reminder_finish_texts.dart`). The scheduled-post caption editor and post
  again carry them. The API stores them in each reminder platform's settings
  (see `API.md`, "Reminder channels"). Copy in all seven languages; privacy
  policy (th + en) and Play data safety notes updated.
- Emulator walk (Pixel_8 Staging profile 12347 from `5c6278e0`, Pro account):
  the caption step showed the section with counters, the review listed both
  texts, sending made one reminder post, the finish screen showed the note
  once and copied the comment ("คัดลอกแล้ว"), and the answers saved.
- Found on that walk and fixed in the follow-up PR: since PR #722 the review
  card of a reminder channel still named after its kind hid the repeated name
  and showed the red "ยังตรวจบัญชีของช่องทางนี้ไม่ได้" line instead; it now
  shows neither.
- Not checked: the scheduled-post caption editor on a device, the website
  composer in a browser, a real hand-off to the Instagram or Facebook app,
  and a real push (Staging keeps `PUSH_SENDER=mock`).

## Several Instagram and Facebook kinds in one account set (2026-12-18, local candidate)

- Owner request 2026-12-17: one account set holds one automatic Instagram
  (professional) and one Instagram personal reminder channel, and one
  automatic Facebook Page plus one Facebook profile and one Facebook group
  reminder channel, one of each kind; every account set works the same.
  Plan: `docs/superpowers/plans/2026-12-17-ig-fb-kinds-per-account-set.md`.
- API (PR #721, Staging deploy `dep-dchiekbl550s73dj5ta0`): the kinds are the
  platforms `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE` and `FACEBOOK_GROUP`
  (see `API.md`, "Reminder channels").
- App: `SocialPlatform` gains `instagramPersonal`, `facebookProfile` and
  `facebookGroup` (`lib/features/platforms/social_platform_kinds.dart`). The
  connections page shows an Instagram group and a Facebook group with a row
  per added kind and "เพิ่ม" while a kind is free
  (`connections_kind_groups.dart`, `connections_platform_row.dart`); the
  account type sheet marks added kinds "เพิ่มแล้ว". Create post, the website
  composer, Calendar, Home and post lists show one row per kind and count by
  brand; AI captions are asked once per brand and copied to each kind. The app
  names the kinds in `X-PostDee-Platforms` and registers the device
  capability `reminder_platforms`.
- Terms of Service (Thai and English) now say each account set holds one of
  each kind; the legal pages were regenerated.

## Reminder channels for Instagram personal and Facebook profiles or groups (2026-12-16, local candidate)

- Owner request 2026-12-16 after trying a competitor's "notify me"
  publishing: Instagram personal accounts and Facebook personal profiles or
  groups cannot be posted to automatically, so a member adds one as a
  reminder channel (name only, no sign-in). At the post time PostDee sends a
  push; the Android app downloads the clip, copies the caption and hands the
  clip to the Instagram or Facebook app (fallbacks: save to the gallery under
  Movies/PostDee and open the app, or the phone's share menu); the member
  posts there and answers "posted" or "didn't post" within 7 days.
- Owner decisions: every plan, the free plan included (automatic Instagram
  and Facebook stay paid-only; the free plan cannot schedule, so its reminder
  posts remind at once); Pro and Business reminder posts use no post unit,
  Basic and Starter count them; "didn't post" and no answer keep the unit, a
  reminder PostDee could not send returns it; exempt from the daily
  per-platform limit; one Instagram and one Facebook per account set,
  automatic or reminder. Android only for the hand-off.
- API in PR #718 (`REMINDER_CHANNELS`, off on Staging and Production); app on
  branch `claude/reminder-channels-app`. Legal drafts (Privacy Policy and
  Terms, Thai and English) and `docs/PLAY_STORE_LISTING.md` describe it as
  "when turned on". Not verified on a real phone, with a real push, or on
  iPhone.

## Unused code, copy and files removed (2026-12-16, local candidate)

- Owner request 2026-12-16: after a read-only survey the owner approved
  "group A", everything customers cannot reach. Removed 183 unused copy keys
  from all seven languages, the unreachable clip-set caption selector, the
  retired add-on purchase path for new buys, the analytics summary client and
  test-only helpers, an unused font, and the store icon from the app bundle.
  API: the never-used Apple and Google Play purchase verifier scaffold and its
  `@apple/app-store-server-library` dependency, the empty planned-routes hook,
  and the transcription comparison benchmark. Docs: the retired AI-edit plans,
  specs and test notes. Environment variables, database columns, the
  templates screen, the Media3 overlay and every compatibility answer for
  older builds stay.

## Every channel is finished on the channels step (2026-12-16, local candidate)

- Owner request 2026-12-16: TikTok's settings saved on the channels step were
  asked again at review (music agreement) and after another clip, caption or
  channel change. The channels step now asks TikTok's agreements too, TikTok's
  consent covers only TikTok's own choices, later steps never clear a
  channel's answers, and picking another clip keeps them (a typed YouTube
  title follows the caption again). The account details are still read again
  when the post is sent. Mobile only; no API change.

## Every post goes out public (2026-12-15, local candidate)

- Owner: sellers do not post drafts or private videos. YouTube is always
  public, TikTok posts directly whenever Direct Post is open (a draft only
  while it is closed; the free plan still picks who can view, as TikTok's
  rules require), and Facebook always publishes on the Page. Older choices
  from remembered settings, presets, drafts or "post again" become public.
  The channels step stops only for TikTok's per-post settings and YouTube's
  first two answers. App and website only; see `apps/mobile/README.md`.

## A sent post's video and the part trimmer play under another window (2026-12-15, local candidate)

- Owner: in the Play Store app a preview would not play even without a call, and a tap changed nothing. That build ignores taps while another window has focus (a call's floating window, a chat bubble, a floating app window), already fixed for the full-screen previews on 2026-12-14. A sent post's "watch" (it showed "the video preview is not ready") and the part trimmer (it paused) now treat such a window as still on screen too, so every clip viewer behaves the same. App only; see `apps/mobile/README.md`.

## A push when a platform drops a connected channel (2026-12-15, local candidate)

- Owner: tell the member as soon as a connected channel is disconnected, not
  when a post fails. The API pushes "{channel} หลุดการเชื่อมต่อ" once and lists
  the channel as needing a reconnect; a tap opens Connect channels. See
  `API.md` and `apps/mobile/README.md`.

## Facebook: a Page is needed, with a link to create one (2026-12-15, local candidate)

- Owner: a seller without a Facebook Page could only go round "connect again and choose a Page". The Facebook connect guide now says a Page is needed (a personal profile cannot post) with a "สร้างเพจ Facebook" link, and after an attempt that shares no Page, Connect channels shows the same with the link. The YouTube guide's channel note gets a "สร้างช่อง YouTube" link. Seven languages. App only; see `apps/mobile/README.md`.

## Instagram and Threads: the Instagram password is not the Facebook one (2026-12-15, local candidate)

- Owner: sellers who open Instagram through Facebook think the Facebook password works, and some have no Instagram password. The Instagram and Threads connect guide notes and the no-account notice now say the Instagram password is not the Facebook one and, for a seller who signed up with Facebook or forgot it, to tap Forgot password on that page to set one first; the professional-account check's tips say the same. Seven languages. App only; see `apps/mobile/README.md`.

## Every preview plays during a call and has a seek bar (2026-12-14, local candidate)

- Owner: a clip set part's preview would not play during a Messenger video call, and every preview should let the seller move to any part of the clip, the same way everywhere. A call's floating window no longer pauses a preview or blocks its play tap; a clip the phone keeps still while a call holds the sound is paused after 3 seconds with a message to end the call and play again (seven languages). A thin seek bar with the played time and the clip length is on every clip viewer: watch clip, the review's preview, a clip set part, a sent post, the split screen's part preview (counted from the part's own start) and the website's post page preview. The clip editor no longer pauses when a call window takes focus. App and website; see `apps/mobile/README.md`.

## Instagram: professional-account check with drawn steps (2026-12-14, local candidate)

- Owner: tell sellers what each channel needs and teach switching to an Instagram professional account with pictures. From three samples the owner picked option 3: "ดูวิธีเปลี่ยนเป็นบัญชีมืออาชีพ" under the Instagram connect guide note and under the no-account notice opens a sheet that asks whether the profile shows the professional dashboard; no shows five drawn steps as sideways cards, yes lists the other common causes, and connect continues or restarts the Instagram connect. Seven languages; Instagram's button names not yet checked in the Instagram app. App only; see `apps/mobile/README.md`.

## Instagram: sign in with the Instagram password, not Facebook (2026-12-14, local candidate)

- Owner: a tester signed in to Instagram's connect page through Facebook and the page hung on Instagram's "redirecting you" spinner, so the connection never came back (Production trace 07:01:51-07:02:46 UTC). The Instagram connect guide and the notice after an Instagram attempt without an account now say to sign in with the Instagram username and password, not through Facebook, and to use Forgot password on that page if needed. Threads is unchanged. App only; see `apps/mobile/README.md`.

## AI caption wait art in the separate caption boxes (2026-12-14, local candidate)

- Owner: while AI wrote separate captions there was no moving picture, only a small spinner. From a sample of three options the owner picked the first: the moving art of the main caption field (the clip, then lines being written) now plays inside each channel box AI is writing, for a single post and for every part of a split clip set, with the box's own text hidden until the wait ends. App only; see `apps/mobile/README.md`.

## Help for connecting Instagram and Threads (2026-12-13, local candidate)

- Owner: Instagram and Threads feel hardest to connect. The Production traces from 2026-12-10 to 2026-12-13 show every Instagram and Threads attempt stopping on Instagram's own pages and coming back without an account, with no message in the app. The Instagram and Threads connect guides now say a personal Instagram account cannot connect (switching to a professional account is free), that Threads needs a Threads profile, and to have the Instagram password ready. An Instagram or Threads attempt that comes back without an account, or whose link fails, shows a notice with the same advice and how to get past a failed sign-in. App only; see `apps/mobile/README.md`.

## EP in split clip set captions instead of part numbers (2026-12-11, local candidate)

- Owner: customers could not see or delete the "(ตอน 1/3)" the app added to every part at send, and some will not want it. The app no longer adds anything at send. When AI writes the set's caption, separate captions turn on and each part's own text starts with "EP 2" and the AI's line for that part, editable and deletable in the part's field; the main caption gets no EP. Deleting EP from every part is remembered for the account on the phone, so the next set leaves it out. The caption style memory alone would not have done this: it learns whole example captions for the AI, while EP is put in by the app. App only; see `README.md`, "Mobile", and `ARCHITECTURE.md`.

## Simpler caption page for split clip sets (2026-12-11, local candidate)

- Owner: the part-number switch and the per-part line fields made the caption page too long, and the AI's captions for the parts should simply not read alike; separate captions should replace the main caption as they used to. The switch and the fields are gone: parts always get their numbers and the AI's lines, which with separate captions are the first line of each part's own text. Turning on separate captions hides the main caption again (it showed whenever it had text since 2026-11-11). App only; see `README.md`, "Mobile", and `ARCHITECTURE.md`.

## Part opening lines in clip-set captions (2026-12-10, local candidate)

- After its number, each part of a split set now starts with one short line about that part, which the AI writes together with the set's caption at no extra credit; the seller can edit or clear each line on the caption step (owner decision 2026-12-10, option B). App and API; see `README.md`, "Mobile", `ARCHITECTURE.md` and `API.md`.

## Part numbers in clip-set captions (2026-12-10, local candidate)

- Every part a channel gets from a split clip used to carry the same caption
  word for word. Each part's captions and YouTube title now start with its
  part number, such as "(ตอน 1/3)", in the caption language, and the caption
  step has a switch to turn it off for the set (owner decision 2026-12-10).
  App only; see `README.md`, "Mobile", and `ARCHITECTURE.md`.

## TikTok ad measurement needs the App Secret (2026-12-10, local candidate)

- TikTok Events Manager gave PostDee's Android app a TikTok App ID and an App
  Secret that it shows only once. TikTok's SDK signs every event upload with
  that secret, so Android store builds now need `TIKTOK_APP_SECRET` beside
  `TIKTOK_APP_ID`; the Production build refuses an ID without it, and the next
  store build must be numbered 2022 or higher. See `ARCHITECTURE.md`, "System
  Overview".

## TikTok ad measurement (2026-12-10, local candidate)

- So the owner can run TikTok App Install ads, Android store builds can tell
  TikTok which ads led to an install, a sign-up or a purchase. It stays off
  until `production.local.json` sets `TIKTOK_APP_ID` (from TikTok Ads
  Manager), never runs in Staging, iOS or the website, and starts only after a
  signed-in member passes the 18+ confirmation. Privacy Policy 1.4 and the
  in-app summaries describe it; Play's Advertising ID and Data safety answers
  change with the next bundle. See `ARCHITECTURE.md`, "System Overview".

## Plans page made easier to compare, schedule days 10 / 15 / 30 (2026-12-09, local candidate)

- Owner decision: Starter schedules up to 10 days ahead (was 14), Pro 15
  (was 30), Business 30. The API sends the number as `maxScheduleAheadDays`
  (billing status and `SCHEDULE_LIMIT_EXCEEDED`) and the app uses it, with
  10 / 15 / 30 as its own fallback. Terms of Service 1.4 states the days.
- The plans page lists the same rows in the same order on every paid card,
  adds a "who it is for" line, and shows the daily 15-post rule once for
  every plan. See `apps/mobile/README.md`.

## Support helper named น้องดี / Dee (2026-12-09, local candidate)

- The AI helper in the support chat is called น้องดี in Thai and Dee in the
  other app languages: the sender label "น้องดี · ผู้ช่วย AI", the typing line,
  the chat intro and the "keep asking" line, in all seven languages. Every
  reply still carries "ตอบโดย AI".
- Its answers, fixed notices and the admin console use the same name, and each
  answer writes one `Support bot trace` log line (see `API.md`).
- Privacy Policy 1.2 (effective 9 December 2026) names the helper; the in-app
  policy summaries show the new effective date.

## Support chat for paid plans and Dot on Gemini (2026-12-09, local candidate)

Branch `claude/dot-gemini`. The owner wants chats answered by AI in a human
tone, decided against running OpenBot or a ChatGPT Plus account for it
(security of the owner's PC, account terms, uptime), and chose Dot on Gemini
at about 0.1 baht per reply. Same day: the in-app chat is for paid plans and
the free plan emails `postdee.support@gmail.com`.

- API: `SUPPORT_BOT_PROVIDER=gemini` with a backup model, human-tone prompt,
  paid-only writing routes with `403 SUPPORT_CHAT_PAID_PLAN_REQUIRED`, and
  `access` in `GET /support/chat` (see `API.md`, "Support Chat And Service
  Status").
- Mobile: a free-plan chat shows the history and an email panel ("ส่งอีเมล",
  "คัดลอกอีเมล") instead of the message box, in every interface language;
  buying a plan while the chat is open brings the message box back.
- Terms of Service 1.3. No migration.

## Business 700 posts a month and extra account sets per plan (2026-12-09, local candidate)

- Branch `claude/business-700-and-extra-set-caps`. Owner decision 2026-12-09:
  Business gets 700 post credits a calendar month (UTC) instead of unlimited
  posts (unlimited since 2026-11-24, 400 before); AI captions stay 220 a month
  and the daily limit (15 posts per connected account per platform per 24 h,
  TikTok 5 drafts) still applies to every plan. Leftover add-on credits are
  now usable by Business too; add-on packs stay retired.
- Extra account sets are capped per plan: Pro may buy 1 (2 sets in total),
  Business up to 5 (6 in total), Starter and Basic none (every paid plan could
  buy up to 9 before). Sets already bought above the cap stay connected but
  locked, and the store keeps charging until the member lowers or cancels the
  purchase there. Products `postdee_extra_sets_6_monthly` ...
  `postdee_extra_sets_9_monthly` are no longer offered and stay in the catalog.
- API: billing status gives Business `unlimitedPosts: false` and
  `monthlyPostLimit: 700` and adds `extraAccountSetsByPlan` while extra sets
  are on; `GET /billing/extra-account-sets` gains the `PLAN_LIMIT` reason,
  plan-based `maxSets` / `maxBoughtSets` and `maxBoughtSetsByPlan`. See
  `API.md`, "Package rules (2026-11-24)" and "Paid extra account sets".
- Terms of Service 1.2 (Thai and English, effective 2026-12-09) describe the
  set caps and drop the "unlimited Business" wording; the Privacy Policy stays
  1.1.
- No database migration and no new environment variable. Production needs an
  owner-approved API deploy; installed app builds already read the server's
  numbers for quotas, and a new app build is needed to show the new plan lines.

## Android release code optimization back on (2026-12-09, for build 2020)

- Play Console's App Bundle Explorer showed "DEX code optimization: low,
  0%" for build 2019 (obfuscation and shrinking were 75%). The merged R8
  rules of that build held one global `-dontoptimize`, from the consumer
  rules of RevenueCat's Amazon Appstore module
  (`purchases-store-amazon` 10.9.1, a dependency of `purchases_flutter`).
  One such line switches optimization off for the whole app. PostDee does
  not sell through the Amazon Appstore.
- `apps/mobile/android/app/build.gradle.kts` now ignores that module's keep
  rules for release (`optimization.keepRules.ignoreFrom`), and
  `proguard-rules.pro` repeats its other rules (`-dontwarn com.amazon.**`,
  `-keep class com.amazon.** {*;}`). `tool/postdee-production.ps1` refuses a
  store build whose merged rules
  (`build/app/outputs/mapping/release/configuration.txt`) contain
  `-dontoptimize`; `test/release_config_hardening_test.dart` guards all
  three.
- Measured on a release APK from this change: no `-dontoptimize` in the
  merged rules, the Crashlytics build-ID switch still kept, and the app's
  DEX code 9.2 MB in one file instead of 12.3 MB in two (build 2019).
  Dart code is not part of this; the change touches only the Android side
  of plugins.
- Checked on the Pixel_8 emulator with a release APK of this change
  (Production settings, upload key), installed as its own app beside the
  untouched Staging app and removed afterwards: start, Google sign-in,
  Home, plan prices from Google Play, the Google Play purchase sheet
  opening (Play answered "item could not be found", as it does for a copy
  not installed from Play; nothing was bought), video pick, preview, and
  the clip editor's split and delete making a new 4-second file. One
  "isn't responding" dialog came from an emulator graphics hang
  (`Buffer processing hung up due to stuck fence`) while the system search
  app hung at the same moment; no crash was logged. Not checked: AI
  captions (they spend credits), posting, a real purchase, a real phone.

## One row for a send split per channel (2026-12-08, local candidate)

- Owner decision 2026-12-08: a send that goes as one post per channel (a clip
  trimmed for some channels, or channels given their own times) shows as one
  row in post lists when the channels go at the same time, instead of one
  row per channel. Channels with their own times stay separate rows.
- The app sends `sendGroupId` (the draft's request id) on every per-channel
  post; the API stores it (migration `20261208180000_post_send_group`) and
  returns it on every post read. Display only: nothing about posting,
  charging or counting changes.
- Home, All posts (phone and website table), the website Home and Calendar
  (phone and website) show such posts as one row with every channel's logo
  and one combined status ("ส่งบางส่วน" when one channel failed). A tap asks
  "เลือกช่องทาง" and opens the chosen channel's own post. Home reads up to 15
  posts so its three rows stay full.
- Posts sent before the change have no group and stay separate rows.

## Free plan welcome credits (2026-12-07, local candidate)

- Owner decision 2026-12-07: the free plan (Basic) no longer gets 3 post units
  every month. After phone verification it gets one free welcome grant of 5
  post units and 5 AI caption credits, valid for 30 days from the first time
  the server sees the member on Basic with a verified phone, once per phone
  number and per account, never refilled. Existing free members get the grant
  the first time the server sees them after the deploy.
- The server keeps a keyed one-way code of the phone number (new table
  `FreeWelcomeGrant`, kept after account deletion with the account link
  removed) so the same number cannot claim again; no new environment variable
  (the code is keyed from `REVENUECAT_WEBHOOK_AUTH_TOKEN`).
- Legal drafts: Terms sections 8 and 9 and Privacy Policy sections 2, 4, 5 and
  8, in Thai and English, plus the in-app summaries in every language,
  describe the grant and the code kept after deletion. Still version 1.0 with
  the 24 November 2026 effective date, like earlier content edits; the served
  legal pages were regenerated and change with the next API deploy. Lawyer
  questions E7 (cutting the monthly free allowance for existing members) and
  H13 (keeping the code after deletion) were added.
- `GET /billing/subscription` gains `freeWelcome`; the contract is in
  `API.md`.

## YouTube without a channel (2026-12-06, local candidate)

- Owner report: connecting YouTube Shorts with a Google account that has no
  YouTube channel did nothing, and the app did not say why. Neither
  connection service reports a missing channel, so the app cannot detect it
  for certain.
- The YouTube connect guide now says a channel is needed. When a YouTube
  attempt comes back without an account (or the link fails), Connect
  channels says the chosen Google account may have no channel and offers a
  "สร้างช่อง YouTube" button that opens YouTube's create-channel page. A
  failed YouTube link no longer hides every channel. Other platforms are
  unchanged. The API is unchanged.
- Details in `apps/mobile/README.md` under the same date.

## AI captions on long clips and split sets (2026-12-04, local candidate)

- Owner report from the Production app: after a clip split the Smart
  (2-credit) AI caption prepared the clip for about a minute and then said
  the AI was busy, while Standard worked. Measured on the POCO M6 Pro with a
  4:00 clip: preparing 64-68 s, uploading 5 s, so the AI had about 21 s of the
  single 90 s limit and needed about 25 s. Nothing was charged.
- The app now (1) decodes only keyframes for the Smart preview of a long clip
  (keyframes up to 10 s apart that still give at least 20 pictures), (2)
  starts preparing when a split or a reopened clip set lands on the caption
  step, and again after a run that timed out or found the AI busy, and (3)
  starts the 60 s / 90 s limit again when the request is sent, so the AI gets
  the whole limit. The server and every message on screen are unchanged.
- Checked on the POCO M6 Pro with a Staging profile build (version code
  10308) and the same clip split into five parts: Smart gave its caption
  choices 31 s after the tap with nothing prepared ahead (preparing 14 s) and
  21.5 s after the tap when the set had been open for 25 s; Standard took
  26 s. The server trace showed the whole limit each time (`clientTimeoutMs`
  89,999 and 59,999). Customers get it with the next store build.
- Files: `apps/mobile/lib/features/uploader/caption_media/caption_visual_proxy_extractor.dart`,
  `uploader_screen.dart`, `uploader_clip_group_composer.dart` and their
  tests; details in `apps/mobile/README.md` under the same date.

## Website front page (2026-12-03, local candidate)

- The root of the website (`/`) is now a plain HTML front page in Thai,
  English, Vietnamese and Filipino: headline, a browser-and-phone picture,
  the five channels, three steps, four features, the four plans with
  Thailand reference prices, six questions and the legal links. The app moved
  to `/app/`; old `/#/...` links land on `/app/#/...`, and an installed web
  app starts at `/app/`. Signed-in visitors see "open the app".
- Files: `apps/mobile/web/index.html` (two modes) and `apps/mobile/web/site/`;
  test `apps/mobile/test/web_front_page_test.dart`. Checked in a browser at
  1440, 1200, 1024 and 375 px wide in all four languages.

## Support chat stickers, pictures and typing dots (2026-12-03, local candidate)

- "แชทกับทีมงาน" gains two buttons beside the message box: eight "น้องดี"
  stickers (app-owned art, drawn without a bubble) and a picture from the
  phone's photos. The app shrinks a picture to 1,600 px on its longest side
  and 1 MB before sending; videos are never accepted. Pictures load when
  shown, open full screen with pinch to zoom, and show "รูปหมดอายุแล้ว" after
  30 days. Three dots show while the team types a reply, and the admin
  console shows the same while the member types.
- New copy in Thai, English, Vietnamese, Filipino/Tagalog and Japanese
  (`postdee_copy_support_media.dart`); the in-app privacy summaries in all
  five languages and `docs/PRIVACY_POLICY*.md` describe the pictures, their
  30-day retention and that the chat helper never receives them.
- Tests: `support_chat_media_test.dart`, `support_chat_media_api_test.dart`,
  `support_picture_test.dart`, `support_stickers_test.dart` and the capture
  test `support_chat_media_visual_test.dart` (light and a narrow dark window).
  Not yet checked on a phone.

## Unused uploads deleted, Production push on (2026-12-03, local candidate)

- A finished upload that no post uses (a send that never went through, an
  AI caption clip, an abandoned draft) is now deleted about 8 days after it
  completed: the upload sweep releases it after 7 days and the released-file
  cleanup deletes it a day later (owner decision 2026-12-03, audit run-4
  finding ก6). Before, such files stayed in storage until the account was
  deleted. Migration `20261203120000_managed_upload_session_completed_index`.
- The app no longer gets stuck on `409 UPLOAD_MEDIA_EXPIRED`: it drops the
  draft's saved upload and uploads the clip again on the next send, for a
  single post, per-channel posts and clip sets. The message is now one
  generic sentence in every language (nothing was sent or charged; send
  again).
- The privacy policy (Thai and English, the public pages and the in-app
  summary) states the new 8-day rule.
- Production has sent real push notifications since 2026-12-03
  (`PUSH_SENDER=firebase`, set by the owner in the Render Dashboard, tested
  on a real phone); `render.yaml` and the docs now say the same.

## Audit run-4 leftovers (2026-12-03, merged in PR #467)

- The "clip file was deleted" message (`UPLOAD_MEDIA_EXPIRED`) now has
  Vietnamese, Filipino/Tagalog and Japanese text; before, those languages
  showed the English sentence.
- The opt-in group-cleanup database test (rule 4) matches buy-only account
  sets (2026-11-24): the plan covers set 1, so the one bought extra set is
  set 2. The cleanup itself was already right; only the test was stale.
- Mobile copy and tests only: no API contract, schema, environment variable or
  migration. The copy reaches phones with the next Android build.

## Audit run-4 rounds 2 to 4 (2026-12-03, merged in PR #465, on Staging and Production)

- Paid members' posts no longer wait behind free members' slower posts: the
  server sends both kinds side by side.
- When the posting service refuses one member's post, other members' posts
  are no longer paused. That post asks the member to reconnect only after
  five refusals while other members' posts go through; if the service
  refuses everyone, nobody is told to reconnect and posts wait (up to the
  usual 24 hours) instead.
- Deleting a post that already went out on one channel keeps it, with that
  channel's result and credit; channels still waiting are cancelled and their
  credits come back. The app shows the post again. A free member's post
  that already went out on one channel is kept the same way (nothing is
  cancelled) and the app no longer says the post was not found. Cancel in
  Post detail and Calendar now says the post was kept because a channel
  already has it, in every interface language.
- Old drafts saved with the retired watermark switch on no longer upload
  their clip again; clip sets save normally with the phone clock set back;
  files made ahead for the next clip stop when the set stops.
- Free members no longer get a "post failed" notification before a retry
  that then posts it, and get one "failed" notification instead of up to
  four when it really fails.
- Store link images can be picked on the website.
- Notifications that arrive while the app is in the background or closed now
  appear in the in-app list too, and their times stay right after a change
  of time zone.
- "Tomorrow" and picked schedule dates stay right across a daylight-saving
  change (Australia, New Zealand).
- Smaller fixes: a Threads topic typed with several `#` is accepted; a clip
  split in progress is never cleaned up as a leftover; a toast with a button
  goes away after 10 seconds; a Facebook Page removed from its account shows
  "reconnect needed"; old app builds' full post list is capped at 2000 posts;
  the expired-plan check runs in small steps; connecting logs how many
  listed accounts lacked a group, so that check can be tightened later.
- Not done yet: cleaning up uploads no post used waits for an owner decision
  (draft pull request #464).
- No schema change, migration or environment variable. Deploy the API first;
  installed apps keep working.

## Audit run-4 top fixes (2026-12-03, merged in PR #463)

- Drafts and clip sets now remember which account ("Account N") they were
  made for, on the phone only. Reopening a draft, or reopening or resuming a
  clip set, posts every part to that account. If that account was removed or
  is beyond the plan, the app says so and does not send, instead of quietly
  posting to the first account. While account sets are off, nothing changes.
  The privacy policy (Thai and English) lists the remembered account among the
  draft data kept on the device.
- Account deletion no longer gets stuck forever behind work that never
  finished. When such work is older than two hours the app says the team must
  check the account first and that nothing was deleted yet; an operator
  script (`npm run owner-operations`) lists and releases those leftovers.
- A Store link page with an email or phone button opens in the app's editor
  again (it failed to load before).
- Uploads on slow networks no longer fail just because one part took a long
  time: a part now fails only after 60 seconds with no progress.
- The API's error reports keep their operation tag for every operation name.
- No schema change, migration or environment variable. Deploy the API first,
  then the app; an older app shows a general error for the new deletion
  answer.

## Automatic watermark retired (2026-12-02, local candidate)

- Owner decision 2026-12-02: the watermark is not needed, and no plan may
  mention it. The paywall no longer lists "ลายน้ำอัตโนมัติ" under Starter, and
  `shouldApplyPostDeeWatermark` always returns `false`, so neither the old
  growth-tool `auto_watermark` setting nor an old draft's `watermarkEnabled`
  puts the PostDee logo on a post.
- The Play listing draft, the plan table in `ROADMAP.md`, and the service
  feature list in both terms-of-service drafts no longer mention a watermark;
  the API's generated legal pages were regenerated and change on the next API
  deploy. Mobile-only otherwise: no API contract, schema, entitlement or
  environment change and no migration.

## Store link browser checks (2026-12-01, merged)

- Added a local Playwright + axe-core check that opens all 176 Store link
  designs (7 simple themes, 160 templates, 9 pages with uploaded images) in
  Android Chrome, iPhone WebKit, Firefox, a 320 px phone and desktop Chrome,
  using the real API routes in memory. See
  [docs/STORE_LINK_BROWSER_CHECKS.md](../STORE_LINK_BROWSER_CHECKS.md).
- First run found colour contrast below 4.5:1 on six designs (simple themes
  `shop`, `garden`, `pastel`, `pink`, `cards` and template
  `minimal-side-lines`). With the owner's approval the same change darkened
  the simple-theme preset colours in the API, the app presets and both app
  previews, and stopped fading the "featured" label to 86% on the page and in
  the app preview. Template colours stay frozen, so the ribbon layout's header
  band now steps lighter (12% to 8%) when the name or description would fall
  below 4.5:1, on the page and in the app preview; that also fixed
  `cute-thin-ribbon`. Pages saved with a simple theme keep their stored
  colours.

## iPhone in-app connect sheet (2026-11-28, local candidate)

- Connecting a channel on iPhone now opens the connection page in the system's
  in-app sign-in sheet (`ASWebAuthenticationSession`) instead of Safari, after
  the same guide sheet as Android. The sheet closes by itself at PostDee's
  return link, and its closing triggers one authenticated refresh, so the
  guide's last step now says PostDee comes back on its own.
- API: `returnTarget` accepts `ios` and `ios-staging` (no migration). Deploy
  the API first; an iOS build against an older API connects through the
  browser as before.
- Verified by API and Flutter tests and the iOS CI build only; a real iPhone
  check is still needed.

## Files of deleted posts (2026-11-22, local candidate)

- Deleting a waiting post now also deletes its video, per-platform copies,
  cover and thumbnail from storage about a day later, unless another post
  still uses them. Migration `20261122170000_released_post_media`; API only.

## API dependency audit fixes (2026-11-16, API dependencies)

- Reason: `npm audit --omit=dev` listed 8 packages under 3 advisories, none
  high: `fast-xml-parser` (`GHSA-474x-hrwr-fgx4`, low, through the AWS SDK's
  XML builder) and `glob` / `minimatch` (`GHSA-3g3m-2fjr-6pw4`,
  `GHSA-g3hv-75wg-m249`, moderate) through the bundler plugins that
  `@sentry/node` installs and through Firebase Admin's optional Firestore
  client.
- Changed: `npm audit fix` moved `fast-xml-parser` from 5.7.3 to 5.12.1 and
  `@aws-sdk/xml-builder` from 3.972.27 to 3.972.43 inside their existing
  ranges. The exact pin of `@sentry/node` moved from `11.8.0` to `11.12.0`
  (its bundler plugins use the fixed `glob` 14 since 11.11.0). The SDK
  changelog for 11.9 to 11.12 lists no change to what Node sends by default,
  and PostDee turns default integrations off and sends only sanitized error
  events; the real-SDK scrubbing test passes on 11.12.0. `sentry_flutter` is
  unchanged and no other direct dependency moved.
- Result: the audit CI runs (`npm audit --omit=dev --omit=optional`), which
  matches what the running service ships, reports 0 known vulnerabilities
  (was 6: 2 low, 4 moderate).
- Not fixed: four moderate findings (`glob`, `minimatch`, `rimraf`,
  `google-gax`) remain in Firebase Admin's optional Firestore client. npm has
  no in-range fix, the client is pruned before the API starts, and PostDee's
  own code does not call those packages.
- Unchanged: no source file, route, environment variable or migration.

## Saved channel sets: 3 per account, Meta AI labels, TikTok reminder (2026-11-15, merged as main `c09afb4d` via PR #179, API Live on Staging)

- Owner decisions: at most 3 saved channel sets per account on every plan
  (was 5; accounts that already hold more keep them and can delete down, but
  cannot add until below 3); the Instagram and Facebook AI labels are
  remembered like YouTube's AI answer (Meta's developer policies allow
  pre-filling while the member sees and confirms the choice); TikTok is the
  only channel with unsaved choices, and the app now says so in the TikTok
  sheet and when a set with TikTok Direct Post is saved or applied.
- API: limit 3; Instagram/Facebook preset settings accept the old one-key and
  the new two-key form with `isAiGenerated`. No migration. Deploy order: API
  first, then Mobile.

## YouTube AI answer remembered, certification tick removed (2026-11-15, merged as main `982f6a5c` via PR #173, API Live on Staging)

- Owner decisions: remove PostDee's own "I confirm this video follows the
  YouTube Community Guidelines" tick (YouTube does not require it and it was
  never sent to YouTube), reword the AI question to "คลิปนี้มีภาพหรือเสียงที่ทำด้วย
  AI ให้ดูเหมือนจริงไหม?", and remember its answer in saved channel sets and
  the device's per-channel defaults. A check of YouTube's help and API
  developer policies found no rule against pre-filling it while the member
  sees it and can change it before posting; the review shows it every time.
- API accepts YouTube settings with or without `communityGuidelinesCertified`
  (older installed apps still send `true`); presets accept YouTube settings
  with or without `containsSyntheticMedia`. No migration. Deploy order: API
  first, then Mobile.
- Terms of Service (Thai and English), the in-app legal summary and the
  README/ROADMAP/GO_LIVE wording now describe the AI question instead of the
  certification.

## Saved channel sets (2026-11-14, merged as main `36d02e3d` via PR #163, API Live on Staging)

- Owner request: save channel setups as "บันทึก 1", "บันทึก 2" and apply one
  in a tap. Owner decisions: stored on the account so a phone change keeps
  them; 5 per account on every plan.
- A set holds the chosen channels, the account per channel and only the
  reusable settings the device already remembered per channel. Per-clip
  choices required by the platforms are never stored.
- API: new `GET/POST /channel-presets`, `PUT/DELETE /channel-presets/:id`
  and the additive `ChannelPreset` table (migration
  `20261114160000_add_channel_presets`); account deletion removes the sets.
  Deploy order: API first, then Mobile. An older API answers 404 and the app
  hides the row.
- Mobile: the single-clip channels step shows the sets above the channel
  list with `บันทึกชุดนี้` and `จัดการ` (rename, replace, delete); copy in
  Thai, English, Vietnamese and Filipino.

## Yearly billing option (2026-11-14, merged as main `e9b84b52` via PR #158, API Live on Staging)

- Owner decision: Starter, Pro and Business each get a yearly product
  (`postdee_starter_yearly`, `postdee_pro_yearly`, `postdee_business_yearly`)
  next to the monthly one; Basic stays free. Yearly reference price = 10 ×
  monthly (Thailand 1,990 / 2,990 / 3,990 THB a year); real prices come from
  the stores. Quotas stay monthly; add-on credits never expire.
- API: optional `REVENUECAT_*_YEARLY_PRODUCT_ID` keys with those defaults map
  to the existing entitlements; plan changes are reconciled from a fresh
  subscriber snapshot when the server REST key is set. No schema change;
  `GET /billing/subscription` is unchanged.
- Mobile: build defines `STORE_*_YEARLY_PRODUCT_ID`; one purchase path for all
  six products (higher plan now, period switch or lower plan at the end of the
  paid period); the paywall shows a Monthly / Yearly switch only when the
  yearly products load.
- The legacy direct-store path (`POST /billing/store/verify`) stays
  monthly-only. Terms of Service sections 8 and 9 and the in-app legal
  summaries (four languages) describe yearly renewal and plan-change timing.
- Not yet done: store products, real-device sandbox tests. Delivery (pull
  request, commit, Staging deploy and APK) is recorded below.

Delivered: PR #158 merged as main `e9b84b52` (tree identical to PR head `0db6de59`, CI run 43583470745 green); API deploy `dep-dbs3hqrrjlhs73d2i5j0` Live on Staging 2026-11-14 10:34:35 UTC, no migration. No APK built yet; store products not created yet. Details in `docs/STAGING.md`.

## Frame-only cover picker (2026-11-14, mobile only)

- Owner decision: remove cover text and styling and keep only frame choice,
  because most destinations cannot take a custom cover image (PostPeer:
  Instagram takes an image, Facebook a best-effort thumbnail, TikTok only a
  frame time, YouTube nothing).
- The cover screen is now `เลือกหน้าปก` with the frame slider, the preview and
  the per-channel notice. The text field, font, weight and size, text and
  background colours, position chips and the draggable text are gone, and
  the processor never draws text.
- Delivery is unchanged: the plain frame JPEG is still uploaded (Instagram
  cover, Facebook thumbnail, PostDee history) and the frame time still goes
  to TikTok. No API, schema, environment or price change.
- The notice now says TikTok uses the frame for Direct post and that an Inbox
  draft's cover is chosen in TikTok, and that YouTube Shorts covers are
  chosen in the YouTube app.
- Drafts saved by earlier builds keep loading and keep the cover image they
  already have, text included, until the seller picks a frame again. The
  legacy text and style fields stay in the draft file for that reason.
- Not verified on a device or with a real account.

## Proposed text for every lawyer TODO in the legal drafts (2026-11-14, documentation only)

- The owner has no lawyer yet and asked for draft text in place of the 14
  `TODO` notes (6 in the Terms, 8 in the Privacy Policy), in Thai and English.
- Terms: scope of the content licence, store prices prevail, disclaimers and a
  liability cap of 12 months' payments with consumer carve-outs, a
  consumer-safe indemnity; three confirm-only notes removed.
- Privacy Policy: legal basis per purpose, AI provider training and retention,
  cross-border transfers, a retention list that matches the system (uploaded
  files are kept until the account is deleted), breach notification within
  72 hours, how to use data rights with a 30-day reply; two confirm-only notes
  removed.
- Only the effective date and the public URL remain as `PLACEHOLDER`s.
- Promises that must be made true before publication are listed at the top of
  `docs/LEGAL_REVIEW_QUESTIONS.md`. Not reviewed by a lawyer.

## Account deletion re-tested on Staging (2026-11-14, switched off again)

- The legal drafts promise account deletion while it is switched off
  everywhere. The owner approved a Staging-only test and then chose to switch
  it off again afterwards.
- Result: a disposable account on a second emulator deleted itself from the
  app's own button. The recent-login guard asked for a fresh sign-in first.
  Afterwards its public Store link page and logo file answered 404 and its
  sign-in identity was gone, while the owner's accounts were untouched.
- Not covered: removing a connected social account at the publishing
  provider, and a physical phone. Production is unchanged.
- Details: `docs/STAGING.md` and
  `docs/superpowers/plans/2026-10-25-account-deletion-postpeer-profile.md`.

## Compact clip-set review (2026-11-14, merged as main b184232e)

The clip-set review step stacked a full schedule card and a full summary for
every part (ten large blocks for five parts) and needed a separate date and
time for each part.

- Mobile: the review now shows one timing card (send all now or schedule each
  part) and one short row per part with its cover, label, post time and
  channel logos. A row opens that part's schedule controls and summary in a
  bottom sheet. Accepted parts stay read-only.
- `ตั้งเวลาทั้งชุด` ("Schedule the whole set"), shown while scheduling and when
  at least two parts can still change, takes a first time and a spacing (every
  hour, 3 hours, day or 2 days) and fills those parts in row order. It refuses
  past times and anything outside the plan's schedule window; any part can be
  changed afterwards.
- Send-all-now/schedule choice, credit check, quota notices, confirm button and
  submission are unchanged. No API change.
- Covered by widget tests run locally. Not built into an APK and not checked on
  a device. Details are in [apps/mobile/README.md](../../apps/mobile/README.md).
- PR #140, merged at the owner's instruction ("รวมเลยตอนนี้") while the Flutter
  Mobile job of CI run 43557358414 on head aef2cc69 was still running; Backend
  API had passed. Evidence: the full local `flutter test` (6,618 passed) on the
  branch before main 198a5bfe was merged in, then analyze and the related tests
  on the merged head. Mobile only, so no Staging deploy.

## System bar colours before the main app (2026-11-14, merged as main 807c400f)

- Seen on Pixel_8 with APK 12160: the age confirmation page had a grey status
  bar band and a black navigation bar after a cold start.
- Cause: only the bottom navigation set the system bar style, and it left the
  status bar colour unset.
- Mobile: the splash, sign-in, age confirmation and first-run intro pages now
  set their own style through one shared widget, and the bottom navigation
  asks for a transparent status bar.
- Also recorded: the app on Pixel_8 stored the age confirmation with
  `recordedOnServer: true`, so the signed-in `POST /account/age-confirmation`
  works against Staging.
- Merged at the owner's instruction ("Merge เลยตอนนี้") before the Flutter
  Mobile job of CI run 43554450743 finished. Evidence: run 43547441139 on
  84fe91eb passed both jobs; the head only added main's PR #136 files, none of
  which this change touches; analyze and 353 targeted tests passed on the
  merged head.
- Not done here: no APK and no device check of the new colours. Mobile only,
  so no Staging deploy.

## Schedule each channel separately (2026-11-14, merged as main 0c0df424)

The owner asked for a way to post one clip to each channel at its own time
from a single post request.

- Mobile: for a single clip with at least two channels, the review step's
  schedule card has a `ตั้งเวลาแยกตามช่องทาง` switch. Off keeps one shared time
  and one post. On gives each channel its own time (post now or a date and
  time, picked in a bottom sheet) and needs a plan that can schedule; the
  plan's schedule window applies per channel. Clip sets keep their per-clip
  schedules.
- Sending prepares and uploads the video and cover once, then creates one post
  per channel through the existing `POST /posts` with `clientRequestId`
  `<draft request id>:<CHANNEL>`, so a retry is an idempotent replay and cannot
  create a second post. Channels with the same time are still separate posts.
  Post credits are unchanged.
- The draft manifest keeps an optional `platformSchedulePlan` (per-channel
  times, accepted channels with their post ids, a started flag) without a
  version bump. A partial failure keeps the draft and the accepted channels;
  a retry, the earlier-submission check and "เริ่มรายการโพสต์ใหม่" act only on
  channels not yet accepted. The switch locks once sending has started or an
  upload receipt exists.
- API: no route, schema or environment change. `API.md` now states that one
  completed upload may back several posts of the same user, each with its own
  `clientRequestId`, and `postSharedUploadPosts.test.ts` adds a regression
  test for two posts sharing one upload.
- Covered by widget and unit tests run locally. Not built into an APK, not
  checked on a device, and not proven with real social accounts. Details are
  in [apps/mobile/README.md](../../apps/mobile/README.md).

## English translations of the legal drafts (2026-11-14, documentation only)

The full Terms of Service and Privacy Policy drafts existed only in Thai while
the launch plan covers Thailand and other ASEAN countries. The owner said to
start on this as the second step of making the product match the drafts.

- New: `docs/TERMS_OF_SERVICE.en.md` and `docs/PRIVACY_POLICY.en.md`, section
  for section translations of the Thai drafts (Terms Draft 0.4, Privacy Draft
  0.3), with the same `TODO` and `PLACEHOLDER` markers and the same
  provider-category wording (no outside provider is named).
- Both Thai drafts now say which language prevails: the Thai text, unless the
  law where the member lives says otherwise (Terms section 16, Privacy
  section 1). This is the drafter's default, flagged for legal review
  (`docs/LEGAL_REVIEW_QUESTIONS.md`, G2).
- The provider's name stays in Thai script with a `PLACEHOLDER` for its
  official spelling in Latin letters, and the transliterated address has a
  `TODO` to confirm its spelling. Neither was guessed.
- `AGENTS.md` now requires both languages to change together.
- How it was made and checked: two model workers translated one document
  each; the result was read against the Thai sentence by sentence and
  corrected in about twenty places, and a script compared sections, bullets,
  table rows, numbers, code spans and markers per section.
- Not done: no review by a lawyer or a professional translator, no Vietnamese
  or Filipino full text, nothing published at a public URL, and the in-app
  summaries were not changed (they do not mention language priority).

## Age confirmation after sign-in (2026-11-13, merged as main 19ff902f)

The Terms draft limits PostDee to adults (age of majority where the member
lives, and at least 18; 20 in Thailand), but the app never asked. The owner has
no lawyer yet and chose to make the product match the drafts first.

- Mobile: a one-time age confirmation screen after sign-in and before the
  first-run intro. It is a self-declaration with no date of birth, in the app's
  four interface languages, with links to the Terms and Privacy pages. Confirming lets the member
  through at once; "not old enough" explains, signs the member out and records
  nothing.
- API: `GET` and `POST /account/age-confirmation` keep `User.ageConfirmedAt`
  (migration `20261113120000_user_age_confirmation`, one nullable column). The
  server sets the time and the first confirmation wins. No other route is gated
  on it.
- The app remembers the confirmation per account on the device and sends it in
  the background, so a slow or older server never blocks the member.
- Legal drafts, the in-app summaries and the store data-safety draft now say
  that the confirmation time is recorded and that no date of birth is collected.
- Delivered to Staging on 2026-11-14 (deploy `dep-dbrmh7p5efls73dcnol0`, main
  `19ff902f`): the migration ran there and both routes answer 401 without
  sign-in. Merged at the owner's instruction before the Flutter Mobile CI job
  finished; the Backend API job and the full local mobile suite had passed.
  See `docs/STAGING.md`.
- Not done here: no APK and no device check, and the signed-in routes have
  not been called on Staging. A self-declaration is not age verification;
  whether it is enough stays an open question in
  `docs/LEGAL_REVIEW_QUESTIONS.md` (B2).

## Vietnamese and Filipino copy review (2026-11-14, merged as main 2a4c51b4)

Reviewed both languages across all six UI catalogs, active shared labels,
legal summaries, native permissions and API messages. Revised unclear
scheduling, credit, audience, draft and account wording, with old-notification
compatibility and customer text preserved. The
[work record](../superpowers/plans/2026-11-13-vi-tl-copy-polish.md) tracks scope,
verification and delivery. Full CI passed 6,350 Mobile and 4,304 API tests;
the API is Live on Staging, and profile x86_64 APK 12155 is prepared but not
installed. This does not certify native-speaker acceptance.

## Vietnamese and Filipino interface (2026-11-13, merged as main 0cf48616)

Added selectable Vietnamese and Filipino/Tagalog alongside Thai and English,
including persistence, the `fil` alias, active feature copy, private notifications
and public store-page chrome. Customer text, drafts, chosen AI output, schedules,
entitlements and retired-feature gates are preserved. Source and verification
receipts, delivery order and remaining acceptance limits are in the
[work record](../superpowers/plans/2026-11-13-vietnamese-filipino-ui.md).

## TikTok Direct Post server switch (2026-11-13, merged as main c04635f8)

`docs/GO_LIVE.md` and `API.md` already said that TikTok Direct Post may be
offered to the public only after the publishing provider's TikTok audit is
approved, but nothing in the code could keep it off: Mobile always showed the
choice and the API always accepted it. The owner approved a server switch.

- `TIKTOK_DIRECT_POST_ENABLED` (code default `false`; `render.yaml` pins
  `false`, `render.staging.yaml` pins `true`).
- While it is `false`: the publishing options lookup and `POST /posts` with
  Direct Post settings answer `403 TIKTOK_DIRECT_POST_DISABLED`; the publish
  worker fails an already queued Direct Post without calling the provider and
  never turns it into a draft; the TikTok entry of the connections list carries
  `directPostEnabled: false`, and Mobile hides the choice and moves a remembered
  Direct Post setting back to draft delivery with a notice.
- TikTok draft delivery, the legacy two-field `DIRECT_POST`/`SELF_ONLY` shape of
  older posts, and the other platforms are unchanged.
- Delivered afterwards, the same day: Staging APK 12153 on Pixel_8, then the
  API on Staging (deploy `dep-dbrhpbrm8hqs73d3dh50`, main `1640f6f9`) with
  `TIKTOK_DIRECT_POST_ENABLED=true` set on `postdee-api-staging` as the owner
  approved. With the switch on, the Direct Post choice and its account options
  were then seen on Pixel_8 after the owner connected a TikTok account. Not
  proven yet: a real Direct Post, and the hidden choice on a device while the
  switch is off. See `docs/STAGING.md`.

## UI polish round four: Calendar refresh row and Store link tab arrow — Staging APK 12152 (2026-11-13)

Two items the 2026-11-08 design round had kept on purpose, and the record
below listed as left for later, were changed with the owner's approval in
[PR #113](https://github.com/NOI56/PostDeeMobile/pull/113) (main `04465a1e`).
Mobile-only; no API, schema, billing rule or publishing rule changed.

- **Calendar:** the "อัปเดตล่าสุด HH:MM · รีเฟรช" row under the day's posts is
  gone. Pull-down still refreshes, and a refresh icon button beside the
  week / month / today controls keeps a way to refresh that does not need a
  drag gesture, with a screen-reader-only live region for progress. The age of
  the data is named only in the notice shown when a refresh failed and older
  posts are still on screen ("กำลังแสดงข้อมูลเดิมจาก 15:45").
- **Store link tab:** its first page is a tab root like Home, Calendar and
  Account: the shared `PostDeeScreenHeader` and no back arrow (the arrow used
  to jump to Home). Sub-pages and the pushed route keep their arrow. Edits
  were already saved on every change and survive a tab switch, so no save path
  was lost.

Checks: `flutter analyze` clean and `flutter test` 6,223 passed, 17 skipped on
the delivered head; Backend API and Flutter Mobile CI green on PR #113 after
main was brought into the branch twice (PR #110 and PR #111 landed in
between). Checked on Pixel_8 with Staging APK 12151 (the pull request's head
before main moved) and 12152 (exact main `04465a1e`), with the login and all
44 drafts kept; see `docs/STAGING.md` for hashes, what was and was not
exercised, and the emulator overload during the second install. The
`postdee-ui-design` skill carries both rules. Still left for later: thumbnails
in the All posts list (needs a server-side cover), the raw file name on the
video preview, the multi-size top-up tab's buttons, and the support address,
which waits for the product domain (the owner has no budget for it yet).

## UI polish in three rounds — Staging APK 12150 (2026-11-13)

The owner asked for a UI/UX review so the app looks more professional and
consistent, then for the findings to be fixed in rounds. A device walk of APK
12147 produced twelve ranked findings; the fixes are Mobile-only and landed as
[PR #102](https://github.com/NOI56/PostDeeMobile/pull/102) (round one) and
[PR #109](https://github.com/NOI56/PostDeeMobile/pull/109) (rounds two and
three, which contains every commit of
[PR #107](https://github.com/NOI56/PostDeeMobile/pull/107)). No API, schema,
billing rule or publishing rule changed.

- **Round one:** the channels step names a draft's unconnected channels and
  offers "Remove from this post"; Account's plan card leads with the spendable
  post credits; Home sits on the shared page background; one `PostStatusPill`
  on Home, All posts and Post details; Post details shows a real still frame;
  the AI balance reads "เครดิต AI".
- **Round two:** one bottom sheet look (`showPostDeeSheet`,
  `PostDeeSheetHeader`) and one date format (`postDeeDate`, `postDeeTime`,
  `postDeeDateTime`: "12 พ.ย. 2026 · 17:44"); a tidier drafts sheet whose
  storage disclosure sits behind "ฉบับร่างเก็บอย่างไร"; "เปิดใน <platform>" and
  a copy button instead of a raw post URL; Calendar on the shared status pill;
  support chat times in the phone's time zone.
- **Round three:** the channels-step warning turns into the error in place
  instead of adding a second box; opening a draft shows quiet lines, not a red
  and a green box; Home names a clip set from its record like the drafts sheet
  (it ignored the shared caption before); preview frames are taken one second
  in; Help and Security are grouped app pages with a direct "chat with the
  team" button; the plans screen has one filled subscribe button and never
  marks the member's own plan as recommended.

Checks: `flutter analyze` clean and `flutter test` 6,167 passed, 17 skipped on
the delivered head; Backend API and Flutter Mobile CI green on PR #109. All
three rounds were checked on Pixel_8 (Staging APK 12148, 12149, then 12150),
with the login and all 44 drafts kept; see `docs/STAGING.md` for hashes and
what was and was not exercised. The `postdee-ui-design` skill carries the new
rules. Left for later by decision or cost: thumbnails in the All posts list
(needs a server-side cover), the raw file name on the video preview, the
multi-size top-up tab's buttons, Calendar's refresh row, the store-link tab's
back arrow, and the support address, which waits for the product domain.

## Mobile integration delivered — Staging APK 12141 (2026-11-12)

The owner approved combining clip-splitting performance/progress, small UI
improvements, clearer sign-in/post-credit errors, notification permission after
post acceptance and an explicit post-again flow. These changes build on the
shared normal/split composer below. Original dirty worktrees are preserved;
existing captions, independent schedules, owner guards and receipts remain.
All five groups are implemented in [PR #84](https://github.com/NOI56/PostDeeMobile/pull/84),
with exact-source Mobile/API CI green. Staging APK 12141 is installed on Pixel_8;
the original login, 12 drafts and temporarily offloaded media are retained.
Native checks confirm Home's single post-credit total and draft naming,
Calendar's outlined create action, failed-post → new composer → choose a local
clip → retained caption → cancel, and splitting a 4K fixture into verified
1080×1920 parts with visible progress. Clip/Caption navigation and Facebook's
per-part category editors remain in the shared wizard. After removing only the
QA drafts, the original 12 drafts and balances remain. PR #84 is merged and
pushed to main at `41dbea29ee2b59fa24ce4effd6408d8937198122`, including
PR #82's original ancestry. Runtime code matches the tested CI and installed APK. Exact
evidence, the emulator's low-space cache limitation and the unverified native
publishing/notification flows are recorded in the delivery record.
See the [scope and verification record](../superpowers/plans/2026-11-12-pending-mobile-integration.md)
and [delivery evidence](../STAGING.md). This is a Mobile integration; it does
not authorize a Production release or change AI pricing.

## Unified caption wizard (2026-11-12)

Normal and split clips use the same caption, channel and review steps. Caption
generation is at the top, AI settings open from a gear, and one switch enables
per-channel text. Separate captions use channel categories for both normal and
split clips: choose a channel, then edit its individual parts or single clip. Shared
text remains the default; existing part overrides and blanks are kept. Each
part retains its own schedule in Review. Split sets can return to Clip without
leaving the wizard or recreating prepared media. Both paths share category order,
schedule controls, review summaries and the bottom action bar. The shared-caption
counter list is removed; caption-length errors still block invalid submissions.
Standard AI captions cost **1 credit per generation**;
Smart costs **2**, for any selection of 1–4 channels. The API must be delivered
before Mobile; no schema migration is needed. See the
[implementation and verification plan](../superpowers/plans/2026-11-11-unified-caption-wizard.md).
The November 11 category delivery is PR #81 / APK 12139. The shared-layout
follow-up is PR #83 / APK 12140, installed on Pixel_8 with the existing sign-in,
12 drafts and all temporarily offloaded media retained. Native checks confirm
returning between Clip and Caption in the same uploader and Facebook's three
parts inside its category. Review scheduling is covered by widget tests; this
account has no connected channels for native review. Exact source, APK hashes
and delivery evidence are recorded in [docs/STAGING.md](../STAGING.md).

PostDee is a mobile app (Flutter + Express/Prisma API) for online sellers,
creators, and affiliate marketers. Upload one vertical video, then post or
schedule it to TikTok, YouTube Shorts, Instagram Reels, and Facebook Page Reels
from one place. It also offers AI captions, local clip splitting with per-part
schedules in the create-post wizard, a public store-link page, and support chat.

**Many countries, not only Thailand.** Thailand is the starting market. The app
supports Thai and English, remembers the chosen language, and otherwise follows
a supported phone language before falling back to English. New work must avoid
Thailand-only assumptions such as fixed THB prices, `+66`-only phone numbers,
Bangkok time, or Thai-only text. See "Multi-Country Direction" in
[AGENTS.md](../../AGENTS.md) and "Global Readiness Plan" in [ROADMAP.md](../../ROADMAP.md).

Dated sections below are a history log. The "Current status snapshot" in
[ROADMAP.md](../../ROADMAP.md) reconciles them; [docs/STAGING.md](../STAGING.md)
records exact hosted deployments and device evidence. Source integration does
not itself update an installed app. Retired features are listed in
[AGENTS.md](../../AGENTS.md).

Latest hosted Staging API delivery (2026-11-11): source `4fd447c8` is on main
and hosted Staging. The November 12 Mobile integration uses the same API code;
it needs no further API deploy or migration. Staging APK 12141 supersedes the
earlier Mobile builds recorded below; see [delivery evidence and limits](../STAGING.md).
Production remains suspended.

## Part captions without a switch (2026-11-10, later)

The owner found the "Separate caption for each part" switch unnecessary, so it
is removed. The Main caption / Full clip / Part N choices are always shown and
start on Main caption. Choosing a part shows the main caption ready to edit;
typing gives that part its own caption, marked with a pencil on its chip, and
"Use main caption" puts it back. Untouched parts keep following the main
caption, including later changes. This supersedes the switch below. No API or
schema change.

## Per-part caption switch for split clips (2026-11-10)

The split-set Caption step no longer shows the source file card (name, size
and Watch button); clips are still previewed during review. A single switch,
"Separate caption for each part", replaces it. Off (the default) shows only the
main caption and its AI helper, used for every part. Turning it on copies the
current main caption into every editable part and opens Main caption / Full
clip / Part N choices, so each part is ready to edit. Turning it off after a
part was edited asks first, then returns every editable part to the main
caption. Reopening a set with saved per-part captions keeps the switch on and
starts on Main caption. Per-platform overrides inside a part are unchanged.
The "All" choice is now labeled "Main caption". No API, schema or entitlement
change.

## Caption scopes in the existing uploader (2026-11-06, Staging APK 12118)

The current local follow-up returns prepared and reopened sets to the existing
parent `UploaderScreen`, on its real second step, Caption. It adds All, Full clip
and numbered-part choices to that page. Full is a prepared delivery member,
identified against the measured original; the retained source backup is never
a selectable delivery. Each choice shows only its actual planned destinations.
The immutable split plan remains authoritative for channels and source ranges.

Shared text, per-clip overrides and per-platform overrides remain separate;
an explicitly blank override stays blank. The whole AI section starts collapsed
and opens only on request, retaining the existing manual-generation and credit
rules. The later group review still handles individual posting times, consent,
recovery and final confirmation through the existing per-member pipeline.
No API, schema, entitlement, provider or environment change is introduced.

Final runtime `37b182ef` also corrects the footer's destination count to use the
real prepared-set targets. It passes a fresh full Mobile suite (5,607 passed /
13 opt-in skips, zero failures, 12m23s) and full analysis. Matching guarded
Staging APK 12118 is installed with UID/storage retained and all 171 current
private files byte-identical before/after update, including the original 57
JSON manifests and 48 media files. Native split/save/reopen proof for the prior
`e7fa4a57` / APK 12117 remains separate historical evidence. The fresh native
acceptance boundary for 12118 is tracked in the
[current work record](../superpowers/plans/2026-11-04-clip-splitting.md).
The source remains local; no new main merge, push or hosted deployment occurred.
No AI generation, store purchase or social publishing is claimed for this UI
delivery. APK 12116 evidence below belongs to the preceding group-owned route.

## Prior main-style group caption route (2026-11-05, Staging APK 12116)

After a split set is prepared or reopened, the candidate uses familiar
create-post caption chrome around the existing shared-caption editor. A compact
summary opens a read-only source-range sheet; an explicit per-clip manager and
the later review steps retain caption/AI, cover, channel and inheritance controls.
The editor stays alive through the sheet and Next/Back. Per-clip posting times
still precede final confirmation, using the same persisted group and pipeline.
The normal uploader's Clip → Caption → Channels → Review order is unchanged.
No API, schema, entitlement, environment or migration change is required.
Mobile checks and emulator acceptance pass on Staging APK 12116. The source
remains local, without a new main merge, push or hosted deployment; see the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## App-language pushes and caption fallback (2026-11-05, local candidate)

Push notifications use each device's Thai/English app language, including after
a signed-in language switch. Known publish/support-reply templates in the
in-app list follow the current language too. Automatic AI captions use the app
language only after speech, main on-screen text and seller guidance provide no
language; a chosen output language remains authoritative. Old clients retain
Thai pushes and the exact Thai caption fallback.

This adds nullable `DeviceToken.language` with no backfill. Roll out migration
and API before Mobile. No environment, feature flag or dependency changes;
keyword captions remain unchanged because Mobile no longer calls that endpoint.
The candidate is local only for Claude Code review. See the
[work record](../superpowers/plans/2026-11-05-multi-country-push-caption-language.md)
for tests, migration evidence and remaining acceptance limits.

## Choose each split part's source range (2026-11-05, Staging APK 12112)

Each split part offers an explicit start/end time editor and preview, including
parts whose automatic length already equals a channel's limit. Editing one part
keeps the other parts in place; omitted source ranges are clearly disclosed.
The shared-parts mode applies the chosen ranges to all selected channels.
Ranges must stay inside the original video, in order, without overlap, and meet
the existing channel duration limits. Full-video destinations stay unchanged.
Automatic ranges can be restored before preparing the set. This remains local
preparation: no AI request, upload, post or quota charge. See the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md) for verification.
Source `46a5fccb` passed analysis and all 5,539 Mobile tests (10 optional skips).
Guarded emulator APK 12112 preserved all 71 existing draft/media files during
update. Native editing, invalid-overlap rejection, preview and actual cuts at
0:20–1:30 / 1:45–3:00 passed; the resulting files measured exactly 70 / 75 seconds
and opened the shared-caption page. No live AI or publishing was performed.

## Clip member editor rendering fix (2026-11-05, Staging APK 12111)

Opening an individual clip's Caption / AI or channel editor now supplies its
own Material/Scaffold screen shell. APK 12110 omitted that shell on the pushed
route, causing missing-Material errors and debug text styling. The embedded
shared-caption editor keeps its existing parent Scaffold. No AI request or
credit charge occurs merely from opening an editor. Regression and native
verification are recorded in the [work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## Posting clarity follow-up (2026-11-05, Staging APK 12110 checked)

Keep the approved split → shared caption → individual schedules → confirmation
flow. This Mobile-only follow-up makes AI cost/results, local versus platform
drafts, episode names, scheduling access and accepted-versus-published outcomes
clearer. Review shortcuts use the existing prerequisite checks. Group draft
previews read current journal captions without rewriting retained originals.
Successful AI choices can be reopened in the same valid editing context without
another provider request; dismissing a preview does not refund generation usage.
No API, schema, entitlement or publishing-policy change. Verification is recorded
in the [clip flow work record](../superpowers/plans/2026-11-04-clip-splitting.md).
Source `3e52737a` passed analysis and all 5,518 Mobile tests (10 optional skips).
The guarded emulator update preserved all 60 draft files; native caption/AI
navigation, episode labels, Back recovery and review prerequisites were checked.
The installed artifact is x86_64-only because the emulator rejected the larger
universal APK for insufficient storage. Live AI and publishing were not run.

## Searchable caption languages (2026-11-04, local candidate)

AI caption output choices expand to all 109 text-language entries in Google's
published general-use language list, plus Automatic. A searchable picker finds
Thai/English names, native names, language codes and supported aliases. The
output choice remains independent of the app's Thai/English interface and the
clip's spoken language; saved drafts and existing 17-code requests stay compatible.

A shared catalog generates both API and Mobile data. This supplies selectable
output preferences; it does not certify audio recognition or actual caption
accuracy for every language on the configured model. API must precede Mobile;
no database migration or model/provider change. See the
[work record](../superpowers/plans/2026-11-04-expanded-caption-languages.md).

## Shared caption first for split clips (2026-11-05, Staging APK 12109 checked)

The owner selected the inline card on the clip-selection step. An overlong clip
can open a Thai/English plan, preview its source intervals and adjust a valid
first boundary. The default splits only affected channels; an alternative uses
the same parts for every selected channel. Equal intervals share one draft,
and the plan shows the existing per-channel post-unit cost before confirmation.

Preparation saves the original first, then opens the shared caption expanded
with the existing AI panel directly inline. AI runs only on an explicit click
and reads the retained full original video; its backup draft is never rewritten.
Compact member rows provide individual caption/AI, cover and channel actions.
Shared edits preserve overrides and accepted/unknown submissions; restoring a
member to the shared caption requires confirmation. Guidance and output language
are saved in optional local group context. Choose each clip's date and time
independently; there is no automatic
interval. A final summary requires explicit confirmation before sending the
remaining clips through the existing single-post pipeline. Save or reopen the
entire set as one Drafts row. The original remains stored, and every member
retains its own submission identity and accepted-post checkpoint.

Local preparation and saves consume no post units or AI credits. Actual post
creation retains fresh readiness, consent and per-channel quota checks. No API,
schema, entitlement or environment change is required; AI editing remains retired.
Source `54b222638` builds on `cffe7191` and verified `main` `8a340638`. Final
analysis, the complete Mobile suite and guarded Staging APK 12109 build/install
passed. Fresh native splitting opened the shared-caption/AI page directly;
override preservation, language-only Back saving and restart/reopen passed. The
source backup and all 22 older JSON files stayed unchanged. No live AI or
publishing occurred. Full evidence is in the work record. APK 12108 proves the
earlier grouped-review version, while APK
12104/12105 prove older splitting behavior; none verifies this new inline AI
flow. Live AI, paid native scheduling, real publishing, iOS and physical phones
remain unverified. Existing AI quota/style/undo/fallback and auth/race guards
remain in use. No provider, credit rule, merge, push or hosted deployment change
is included. See the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## AI caption output language (2026-11-04, local candidate)

The create-post AI caption panel offers Automatic plus seventeen explicit
output languages. Automatic retains the existing choice from the clip;
an explicit choice can differ from its spoken language and applies to shared
and per-channel captions, including hashtags and search metadata. The choice
is kept with the local draft and is independent of the app's Thai/English UI.

The configured caption model is `gemini-2.5-flash-lite`. Google documents audio
input and text output, but does not provide a fixed supported spoken-language
count for this `generateContent` audio-understanding pipeline. The picker is
an output preference, not a guarantee of language accuracy. No live multilingual
provider acceptance or rollout is included. API must precede Mobile; no database
migration. See the [work record](../superpowers/plans/2026-11-04-caption-output-language.md).

## Clip duration guide (2026-11-04, local candidate)

The clip-selection step shows the current PostDee duration rules before a clip
is chosen and checks its measured duration after selection. Facebook Page Reels
uses 3–90 seconds, Instagram Reels 3–900 seconds, and YouTube Shorts up to 180
seconds (square or vertical). TikTok distinguishes the 600-second inbox-draft
transfer ceiling from Direct Post's account-specific maximum, capped at 600.
Unknown Direct limits stay pending and can be retried. Mobile guidance and
preflight share one duration policy. No merge, deployment, or device update is
included; see [Mobile details](../../apps/mobile/README.md#clip-duration-guide-2026-11-04-local-candidate).

## Package Test Store activation (2026-11-04, Staging)

The owner authorized Business and the three replacement top-ups in RevenueCat
Test Store, plus four Staging environment overrides. The initial 02:37 Thai-time
activation used API source `2893dabd`; code defaults and Production remain
unchanged. Test products cost USD 0.99 each, separately from the unchanged THB
reference prices.
Native APK 12101 passed Business cancellation/retry, all three top-up purchases
and a repeat Small purchase; API-confirmed credits reached 360 post units / 200
AI credits. Reopening on APK 12103 against Staging API `927a3020` read back
550/300 after a distinct additional Large purchase. Business renewal succeeded
after a sandbox webhook delay; Basic at the later check followed the final
expiry, with credits retained. Refunds, interrupted recovery, quota enforcement,
real-store billing and Production remain unverified. See the
[delivery record](../STAGING.md#package-test-store-activation-2026-11-04).
Older dated sections retain their original scope.

## Edit scheduled captions (2026-11-03, local candidate)

Post details allow manual caption and YouTube-title edits for queued scheduled
posts until 60 seconds before publication. Shared and per-channel captions use
the existing validation, preserve other publishing settings and consume no
additional post units or AI credits. Both queue modes publish the latest saved
caption after claiming the post. Automatic YouTube titles follow the edited
effective YouTube caption; distinct custom titles stay unchanged.
Thai/English editing includes unsaved-change,
conflict and account-change protection. API rollout must precede Mobile; no
migration or live rollout is included. See the
[work record](../superpowers/plans/2026-11-03-edit-scheduled-caption.md).

## Premium storefront category (2026-11-03, local candidate)

The store-link picker shows Simple, 3D, Cartoon and **พรีเมียม (Premium)**,
twenty designs each. Premium is a new catalog category, `premium`,
with twenty original drawn pictures (gold leaf, marble, Thai gold pattern, Art
Deco, cut emerald, pearls, velvet and more) on five premium layouts with gilded,
plated, stitched and cut-corner links. The classic `luxury-*` designs stay in
the catalog unchanged for saved pages but are no longer listed.

Catalog version 5 appends the twenty designs with `"since": 5`; apps that send
catalog 4 or older keep receiving their fallback. Membership rules are
unchanged. **Delivery order: API before Mobile.** No schema, migration or
environment change. See the [premium plan](../superpowers/plans/2026-11-03-premium-storefront-templates.md).

## Store-link theme membership (2026-11-03, local candidate)

The Simple (`minimal` / เรียบง่าย) category stays free. Every other theme
category requires an active purchased Starter, Pro or Business membership;
credit top-ups and admin-trial-only access do not qualify. Mobile uses the
server's theme entitlement, and API selection/publishing enforces the same rule.
(Changed 2026-11-12: an active admin trial now qualifies as well; credit top-ups
still do not. See `API.md`, "Store-link theme access".)

Expired or unavailable membership displays a temporary Simple appearance on
the public page and editor preview, preserving the saved theme and all user
content. Content edits can retain that saved style; new premium style changes
require membership. Restoring membership makes the retained style available
again unless the owner explicitly changes it. No schema migration or live
rollout is included. See the [work record](../superpowers/plans/2026-11-03-profile-theme-membership.md).

## Combined Staging delivery (2026-11-03, Staging Live)

Posting-readiness UX (PR #50) and Business (PR #56) are merged and pushed to
`main`. Staging is Live at `bd096ea3` with all 30 migrations, retaining the
package/top-up, 3D and Cartoon work from `6c7ff068`. API/Mobile CI and local
suites passed; APK 12096 was installed in place on Pixel_8 with its package UID
and storage unchanged. Native startup reached the Staging store editor, but
the emulator's slow startup remains unresolved. Sales defaults stay off and no
environment values were changed; actual Dashboard values were not readable.
Store setup, native billing and real publishing acceptance remain pending.
Production is unchanged. See [delivery evidence](../STAGING.md#ux-การโพสต์และแพ็กเกจ-business--3-พฤศจิกายน-2026).
Older dated sections below record their original preparation scope.

## Cartoon storefront category (2026-11-02, second set 2026-11-03, local candidate)

A third store-link category, **การ์ตูน / Cartoon**, adds twenty original drawn
designs: doodle shop, comic panels, a little hang-tag mascot, sticker sheet,
chalkboard, street shopfront, chat bubbles, signposts, crayon sky, a cartoon
rocket, puppet stage, corkboard, treasure map, party bunting, jigsaw, pixel
landscape, rainy day, hot-air balloons, under the sea and tiny town. Every drawing was made as code in this repository with no existing
characters, brands or fonts; the seller's real name, logo, description and
links stay native, and a custom cover replaces the drawing. Older installed apps
keep working. Deliver PR #51, then the API, then Mobile. See the
[cartoon plan](../superpowers/plans/2026-11-02-cartoon-storefront-templates.md).

## Additional monthly main plan (2026-11-02, local candidate)

Prepare a fourth main subscription with 400 post units and 220 AI caption
credits per UTC calendar month, plus capacity for 50 links on the account's
Link-in-Bio page. The requested reference price is THB 399/month; checkout uses
the verified store quote. **Business** / `BUSINESS` is provisional branding.
Other capabilities inherit Pro, including 30-day scheduling and visual captions.
Basic, Starter, Pro and all approved top-up products retain their existing rules.

This integration candidate keeps `BILLING_BUSINESS_ENABLED=false` by default.
Real Business checkout uses RevenueCat, including its Play/App Store integration;
the legacy direct Store bypass is unavailable for this new plan.
The additive enum migration and API must precede compatible Mobile and any
separately approved store setup/activation. Existing clients cannot fully use
the new plan's limits; keep it unavailable until compatible builds are ready.
The earlier `5fa8965` Staging proposal excluded this plan. The owner has now
authorized its inclusion in the combined merge, push and Staging delivery;
deployment and native billing acceptance remain unverified.
See the [implementation and rollout record](../superpowers/plans/2026-11-02-business-monthly-plan.md).

## Package categories and replacement top-ups (2026-11-02, consolidated draft)

Separate Thai/English Main plans and Add-ons categories while retaining Basic,
Starter and Pro. Add-ons keep owned credits and pending recovery visible even
when sales are disabled; loading and error states remain retryable.

Prepare three one-time credit packs: Small 40 post units / 25 caption credits
(THB 49 reference), Medium 90 / 50 (THB 99), and Large 190 / 100 (THB 199).
The payable amount always comes from the selected store product. Historical
`postdee_post100_caption50` purchases retain 100 / 50; purchased balances,
pending receipts, eligibility and non-expiry rules are preserved.

This consolidated draft combines the package scope of PR #52/#53 and only the
paywall safeguards from PR #50; unrelated PR #50 work is excluded. The existing
PR branches remain unchanged. New-tier sales stay disabled by default. No store
products, hosted migration or deployment have been performed. Apply the additive
grant-snapshot migration and compatible API to every instance before Mobile and
before enabling different-sized SKUs. See the [consolidation record](../superpowers/plans/2026-11-02-packages-consolidated.md).

## Second 3D storefront set (2026-11-02, local candidate)

The **3D** category grows from ten to twenty designs: night chrome, low-poly
dawn, zen garden, wooden toy blocks, parcel stack, glazed tiles, pop shapes,
neon night, raw concrete and terrazzo steps, on five new page layouts. Every
design uses the seller's real name, logo, description and links; artwork is
decoration only and a custom cover replaces it. Older installed apps keep
working and never see IDs they do not know. Deliver the API before Mobile. See
the [second-set plan](../superpowers/plans/2026-11-02-3d-storefront-second-set.md).

## Caption quality and recovery (2026-11-01, main / Staging API delivered)

AI captions read clip evidence before writing, preserve the original meaning,
and return an uncharged fallback when evidence is insufficient. Generation has
a bounded lifetime and validates platform text before charging success. Mobile
adds shared-caption choices and undo, preserves manual text on fallback, and
prepares a small visual proxy for large clips without extractable audio.
Per-channel credits and package rights stay unchanged. No migration or new
environment variable; deploy API before Mobile. See the [change and verification
record](../superpowers/plans/2026-11-01-caption-quality-reliability.md).
Staging API runs `604ecad7`; the Staging APK is installed on the test emulator.
English live quality still awaits the same test key's daily quota reset, and
silent visual clips/native proxy/R2 end-to-end checks remain pending. CI and
deployment health do not establish caption accuracy for every clip. Production
is unchanged; see the [delivery record](../STAGING.md).

## Preserved-work integration (2026-11-01, main / Staging API delivered)

Integrate Thai store-link readability, publishing error contrast in both themes,
sanitized push failure categories with a separately timed permission prompt,
and conditional app-first social authorization. Preserve all ten 3D themes,
package rights, drafts and owner-bound connection completion. Supported native
links retain the trusted browser fallback. No new migration, dependency or
environment setting is required. See the
[integration record](../superpowers/plans/2026-11-01-pending-work-integration.md)
for validation and actual delivery state. Staging API runs `449b4657`; Mobile
source is on main, but the APK is not installed and native acceptance is pending.

PostDee is a cross-platform mobile app and backend for e-commerce sellers,
affiliate marketers, and creators in many countries; Thailand is the starting
market. The selectable interface is complete in Thai and English since PR #43.
`PostDeeLocalizations` also lists vi, zh, id, ms, tl and ja, but those have only
a few app-wide labels and cannot be selected yet. The Flutter app supports
light and dark palettes (light is the current default), backed by Express,
Prisma, and provider adapters that remain mock-safe until explicitly enabled.

> **Retired features (2026-11-01):** AI video editing / auto editing, Groq, AI
> Clip Review, social post analytics (including all secondary entry points),
> and the Home monthly views/likes cards are out of the active product.
> Sections below that still describe them (including the AI editing notes under Mobile and Backend) are
> history. The canonical list is in `AGENTS.md` under "Retired Features".

## 3D storefront templates (2026-11-01, local candidate)

The website decorator adds a separate **3D** category with ten designs: four
clay, three paper-layer and three frosted-glass treatments. The visible picker
contains Minimal (20) and 3D (10); all 100 previous catalog entries remain intact.
Store names, links, logos, covers and custom colors remain editable content.

Package rights are unchanged: Basic allows two active links, Starter seven and
Pro twenty. Any visitor can open an already published `/p/:slug` link without
signing in or installing PostDee; managing that page still requires its owner.
The API must be delivered before Mobile so older installed apps receive a safe
legacy appearance fallback. Ambiguous edited or stale legacy fallback writes
return `409 LINK_IN_BIO_APPEARANCE_CONFLICT` rather than replacing the saved
3D design; reload the page data or update the app before trying again.
No Prisma migration is needed. This candidate has
not been merged, pushed or deployed; final verification is recorded in the
[3D implementation plan](../superpowers/plans/2026-11-01-3d-storefront-templates.md).

## System failure messages and owner alerts (2026-11-01)

The Mobile candidate reports failed push registration on an explicit bell tap,
keeps background startup non-blocking, and uses safe Thai/English recovery
messages for channel requests and a failed publish after returning to the draft.
The API candidate reports non-dead-token FCM failures to Sentry using a fixed
operation label and no recipient or message data; an allowlisted `push_error`
tag names the Firebase cause. A slow answer to the first-time permission prompt
no longer shows the bell failure message. Custom Sentry owner alerts
and a Staging readiness monitor are configured; the native test notification
reached the owner's inbox. Staging's existing service account also needs FCM
send permission; setting `PUSH_SENDER=firebase` alone does not establish it.
This does not claim a real outage/recovery drill. See the
[verification record](../superpowers/plans/2026-10-22-sentry-monitoring.md#system-failure-recovery-follow-up--2026-11-01).

## Social post analytics retirement (2026-11-01, local candidate)

The app no longer offers social post statistics from post details or publish
results, and onboarding and Pro package copy no longer promise analytics.
Authenticated `GET /analytics/summary` returns `410 ANALYTICS_RETIRED` for every
plan; `subscription.canUseAnalytics` remains present and always `false` for
older clients. Firebase app telemetry, error monitoring, publishing, schedules,
delivery status and saved drafts keep their existing behavior.

Historical analytics stores and `PlatformPublish` metrics remain for account
deletion and publishing compatibility. This change deletes no historical data
and needs no schema migration or environment change. Roll out the Mobile
removal before or together with API retirement; older Mobile versions that
still expose the button receive the explicit retired response after the API
upgrade. This record does not claim a hosted deployment or app-store release.

## Dot, the AI support helper (2026-10-28, local candidate)

Dot answers most support chat questions, from open service notices, errors
Sentry saw in the last 30 minutes (by area, never error text), plan facts and
the member's recent post results. When a person is needed (money, an account
problem it cannot explain, or the member taps "ขอคุยกับทีมงาน") it flags the
chat for the team and keeps helping. Set `SENTRY_SIGNALS_TOKEN` (Sentry auth
token with `event:read`) so Dot and the admin status tab can see Sentry.
It is off until the server sets `SUPPORT_BOT_PROVIDER=openai` and an owner
turns it on in **แชทช่วยเหลือ** in the admin console. Update the privacy
policy first: chat text is sent to OpenAI (never email, phone or name).
Deploying needs migration `20261028030000_support_bot`.

## Support chat (2026-10-28, local candidate)

Members tap **บัญชี › แชทกับทีมงาน** to message the PostDee team; known
service notices show at the top of the chat. Owners and viewers answer in
the admin console's **แชทช่วยเหลือ** tab, where conversations are listed newest
first and filtered by "รอทีมงานตอบ / รอลูกค้า / ปิดเรื่องแล้ว". A reply sends a
push to the member (when `PUSH_SENDER=firebase`). Never ask members for
passwords, OTP codes or card details in chat. Deploying needs migration
`20261028020000_support_chat`; the chat entry needs a new Mobile build. Phase 2
of the support chat plan in `ROADMAP.md`.

The 2026-10-29 admin alert candidate adds a **รอทีมงานตอบ** count beside
**แชทช่วยเหลือ**, refreshed every 30 seconds while the admin tab is visible.
It counts conversations in `WAITING_TEAM`, independently of the inbox filter;
opening a chat does not clear it. When a chat starts waiting for the team (not
on every follow-up message), a generic push also goes to configured owners and
viewers through the existing Firebase sender, including when the admin web
page is closed. An administrator must
have signed into Mobile with the same Firebase identity and registered an
opted-in device; `PUSH_SENDER=firebase` and working messaging credentials are
required. Push delivery is best effort, and tapping it opens Mobile rather
than the admin console. No new environment key, migration or Mobile build is
needed for these alerts. See the [admin guide](../ADMIN_CONSOLE.md) for
setup and acceptance checks; live delivery is not implied by local tests.

## Service status notices (2026-10-28, local candidate)

When the app has a problem, an owner opens the admin console's "สถานะระบบ"
tab, writes a short notice (title, message, affected channels, stage) and
reviews a preview before publishing. Open notices appear as an amber banner at
the top of Mobile Home and disappear once closed. Viewers can read the tab but
not post. Notices go to every customer, so never put member names, emails or
other personal data in them. Deploying needs migration
`20261028010000_service_incidents`; the Home banner needs a new Mobile build.
This is phase 1 of the support chat plan in `ROADMAP.md`.

## Compact post quota on the clip step (2026-10-25, follow-up candidate)

The uploader's clip-selection step shows a small post-quota strip immediately
on entry, including before a clip is selected. It uses the existing
authenticated `GET /billing/subscription`
snapshot: effective plan, monthly remaining/limit in `เครดิต`, used post units
and a thin remaining bar. Paid members see a short purchased-credit line when
their post bank is nonempty. Basic users who still need phone verification see
that explanation rather than mistaking the gated balance for used-up quota.

Load on composer entry even with an empty clip, then refresh for handed-in
clips, selection/reselection, app
resume, auth-session changes, successful in-composer subscription resync and
post acceptance/failure or recovery while the composer remains open. Billing or
phone-verification changes are reread on the next such refresh. Owner/session/
request/clip guards reject late results;
loading, missing data or errors show loading/retry without inventing zero.
Selecting a clip does not spend quota, publish, generate AI or open checkout.
Existing post-unit rules, paid add-on access, phone gates and caption-credit
work remain unchanged. No new endpoint, schema, migration or provider change
is required. An updated Mobile build is required to see this UI; deploying the
Render API does not update an installed app. This is not deployment evidence; see the
[post-quota strip plan](../superpowers/plans/2026-10-25-post-quota-strip.md).

## AI caption credits per channel (2026-10-25, implementation candidate)

Advanced AI caption generation costs **one credit per selected channel**:
one, two, three or four selected channels cost 1, 2, 3 or 4 credits. The button
shows `สร้างแคปชั่น · N เครดิต` without adding another cost row. Shared-caption
generation and the legacy keyword endpoint still cost one credit. Starter/Pro
monthly allowances (50/120), plan and add-on prices, and credit expiry rules
remain unchanged.

The API derives the cost from the validated channel selection and reserves the
whole amount atomically, using monthly credits before the retained add-on bank.
Insufficient total credits produce no partial debit or provider call. One
provider operation still produces the selected set. A fallback or failed set
releases the entire reservation; dismissing a successfully generated preview
does not refund it. Responses report requested and actually charged credits.

New Mobile sends `expectedCredits` with the displayed cost. Multiple-channel
requests without a matching confirmation return `409
AI_CAPTION_COST_CONFIRMATION_REQUIRED` before any charge, so older apps cannot
silently spend more than their displayed one-credit price. Coordinate the API
and Mobile rollout: older multi-channel clients need an update, while new
Mobile against the older API can quote more than that API charges. No schema,
migration, provider or flag change is required. This is not deployment evidence;
see the [credit-per-channel plan](../superpowers/plans/2026-10-25-caption-credit-per-channel.md).

## Compact AI caption quota strip (2026-10-25, visibility follow-up candidate)

The composer adds a small quota strip directly above its existing AI generation
action in both shared and advanced caption modes, for every validated plan:
actual plan badge, monthly remainder/limit, used credits and a thin remaining
bar. Basic shows its actual zero monthly allowance and retained historical
usage, with a short Starter/Pro eligibility hint; viewing the balance does not
unlock AI. A paid user's nonempty purchased bank adds only a small
`+ เครดิตเติม N เครดิต` line. Basic's retained bank is not presented as
spendable. Monthly exhaustion does not block generation while paid add-on credits
cover the selected cost; known total availability below that cost disables the
AI action. Manual caption editing and posting keep their existing rules.

`GET /captions/quota` loads the authenticated quota on composer entry and app
resume. Generation responses update it even if the user changes text or cancels
the advanced-caption preview. Failures and pending refund refreshes reread it;
loading/errors never become a fabricated zero and offer retry when unavailable.
The pushed four-step wizard, account guards, per-platform captions, nonexpiring
credits and existing generation/refund behavior are preserved.

Deploy the additive API before the Mobile build. Older APIs returning `404`
show quota unavailable/retry. There are no package-rule, flag, schema or
migration changes. This visibility follow-up needs an updated Mobile build and
installation; an API deployment does not update the installed screen. The
reference image's `38/50` is an example, not a fixed balance. Units remain
`เครดิต`, and this candidate is not a deployment receipt. See the
[implementation plan](../superpowers/plans/2026-10-25-caption-quota-strip.md).

## Per-channel clip-duration alerts (2026-10-25, local candidate)

The Mobile candidate warns about clip length after picking a video, receiving a
prefilled video or restoring a draft. Connected channel rows show their own
duration error. An incompatible unselected row cannot be selected; an already
selected row stays selected and can be unchecked. Next and final confirmation
remain blocked until selected duration errors are resolved. Select all adds only
compatible channels and never removes an existing selection. No clip is trimmed
and no destination is silently dropped.

| Destination | Duration used by the Mobile guard |
| --- | --- |
| Facebook Page Reels | 3–90 seconds, inclusive |
| YouTube Shorts | At most 180 seconds |
| Instagram Reels | 3–900 seconds, inclusive |
| TikTok Inbox | At most 600 seconds |
| TikTok Direct | At most the lower of 600 seconds and the fresh connected creator limit |

An unknown source-duration hint does not mean a clip passed. Final preflight still
checks the actual outgoing file; YouTube/Instagram/Facebook block unknown required
metadata, and TikTok retains its existing preparation and Direct validation.
Owner-bound cached receipts and accepted-request recovery remain intact. There
is no backend, schema or feature-flag change. Source requirements were reviewed
on 2026-10-25; Mobile tests, analysis and Staging APK12052 build/package/signature
checks pass. Installation, runtime and real-account PostPeer E2E remain unverified. See the
[duration contract and sources](../superpowers/plans/2026-10-15-platform-publish-preflight.md#per-channel-duration-alerts--2026-10-25-local-candidate).

## Facebook Page Reels contract (2026-10-24)

Facebook now requests Page Reels only through the existing PostPeer integration.
`FACEBOOK_REELS` always sets `contentType: 'reel'`, with no Page feed fallback.
Existing publish/Page-draft choices, optional AI disclosure, per-platform captions
and immutable target snapshots are preserved. Real-account Reel/draft/thumbnail
E2E remains pending; the contract change alone does not establish production readiness.

## Identity and pre-auth hardening (2026-10-24, security Batch 4)

The API stores a Firebase email only when the ID token marks it verified;
unverified accounts keep `firebase-<uid>@postdee.local`. A verified address
still held by another PostDee row also falls back instead of failing with `500`.
The built-in Firebase verifier shares one certificate refresh, times out after
5 seconds and briefly reuses a failed refresh. Per-IP rate limiters sweep at
most once per window and cap remembered addresses at 10,000. No schema change,
migration or mobile change. See
[`2026-10-24-identity-preauth-security-batch4.md`](../superpowers/plans/2026-10-24-identity-preauth-security-batch4.md).

## Review post preview (2026-10-24, local candidate)

The final review step replaces clip/caption edit links with one `พรีวิว` action
under the thumbnail. Channel editing and wizard Back remain available. Preview
plays the selected local clip and shows an approximate post view only for chosen
destinations, using each effective caption, connected identity and YouTube title.
Chosen-cover capability and watermark notes remain explicit; platform layouts
can differ. The current follow-up gives TikTok portrait preview a bottom gradient,
real identity/caption and decorative heart/comment/save/share icons without
invented counts. Preview volume is 0–100%, with mute/restoration of the previous
audible level; it changes playback only, not system volume or the exported clip.
Opening preview does not upload, generate AI, render with FFmpeg, publish or
consume quota. Owner-bound post metadata is separated from existing plain local
playback and authenticated network playback.

On fresh main `6afe4d6`, the full Mobile rerun passes **2,867 tests / 6 skipped**,
with **150** Staging checks, **187** API regressions/typecheck, analyzer and **10**
real-font visual checks also passing. Verified Staging APK **12049** builds with
eight complete-source matches and the intended environment. It is installed
with the same package UID/storage. After manual sign-in, native playback, pause,
seek and volume changes (100% → 36% → mute → 36% → 62%) pass on an existing
45-second draft. Returning to review preserves its clip, empty caption, zero
selected destinations and the single draft. One initial pause showed a transient
player error; later explicit resume/pause and seek work without an error. Its
cause is unconfirmed. The current Home shows Free with only YouTube connected,
so this run does not verify TikTok/Instagram tabs or restoration of the earlier
Pro demo draft. TikTok-specific evidence remains the older 12048 native checks
and final visual tests. No draft save, AI, upload, post or purchase occurred in
this follow-up. This preview uses generic Facebook wording and establishes no
provider-delivery claim. It is not merged, pushed or cloud-deployed.
Earlier build/native results and resolved verification issues are in the
[preview work record](../superpowers/plans/2026-10-24-publish-post-preview.md).

## Immersive post preview (2026-10-24, local APK 12051)

The next local candidate follows the user's full-screen reference: post preview
removes the bottom seek/replay/time/volume panel and places white navigation,
caption and decorative social icons over the video. Tap the video to play or
pause; a top speaker button opens the playback-only volume controls on demand.
The video keeps its natural aspect ratio without cropping. Chosen destinations
retain their own real captions, identities and YouTube titles. With no chosen
destination, the shared caption and a generic social rail appear without an
invented account or counts. Compact inline information keeps publishing/cover/
watermark caveats available, pauses playback and is removed with the owner-bound
preview. The plain local/network clip viewer retains its existing controls.

The working baseline is now `8872f0e`, preserving nine incoming API-security/docs
commits. No incoming Mobile or schema change was introduced; all ten candidate
Mobile runtime/test hashes remain identical across that refresh.

Before the cosmetic follow-up, full Mobile validation on 12050 passes
**2,880 tests / 6 skipped**;
analysis reports no issues, and the joint preview suite passes **76** checks.
Fresh-baseline API static/build checks and **206 tests across 11 targeted files**
also pass; their scope is separate from the historical 187 API checks above.
Final **163** Staging checks and **15** exact-color visual checks also pass.
APK **12050** builds with eight complete-source and package/Firebase checks
matching. Installed 12050 retains the same UID/storage, signed-in Free account,
YouTube connection and existing draft. Native immersive play/pause, removal of
the bottom panel and inline volume 100% → 34% → mute → 34% pass. An initial
startup ANR recovered after one app-only restart; its cause is unconfirmed.
The draft has no destinations/caption, so this proves the generic view rather
than connected TikTok tab acceptance. Final **12051** improves Staging status-bar
contrast, passes **44** player/**165** Staging checks and analysis, and builds
with eight exact-source/package/Firebase matches. Its retained-data installation
and native play/pause/replay, volume, information panel and Back checks pass.
Cold launch reaches Home in approximately 45 seconds without an app restart;
the 12050 startup ANR remains a separate historical observation. The current
landscape clip is letterboxed without cropping, and the preview is left paused.
Connected TikTok tabs and native iOS remain unverified. The subsequent user
instruction authorizes `main/push` for this verified UI. The source-only handoff
preserves the tested runtime and requires no backend deployment.
The 12049 results above describe the previous UI and
retain their account/platform limitations. This follow-up needs
no API, database, dependency, configuration or backend deployment change and
does not change exported audio or perform publication. See the
[preview work record](../superpowers/plans/2026-10-24-publish-post-preview.md).

## Expired-plan reason on post detail (2026-10-24)

A scheduled post that the API stopped because the owner's Starter/Pro plan
ended before its time (platform reason `PAID_PLAN_REQUIRED`, see PR #29) now
shows a Thai reason on post detail instead of the raw code: "แพ็กเกจหมดอายุก่อนถึงเวลาโพสต์
จึงยังไม่ได้ส่งโพสต์นี้ ต่ออายุแพ็กเกจ Starter หรือ Pro แล้วสร้างโพสต์ใหม่". The
channel-review button is hidden for that reason. No API or schema change. See
[`2026-10-24-paid-plan-failure-message.md`](../superpowers/plans/2026-10-24-paid-plan-failure-message.md).

## Wheel time selection (2026-10-24)

Create Post and Calendar rescheduling share a 24-hour Flutter wheel picker.
Hours and minutes loop independently (`23 → 00 → 01`, `59 → 00 → 01`), without
changing the chosen date. Existing time is preselected; a new uploader schedule
keeps its 18:30 default. Cancel leaves the previous time intact. The selected
time uses the device's local timezone and the existing UTC request serialization.
Future-time checks, Starter's 14-day/Pro's 30-day rolling limits, quotas and
account safeguards remain unchanged. No API, schema or backend change is needed.
The full Mobile suite (2,819 passed / 6 skipped), analysis, 93 Staging-configured
checks and exact-source Staging APK 12046 pass. Real-font checks cover both
themes and narrow enlarged text. The user authorized main/push after verifying
the implementation. APK installation and native acceptance remain pending;
the installed app is unchanged. See the
[wheel-picker work record](../superpowers/plans/2026-10-24-wheel-time-picker.md).

## Per-owner resource caps (2026-10-24, security Batch 5)

The API now bounds what one account can keep in the shared database and
process:
- Templates: 200 per owner, with 120/5000-character title/body.
- Device tokens: 10 per owner, FCM-shaped, oldest evicted first.
- Managed upload sessions: 10 open per owner, 255-character file names,
  exact video/image types.
- New post captions: at most 63,206 characters.

Limited post lists and single-post reschedule/publish-now no longer read the
full history. No schema change, migration or mobile change. See
[`2026-10-24-resource-caps-security-batch5.md`](../superpowers/plans/2026-10-24-resource-caps-security-batch5.md).

## Social linking security Batch 2 (2026-10-23, review candidate)

Connecting TikTok, YouTube Shorts, Instagram Reels or Facebook Page Video now
requires a 10-minute, single-use attempt tied to the signed-in user, platform
and provider profile. Refresh cannot silently import integrations without that
attempt. Atomic database uniqueness prevents an account already claimed by
another connection from being linked twice, and Mobile explains conflicts in
Thai. Saved connection listing and publishing retain their existing contracts.

One migration adds hashed attempts and account uniqueness indexes. Run the
[read-only duplicate preflight](../../apps/api/prisma/social-linking-preflight.sql),
resolve any ownership conflicts with affected owners and PostPeer, then apply
migration/API before updated Mobile. Do not delete or move customer records
automatically. Older apps cannot finish new connections until updated. Hosted
duplicate counts and real PostPeer OAuth behavior are unverified; Staging's
database blocks external access and Production is suspended. Neither setting
was changed.

The local nonce does not prove which human consented through a shared OAuth
URL. Provider URL/browser binding, stable external IDs and integration-ID reuse
on reconnect still need owner validation. This is a separate review candidate
based on merged Batch 1 (`5313f26`); no Batch 2 merge, deployment, dashboard
change or app installation is authorized. Details and validation are in the
[Batch 2 work record](../superpowers/plans/2026-10-23-social-linking-security-batch2.md).

## Compact caption AI panel (2026-10-23, Staging delivered)

The advanced caption panel uses the header `ให้ AI ช่วยเขียน`, a `สไตล์`
action and a uniform two-by-two channel grid beneath `เลือกช่องทางที่ต้องการ`.
The action shows `สร้างแคปชั่น · N เครดิต` for the selected channel count and
stays disabled until a channel is chosen.
Select-all/clear actions and a separate cost row are removed; writing style and
clip guidance remain available behind the style action. The four manual
editors, remembered draft targets and selected-only preview/apply/undo are
retained. The original fixed one-credit label and accounting are superseded by
the 2026-10-25 credit-per-channel contract above. The original presentation
release changed no backend runtime. Follow-up source `4a1c0f9` is on main and
Staging APK
**12045** is installed with the existing account and storage retained. Selected
channels now use only a green outline, with no checkmark covering their logos.
The follow-up passes analysis, 35 Staging-configured checks and light/dark
real-font rendering checks. Native checks confirm the new appearance and
zero/two-target behavior; complete four-target native interaction was stopped
when the screen changed independently. Earlier compact-panel full-suite and
style-cancel evidence remains recorded separately. No AI credit was spent or
post published. The original presentation used the then-current API without a
redeploy; the later pricing change requires coordinated delivery. See the
[compact-panel record](../superpowers/plans/2026-10-23-caption-ai-compact-panel.md).

## Mobile and CI hardening (2026-10-24, security Batch 6)

- **Android:** backup and device-to-device transfer of app data are off
  (`allowBackup="false"` plus data extraction rules), so a signed-in Firebase
  session does not move to another device. The unused `postdee://billing`
  deep link is removed.
- **iOS:** the CI IPA now passes the production `API_BASE_URL`. A release
  build with Firebase sign-in refuses any non-HTTPS API base URL before
  sending a request (`INSECURE_API_BASE_URL`).
- **AI captions:** frame extraction passes FFmpeg arguments as a list.
- **Workflows:**
  - read-only `contents: read` token;
  - checkouts without persisted credentials;
  - actions pinned by commit SHA;
  - a manual `apk_source_ref` must be a commit on a branch of this
    repository.

See [`2026-10-24-mobile-ci-security-batch6.md`](../superpowers/plans/2026-10-24-mobile-ci-security-batch6.md).

## Choose AI caption channels (2026-10-23, Staging Live)

Advanced mode keeps all four manual caption editors, but AI generation starts
with no channels selected. Choose 1–4 channels independently of the publishing
destinations, then explicitly request AI for that selection. The preview,
application and undo cover only those channels; other captions remain intact.
Local post drafts remember the selection through mode switches and reopening.
It is not a reusable channel/account preference or a field in post submissions.

The original release used one credit per set; that rule is superseded by the
2026-10-25 per-channel contract above. The selection release's deployed API
already accepted a selected `platforms` subset; that follow-up introduced no
backend runtime, schema, migration or configuration change. The user explicitly
requested a synchronized Staging deployment during release.
Checks pass: 2,787 Mobile tests, 2,504 API tests, Mobile analyze,
API static/schema checks and 28 Staging-configured widget smoke tests.
Feature `dab94fb` is on `main`/GitHub, Backend/Mobile CI passes, and its Staging
deployment is Live. Verified APK **12043** is installed with account/data
preserved. Emulator smoke confirms empty initial selection, one-channel mode
retention, and a two-channel draft restored after a cold restart. No AI request,
credit spend, purchase or post was made. iOS no-codesign CI also passes;
actual provider quality and publication remain unverified. See its
[scope and verification record](../superpowers/plans/2026-10-23-caption-target-selection.md).

## Four-platform captions (2026-10-23, Staging Live)

The post composer's optional advanced caption mode hides the shared input and
shows separate editable captions for TikTok, YouTube Shorts, Instagram Reels
and Facebook Page Reels. Users can write them manually or explicitly request
AI for all four, inspect the preview, then apply the set and edit it. An undo
action restores the text from before applying AI, including across mode toggles.
Switching back retains the original shared text and saved advanced text; shared
mode does not send the retained platform overrides. Local drafts retain the mode
and text. Saved channel defaults do not carry captions into the next post.

The API stores an optional `caption` inside each existing
`platformSettings.<platform>` JSON snapshot. Missing overrides use the shared
caption, keeping old clients compatible. Validation and publishing use the
effective caption for that destination; YouTube's automatic title follows its
own effective caption while an explicit custom title remains unchanged.
YouTube alone accepts an explicitly empty/whitespace override, normalized to an
empty description without falling back to shared text. TikTok, Instagram and
Facebook overrides must remain nonempty; YouTube's existing title/settings
requirements still apply.
`POST /captions/generate-from-clip` accepts optional selected `platforms` and
returns a matching `platformCaptions` map alongside its existing fields. One
provider operation produces the selected set, retaining the existing transient
retry policy. Under the 2026-10-25 contract, the set atomically reserves one
credit per channel. Incomplete/malformed AI output becomes a labeled local
fallback, with the entire batch refunded when release succeeds.

The feature is merged and pushed to `main`; Staging API `a391bc4` includes
the caption implementation and a bounded owner-transaction conflict fix found
during release smoke. APK **12042** was installed after the API, preserving app
data. Final CI passes **2,500 API tests** and **2,767 Mobile tests**; the unchanged
Mobile tree also passes the iOS no-codesign build. No database migration,
provider credential or new integration is introduced. Real AI output and real
publication have not been tested for this feature. See the
[implementation and verification record](../superpowers/plans/2026-10-23-platform-captions.md).

## Sentry error reporting (2026-10-23, candidate verified)

The candidate adds opt-in error reporting for Flutter and the Node API/current
in-process publisher, with the same reporting boundary in the optional standalone
worker. `SENTRY_DSN` is empty and disabled by default. Set
`SENTRY_ENVIRONMENT` explicitly to `development`, `staging` or `production`;
the Staging API still uses `staging` when `NODE_ENV=production`. An optional
`SENTRY_RELEASE` identifies the deployed build without customer information.

Outbound events retain allowlisted error types, safe source locations and
bounded operation/status labels. Mobile also retains bounded nonidentifying
manufacturer/model, OS name/version/build and Dart/Flutter runtime metadata;
device identifiers/names, user records and arbitrary context maps are excluded.
Customer captions, media URLs/keys, request
bodies, credentials, user/account identifiers and raw provider errors are not
sent. Tracing, performance monitoring, log export, Replay, screenshots, view
hierarchies and attachments are off. This is error reporting, not a complete
cross-service performance or native crash monitoring rollout.

Flutter's automatic native SDK/crash collection is disabled because native
envelopes bypass the Dart sanitizer. Dart/Flutter unhandled failures and safe
handled API 5xx reports use Sentry. Existing native Crashlytics collection stays
enabled whenever Firebase monitoring is available, including when Sentry is on.
Sentry owns only the Dart `FlutterError`/`PlatformDispatcher` error hooks; when
Sentry is absent/unavailable, Crashlytics retains those hooks too. Firebase
Analytics, Auth and FCM remain connected. Sentry-native crash/ANR and iOS
acceptance remain separate work; retained native Crashlytics is not a new native
crash acceptance result.

The pinned SDKs are `sentry_flutter: 9.30.1` and `@sentry/node: 11.8.0`; iOS
remains on its existing CocoaPods integration. No endpoint, schema, migration,
publishing or billing change is required. No real post or purchase is needed to
verify reporting. Full API checks and final-3 Mobile tests/analysis/build pass.
The exact APK12041 is installed on QA Pixel_8 with UID/data retained; Home opens,
native Crashlytics collection reads enabled, and a generic production-reporter
API 500 event reaches Sentry with the correct build/environment. A local API
synthetic error also reaches its own project. Both latest dashboard events have
no geography after enabling IP storage prevention and scrubbing `$user.**`.
No native crash was triggered. Live entitlement/publish/checkout acceptance
remains unverified. The user's 2026-10-23 `main/push/deploy` request authorizes
main integration, GitHub push and Staging API activation. Feature `b486ca3` is
on `main`/GitHub, followed by lockfile-only CI fix `35512aa`. The first Staging
build failed at `npm ci`; `35512aa` repaired that build, then cloud inspection
found an empty-stack processing warning. The two-file API sanitizer fix
`12e0589` is on `main`/GitHub; its unchanged API tree is now served by Staging
source `a0540a3` after the separately authorized main-process drill, with health/readiness
HTTP 200, 22 migrations/none pending and no monitoring-init failure. Full API
checks pass 2,422 tests; the earlier isolated `12e0589` module event matched its
own source/release/environment and had no processing warning. It was emitted through
an isolated Render Web Shell process, verifying deployed module/configuration/
network ingestion without forcing an Express-main-process HTTP failure.
Local API and exact Android acceptance are retained. Prior Backend/Mobile CI
and unsigned iOS compilation pass; exact-source CI `39893356044` also passes
Backend and Flutter Mobile. The API-only correction changes no Mobile code/APK.
The later controlled drill records an actual uncaught fatal in the API's own
process after graceful drain, Sentry's matching Fatal/Unhandled event, exit code
1 and Render recovery. The temporary hook is removed and the clean redeploy is
healthy. Observed 502s last about 33 seconds. This does not test a crash during
active publishing or a forced HTTP-500 middleware path; no real post/purchase
is submitted.
Acceptance scope and remaining device/native limits are recorded in the
[Sentry work record](../superpowers/plans/2026-10-22-sentry-monitoring.md).
Live deployment and remaining acceptance evidence are recorded in the work record.
Release preflight also updates the CI-only Staging-define validator to accept
and validate the three Sentry fields; its 21 Python tests pass, including the
checked-in example with billing disabled/enabled. That CI-only validator change
does not change runtime code; the later API sanitizer fix changes no Mobile
source or APK12041. iOS compilation uses Sentry disabled and does
not establish iOS monitoring runtime acceptance.

## Calendar history pages (2026-10-24, security follow-up)

Calendar no longer asks the API for the complete post history in one response.
The app reads `GET /posts?pageSize=100` pages, newest created first, following
`nextCursor`. Since 2026-10-25 it asks only for posts active since the start
of the oldest month or week the user has viewed (`activeSince`: created,
scheduled or published since then), so posts rescheduled far from their
creation date are included. The first load also covers the current week when
it starts in the previous month. It stops at the last page or after 20 pages.
Browsing to an earlier period, or switching week/month view, loads further
back. Plain `GET /posts` is
unchanged for installed apps, and a new app works with an older API, which
returns everything at once. No schema change or migration. Deploy the API
before shipping the app build, although either order works. See
[`2026-10-24-calendar-post-pagination.md`](../superpowers/plans/2026-10-24-calendar-post-pagination.md).

## Calendar selected covers (2026-10-21)

Calendar post cards add the saved selected cover as a small portrait thumbnail,
while retaining time, caption, actual channel status and existing navigation.
The full calendar history read is unchanged; only selected-day cover previews
use the existing owned single-post endpoint. Older posts without an image use
the saved selected frame, or the first frame when no choice was recorded, as a
small static image. A bounded proxy inside the device handles HTTPS video reads
for the existing thumbnail extractor. New posts retain
the chosen image for all four supported destinations; this does not add provider
thumbnail capabilities. Missing or unavailable covers use a placeholder.
The user authorized main integration and GitHub push on 2026-10-21. No API
deployment, migration or dependency is required on the current Staging API.
Verification and delivery are tracked separately in the
[work record](../superpowers/plans/2026-10-21-calendar-post-covers.md).

## Usability follow-up (2026-10-21)

The 100 synthetic-scenario review is followed by owner-scoped single-post reads,
live detail refresh, clearer result/recovery navigation, searchable post history,
visible composer validation, accessible onboarding and clearer account/quota
actions. New reads never publish a video or consume quota. Native checkout and
public posting are not used for verification. The selected smooth progress
animation and existing draft/consent/receipt safeguards remain in place.

Deploy the API before updating Mobile: `GET /posts/:id` is new and the optional
`monthlyQuotaResetsAt` describes the included allowance's next UTC month boundary.
Purchased credits still never expire, and add-on sales remain disabled. No schema
migration or dependency change. The
[work record](../superpowers/plans/2026-10-21-ux-review-fixes.md)
tracks tested source, release order and remaining limits. Deployment and native
installation are verified separately for each release.

## Publishing progress motion (2026-10-20, locally verified and Staging APK installed)

A local Home follow-up places its sending badge below the caption, the activity
rail above real channel results, and a subtle accent border, matching Calendar's
feedback order. Verification/delivery state is tracked in the
[Home work record](../superpowers/plans/2026-10-20-home-publishing-feedback.md).

The selected smooth progress screen adds a gentle orbit, a light confined to
the filled progress bar, destination labels and three stage indicators. Activity
never advances the reported percentage or implies publication. Background,
reduced-motion and TickerMode guards stop it. The 51 focused cases, full Mobile
suite (2,488 passed / three optional skips), final opt-in render and analysis pass.
Staging x86_64 APK12028 is built and installed with the original app data and
signed-in Home preserved. Motion uses controlled production-widget fixtures;
no real post was submitted. No API/configuration changes or migration.
Source is integrated into `main` on 2026-10-20 under the user's main/push
request. The delivery changes no backend runtime and requires no API deployment.
See the [work record](../superpowers/plans/2026-10-20-publish-progress-smooth-motion.md).

## Remembered channel settings (2026-10-20, YouTube native restart verified)

Mobile remembers reusable choices on this device per signed-in owner and
connected channel: TikTok delivery mode, YouTube visibility/audience, Instagram
feed sharing and Facebook Page Reels delivery mode. New clips still require
content declarations and current confirmation; TikTok privacy/interactions
remain manual. Saved drafts keep their own values. No API change or migration.
Within an open TikTok settings sheet, changing viewers, interactions or the AI
answer preserves explicit music/policy confirmation. Changing commercial/brand
disclosure still clears confirmation; opening a new sheet or changing the
account/clip/content still requires fresh confirmation. This follow-up is
integrated into `main` on 2026-10-20 for the authorized main/push delivery;
APK12029 remains built but not installed. Details are recorded in
[the consent work record](../superpowers/plans/2026-10-20-platform-settings-consent.md).
Local verification passes: 2,480 tests, two optional skips, clean analysis and
Staging APK12027 built and installed. After login, a native force-stop/restart
check confirms YouTube visibility/audience return in a fresh post while its AI
answer and community confirmation stay unanswered; Cancel preserves the saved
audience. Home still shows the existing draft entry and unchanged quota.
Instagram/Facebook remain covered by automated fixtures. This feature is now
integrated into `main` together with smooth progress, retaining the tested
runtime used by APK12028. See the
[work record](../superpowers/plans/2026-10-18-remember-platform-defaults.md).

## Publishing activity (2026-10-18, Android Staging delivered)

The selected variant 3 adds a shared sending badge, indeterminate rail and real
per-channel delivery row to Home, Calendar and post detail. Each post uses one
guarded motion clock; the activity indicator does not estimate a percentage or
turn a partial result into confirmed completion.

Home silently refreshes its existing recent-post read every 30 seconds only
while a loaded post is `PUBLISHING`, with the app resumed, Home active, its route
current and the same signed-in owner. Calendar retains its existing visible
`QUEUED`/`PUBLISHING` polling. Detail was a navigation snapshot in this release;
the 2026-10-21 usability follow-up adds a single-post read and refresh. No API,
schema, dependency, flag,
entitlement or migration changes are required. Targeted tests pass 145/145; the
full Flutter suite passes 2,437 with two optional previews skipped, and analysis
reports no issues. Release CI repeats those checks and builds Staging APK 12026
with the existing Test Store configuration. Local signing and the guarded update
preserve the account, drafts, Pro quota and adopted volume; Home, Calendar,
existing detail and Account smoke checks pass. Staging API is Live with the same
API runtime as the release candidate. Native active-sending/FPS and a new provider
publication remain unverified because no real sending post was created. See the
[plan and verification record](../superpowers/plans/2026-10-18-publishing-motion.md).

## YouTube title from shared caption (2026-10-18, local implementation)

Write the shared caption once. The YouTube sheet shows a live title preview
from the first sentence of its first nonempty line, removing `<`/`>` and
limiting the title to 100 Unicode code points. `ปรับชื่อเฉพาะ YouTube` reveals
an optional custom title; caption edits preserve it and `ใช้ชื่อจากแคปชัน`
resets it to automatic. The full caption remains the description and keeps its
existing validation; title cleanup does not alter the description.
With the 2026-10-23 advanced-caption candidate, these automatic rules use the
YouTube-specific effective caption; shared mode retains the behavior above.

The local empty `youtubeTitle` means automatic. Before review/submission Mobile
resolves it into the existing `platformSettings.YOUTUBE_SHORTS.title`; there is
no top-level API field or new database column. A blank caption is allowed only
for a YouTube-only post with a valid explicit nested title and all existing
visibility, audience, synthetic-media and certification settings. Create,
accepted replay and read-only recovery use the same exception. Other selected
destinations still require a caption. Existing explicit draft titles remain.

Local automated verification passes; [results and delivery limits](../superpowers/plans/2026-10-18-unified-platform-settings.md#youtube-title-follow-up-2026-10-18-local-implementation)
are recorded separately. Staging Android **12025** builds, installs on the existing
volume and opens Home with retained drafts/posts. No new migration is needed.
Entitlement loading, the exact updated API deployment, provider publication and
Production remain unverified; blank descriptions require the updated API.

## Unified channel settings (2026-10-18, Staging delivered)

TikTok, YouTube, Instagram and Facebook Page Reels share a content-sized settings
sheet with account identity, grouped controls, visible validation and fixed
Cancel/Save actions above the keyboard. TikTok Inbox no longer requests Direct
creator options; each Direct opening fetches fresh account-bound options and
discards stale responses when switching mode. Required consent stays manual.
Instagram/Facebook add optional AI-generated media disclosure, retained in drafts,
review, immutable post intent and provider requests. Omitted legacy values remain
omitted, distinct from an explicit false. This is media disclosure, not AI caption
generation. Existing feed, cover, privacy, quota and recovery behavior remains.

Source `866f0e3`, based on verified main `c813eef`, is merged/pushed to main and
Live on Staging deploy `dep-dba2oieq1p3s73a3g6qg`. Exact-source Backend/Flutter
CI `39089186176` and unsigned iOS build `39089186129` pass. Health and readiness
return HTTP 200. Staging runs publishing in the API's memory queue, with no
separate worker. Android **12024** is now installed on the same emulator after a
verified full backup, adding a separate **16 GiB private volume** and recovering
the existing app data. A guarded same-volume reinstall and cold boot retain
version 12024 and the original UID. After cold boot, the signed-in Home, both
existing drafts and actual local video playback pass native checks. TikTok
Inbox was checked read-only with Cancel; this storage follow-up
does not claim native checks of every new platform dialog or real publication.
One existing draft still shows a connection warning despite both selected
channels being connected; the work record separates this remaining UI issue
from the completed storage/data recovery.
The Android desktop launcher now preserves the installed storage volume rather
than allowing an update to select a fresh data location. This separate
installer/tool follow-up has local validation; the CI IDs above cover source
`866f0e3`. The tool/document delivery does not require another API deployment.
No schema/migration, dependency, environment or plan change is required.
API **2,207 tests**, Mobile **2,371 tests** (two optional previews skipped),
analysis and the exact Staging APK build pass; the new preview runs separately.
Connected-account publication and iOS device delivery remain unverified.
See [implementation and checks](../superpowers/plans/2026-10-18-unified-platform-settings.md).
Earlier sections record their respective deliveries.

## Private admin console and trials (2026-10-18, Staging enabled)

The API can serve a Thai `/admin` console for overview, members, posts, trials,
connections, usage reports/CSV and administrator history. Owner and read-only
viewer roles use explicit server-side Firebase UID allowlists and revocation-checked
Firebase Admin authentication. Both admin and trial feature flags default to off.
No administrator or customer access is granted by the source configuration.

Time-limited Starter/Pro grants are stored separately from purchased subscriptions.
API and publishing workers use the higher valid plan; expiry/revocation preserves
paid access and existing usage. RevenueCat remains responsible for paid purchases.
The additive trial migration and existing platform-enum history reconciliation
must precede enabling trial access on API **and workers**.
Update Mobile purchase confirmation before granting customer trials; it reads the
separate purchased plan rather than treating trial access as proof of a purchase.
Source `50fba5e` is Live on Staging in `dep-dba5im61egvs739eoteg`; health/readiness,
admin assets and public configuration return HTTP 200. Both additive migrations
were applied earlier. The read-only Firebase Admin credential is installed and
both admin/trial flags are enabled. Owner identity, Firebase Web app and the
Staging sign-in domain are verified/configured. After manual Google sign-in,
the live owner session passed read-only inspection of all seven views, member
search/detail, post filters and trial-form validation/review/cancel. Mobile menu,
overview and drawer layout were checked at 390px. Real trial writes, nonempty
CSV export and live ordinary-user denial remain separate acceptance checks.
No customer trials were granted.
The admin UX follow-up translates overview/channel results, distinguishes
TikTok Inbox drafts from publication, opens neutral member details before trial
actions, and explains empty Trials/Reports/Audit pages and disabled CSV. API
status/filter values and trial safeguards are unchanged. CI run `39100690775`
passed API and Flutter checks. Post-deploy JS/CSS match the release commit;
the existing owner session verified Thai overview, two TikTok draft results and
five legacy unknown-outcome results. Fresh owner sign-in/member UI verification
after this deploy remains separate; the new UI was exercised with local fixtures.
Configuration, the local fixture preview and
report limitations are in [the admin guide](../ADMIN_CONSOLE.md); implementation
and verification evidence are in [the plan](../superpowers/plans/2026-10-18-admin-console-and-trial-access.md).

The admin usage update adds all-account/date-range usage reports, whole-cohort
summaries, separate quota and recorded delivery outcomes, consistent read snapshots
and safe visible-page refresh. Registered accounts do not mean online users;
reserved usage does not mean successful AI work or public posts. This update needs
an API/admin-asset release only, with no Mobile update, migration or flag change.
Source `fc457b2` is merged/pushed to main and Live on Staging deploy
`dep-dba64iqjnfac73egt8i0` at 13:10:11 Bangkok on 18 October 2026. Exact-source
API/Flutter CI `39102818467` passes. Health/readiness and source-matching assets
pass; fresh Google owner login and all-account reports return three accounts
with matching row/summary totals. No trial or customer data was changed.
Its verification and remaining delivery limits are tracked in the
[usage accuracy plan](../superpowers/plans/2026-10-18-admin-usage-accuracy.md).

## Channel publishing preflight (2026-10-15, Staging delivered)

The uploader checks YouTube/Instagram/Facebook captions before upload and
checks the actual rendered file before sending it. A read-only, owner-scoped
channel-readiness endpoint exposes explicit reconnect/permission problems without
creating profiles, synchronizing accounts or publishing. Missing provider
capability evidence is shown as unverified, never as a promise of successful
publication. YouTube offers a title suggestion only for an empty title; audience,
AI disclosure and certification still require the user's answers.
All connected platforms now expose the same opaque account revision in ordinary
connection lists. A separate read-only submission-recovery lookup can return an
already accepted original request before new media/readiness/caption guards,
without creating a post or enqueueing it again.

Source `2e86634` is merged into main, pushed and Live on Staging deploy
`dep-db8focbrjlhs73bs5s90`. Exact-source Backend/Flutter CI `38766556966` and
unsigned iOS build `38766556987` pass. API was deployed before installing Android
Staging **12023** on the user's emulator, preserving login and both local drafts.
Authenticated connection/readiness GETs and the refreshed Home screen pass;
TikTok/YouTube are connected with unconfirmed publishing capabilities, while
Instagram/Facebook are not connected. No real upload/publication or iOS device
test is claimed. There is no schema, dependency or environment change.
Earlier release sections below are historical delivery records.
See [scope, checks and remaining validation](../superpowers/plans/2026-10-15-platform-publish-preflight.md).

## TikTok Direct Post (2026-10-15, Staging delivered)

The new explicit Direct Post path reads the connected creator's latest options
through PostPeer before showing settings, before accepting a post, and again
before the worker sends it. Privacy has no default, interactions require opt-in,
and music/commercial-content consent is collected in the publishing flow. A
creator revision binds those choices to the same owner and account. Inbox remains
available and existing Inbox receipts retain their DRAFT outcome.

Source `5681602` is on main and Live on Staging deploy
`dep-db8ep7brjlhs73e46qc0`; exact-head Backend/Flutter CI `38757735457` passes.
Android Staging **12022** is installed without clearing user data. The logged-in
app fetched current creator options and showed public/friends/self choices with
no privacy default. Duet remained disabled by the creator restriction; Save
remained disabled pending valid choices and consent.
This read-only check made no upload or publication; provider TikTok audit/public
approval and real Direct delivery remain unverified. iOS CI `38757735448` passes
its unsigned build and IPA artifact checks; no iOS device test is claimed.
No historical-data repair or Production change is included. Other
environments must deploy API before Mobile; no new database migration is needed.
See [the implementation and validation record](../superpowers/plans/2026-10-15-tiktok-direct-post.md).

## TikTok Inbox CREATE confirmation (2026-10-15, Staging delivered)

A later TikTok-only post was FAILED locally although its canonical PostPeer GET
confirms a completed Inbox handoff. The documented CREATE response example omits
the selected-platform status and Inbox ID required by the mapper. An injected
example reproduces rejection before GET; the real historical CREATE payload was
not captured, so this is a reproduced contract gap and an inferred incident
explanation. The correction uses the genuine CREATE post ID for a bounded
read-only GET when the successful selected summary lacks status and ID, retaining
strict Inbox proof without another POST. Regression-first tests reproduce 21
failures; all 102 publisher and 1,981 full API tests pass, together with
typecheck/build, Prisma checks and two compiled confirmation/unknown smokes.
Independent review finds no blocker. Source `e191ed7` is on main and Live on
Staging deploy `dep-db8dr449v7es738gr9vg`; exact-head CI `38747979249` passes
Backend and Mobile (2,252 tests/analysis). Health/readiness pass twice; all 18
migrations and the empty-backlog guard pass. The separately guarded two-row
repair and independent readback complete; APK12021 Calendar/detail show
`ส่งเป็นร่างแล้ว` at 14:13 UTC. All five unresolved operation markers remain
untouched, with no resend or new APK. User-side Inbox/public posting remains
unverified. The completed 12:43 repair stays separate. Receipt:
`docs/superpowers/plans/2026-10-15-tiktok-inbox-create-confirmation.md`.

## TikTok Inbox delivery status (2026-10-15, Staging delivered)

A completed PostPeer TikTok Inbox job can return `published` with an Inbox
receipt rather than literal `draft`. The correction recognizes that strict
receipt only for the requested INBOX_DRAFT delivery and retains DRAFT semantics,
without claiming public publication or retrying the provider request. Historical
FAILED rows require a separately verified repair; deploying the mapper alone
does not rewrite them. No mode, schema, quota or native preparation changes are
needed. All 1,947 API tests, typecheck/build, Prisma checks and the compiled
worker smoke pass. Source `7a55fe8` is merged and pushed to main; exact-head CI
`38741265826` passes Backend API (119 files / 1,947 tests) and Mobile (2,252 tests
and clean analysis). Staging deploy `dep-db8d6gss728c7391ajp0` is Live at
13:23:04 UTC with health/readiness HTTP200, 18 migrations/no pending and the
empty-backlog guard retained. A separately guarded one-time repair corrects the
matched historical post to DRAFT delivery; Calendar and post detail now show
`ส่งเป็นร่างแล้ว` without the error. All five unresolved operation markers remain
untouched. No provider resend, environment/configuration, Production or installed
APK12021 change is included. The user must still finish the TikTok Inbox flow;
public publication is unverified. Evidence and verification:
`docs/superpowers/plans/2026-10-15-tiktok-inbox-delivery-status.md`.

## TikTok native completion with background engines (2026-10-15, local app updated)

The real Staging app exposed a lost FFprobe completion event when Firebase's
background FlutterEngine became the FFmpeg plugin's global callback owner.
TikTok preparation now awaits each pre-created session's native MethodChannel
result, retaining its own cancellation ID and existing media checks. The upload
copy also normalizes dimensions to TikTok's 360–4096-pixel range; the local v2
receipt policy prevents reusing older unvalidated sizes. Source media is retained.
Firebase messaging, API contracts, package rules, and Calendar stay unchanged.
All 2,252 Mobile tests and analysis pass; the exact helper also passes six native
two-engine cases, a cold start, and scoped cancellation. Staging APK 12021 is
installed on the user emulator with its account and original draft retained.
The draft opens at review with TikTok selected. Public TikTok publication is
unverified. At the earlier account check, Home/Profile showed Free with 0/3
remaining and an unverified phone; existing free-plan rules require phone
verification. The native source
is included in the main/CI/Staging delivery above; APK12021 remains installed.
Push CI skips APK building/uploading and does not replace its native receipt.
Full receipt:
`docs/superpowers/plans/2026-10-15-tiktok-native-session-completion.md`.

## TikTok media and Calendar activity (2026-10-15, Staging delivered)

Calendar now reads all owner-scoped posts through the existing `GET /posts`, so
immediate and partially published activity appears alongside scheduled posts.
Real schedules remain optional, and queue actions require a queued scheduled
post. TikTok-selected uploads prepare and validate H.264/AAC constant-30-FPS
media on-device, including a bounded decoded-frame check before upload;
historical upload receipts without the preparation
policy require explicit recovery rather than an automatic repost. Known TikTok
frame-rate rejections have fixed Thai guidance; unknown provider details remain
private. No schema or package-rule change is required. Source `0f2941b` is merged
and pushed to main; exact-head CI `38725833299` passes Backend and Mobile (1,914
API / 2,226 Flutter tests). Staging deploy `dep-db8bdj2vcj2c738t2ke0` is Live with
health/readiness HTTP200 and the empty-backlog guard retained. Exact APK12020
is installed on the existing emulator with its account retained; the Oct14
immediate partial post now appears in Calendar, including the Shorts filter. Verification,
APK delivery, and limits:
`docs/superpowers/plans/2026-10-14-tiktok-media-and-calendar-activity.md`.

## Main integration (2026-10-13, completed)

The user-authorized latest `codex/audit-system-fixes` branch is fast-forwarded
into main and pushed at `be7732f6a14f9f91e6eda4a39179b30c385427ab`, after exact-head
CI `38386971185` passed Backend and Mobile (2,058 tests, analysis8.9 s). All 29
verified commits are included; no old dirty worktree content was copied. Runtime
is identical to Staging Live `7b0c51d` and installed8016; no new build/migration
or Production deployment. Staging stays Live with auto-deploy disabled;
Production API/database remain user-suspended, with no new deploy observed.
Earlier Oct12 “no main merge” statements describe that historical delivery.
Details: `docs/superpowers/plans/2026-10-13-main-motion-audit-integration.md`.

## Mobile motion smoothness audit (2026-10-12, Staging delivered)

Audit every main tab and the composer, video preview, publish results and account
overlays. Fix interrupted press/selection/entrance feedback, hidden Home actions,
background thumbnail decoding and replayed shop-preview entrances while retaining
existing data and business flows. Final source passes 2,058 Flutter tests and
analysis (No issues, 8.6 s). Exact Staging x64 4016/8016 is built/installed with
retained account/shop data; native navigation, preview background/resume and
composer return pass without data changes. Debug emulator frame samples are
diagnostic only; physical-device 60/120 FPS remains unverified and the two sample
windows do not prove a speedup. No API/schema/config/dependency change or new
migration. Combined source `7b0c51d71090e5c080182daa8630d5b90e6d3d49` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38249605630` passed Backend
and Mobile (2,058 tests, analysis14.2 s; CI APK build/upload skipped). Render
`dep-db6d96vavr4c73b21o2g` is Live at 19:39:44 GMT+7 with 16 existing migrations,
none pending; health/readiness return HTTP200. Installed8016 and disabled
publishing/memory queue stay unchanged. Post-Live Home→Shop→Account→Home
preserves account/shop data. No main merge; the following receipt is docs only.
Preserve the initial 8015 receipt below. Details:
`docs/superpowers/plans/2026-10-12-mobile-motion-smoothness-audit.md`.

## Bottom navigation motion (2026-10-12, Staging delivered)

The approved mobile-only follow-up adds a soft selected-icon halo, finite icon
lift/scale/color transitions and native press feedback to the four ordinary dock
tabs. Keep the existing running dot, center Create post action, tap targets,
semantics and navigation/state/owner guards. Reduced motion, lifecycle and parent
`TickerMode` settle feedback without replay. No new API request, persistence,
business callback, schema/config/dependency or migration. The initial dock-only
source passed 1,979 Flutter tests and analysis, including 13 new navigation cases.
Exact Staging x64 APK 4015/8015 was installed at that verification with the account/shop data retained. Native four-tab
halo/icon/dot and one composer open/close/previous-tab return checks pass without
changing data; motion/accessibility guards use controlled fixtures. Combined dock/
audit source `7b0c51d` passes CI `38249605630` and is Live through
`dep-db6d96vavr4c73b21o2g`; current installed8016 and its 2,058-test receipt are
separate from initial8015. Post-Live account/shop data are retained. Plan:
`docs/superpowers/plans/2026-10-12-bottom-nav-ui-motion.md`.

## Account UI motion (2026-10-12, Staging delivered)

The approved Account-only follow-up adds brief press feedback and a finite
220 ms/six-pixel entrance to the existing content and setting sheets. Preserve
native controls, owner/request guards, email/phone verification, billing,
settings, deletion confirmation and sign out. Stop effects for reduced motion,
lifecycle, `TickerMode` and inactive tabs without adding persistence or provider
requests. Final source passes 1,966 Flutter tests and analysis, including 29 new
Account cases. Exact Staging x64 APK 4014/8014 is built and installed with the
retained account. Native edit/connections/paywall browse, setting-sheet close,
help and tab-return checks pass without changing data; the existing scroll
position and account values remain. Mutation/business actions use controlled
fixtures. No API/schema/config/dependency/migration change. Combined source
`904a3f89c3601a1fac28eedfaf8781434b19bd49` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38205149761` passed both jobs
with 1,966 Mobile tests. Render `dep-db66eh8473hc73dabfcg` is Live at 11:53:11
GMT+7; 16 existing migrations have none pending and health/readiness return HTTP
200. Disabled publishing/memory queue and installed 8014 are unchanged.
Post-Live Home → Shop → Account navigation retains account/shop data; no main merge. Plan:
`docs/superpowers/plans/2026-10-12-account-ui-motion.md`.

## Shop-link UI motion (2026-10-12, Staging delivered)

The approved mobile follow-up adds brief press feedback, current-only section
entrances and drag-proxy feedback to the existing shop-link manager and theme
controls. Preserve owner-scoped serialized local draft autosave, explicit
publish/update/unpublish, confirmed-URL sharing and all 100 templates. Public
page motion and API/schema/configuration/dependencies remain unchanged; no new
migration is required. The earlier Shop-only source passed 1,937 Flutter tests and analysis,
including 22 new motion cases. At that Shop release, exact Staging x64 APK 4013/8013 was installed with
the account and original shop data preserved. Native manager/info/Add cancel/
theme browse and preview cancel/review/navigation checks pass; Save, theme Apply,
edit/reorder and publication outcomes use controlled fixtures. Combined Shop/
Account source `904a3f8` passes CI `38205149761` and is Live through Render
`dep-db66eh8473hc73dabfcg`; installed 8014 is retained. Post-Live Shop remains
published/saved clean with its two original links and confirmed URL. Plan:
`docs/superpowers/plans/2026-10-12-shop-link-ui-motion.md`.

## Guided create-post revision (2026-10-12, Staging delivered)

The approved “ทีละขั้น” direction keeps the existing four-step composer and
explicit draft saving. It makes the AI action visible while collapsing optional
writing controls, shows verified destination account names and clip metadata,
and keeps a concise step/channel-count summary beside the confirmation action.
Date/time remains in the shared review and schedule panel.
Connection refreshes reject stale owner/request results and withhold account
names while the latest lookup is loading, failed or belongs to another owner.
Home press feedback and current-only step entrance effects must respect reduced
motion, `TickerMode` and background state. Publishing, caption-style learning,
cover editing and all account/package/scheduling gates remain unchanged; no API,
schema, dependency or environment change or migration is required. The latest
local feedback follow-up adds focused inline caption validation, a waiting
indicator tied to the existing AI request/full returned caption and a temporary
check only after a verified explicit local-draft Save. The final rapid-save guard
rejects duplicate busy callbacks before clearing success-feedback generation.
Final feedback has 10 new tests; guard/save tests pass 86/86, the full Flutter
suite passes 1,915/1,915 and analysis passes. At that composer release, APK
4012/8012 was installed with the retained account. Native blank-caption Next
showed inline error/focus/keyboard; the app was left on clean empty step two.
Prior 187/187, 1,914/1,914 and native validation on 8011 are pre-guard receipts;
AI/save success uses widget fixtures.
The preceding connector source passed 1,905 Flutter tests and analysis. It adds
three thin lines between the four progress circles and outlines pending steps.
At that release Staging APK 4010/8010 was installed with the same signature and
retained session; native checks showed lines/outlines and the active circle moving from
clip to caption without inventing completion. The base 8009 four-step/AI/
zero-destination checks are separate history; positive identities, metadata,
schedules, AI and narrow/large-text cases use widget fixtures. Authorized source
`430f82ad1c493b5a8bcf1f51b007e2a7604dae1e` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38200231563` passed Backend
and Mobile. No remote APK build was requested; local 8012 was unchanged in that delivery.
Render specific-commit deploy `dep-db65d08473hc73d6fp50` is Live at 10:41:35
GMT+7 on the existing Staging service. Its 16 existing migrations have none
pending; `/health` and `/ready` return HTTP 200. Social publishing stays disabled
and the queue remains memory; no new migration or main merge was required.
Scope, source/build hashes and separate native/fixture receipts belong in
`docs/superpowers/plans/2026-10-12-create-post-guided-ux.md`.

## System audit fixes (2026-10-09)

The audit-fix branch starts from verified `main` `c4e5220`. It preserves the
four-step composer, all 100 profile templates, package limits and disabled
Staging social publishing. It adds safe media-aware publish replay with saved
upload receipts, owner-bound notifications, nonblocking session restore, a full
post list, fresh entitlement state, local shop-draft autosave and durable image
protection. Store prices come from the device store; a timed-out purchase keeps
its existing operation for rechecking instead of starting a second purchase.
Failed AI-provider requests identify their fallback and release only their own
quota reservation. Local/mock template generation retains scaffold quota rules.

API commit `9f0b72904d610c7161c8fca863e7d21f0ff1a1f6` is Live on Staging at
14:16 GMT+7 on 2026-10-09, deploy `dep-db498ejl550s73b0qu20`; all 16 migrations
are applied with none pending. Exact-source CI `37897827978` passed API and Mobile.
The exact split x64 APK is installed locally with the account preserved. An
injected Android VIEW URI returned to the same Connections screen with its 1/4
state retained; real provider/browser handoff, Open App confirmation and cold
callback remain unverified. Direct Staging web checks remain blocked by browser
access settings. Test private posting, actual payment/OTP and
two-account native notification delivery separately with authorization.
Details and verification:
`docs/superpowers/plans/2026-10-09-system-audit-fixes.md`.

## Calendar compact revision (2026-10-12, Staging delivered)

The compact-list Calendar has week/month views, Today, real per-day
post counts, all/four-platform filters and readable time/status rows. Its create
action passes the selected local date to the existing full-screen composer;
choosing a date does not publish, save or bypass scheduling entitlement/time
validation. The initial view is week; the existing first upcoming-day selection
is retained when today has no post in the current month. Refresh retains confirmed content and selection while showing
read errors/retry. Existing queue actions, real publish timestamps, partial/
unknown outcomes and visible-only polling remain. This mobile-only revision adds
no API/schema/provider/configuration change. The composer date labels now use
its injected local clock consistently; the default remains `DateTime.now`.
Authorized feature SHA `3368f4d` is pushed; exact-source CI `38187776818` passes
1,883 Flutter tests, analysis and Backend checks. Staging APK 4007/8007 installs
with the same signature and retained data/session; the post-deploy native cold
launch opens Home. Full native Calendar/date-handoff/Free-guard checks passed on the
preceding 8006 revision, without saving. The real account has no posts;
positive queue/partial/mutation cases use fixtures. Render deploy
`dep-db62jdvlot8c738l37q0` is Live at 07:30:34 GMT+7 on 2026-10-12 with this
exact source; all 16 existing migrations are applied with none pending, and
`/health` plus `/ready` return HTTP 200. Staging social publishing remains disabled.
The preceding Home release is a separate receipt. Plan:
`docs/superpowers/plans/2026-10-11-calendar-ux.md`.

### Calendar motion follow-up (2026-10-12, Staging delivered)

Calendar now reuses Home's brief press feedback and initial-loading skeletons.
Day/view/platform selection transitions over 160 ms; week/month height adjusts
over 220 ms. Only the current owner/day/filter content is mounted during its
180 ms fade and eight-pixel entrance, so outgoing post actions do not linger.
Silent refresh keeps confirmed data visible. Reduced motion, inactive tabs and
background state stop the effects. Existing owner guards, date handoff,
scheduling limits and API behavior are preserved; no migration, environment
setting or dependency is added. Authorized source `df8df1d` is pushed;
exact-source CI `38189859822` passes 1,891 Flutter tests, analysis and Backend
checks. Render deploy `dep-db6327ajnfac73c7vr90` is Live at 08:02:20 GMT+7;
16 existing migrations have none pending and health/readiness return HTTP 200.
At that Calendar release, the locally verified Staging APK 4008/8008 was
installed with its account. Post-Live native refresh preserved the selected
date/filter and account state; the later guided revision updates the local APK.
Verification and delivery are recorded separately from the preceding release in
`docs/superpowers/plans/2026-10-11-calendar-ux.md`.

## Home next-action revision (2026-10-11, Staging delivered)

Home prioritizes continuing the latest saved draft or creating a post, followed
by a compact connection summary, the next future queued post, recent posts and
the store-link publication state. The package row stays compact and retains
the existing authoritative subscription refresh and failure states. Drafts
are account-scoped and device-local; an unsaved composer is not a saved draft.
Connection counts cover the four currently supported destinations and do not
promise valid tokens or publishing readiness. Failed reads remain unknown,
with a retry action, rather than fabricated empty or disconnected states.
The store-link row reports publication only from the server-confirmed profile
and public URL. This mobile revision uses existing API reads, keeps the
full-screen composer and five-item navigation, and adds no analytics request,
provider, package rule, configuration flag or database migration.
Implementation, concept fidelity and verification:
`docs/superpowers/plans/2026-10-11-home-ux.md`. The base Home checks pass: 1,825 Flutter
tests, clean analysis, 1,781 API tests across 109 files, API build and Prisma
validation/helper type-check. The exact-source Staging x86_64 APK (build 4003,
installed version code 8003) is installed without clearing account data. Native
Home reads the current Free 0/3 quota and three existing local drafts; create,
resume, Connections, Calendar and the published shop shortcut open correctly.
Checks closed forms without saving and performed no purchase, OAuth connection
or social post. Future-queue/partial-outcome cases use tests and sample widgets,
not customer writes. These results and version 8003 cover the base revision,
before the subsequently approved motion follow-up.

The selected interactive-preview variant is “พร้อมภาพปก”: a full-width real
saved-draft cover, or a muted paused first frame of its local clip when no cover
is usable. The preview is a compact 120 logical-pixel crop matching the selected
prototype, with `BoxFit.cover`, rather than a full video player. Initialization
has a five-second limit and falls back to a static
icon; the decoder is disposed when hidden, backgrounded or replaced. This
preview never plays the clip, writes a thumbnail, uses FFmpeg or uploads media.
The card also has a next-required-step hint derived from existing draft fields,
brief press feedback and accessible loading skeletons
and pull-to-refresh across the existing Home sections. Drafts do not persist
an exact current wizard step. Refresh awaits/coalesces all six existing data
sources, retains current content including previously confirmed empty results,
and never announces that everything updated when a read failed. Narrow layouts,
large Thai text and reduced-motion preferences are verified by the final
1,863-test Flutter suite (2m54s, concurrency 2). Intermediate native
version 8004 confirms the real Free 0/3 state, initial loading, retained
content during pull refresh, press feedback and existing composer/Connections/
Calendar/shop navigation without saving. Final source adds the 120-pixel cover
correction and accessible notification-button action. The frozen-source APK is
built and installed at version 8005; clean analysis and final native bell/pull/
create-and-close checks pass with the existing account preserved. The emulator has no draft for
this follow-up, so positive draft/cover acceptance uses fixtures instead of
creating customer data. These are pre-delivery local verification receipts.
Feature source `ce89a0e464517f87f5902dd8ab32c764f2e67a72` is pushed to
`origin/codex/audit-system-fixes`. Exact-source CI `38125004499` passes API and
Mobile; Render deploy `dep-db5kk4h42hec739a7gg0` is Live at the same source.
Post-deploy health/readiness return 200, and native version 8005 refreshes
successfully with the same Free 0/3 and connections 0/4. CI intentionally skips
APK build/upload; the verified local Staging debug/Test Store APK stays
installed. Main and Production remain unchanged; detailed receipts are in the plan.
## Security integration delivery (2026-10-13)

Branch `codex/security-main-delivery` initially started from verified main
`c4e5220`; delivery now reconciles the newer verified remote main
`f5dea16f59bfb317c92971c6bbef60d8b742ea5d`. It selectively ports the earlier
security work while retaining current Store link publication/customization,
the four-step composer, scheduling/idempotency and pending billing confirmation.
The old audited worktree remains untouched; its unrun cases and dated CI/smoke
results are not verification of this branch.

Purchase readiness is an additive protocol-1 POST before a new RevenueCat buy.
Legacy GET user preparation remains during this stage, subject to the final
owner write fence; read-only GET cutover is deferred until incompatible mobile
builds are retired. Session-bound auth/native operations, push recipient UID
and final User/Post/Subscription transactions are integrated in this branch.
Source review, API 1,816 tests/build/schema and Flutter 2,171 tests/analyze pass.
Runtime source `9244f16` is pushed to main and deployed Live to Staging. Exact
Staging debug APK8017 is installed over the existing Emulator app with the same
signature; published shop data and signed-in state are retained. Basic device
smoke passes. Production remains outside this delivery stage. See
[`2026-10-13-security-main-delivery.md`](../superpowers/plans/2026-10-13-security-main-delivery.md).

## Shared owner operation drain (2026-10-14, delivered to Staging)

The follow-up started from typing commit `1b5a403` on
`codex/staging-regression-and-test-types`, based on verified main `f07ee30`.
Source `7576ee3` is now pushed on main and Live on Staging through
`dep-db7gsd3bc2fs73f64600` at 12:09:57 Asia/Bangkok. PostgreSQL records admitted
owner-operation lifetimes and an exclusive account-cleanup claim. Deletion seals
the owner, waits for admitted
work in upgraded processes, and re-reads provider cleanup scope before cleanup.
HTTP handler/finally work, managed uploads, queue admission and worker execution
participate. Unknown outcomes, process crashes and unconfirmed releases keep
private blockers; no timer expires them. Actual local PostgreSQL 18.1 with all
18 migrations and two independent Node processes passes 10/10 checks using a
loopback synthetic provider. The full API suite passes 1,909/1,909 in 119 files;
typecheck, production build, Prisma schema/helper validation and independent
review pass locally. Exact-source [feature CI `38514367627`](https://github.com/NOI56/PostDeeMobile/actions/runs/38514367627)
passes 1,909 API and 2,189 Mobile tests, typecheck, build, analyze and Prisma
checks. Exact-source [main CI `38514981824`](https://github.com/NOI56/PostDeeMobile/actions/runs/38514981824)
also passes; real Redis/provider/Firebase deletion acceptance remains unverified.
HTTP/worker lifetimes run concurrently; explicit queue/store FIFO remains intact.

Additive migration `20261014020000_track_owner_operations` is applied on
`postdee_staging` with all 18 migrations complete before the upgraded API
started. Authenticated account and synthetic R2 part/recovery/abort checks pass;
the retained Staging app/session/shop draft remain intact. Before activation in
another environment, apply the migration and upgrade/quiesce/drain every
API/worker process. Hosted flags remain unchanged and no disposable account was
created; Production stays user-suspended and receives no deployment.
Keep `FIREBASE_AUTH_DELETE_ENABLED=false`, `SOCIAL_PUBLISHER=disabled` and the
existing single-instance Staging memory queue. Real Redis/provider/Firebase,
OAuth and legacy signed-PUT acceptance remain gates. See
[`2026-10-14-shared-owner-operation-drain.md`](../superpowers/plans/2026-10-14-shared-owner-operation-drain.md).

## Staging regression and test typing (2026-10-14, delivered to Staging)

Starting from verified main `f07ee30`, the local branch
`codex/staging-regression-and-test-types` repairs all 142 existing test-inclusive
TypeScript errors with typed fixtures. `npm run typecheck` now checks tests as
well as runtime source, and CI runs it after Prisma generation. Targeted tests
pass 474/474; the full API suite passes 1,871/1,871 in 116 files, with typecheck,
production build and Prisma validation passing at the typing-only phase.
That commit leaves runtime, schema, dependencies and mobile source unchanged;
it is included in the later `7576ee3` main/Staging delivery above. The existing
Staging app retains its session and original shop draft after restart and a
temporary edit/restore. Two independent processes on a local
PostgreSQL instance verify durable owner admission, while a simulated remote
operation demonstrated the cross-process drain gap addressed by the later
shared-operation implementation. Real Redis/provider acceptance remains pending.
A disposable Staging deletion account does not exist yet; creation steps are
prepared only. Keep
deletion and social publishing disabled. Native synthetic clip/manual-caption
checks and authenticated Staging R2 part transfer/recovery/abort pass; upload
completion and social delivery remain unverified. Evidence and enablement gates:
[`2026-10-14-staging-regression-and-typecheck.md`](../superpowers/plans/2026-10-14-staging-regression-and-typecheck.md).

## Account deletion retry authorization (2026-10-14, delivered to Staging)

The follow-up starts from main `1bf125c` and separates a lifecycle tombstone
from permission to finish account deletion. A missing Firebase UID by itself
must not let an old token delete PostDee data. The API must first persist a
server-generated deletion authorization for the same UID after a recent
Firebase authentication; only that proof can authorize a later retry. The
observed failure used a Firebase SDK fixture, not a confirmed real-Firebase
exploit. Local verification passed 1,871 API cases, the production API build,
Prisma generation/schema/helper checks, 159 mobile compatibility cases and
Flutter analyze. Disposable PostgreSQL execution passed 16 checks and actual
migration deployment. Source `3481f3f` is pushed on main and Live on Staging at
`dep-db785nvavr4c73a1cm80`; migration 17 is applied and health/readiness pass.
Exact-source CI `38452410378` passed 1,871 API and 2,189 Mobile cases plus
build/analyze/schema checks. The logo follow-up adds `await` to normalization
before resource disposal to satisfy the newer Flutter analyzer. No new APK
was installed. At that delivery, full test-inclusive TypeScript
checking retained main's 142 existing fixture errors with no new errors;
the separate local follow-up above repairs them.
This is not a Production-readiness claim.

The nullable `ManagedUploadOwner.deletionAuthorizedAt` column requires migration
`20261014003000_authorize_account_deletion` and a regenerated Prisma client
before deploying the API. Existing tombstones remain `NULL` and cannot be
automatically treated as authorized. A legacy account whose Firebase identity
is gone without proof needs verified operator recovery. This patch does not
change mobile response fields, dependencies or feature flags. See
[`2026-10-14-account-deletion-authorization.md`](../superpowers/plans/2026-10-14-account-deletion-authorization.md).

## Pending-work integration (2026-10-08)

The mobile UI cleanup is on remote `main` at `b1f793c`; its app source is
`aafd076`, verified by CI `37749129032`. The completed source integration is
`36dbaccb1d23ee46f9c970f2fdd8fff3d32b01d0`, pushed on both the integration
branch and remote `main`. Exact-source CI `37754460435` passed both Backend API
and Flutter Mobile jobs. The main-push CI intentionally skipped APK building;
the installed APK uses the separately validated local build receipt.
This integration adds bounded
owner-only Home media previews, `/ready`, graceful shutdown, evidence-only
interrupted-publish recovery, and complete coverage of mutating reads inside
the existing account mutation barrier. Relational user preparation already
exists on main in individual routes after their validation/quota gates;
the integration preserves it without adding a generic duplicate upsert.
It changes no database schema, provider
activation, dependency lock, package entitlement or Render topology.

Home requests `GET /posts?includeMedia=true&limit=3`. The API signs only owned
objects, prefers a cover, and omits unavailable URLs without hiding the post.
Older APIs still show the mobile placeholder. `/ready` probes the database and
queue, not a social provider, account connection or separate-worker heartbeat.
The memory scheduler and owner locks remain limited to one API process; unknown
publishing outcomes require reconciliation rather than automatic resending.
Case/trailing-slash variants of social/billing reads and `GET`/`HEAD`
`/uploads/:uploadId` retain the owner barrier. Upload status can reconcile
durable state, so its guard drains through response completion.

Staging API delivery completed on 2026-10-08: source
`9baa18c3483b2abd9b6f0ac619e74c00e15cbec6` (same API/runtime as tested `36dbacc`)
is Live on Render deploy `dep-db3m2g59fdbs73ecbib0`. Health/readiness return
`200`; authenticated empty-owner contracts and separate R2 image/video delivery,
range and cleanup checks pass. The checked owner has zero posts, so nonempty
native Home and two-account isolation remain unverified. Configuration is
preserved; full evidence/limits are in the integration plan linked below.

The validated Staging helper sets `POSTDEE_STAGING_BUILD=true`, showing a small
noninteractive strip above the app. Production defaults off. Windows developers
can inspect launcher paths without opening or installing anything:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\apps\mobile\tool\launch-postdee-android.ps1 -ResolveOnly
```

Omit `-ResolveOnly` to build the exact checked-out `main` through the Staging
helper and update the emulator. Pass `-AvdName PostDee_Pixel` to select this
project's AVD explicitly. The updater checks the existing package UID, version
and storage; for an adopted private volume it requires that exact mounted UUID
and uses `install -r --force-uuid` with that UUID. It does not migrate, uninstall,
clear data or retry on another volume. The build number preserves the installed
version instead of defaulting to a lower version. SDK paths come from the local
environment/configuration; the existing debug keystore and validated ignored
RevenueCat Test Store overlay remain in use. On adopted storage, use this
launcher and then `flutter attach -d emulator-5556` for debugging; raw
`flutter run` or a plain `adb install -r` can select another data location.
The Staging `run` helper refuses that unsafe Android path before installation.
Delivery/current verification is tracked in
`docs/superpowers/plans/2026-10-08-integrate-pending-main-work.md`.
The capacity roadmap in `docs/superpowers/plans/2026-07-17-scaling-roadmap.md`
is a future proposal, not enabled infrastructure or a capacity guarantee.

## Profile Link Replaces AI Editing (2026-10-05)

The active mobile navigation is Home, Calendar, Create post, Store link, and
Account. Store link opens the internal link manager; Account opens the
existing profile/settings screen. The navigation uses a full-width opaque dock
painted through the bottom safe area, rounded top corners, outline icons, and a
raised solid green upload action. Selected items use green icons/text/dots. The
center action has no visible label but retains its localized tooltip and
accessible Create post name.
Create post is a full-screen action rather than a retained tab: the composer
hides the dock and returns to the previous tab when closed. Its current
four-step flow is described under Mobile below.
This navigation-only revision is recorded in
`docs/superpowers/plans/2026-10-06-flat-bottom-navigation.md`.
The Account tab uses a compact profile and four labeled menu groups. Only the
current package is shown; all packages open in the existing paywall. Language
and display mode open selection sheets, and logout sits at the bottom.
The Channels/tools group contains the social-connection row. Profile links open
from the Store link tab, and saved caption templates are selectable in Create
post. Their former shortcuts are removed from Account.
See `docs/superpowers/plans/2026-10-07-grouped-account-ui.md` for the mobile-only
scope and verification.
Home now puts a saved-draft/new-post action before compact connection,
upcoming-post, recent-post and profile-link sections. The monthly
views/likes cards remain removed, and Home does not request
`GET /analytics/summary`. The former publish-result/post-detail analytics
actions are also removed as of 2026-11-01. AI video
editing and Subtitle Studio no longer have a product entry point, and the
paywall/profile no longer advertise editing minutes or top-ups. AI captions in
the upload flow remain available. The editing implementation and shared media
helpers below are retained as compatibility code, not an active product offer.
Since 2026-10-24 the API also stops serving it: every `/ai-edits/*` request
returns `410 AI_EDITING_RETIRED` without provider work unless the
`AI_EDITING_ENABLED=true` rollback switch is set. Real-clip AI captions now
accept only image frame keys, cap frames at 5 MiB, and return
`503 AI_MEDIA_BUSY` when two requests already hold media on the instance. See
`docs/superpowers/plans/2026-10-24-ai-editing-retirement-security-batch3.md`.

The 2026-10-30 local follow-up applies the same admission limit to legacy
caption transcription, reserves caption credits before Gemini media downloads,
and prevents a busy rejection from leaving an account-deletion blocker. Existing
pricing, fallback/refund behavior and AI-editing retirement remain unchanged.
See `docs/superpowers/plans/2026-10-30-pending-work-reconciliation.md`.

The Android main-worktree launcher now defaults to the exact `Pixel_8` AVD and
rechecks its identity before install/launch. Use `-OpenOnly` to open the existing
Staging app without rebuilding, reinstalling or force-stopping it; this mode
does not certify the installed APK as the latest main build. See `docs/STAGING.md`.

Each authenticated account keeps one profile page. The 2026-10-26 shop-link
limit candidate allows Basic/free 2, Starter 199 THB/month 7, and Pro
299 THB/month 20 enabled links per new publish/update. New draft additions count
all stored links, including disabled links, against the same plan limit.
Existing drafts are not trimmed; a previously published over-limit page stays
public unchanged until the owner next publishes a permitted enabled subset.
The compatibility storage/input ceiling remains 20. Active valid trials use
the existing effective-plan resolver; expired paid access falls back to Basic
unless another valid entitlement applies. Deploy API enforcement and additive
`subscription.maxProfileLinks` before the matching Mobile build; older clients
receive `403 LINK_IN_BIO_LINK_LIMIT_EXCEEDED` without changing the saved page.
The API is deployed to Staging at `f4f39922`; Mobile build 12060 is installed
on the test Emulator. Store/Production release and live paid-account acceptance
remain separate. See the
[plan and compatibility rules](../superpowers/plans/2026-10-26-shop-link-plan-limits.md).
The page is hosted by the existing PostDee API at
`/p/<slug>`; the app resolves the URL against its configured API domain. No
`postdee.link` domain or third-party statistics subscription is assumed.
Since 2026-10-24 a slug left by a rename or account deletion stays reserved for
30 days, so another seller cannot take over an old shared link. Only the
previous owner can reclaim it, and only after a rename. Brand and system names
(any slug containing `postdee`, `admin`, `support` and similar) cannot be
newly claimed. The app shows its existing "name already used" message. See
[`2026-10-24-link-in-bio-slug-reservation.md`](../superpowers/plans/2026-10-24-link-in-bio-slug-reservation.md). Public
pages show the store information, images, and links the owner explicitly publishes.
Draft edits remain private until Publish/Update is pressed. Publishing, copying
the confirmed URL, opening the page, and unpublishing are supported. Scheduled
post auto-updates and click analytics are not included.

All packages have the same profile customization: seven starting themes
(`minimal`, `shop`, `pastel`, `dark`, `pink`, `garden`, `cards`), separate text colors/fonts for names,
descriptions, categories, buttons and branding, per-link overrides, button
shapes, categories/order, and one featured promotion. Logo, cover, and image
backgrounds use the existing private media bucket; solid/gradient backgrounds
are also available. Draft customization stays private until Publish/Update.
The preview and public page share the same appearance contract and palettes.
Product cards/prices are not part of this release.

The 2026-10-07 decoration expansion adds pink pastel, cottage garden and lavender
storefront link cards. A collapsed `ลูกเล่น` group controls background movement,
link entrance, a featured-button lift and heart/flower/sparkle decorations.
Reduced-motion settings disable animations. The four earlier presets remain still by default. Cards
contain existing outbound links, not product inventory or prices. Free-position
dragging and animated media uploads are not included. No paid provider, dependency,
flag or schema change is required. Deploy the API theme/optional-effects contract
before distributing the new mobile build; older mobile builds need updating to
read the new theme IDs. The feature was pushed and deployed to Staging at
`8d96ea66d8086c66bf800920871ac5d71c65b209` on 2026-10-07; API and Mobile CI
passed on that exact commit. Deployment and remaining verification limits are in
`docs/superpowers/plans/2026-10-07-profile-themes-motion.md`.

The original 2026-10-07 profile customization revision added 100 layout/style
templates in five categories (minimal, cute/pastel, nature/warm, luxury/premium,
creative/colorful),
twenty per category. The Mobile decoration picker now offers only the twenty
minimal (`เรียบง่าย`) templates (2026-10-26 candidate), with the other category
controls and legacy-theme chooser hidden. Preview and explicit apply remain.
All 100 catalog IDs and seven legacy theme IDs remain supported for existing
drafts, saved appearances, native/public rendering and API compatibility.
Opening the picker does not convert an existing appearance; it changes only
when the owner explicitly applies a template. This picker-only change needs
an updated Mobile build, with no API, migration, configuration or entitlement
change. The visitor/preview pause buttons remain removed; owner effects
controls and OS reduced motion remain.
The original shared catalog and nullable version-1 `templateId` required API
delivery before Mobile, without a schema migration. The earlier API silently drops the
new template selection; older clients sending a complete appearance without
`templateId` can clear it. Update clients before editing new-template profiles.
That original revision was pushed at `fc087c4119cd46503c569879e61cddf99e402fb2` and
deployed to Staging on 2026-10-07 at 16:18:19 GMT+7. Exact-commit CI passed
1,469 API tests and 1,422 Flutter tests; the running service also validated and
rendered all 100 templates in a read-only check. The matching Android Staging
APK was installed with existing account/draft data preserved. Delivery evidence
and verification limits:
`docs/superpowers/plans/2026-10-07-profile-template-categories.md`.

The subsequent Pinterest-inspired composition revision is **delivered to the
Staging API and installed on the Android emulator**. On 2026-10-07 the user accepted all fifteen
short-page directions A1–E3 and asked to expand them into one hundred choices.
Each category now has twenty different `layout.composition` values, replacing
the earlier five-header/four-button variation model. All hundred published
template IDs, appearance version 1, seven legacy themes, editable content and
custom styling remain supported. The chooser uses scaled instances of the real
native page renderer instead of schematic thumbnails; the selected preview
uses the owner's draft before explicit apply/publication.

This local revision bundles eight ImageGen raster decorations in
`apps/api/assets/profile-decorations` and
`apps/mobile/assets/images/profile_decorations`. The read-only allowlisted
`GET /profile-decorations/:file` serves local PNGs with one-day public caching
and nosniff; Pinterest is visual inspiration, never a runtime image source or
API dependency. Public HTML and Mobile share the generated catalog and matching
composition strategies. Pages remain short lists of existing links, with no
product or multi-section website builder. No database migration, credentials,
new provider or dependency is introduced, and the hundred brand-logo assets
remain unchanged. Pre-integration local checks passed: 1,555 API tests, 1,499
Flutter tests, analysis, API build/schema checks and the pre-integration Staging
debug APK build; that APK is not the combined release artifact.
Browser/IAB checks cover all hundred pages at 320px and native captures cover
all twenty structures. Initial integrated source `9c7fa74` preserves the latest
Account UI from `main` (`ebc9c47`) and the live four-step composer (`550f73a`).
Exact-source CI run `37623591224` passes 1,555 API and 1,556 Flutter tests plus
analysis/build/schema/audit checks. Render deployment `dep-db342ek9v7es73astung`
became Live; read-only runtime fixtures verify 100 stable IDs, five groups of twenty
compositions, eight PNGs and seven legacy themes. No migration is added.
Windows Flutter-tool startup prevented a new local build; opt-in manual CI
`37627939566` built the exact `9c7fa74` APK with Flutter 3.47.6 / Dart 3.13.5
after passing the same checks. Its tracked Staging example matches all nine
local configuration values. The APK was re-signed locally with the existing
debug key and installed in-place on emulator-5556. Installed bytes match the
verified artifact, and account/draft/preference fingerprints remain unchanged.
Keys and private JSON stay local. Provisional native QA opens/cancels all fifteen
accepted base previews, confirms five groups of twenty, and opens Account and
the four-step composer without changing the saved account/draft. It exposed
logo clipping in a tall gallery frame: a follow-up uses centered `contain` for
uploaded shop logos across all new compositions, retaining frame geometry and
cover/background-photo cropping. Correction source
`ae65b9d5eacddf6f9cf000bdb4efb44b4e82b3e0` passes exact-source CI
`37633935019` (104 API files / 1,556 tests; Flutter analyze / 1,559 tests;
Staging APK build). It is Live on `dep-db35c71srm7s73e5sf1g`; read-only compiled
fixtures confirm 100 centered contain-fit logos, retained IDs, cover cropping
and eight PNGs. Its separately verified/re-signed APK is installed in place on
emulator-5556 with the stored account/draft/preferences unchanged immediately
after installation. The initial `9c7fa74` APK receipt above is historical.
Public Staging browser/owned-image, iOS and physical-device checks remain
unverified. Signing keys and private configuration remain local.
Current delivery evidence and visual adaptations are recorded in the same plan.

The 2026-10-06 mobile revision opens the internal link manager for both new and
existing profiles. It shows the shop identity, separate Store information,
Appearance, and Preview actions, a primary Add link button above the list, and
cards for editing, visibility and drag ordering. The existing move up/down,
featured-promotion and delete menu actions remain available. Store information,
theme customization and review open as separate views; the manager does not
replace or redesign the public page. Advanced options retain their values.
The footer exposes Save draft and review, with Publish/Update kept as an explicit
action in review. Confirmed publication returns to the manager. Copy/open uses
only the confirmed public URL; status refresh and unpublishing remain available.
At that 2026-10-06 revision the mobile draft held at most 20 links, including
disabled links, and published only enabled links. The 2026-10-26 plan-limit
candidate retains that hard compatibility ceiling while limiting new additions
and the next publish to Basic 2 / Starter 7 / Pro 20; existing drafts remain
editable without deletion. At that earlier revision drafts saved explicitly;
the later system audit adds owner-scoped serialized local autosave. Publication
still requires the explicit review action.
This revision requires no API/schema/configuration change. All 1,132 Flutter
tests, analysis, the Staging debug build and native Android emulator checks pass.
Evidence and remaining device/server limits are recorded in
`docs/superpowers/plans/2026-10-06-link-manager-ui.md`;
the earlier wizard's evidence remains in its dated plan.

The URL-title follow-up fills an empty link title from a recognized platform
name or the destination hostname. Generated titles follow URL changes until
the user enters a custom title; existing saved titles are preserved. Suggestions
use local URL rules only, without fetching page metadata or calling AI. The
follow-up passes 1,144 Flutter tests, analysis, the Staging debug build and native
Android emulator checks, with evidence and limits in the same plan. The earlier
verification above records the manager before this follow-up.

The 2026-10-06 platform-logo follow-up uses the same bundled full-color marks
for YouTube, Shopee, Lazada, LINE, TikTok, Instagram, Facebook, Messenger,
WhatsApp and Google Maps in mobile link
cards, the mobile preview and public pages. Marks occupy a transparent 40 x 40 slot.
Trusted source bounds fit the visible artwork's longest side to 40 and center it,
preserving its original aspect ratio and colors; this avoids shrinking marks
with large transparent canvases. All ten platforms have explicit bounds.
Website, email and telephone destinations use decorative vector icons;
manual generic-link and brand overrides remain available. Unknown HTTP(S)
destinations use the website icon. Draft/publication behavior remains unchanged.
The API serves only these ten PNGs at
`/profile-platforms/:file` from the page origin under the existing self-only CSP.
The earlier background correction uses the official transparent YouTube PNG and removes
the added white frame fill; original white elements inside marks stay intact.
Public YouTube images use `/profile-platforms/youtube.png?v=2` to bypass the
previous image cache. Other six files are unchanged.
The size-normalization follow-up changes display geometry only: all seven PNGs
retain their exact bytes, original white/colored artwork and public asset URLs.
Only transparent margins may fall outside the slot; visible content is retained.
Deploy the API with `apps/api/assets/profile-platforms` to update existing
published pages without republishing; this follow-up needs no database migration.
Verification and delivery status are recorded separately in
`docs/superpowers/plans/2026-10-06-profile-platform-logos.md`.

The contact expansion recognizes Messenger, WhatsApp and trusted Google Maps
domains/paths locally, without fetching linked pages or calling an AI/provider.
Empty titles are suggested as `Messenger`, `WhatsApp`, `Google Maps`,
`ส่งอีเมล` or `โทรหาร้าน`; custom titles and the hostname fallback remain intact.
The mobile destination field also accepts a plain email address or a phone
number (optional `+`, 7–15 digits), then normalizes it to `mailto:` or `tel:`
before saving/publishing; users do not have to enter those prefixes themselves.
Alongside existing credential-free HTTP(S), links may use a single plain ASCII
`mailto:` address without query, fragment, percent encoding or multiple recipients,
or `tel:` with an optional leading `+` and 7–15 digits. Other URI schemes and
malformed contact destinations remain rejected. These are outbound contact
links, not chat, maps, email or telephony integrations. The app lets the visitor's
installed software handle the selected destination.
Deploy the updated API/assets before distributing the new mobile build: older
APIs reject the added icon values and `mailto:`/`tel:` destinations. Existing
HTTP(S) links and icon values remain valid. This expansion changes the profile
URL/icon contract but adds no schema, database migration, dependency, package
benefit, environment flag or paid-provider call. Its verification/release status
is tracked in the same platform-logo plan; earlier test totals above are historical.

The 2026-10-07 global-logo expansion provides **100 brand logos in total**:
the ten existing marks plus 90 additional destinations associated with China,
Korea, Japan, India, Southeast Asia, Europe, the Americas and global services.
This is a curated selection, not a ranking of the world's 100 largest apps.
Website, email, telephone, generic link and automatic-selection values do not
count as brand logos. In Mobile, one searchable picker finds logos by brand
name, alias and country; recognized URLs suggest a platform name only when the
user has not supplied a custom button title. Existing manual overrides, contact
validation, draft/publication behavior and the 20-link limit are preserved.

`shared/profile-platforms.json` is the common catalogue for domains, display
names, search aliases, sources, PNG hashes and audited visible bounds. Its
generator produces the TypeScript/Dart catalogues; the generator's `--check`
mode checks generated output and the 100 API/Mobile asset copies for parity.
Both surfaces retain transparent 40 x 40 display slots, original proportions
and colors. No extra white badge is added; any original app-icon background
and visible white artwork remain intact. Public `/profile-platforms/:file`
accepts exactly the 100 bundled PNG filenames. No runtime vendor-logo fetching,
paid API, provider integration, dependency, feature flag, schema or migration is
added. Deploy API/assets before distributing Mobile because older APIs reject
the new icon IDs. Current verification and release status are tracked in
`docs/superpowers/plans/2026-10-07-global-profile-platform-logos.md`;
earlier release results above do not verify this expansion.

Migration `20261005193000_customize_link_in_bio_profile` adds nullable appearance
JSON and owner-scoped image metadata. Old profiles use the original cream/green
defaults; clients omitting the entire appearance object can publish links
without overwriting customization. Old clients sending a complete appearance
do not preserve fields they do not understand.
Deploy the generated Prisma client, migration, API and bundled font assets
before distributing the new mobile build. Staging now runs this migration/API
at `9195211f16519fd58c9cc01d6949dd8486190d01`; real logo upload and authenticated
image reload after restarting the app passed. Public page/image and unpublishing
checks remain unverified for this customization release. The user deferred live
browser and R2 lifecycle checks after access was blocked. See the dated verification in
`docs/superpowers/plans/2026-10-05-profile-page-customization.md`.

The 2026-10-13 mobile logo-positioning follow-up lets the owner drag and zoom
the chosen shop image inside a circular preview before confirming it. Both
shop information and decoration use the same crop flow; cancel retains the
previous logo and draft. Export produces a bounded square PNG through the
existing owned-image upload contract. Delivery verification is recorded in
`docs/superpowers/plans/2026-10-13-shop-logo-position-main.md`.

Production persistence uses `POST_STORE=prisma` and the additive LinkInBioProfile
migration. In-memory mode is local scaffolding and loses pages when restarted.
Deploy the API and run its migrations before shipping the mobile build. This
change is deployed on the existing Staging service; Production remains unchanged
and no new domain was registered. Hosting/database availability and their
existing costs still apply.
