# Direct TikTok publishing through PostDee's own TikTok app

Date: 2026-11-26. Baseline: `origin/main` 4bf63c4a. Status: owner approved the plan and step 1
("Start step 1", 2026-11-26); step 1 (API foundation) is the first PR. Steps 2-7 open.

## Why

The owner chose to post to TikTok through PostDee's own TikTok for Developers app
("PostDee", client key `awtsuttnhf1xwn8y`, app id 7710410180290578453) instead of
PostProxy's shared TikTok app. Gains over the PostProxy path:

- Real `creator_info`: the member sees their own privacy choices (PostProxy's
  TikTok path is public-only and its inbox drafts drop the caption).
- Inbox drafts keep working the TikTok way, Direct Post supports every privacy level
  TikTok offers the creator.
- TikTok stops depending on PostProxy's audit and support answers.

YouTube, Instagram and Facebook stay on PostProxy. The TikTok app review cannot be
submitted until this integration exists, because the review needs a Sandbox demo video
of the real flow.

## Current code (facts, origin/main)

- One publisher for all platforms: `SOCIAL_PUBLISHER` (`apps/api/src/config/env.ts:27,567`),
  recorded per post (`Post.publishProvider`, `postStore.ts:78`) and per connection
  (`SocialConnection.provider`, `socialConnectionStore.ts:44`). No per-platform routing.
- No OAuth token storage and no at-rest encryption helper anywhere in the API.
- Connect flow: app asks `POST /social-connections/:platform/connect`, opens the provider
  URL in the TikTok app / Custom Tab, provider returns to an API route that 302s to
  `postdee[-staging]://social-connect/return` (`socialConnectionRoutes.ts:509-538`).
- PostProxy publishing is an outbox (`PlatformPublish.provider*` columns,
  `platformPublishStore.ts:81-130`) with webhooks, a reconciler, refunds and one push
  (`postProxyPublishing.ts`).
- TikTok types already use raw TikTok shapes and are reusable: `TikTokCreatorInfo` +
  parser (`postPeerTikTokClient.ts:4-70`), `TikTokDirectPostSettings`
  (`platformSettings.ts:4-31`), `validateTikTokDirectSettings`, connection revision,
  `GET /social-connections/TIKTOK/publishing-options`, and the mobile
  `tiktok_publishing_settings_sheet.dart` in its non-public-only mode.
- Videos live in private R2; providers get presigned R2 URLs (R2 host, not a PostDee
  domain). 7-day media retention after a post finishes.

## TikTok rules that shape the design (official docs, read 2026-11-26)

- OAuth web: `https://www.tiktok.com/v2/auth/authorize/`, static https `redirect_uri`
  (no query string), `state`. Token `POST https://open.tiktokapis.com/v2/oauth/token/`.
  Access token 2 h, refresh token 180 days and **rotates on every refresh** (store the new
  one each time). Revoke `POST /v2/oauth/revoke/`.
- Android Login Kit SDK needs PKCE and an https App Link redirect; PostDee has no App
  Links today. The web flow in a Custom Tab matches the existing connect pattern.
  Whether TikTok accepts the web flow for an Android-only app is **unconfirmed**; the
  app registration must add the Web platform (website https://postdee.link) for it.
- Scopes: `user.info.basic`, `video.publish` (Direct Post + creator info),
  `video.upload` (inbox draft).
- Direct Post: `creator_info/query` (20/min/user) before showing the settings,
  `video/init` (6/min/user) with `post_info` + `source_info`. `PULL_FROM_URL` needs a
  verified domain or URL prefix, https, **no redirects**, reachable for 1 h.
  postdee.link is already verified as a Domain (TXT record added 2026-11-26), which also
  covers subdomains. `FILE_UPLOAD` chunks are 5-64 MB, upload URL valid 1 h.
- Status: `status/fetch` (30/min/user) and app webhooks `post.publish.*`.
- **Unaudited app: SELF_ONLY only, the posting account must be private, at most 5 users
  per 24 h.** Public posting needs the audit.
- App review needs: the app published on Google Play (the listing is not public yet:
  `play.google.com/store/apps/details?id=com.postdee.postdee_mobile` answers 404),
  package + MD5 signatures (filled), a Sandbox demo video that starts by opening the app.
- Content Sharing Guidelines: show creator nickname; privacy picker with **no default**;
  comment/duet/stitch off by default and greyed when creator_info disables them;
  commercial content toggle with the two label texts; Music Usage Confirmation
  declaration before Post; tell the member processing can take minutes.

## Design

### Switch
New `TIKTOK_PUBLISHER=postproxy|direct` (default `postproxy`, so nothing changes until it
is set). `direct` needs `TIKTOK_CLIENT_KEY`, `TIKTOK_CLIENT_SECRET`,
`TIKTOK_TOKEN_KEY` (32-byte base64 for AES-256-GCM), `TIKTOK_REDIRECT_URI`,
`TIKTOK_WEBHOOK_SECRET` (if TikTok signs webhooks; otherwise status polling only).
Boot refuses `direct` with any of them missing. Rollback = set it back to `postproxy`
(members reconnect TikTok).

### Connections
- `SocialConnectionProvider` gains `TIKTOK`; `PostPublishProvider` gains `TIKTOK`.
- New table `TikTokCredential` (one per connection): `openId`, encrypted access and
  refresh tokens (AES-256-GCM, random IV, key version), `accessExpiresAt`,
  `refreshExpiresAt`, `scopes`. Never returned by any route, never logged.
- Connect: reuse `SocialConnectAttempt`. `state` = attempt return token. Callback
  `GET /social-connections/tiktok/callback` exchanges the code, fetches the profile
  (`user.info.basic`), saves connection + credential, then 302s to the existing
  `postdee[-staging]://social-connect/return`. The postdee.link host must let this path
  through if the redirect URI lives there; otherwise use the API host
  (decide with the owner: the redirect URI is registered in the portal).
- Token use: refresh when access expires within 5 min; save the rotated refresh token
  in the same transaction; one refresh at a time per connection (row lock).
- Refresh sweeper (daily, `BackgroundJobCursor`) refreshes credentials whose refresh
  token expires within 30 days, so idle members do not silently lose TikTok.
- `auth_removed` / `invalid_grant` -> connection `reconnectRequired`, waiting TikTok
  posts fail with a refund and the existing reconnect notice.
- Disconnect, transfer, account deletion and the operator deletion revoke the token
  (best effort, logged) and delete the credential.

### Publishing (we own the schedule)
- Same outbox shape as PostProxy: `ensurePending` at post creation, a runner that sends
  rows whose time has come (PostProxy held the time for us; TikTok does not).
- Before `init`: refresh token if needed, call `creator_info` again, refuse if the chosen
  privacy is no longer offered or the clip is longer than `max_video_post_duration_sec`
  (refund, clear message), same revision check as today.
- Media: `PULL_FROM_URL` from a short-lived signed media route on a verified host
  (e.g. `https://postdee.link/m/<token>`), streaming the R2 object with no redirect.
  Fallback if streaming through Render proves too slow: `FILE_UPLOAD` from the worker in
  5-64 MB chunks. Measure on Staging first (Render bandwidth and the 1 h window).
- Inbox draft (`INBOX_DRAFT`): `inbox/video/init` with `video.upload`.
- Results: TikTok webhooks (dedupe in `ProviderWebhookEvent` with provider `TIKTOK`) and
  a reconciler polling `status/fetch` for rows without a final state. Map
  `PUBLISH_COMPLETE` -> published, `SEND_TO_USER_INBOX` -> draft delivered,
  `FAILED` + `fail_reason` -> failed (refund when TikTok never received the post, per the
  owner's 2026-11-23 refund rule). Reuse the settler for refunds and the single push.
- Rate limits: one init per user per 10 s queue spacing; 429 -> retry with backoff;
  `spam_risk_too_many_posts` -> fail with the daily-limit message.
- Edit/cancel/publish-now keep today's rules for posts not yet sent; once `init` is
  accepted the post cannot be changed (TikTok has no cancel API).

### Mobile
- Connect: allowlist the TikTok authorize host (tiktok.com is already allowed).
- Publishing options come from real creator info: creator nickname, privacy picker with
  no default, toggles off by default and greyed when disabled, commercial content
  disclosure + label texts, Music Usage Confirmation line before Post.
- While unaudited, the API sends only `SELF_ONLY` in the offered options and the sheet
  says posts stay private until TikTok approves PostDee.

## Delivery steps (one PR each, all behind `TIKTOK_PUBLISHER=direct`)

1. API foundation: config + boot guards, AES-GCM token box, TikTok client (oauth,
   user info, creator info, init, inbox init, status, revoke) with a fake, migration for
   `TikTokCredential` + enum values. Inert.
2. API connections: connect + callback, refresh on use, refresh sweeper, revoke on
   disconnect/transfer/account deletion, publishing-options from real creator info.
3. API publishing: outbox runner with our own due time, signed media route, webhook
   route + reconciler, settle/refund/push, schedule guard parity.
4. Mobile: settings sheet direct mode (no default privacy, unaudited notice, consent
   text), connect launcher, copy in th/en/vi/tl.
5. Docs (API.md, ARCHITECTURE.md, README, ROADMAP, RENDER_ENVIRONMENT_KEYS, skills) and
   regression tests for the PostProxy path staying unchanged by default.
6. Staging: owner sets the Sandbox keys + switch, Sandbox target users added, real
   SELF_ONLY Direct Post and inbox draft on a private test account
   (`postdee-publish-e2e`), then the owner records the demo video.
7. Review: Google Play listing public, submit the TikTok app with the video; after the
   audit, lift the SELF_ONLY limit; Production switch only on owner OK.

## Step 2 design (connections, 2026-11-26)

Decisions made while reading the connect code on main 9f44d9ca:

- **Active provider per platform.** With `TIKTOK_PUBLISHER=direct` (always with
  `SOCIAL_PUBLISHER=postproxy`) TikTok connections are active only with
  `provider = 'TIKTOK'` and a stored `TikTokCredential`; TikTok rows saved through
  PostProxy (or with no credential) read as `reconnectRequired`. YouTube, Instagram and
  Facebook keep the PostProxy rules. One helper decides this for every reader
  (connections payload, readiness, target resolver).
- **Connection row:** `provider 'TIKTOK'`, `postPeerAccountId 'tiktok:<open_id>'`,
  `externalAccountId <open_id>`, `displayName` from `user.info.basic`.
- **Connect** (`POST /social-connections/TIKTOK/connect`): same nonce attempt as today
  with `provider 'TIKTOK'`, `profileId 'tiktok-direct'`, `returnTokenHash` = sha256 of a
  random 43-char `state`. The answer is the TikTok authorize URL (scopes
  `user.info.basic,video.publish,video.upload`, web Login Kit, no PKCE).
- **Callback** `GET /social-connections/tiktok/callback` (public, rate limited, the
  path `TIKTOK_REDIRECT_URI` must end in, allowed on the postdee.link host too): never
  completes anything. It seals the `code` (token box, context bound to the return token
  hash) into the attempt's provider result, or records `access_denied` as abandoned, then
  302s to the app return target (or the bilingual "return to the app" page).
- **Refresh with the nonce** (authenticated, the only place that completes): opens the
  code, exchanges it, requires all three scopes, reads the profile, and completes the
  attempt and the sealed credential in one store call. Concurrent refreshes of one nonce
  coalesce in-process. A TikTok account another member holds answers
  `SOCIAL_ACCOUNT_ALREADY_LINKED` with `transferAvailable: false` (transfer for direct
  TikTok is a follow-up) and the fresh token is revoked.
- **Tokens:** sealed with context `tiktok-access|refresh:<userId>:<openId>`. Access
  tokens refresh when they expire within 5 minutes, one refresh per connection at a time,
  the rotated refresh token saved with a compare-and-swap. `invalid_grant` deletes the
  credential (the slot reads `reconnectRequired`). A 12-hourly sweeper refreshes
  credentials whose refresh token expires within 30 days.
- **Revoke** (best effort, logged without secrets): disconnect, slot replaced by
  another account, account deletion (member and operator paths).
- **Publishing options:** real `creator_info` for direct connections. While
  `TIKTOK_APP_AUDITED` is not `true` (new switch, default false) only `SELF_ONLY` is
  offered, because TikTok refuses anything else from an unaudited app.
- **Posting stays closed until step 3:** a post to a direct TikTok connection is refused
  before anything is charged or stored (`TIKTOK_PUBLISHING_UNAVAILABLE`).

## Step 3 design (publishing, 2026-11-26)

Status 2026-11-29: step 3 built on `claude/tiktok-direct-publish-v2` (from main
44df6847), PR pending; not on Staging, no real TikTok Sandbox test yet.
Migration `20261129120000_tiktok_direct_delivery`. Built as designed below,
with these notes: posts keep PostProxy's change windows (6 minutes before the
time) for TikTok rows too; an accepted TikTok row's post reports the held
rules (`cancelClosesSecondsBefore: 300`, all closed since TikTok accepts at the
time); a result check whose tokens are gone ends as unconfirmed without a
refund; the TikTok work runs inside the scheduler poll (at most two owners'
uploads at once).

Decisions made while reading the PostProxy outbox on main d677f03f:

- **Row marker, not a new post provider.** Posts may hold several platforms, so the
  route is per platform row: an additive nullable `PlatformPublish.deliveryProvider`
  column, `'TIKTOK'` on TikTok rows created while `TIKTOK_PUBLISHER=direct` and the
  post's TikTok connection is a direct one. Null keeps today's meaning (the post's
  provider). PostProxy create, result-check, guard and sync code skip `TIKTOK` rows; the
  PostProxy 24-hour create give-up still covers them, so after a rollback they fail with
  a refund instead of waiting forever. Rows already handed to PostProxy before the switch
  keep finishing through PostProxy.
- **We hold the schedule.** A TikTok row waits in the outbox until its due time
  (`providerNextAttemptAt = providerDueAt`). Right before sending, the runner repeats the
  PostProxy checks (plan for scheduled posts, account set lock, active direct
  connection) and re-reads `creator_info` (chosen privacy still offered, SELF_ONLY only
  while `TIKTOK_APP_AUDITED` is not true, clip not longer than
  `max_video_post_duration_sec`).
- **Media by FILE_UPLOAD**, streamed from R2: the runner reads the object size and then
  10 MB ranges through a short-lived signed GET and PUTs each range to TikTok's upload
  URL. No public media route; memory stays bounded. (`PULL_FROM_URL` would need the
  file on a verified host without redirects, and signed R2 URLs are on R2's host.)
- **One send per row:** `init` (Direct Post or inbox) -> `markAccepted` compare-and-set
  with TikTok's `publish_id` (a second instance that loses never uploads, so its
  dangling init never publishes) -> upload. An upload that fails is requeued with a new
  generation (TikTok only publishes a complete upload, so nothing is posted twice).
- **Results by polling** `status/fetch`: 1 minute after the upload, then every
  2 minutes for 20 minutes, then every 10 minutes, giving up after 72 hours.
  `PUBLISH_COMPLETE` -> published (public post id when TikTok gives one),
  `SEND_TO_USER_INBOX` -> delivered as a TikTok draft, `FAILED` -> failed with the
  TikTok reason kept internal. A row still in `PROCESSING_UPLOAD` 2 hours after
  acceptance (upload URL expired) is requeued. TikTok webhooks are a later step.
- **Refunds** follow the owner's 2026-11-23 rule: refundable when TikTok never got the
  post (local preparation, reconnect needed, plan or lock, init refusals such as the
  daily limit or an unaudited-app refusal, the 24-hour give-up); not after TikTok
  processed and rejected the upload.
- **Changes:** a TikTok row not yet sent can be edited, rescheduled, published now or
  cancelled locally; once sent it cannot change (TikTok has no cancel), and the post's
  change rules say so.
- **Opens posting:** the step 2 `TIKTOK_PUBLISHING_UNAVAILABLE` refusal goes away for
  direct connections, and `POST /posts` checks TikTok Direct Post settings against the
  real creator info.

## Step 4 design (mobile, 2026-11-29)

Status 2026-11-29: step 4 built on `claude/tiktok-direct-mobile` (from main
ad40881f), PR pending; no device or TikTok Sandbox check yet. Built as designed
below. Notes: "privacy no longer offered" and "result could not be confirmed"
reuse server messages the app already translated (`TikTok publishing options
changed...`, `Publishing result could not be confirmed...`), so only the daily
limit is a new result message. Any TikTok web authorize URL
(`tiktok.com/v2/auth/authorize`) skips the installed-app step on Android and
iPhone; no Kotlin change was needed (the Custom Tab is pinned to the browser
package).

The TikTok settings sheet from the PostPeer era already has the non-public-only mode
TikTok's guidelines ask for (creator nickname, privacy list from creator info with no
default, interaction toggles, commercial content, music confirmation), and the app
already reads `directPostPublicOnly` / `inboxDraftCaptionIncluded`. Step 4 adds only:

- **API:** `GET /social-connections/TIKTOK/publishing-options` adds
  `privateOnlyUntilReview: true` for direct connections while `TIKTOK_APP_AUDITED` is not
  `true` (absent otherwise), so the app can explain why only "Only me" is offered.
- **Sheet notice:** with that flag, a short notice above the privacy picker: posts stay
  visible only to the creator until TikTok approves PostDee, and TikTok needs the account
  set to private meanwhile. Same look as the sheet's existing notices.
- **Connect:** the TikTok authorize page (`https://www.tiktok.com/v2/auth/authorize/`)
  opens in the in-app browser tab, never handed to the TikTok app (which would not return
  to our callback), and the return to the app completes as for other platforms.
- **Messages in every UI language** (registry in `docs/ADDING_A_UI_LANGUAGE.md`):
  `SOCIAL_TIKTOK_PERMISSIONS_MISSING` on connect, and the new direct-publishing result
  messages (TikTok daily posting limit, privacy no longer offered, result could not be
  confirmed) wherever the app maps known server messages.

## Owner steps (cannot be done by Claude)

- TikTok portal: add Login Kit + Content Posting API (Direct Post on), scopes, the Web
  platform with the redirect URI, the webhook URL; create a Sandbox and add target users
  (each must log in); paste the Sandbox client secret into Render Staging env vars
  (env var change = owner approval).
- Google Play: make the production listing public before the TikTok review.
- Record the Sandbox demo video (start by opening the app).

## Risks / open questions

- Web OAuth for an Android-only app may be questioned in review; fallback is the
  TikTok Android SDK + App Links (bigger mobile change).
- Streaming videos through Render (0.1 CPU) for `PULL_FROM_URL`; measure.
- Unaudited limits (5 users/day, private accounts only) block real customers until the
  audit passes; keep PostProxy TikTok for customers until then.
- Existing PostProxy TikTok connections must reconnect when the switch flips.
