# Switch social publishing from PostPeer to PostProxy

Date: 2026-11-22. Baseline: `origin/main` 4d508c69. Branch: `claude/postproxy-switch`.
Status (2026-11-23): step 1 merged (PR #265, main 0531e955); steps 2–4 built and reviewed (PRs #267, #275, #277; #277 contains the other two and merges them). Step 7 docs and skills: branch `claude/postproxy-followups`. No environment runs `SOCIAL_PUBLISHER=postproxy` yet. Step 5 waits for the owner's store products; step 6 (TikTok Direct Post, answered by the owner's live test on 2026-11-23, see §7) is built on `claude/postproxy-tiktok-direct` (local, not merged); step 8 waits for the owner's PostProxy purchase and API key.

## Goal

The owner's decisions (2026-11-22):

1. Replace PostPeer with PostProxy (postproxy.dev) for connecting customers' TikTok, YouTube, Instagram and Facebook Page accounts and for posting.
2. Let PostProxy hold the schedule and publish at the scheduled time. Our scheduler no longer sends posts at the due time.
3. Extra account sets become paid monthly add-ons: the first bought set costs 99 THB, the second 89 THB, and each later set 79 THB. A customer has at most 10 sets in total. Plans keep the sets they include today (BASIC 1, STARTER 1, PRO 2, BUSINESS 3). Bought sets count after those. BASIC cannot buy sets.
4. Automatically delete the PostProxy profile groups of customers who stopped using PostDee, so we do not pay for them every month (rules below).
5. Analytics comes later and is out of scope. Social post analytics stays retired (see AGENTS.md).

Why the move works for the original problem: PostPeer caps YouTube at 150 uploads per day on our Standard plan. PostProxy support (chat on 2026-11-20) said PostProxy imposes no limits of its own, retries YouTube quota/rate errors, and copies media into its own storage when a post is created. If the Google quota ever binds, PostProxy supports bring-your-own Google credentials for YouTube.

## PostProxy facts this plan relies on

From the API spec (`https://postproxy.dev/openapi.json`, version 2026-09-21), the reference pages and the support chat.

- Auth: `Authorization: Bearer <key>`. Keys are live or sandbox. Group-scoped keys exist; we use one account-wide key on the server only. The key never goes to the app.
- Profile group = one tenant. A group holds at most one profile per platform. Billing is per group with at least one connected profile, prorated on add and credited on removal. Expired connections still count.
  - Business: $49/month including 20 groups, then $2 (21–50), $1.75 (51–100), $1.50 (101–250), $1.25 (251+). Custom plan from 500 groups: $699 plus $0.97 per extra group. Promo code `3M20` = 20% off the first month.
- Connect: `POST /api/profile_groups/:id/initialize_connection {platform, redirect_url, refresh_connection?, onboarding?}` returns `{url}`. After OAuth the browser goes to `redirect_url` with `?id=<profileId>&platform_id=…`, or `?failure=true&error_code=user_abandoned|account_is_already_connected|update_failed`. `refresh_connection: true` re-authorizes the same account in place (same profile id).
- Profiles: `GET /api/profiles?profile_group_id=`, `DELETE /api/profiles/:id`. `Profile.status` is `active | expired | inactive`.
- Facebook Pages are "placements": `GET /api/profiles/:id/placements`; a post needs `platforms.facebook.page_id` (the placement `external_id`). Placements sync in the background after connecting (`placements_sync_status`).
- Groups: `POST /api/profile_groups {profile_group:{name}}`, `DELETE /api/profile_groups/:id` (also deletes its profiles).
- Posts: `POST /api/posts {post:{body, scheduled_at?, draft?}, profiles:[ids], media:[url], platforms:{…}, profile_group_id}` with an `Idempotency-Key` header (kept 24 h; a replay returns the original response).
  - `PATCH /api/posts/:id` fully updates a scheduled post only until 5 minutes before its time.
  - `DELETE /api/posts/:id` removes the post (soft delete; media cleaned later). Without `delete_on_platform` nothing is removed from the social platform.
  - `GET /api/posts/:id` returns per-platform `status` (`processing | published | failed | …`), `error`, `error_details`, `permalink`.
- Webhooks: `POST /api/webhooks {url (https), events, description}` returns a secret once. Headers `X-Postproxy-Event`, `X-Postproxy-Delivery` (`whevt_…`), `X-Postproxy-Signature: t=<ts>,v1=<hex>` = HMAC-SHA256 of `<ts>.<raw body>`. Up to 5 attempts (immediate, 1 min, 5 min, 30 min, 2 h); reply 2xx within 30 s.
  - Events used: `platform_post.published`, `platform_post.failed`, `platform_post.failed_waiting_for_retry`, `media.failed`, `post.processed`, `profile.connected`, `profile.disconnected`.
  - `platform_post.published` has `post_id`, `profile_id`, `platform_id` but no permalink, so we read `GET /api/posts/:id` for it.
- If our PostProxy subscription stops, or a profile is disconnected, scheduled posts are not sent. Missed posts do not burst out on reconnect.
- Platform parameters we map (from the platform reference pages):
  - TikTok: `privacy_status`, `disable_comment`, `disable_duet`, `disable_stitch` (all default true), `brand_content_toggle`, `brand_organic_toggle`, `made_with_ai`, `upload_as_draft`. No creator-info endpoint exists in the spec.
  - YouTube: `title`, `privacy_status`, `made_for_kids`, `category_id`, `contains_synthetic_media`.
  - Instagram Reel: `format: "reel"`, `share_to_feed`, `made_with_ai`, `cover_url`, `thumb_offset`.
  - Facebook Reel: `format: "reel"`, `page_id`, `title`. No Page draft option (only PostProxy's own `post.draft`). Reels are 3–90 s.

Open questions sent to PostProxy on 2026-11-22 (chat): TikTok creator info, TikTok audit status for public Direct Post, error behaviour for disallowed TikTok options, Facebook draft Reels, and whether two TikTok accounts for one customer need two groups.

## Design

### 1. Provider switch and rollback

- Add `SOCIAL_PUBLISHER=postproxy` next to `mock | disabled | postpeer`. New env vars: `POSTPROXY_API_KEY` (secret), `POSTPROXY_API_BASE_URL` (default `https://api.postproxy.dev`, to confirm), `POSTPROXY_WEBHOOK_SECRET` (secret), `PUBLIC_API_BASE_URL` (our public API origin, used for the connect return URL).
- Production guard: `postproxy` requires the key and webhook secret, and refuses any `POSTPEER_*_ACCOUNT_ID`.
- PostPeer code stays until Production has run on PostProxy for a while, so a rollback is one env change. A later PR removes it.

### 2. Data model (one migration, additive)

- `SocialConnection`: add `provider` (`POSTPEER | POSTPROXY`, default `POSTPEER`). The field `postPeerAccountId` keeps its name and holds the PostProxy profile id for PostProxy rows; the rename waits for the PostPeer-removal PR. Rows from the other provider are treated as "reconnect needed".
- New `PostProxyProfileGroup` (`userId`, `setNumber`, `groupId` unique, `createdAt`); PK `(userId, setNumber)`. One PostProxy group per account set. Cleanup fields come with step 4.
- `SocialConnectAttempt`: reuse `profileId` for the group id; `baselineIntegrationIds` stays empty for PostProxy. Add `provider`, `returnTokenHash`, `returnTarget` and `providerResult` (JSON: id/platform_id or error_code from the return URL).
- `Post`: add `providerPostId?` (PostProxy post id) and `providerState` (`NONE | PENDING_CREATE | ACCEPTED | CANCEL_PENDING`), plus `providerAttempts`, `providerLastError?`.
- New `ProviderWebhookEvent` (`deliveryId` unique, `type`, `receivedAt`, `processedAt?`) for de-duplication.
- `User.lastActiveAt?`, updated at most once per day by the auth middleware (needed for the inactive-free-user rule).
- Facebook: store the chosen Page on the connection (`externalAccountId` = page id, `displayName` = Page name).

### 3. Connecting accounts

- Connect `(user, setNumber, platform)`:
  1. Ensure the set's group exists (create `PostDee user v3-<hmac(userId)>-s<setNumber>`; lookup by stored id).
  2. Create the attempt (nonce, 10-minute expiry) as today.
  3. `initialize_connection` with `redirect_url = <API>/social-connections/postproxy/return?a=<attemptId>` and `refresh_connection` when the slot already holds the same platform.
  4. Return `{connectUrl, nonce, expiresAt}` to the app (same response shape).
- New public route `GET /social-connections/postproxy/return`: stores the query result on the attempt (never trusted alone), then redirects to `postdee[-staging]://social-connect/return` (Android) or shows a small "return to PostDee" page (iOS/other).
- Refresh (unchanged app call): reads `GET /api/profiles?profile_group_id=` and takes the group's profile for that platform as the source of truth; maps `account_is_already_connected` → `SOCIAL_ACCOUNT_ALREADY_LINKED` (transfer path), `user_abandoned` → attempt cancelled, `update_failed` → `SOCIAL_CONNECTION_FAILED`.
- Facebook: after connecting, list placements. One Page → use it. Several → the app shows a Page picker (new small sheet). Placements still syncing → "finishing setup" state, retried on refresh.
- Disconnect: `DELETE /api/profiles/:id`, cancel that account's waiting posts (see 4), delete the row.
- Readiness: `Profile.status` `active` → ready, `expired`/`inactive` → `reconnect_required`.
- Transfer: offered only when the account is active in the caller's own group and another member holds it; the return URL's `platform_id` alone never triggers a transfer (it can be edited). If PostProxy refuses one account in two groups, the holder must disconnect first. Verify on Staging.
- Webhooks `profile.connected` / `profile.disconnected` trigger the same reconcile.
- Mobile: add PostProxy's connect host to the trusted lists (`connections_screen.dart:171`, `MainActivity.kt:69`, API client host check) and replace the "PostPeer connect URL" internal error text. No other connect UI change except the Facebook Page picker.

### 4. Posting with PostProxy holding the schedule

- `POST /posts` keeps every current check and the quota transaction. The row is written with `providerState = PENDING_CREATE`. Then the API calls PostProxy `POST /api/posts` with `Idempotency-Key = post.id`, `scheduled_at` (omitted for post-now), the set's profile ids, a signed R2 video URL (valid ≥ 1 h), and the mapped platform settings.
  - 2xx → store `providerPostId`, `ACCEPTED`. The app sees QUEUED as today.
  - 422 (validation) → post FAILED with a fixed message, units refunded (never sent).
  - 402/429/5xx/network → stays `PENDING_CREATE`; an outbox sweeper retries with the same key for up to 24 h after the due time, reusing the refusal pause from PR #238; then FAILED and refunded.
- Results by webhook: `platform_post.published` → `GET /api/posts/:id` for the permalink → PlatformPublish PUBLISHED with `externalPostId` = permalink. `failed` → FAILED with a fixed English message (admin list updated). `failed_waiting_for_retry` → stays pending. When every platform is final, aggregate the Post status (same rule as `interruptedPublishRecovery.ts`) with a compare-and-set, then send the one push notification.
- Missed webhooks: a reconciler polls `GET /api/posts/:id` for ACCEPTED posts 15 minutes past due and not final.
- Edits:
  - Caption edit and reschedule: `PATCH` PostProxy first, then our row. The edit window closes 6 minutes before the time (PostProxy needs 5). Mobile guard changes from 60 s to 6 min.
  - Publish now: `PATCH scheduled_at` to now if PostProxy accepts it; otherwise delete and recreate with a new key (verify in sandbox).
  - Cancel/delete: `DELETE /api/posts/:id`, then the local delete (refund as today).
- Due time (review fix 2026-11-23): every platform row stores when it is due (the post's time, or creation for post-now), moved by reschedule and set to "now" by publish now, and PostProxy's publish time once accepted. The 24 h create give-up and the 72 h result give-up count from it, so publish now on an old post is sent, not failed.
- Refunds (owner 2026-11-23, "คืนทุกกรณีที่ไม่ได้ส่ง"): in PostProxy mode a platform's unit is returned once whenever it never reached the social platform: 422, a confirmed missing profile (404), local preparation failures (account missing/changed/locked/PostPeer, caption, Direct Post, paid plan ended), the 24 h give-up, `media.failed`, a post PostProxy lost or kept without the platform, schedule-guard failures (`PAID_PLAN_REQUIRED`, `SOCIAL_ACCOUNT_LOCKED`), disconnect or a different account in the slot, and legacy PostPeer posts failed as reconnect required. Not refunded (conservative, PostProxy's data cannot always tell a real attempt apart): `platform_post.failed` and reconciler `failed`/`deleted`/`pending_deletion`, and "could not be confirmed" after 72 h. The row marks it (`providerRefundable`) atomically with FAILED; the post settler returns the unit before it writes the final status (idempotent, add-on unit first, recorded in `Post.refundedPlatforms`, so cancel, platform removal and transfer never return it again). Results show `refunded: true`; Mobile shows "The post credit for this channel was returned." PostPeer mode is unchanged.
- Outage path: a 402 (and an unconfirmed 404) pauses only creates; 401/429/5xx pause every call. Result checks, the settle sweep, owed deletes and the schedule guard run independently of the create pause. The outbox re-checks the plan (scheduled posts) and the account set right before each create, the 24 h cap is enforced by its own sweep even while creates are paused, and each pause start sends an administrator push (no member notice). A 404 on create fails the platform only when PostProxy confirms the profile is gone; otherwise it pauses creates and alerts (a wrong base URL). Rows PostProxy dropped fail at the next result check with "This post was not sent. Post it again." instead of "could not be confirmed" after 72 h.
- Owed deletes: a PostProxy delete that fails while the local change goes on (orphaned create, `continue` cancels on transfer/disconnect, rolled-back creation, locally deleted post) is recorded in `PostProxyPendingDelete` and retried until PostProxy answers `deleted` or `not_found`. A cancel moves outbox-only rows to the next generation first, so a create in flight cannot be recorded after the local delete.
- Change rules: every post response carries `changeRules` (caption edit, reschedule, cancel closing seconds before the time, or null). PostPeer/legacy posts keep `{60, null, null}`; PostProxy posts `{360, 360, 300}` once PostProxy holds a platform, `{360, 360, null}` while all rows are outbox-only. Mobile follows them and keeps its earlier rules when they are missing. A reschedule to a time 6 minutes away or less is refused.
- Rollback: whenever the PostProxy key is configured, posts with `publishProvider = POSTPROXY` keep their outbox, webhooks, reconciler, settle sweep, owed deletes, schedule guard and change paths, also under another `SOCIAL_PUBLISHER` (the scheduler runs this after its due-post loop). New posts follow `SOCIAL_PUBLISHER`; legacy-post failing runs only in postproxy mode.
- Scale: the settle sweep reads only posts already due or with a row finished in the last 6 hours; the guard sweeps owners with a row due within 30 minutes (or overdue in the outbox) and reads one owner's waiting rows and posts in two queries. Indexes: `PlatformPublish (status, providerDueAt)`, `(status, updatedAt)`, `Post (userId, status)`.
- Checks that used to run at publish time move to events and sweepers:
  - Paid plan ended (posts scheduled by a paid plan): a sweeper every 10 minutes plus RevenueCat EXPIRATION/CANCELLATION webhooks finds owners whose effective plan is BASIC with waiting scheduled posts → `DELETE` at PostProxy, mark FAILED `PAID_PLAN_REQUIRED` (the app already explains it), units returned, push once.
  - Account set over the plan limit after a downgrade: same sweeper → `SOCIAL_ACCOUNT_LOCKED`.
  - Account deletion: cancel every waiting post at PostProxy before deleting groups.
  - Disconnect/transfer/reconnect to a different account: cancel that account's waiting posts.
  - TikTok Direct Post switch turned off: cancel waiting Direct Posts (schedule guard, step 6).
- Our in-process scheduler stays only for the outbox, reconciler and sweepers when `SOCIAL_PUBLISHER=postproxy`; it no longer sends posts. The upload-session sweep gets its own timer.
- Media: the 7-day retention job stays. Optional later step: once PostProxy reports the media processed, point app previews at PostProxy's hosted URL and delete the R2 copy early.

### 5. Automatic group deletion (owner-approved rules)

Status 2026-11-23: step 4 built on `claude/postproxy-cleanup` (local
candidate) behind `SOCIAL_GROUP_CLEANUP=off|dry_run|on` (default `off`). An
hourly sweeper replaced the daily job; there are no immediate hooks besides
account deletion (rule 1, unchanged). Rule 2 counts 7 days from the first run
that sees the set locked (also after a downgrade between paid plans) and needs
`SOCIAL_MULTI_ACCOUNT_ENABLED=true`; the chosen interpretation is the default
(`paidPlanEndCleanupScope = 'sets_above_plan_limit'`, one line to change). Rule
3 reads `lastActiveAt` (else `updatedAt`) and the newest post. Rule 4 waits for
step 5. Warnings go 3 days before the deadline, deletion only after a warning
at least 48 hours old (none for a group without profiles).
Details: `API.md`, "PostProxy group cleanup". Staging: deploy, then `dry_run`
(owner approval for the env var), then `on`.

Review fixes 2026-11-23 (same branch, before the switch is ever on): rule 3
never counts paid time (its clock starts no earlier than 7 days after paid
access ends, including a `PAST_DUE` hold or a late renewal webhook) and allows
one day of slack on `lastActiveAt`; rule 5 counts any active PostProxy profile,
saved locally or not, and skips a set while the member is connecting into it.
Only provider-wide PostProxy failures stop a run; any other error skips that
group. An empty read must repeat on a later run, a `404` is confirmed with a
direct group lookup, and local rows go only after PostProxy deleted the group
or a lookup confirmed it gone. Warnings are a compare-and-set, listed in the
app on Connect channels (`cleanupWarnings`) so members without notifications
see them, and recorded for the admin member detail; the sweep cursor is
stored. Order kept on purpose: the group is deleted at PostProxy before the
waiting posts fail (the text below lists the posts first), so a PostProxy
failure never leaves failed posts while the set stays connected; every step
repeats safely on the next run.

A daily job (plus immediate hooks) deletes PostProxy groups we would otherwise pay for. Deleting a group cancels its waiting posts at PostProxy (posts become FAILED with a clear reason, units not charged again), calls `DELETE /api/profile_groups/:id`, deletes local connection and group rows, and sends one push. Except for account deletion, the customer gets a warning push 3 days before.

| Rule | Trigger | Deleted |
|---|---|---|
| 1 | Customer deletes their PostDee account | All groups, at once (inside the deletion flow) |
| 2 | Paid plan ended (period end passed, not renewed) | After a 7-day grace: every set above the free limit. The main set then follows rule 3 (interpretation to confirm, see below) |
| 3 | BASIC user with no app activity (`lastActiveAt`) and no post for 30 days | All groups |
| 4 | A bought extra set is not renewed | That set's group, at the end of its paid period |
| 5 | Every connection in a set is expired/inactive/disconnected for more than 14 days | That set's group |

The customer can always come back by connecting again.

Interpretation to confirm with the owner: rule 2 as approved says "delete after 7 days". The plan deletes only the sets above the free limit at day 7 and lets the main set follow the 30-day inactive rule, so an ex-paid customer who keeps posting on the free plan keeps one set. If the owner wants everything deleted at day 7, it is a one-line change.

### 6. Paid extra account sets

- Store side (owner action, store consoles): one auto-renewing subscription group "extra account sets" with 9 monthly products, one per quantity, so customers move up and down inside the group: 1 set 99, 2 sets 188, 3 sets 267, 4 sets 346, 5 sets 425, 6 sets 504, 7 sets 583, 8 sets 662, 9 sets 741 THB. RevenueCat: one entitlement, product id → bought set count.
- API: `maxSocialAccountSets` 3 → 10; limit = included sets by plan + bought sets, capped at 10. BASIC: 1, cannot buy. Webhook/restore handling like the existing add-on (`addonRoutes.ts`).
- Mobile: account-set UI for up to 10 sets (list instead of three fixed slots), "add a set" purchase sheet with store prices, locked/unlocked states. Copy in th/en/vi/tl.
- Cost check (34 THB/USD, 7% VAT, 15% store fee → we keep ~79% of the price): 79 THB nets ~63 THB against a group cost of 68/60/51/43/33 THB at PostProxy's $2/$1.75/$1.50/$1.25/$0.97 tiers. The 79 THB floor loses a few baht per set while we have fewer than ~50 groups in total and makes money after ~100.

### 7. TikTok (answered by the live test, 2026-11-23)

The owner tested PostProxy's dashboard with a real TikTok account connected after 2026-09-30 (so through TikTok's Business API):
- A direct video post with `privacy_status: "PUBLIC_TO_EVERYONE"` published within about a minute, caption and hashtags intact.
- `PUBLIC_TO_EVERYONE` is the only privacy PostProxy offers for these profiles: TikTok publishes Business-API videos publicly (`privacy_status` matters for photo posts only).
- `upload_as_draft: true` puts the video in the creator's TikTok inbox, but PostProxy ignores every other parameter, the caption included.
- Video parameters: `privacy_status`, `disable_comment`, `disable_duet`, `disable_stitch` (all three default `true`), `made_with_ai`, `brand_content_toggle`, `brand_organic_toggle`, `upload_as_draft`. PostProxy's composer shows "By posting, you agree to TikTok's Music Usage Confirmation". There is no creator-info endpoint.

Decision (built on `claude/postproxy-tiktok-direct`): show fixed options instead of creator info.
- `GET /social-connections/TIKTOK/publishing-options` answers from the saved PostProxy connection: public only, comment/duet/stitch all allowed, 600 seconds (the app's existing TikTok limit), name from the saved display name. The connection revision and the stale-option checks stay; PostPeer is never called.
- `POST /posts` and the outbox check Direct Post against those options and the `TIKTOK_DIRECT_POST_ENABLED` switch; the outbox sends `privacy_status`, explicit `disable_*` values (the inverse of the member's choices), `made_with_ai` and the brand toggles. Inbox drafts still send only `upload_as_draft: true`. The schedule guard deletes waiting Direct Posts while the switch is off.
- Mobile (only when the connection carries `directPostPublicOnly: true`): the audience is shown as "Everyone", music usage is confirmed by the "By posting, you agree" line, and the inbox-draft choice says the caption must be written in TikTok (`inboxDraftCaptionIncluded: false`). PostPeer mode is unchanged.

### 8. Verify in the PostProxy sandbox (before the Staging switch)

- Idempotency-Key replay with a different body: each outbox retry signs a new R2 URL, so a retry with the same key carries a different `media_urls`. Confirm PostProxy replays the first answer (not a 409/422 for a changed body); if it refuses, keep the first signed URL per generation.
- Key retention vs retries: PostProxy keeps keys about 24 h, but the outbox may retry until due + 24 h (days after creation for a far-scheduled post). A retry after the key expired could create a second post. Decide between re-keying per day or looking up an existing post (by group and time) before creating again.
- Instagram `cover_url` (a signed URL valid about 1 h): check whether PostProxy fetches it when the post is created or when it publishes. If at publish, a post scheduled later loses its cover; use a longer-lived URL or upload the cover as media.
- A wrong `POSTPROXY_API_BASE_URL`: every call answers 404. Implemented: a create 404 fails the platform only when the group still answers and the profile does not; otherwise creates pause 10 minutes with an alert. Confirm the real 404 bodies for a missing profile and a missing group, and that `GET /api/profile_groups/:id` answers 200 for a healthy group.
- Webhook `platform_post.failed` payloads: check whether `attempted_at` (or another field) tells "never attempted" apart from a platform refusal; if so, those can be refunded too (today they are not).
- 402 scope: confirm 402 blocks only creates (GET/PATCH/DELETE still work), which the outage path relies on.

## Delivery (pull requests, each behind `SOCIAL_PUBLISHER`)

1. **Config + client + webhook receiver**: env vars and guards, typed PostProxy client with a fake for tests, `POST /webhooks/postproxy` (signature, timestamp window, de-dupe table), `User.lastActiveAt`. No behaviour change while the publisher is `postpeer`.
2. **Connections on PostProxy**: group per set, connect/return/refresh/disconnect/readiness/transfer/account deletion, profile webhooks, Facebook Page picker, mobile trusted hosts.
3. **Posting on PostProxy**: create at schedule time with outbox, result webhooks, reconciler, edits/reschedule/publish-now/cancel, plan-end and account-set sweepers, push, mobile 6-minute edit guard.
4. **Automatic group deletion**: the five rules, warnings, admin visibility of deletions.
5. **Paid extra sets**: needs the store products and RevenueCat setup from the owner first.
6. **TikTok**: public-only Direct Post and the inbox-draft caption note (§7), branch `claude/postproxy-tiktok-direct`.
7. **Docs, skills, legal text**: README, ARCHITECTURE, API, ROADMAP, AGENTS (Facebook Reels rule, adapters), LAUNCH_CHECKLIST, docs/GO_LIVE, docs/RENDER_ENVIRONMENT_KEYS, docs/STAGING, PLAY_STORE_LISTING data safety, privacy policy destination country (PostProxy: EU/Germany), skills `postdee-publish-e2e`, `postdee-staging-deploy`, `postdee-release-check`, `scripts/check-render-env.ps1`, banned-name tests (add PostProxy to `accountDeletionPage.test.ts:38` and `legal_document_screen_test.dart:61`).
   Done on `claude/postproxy-followups`: README, ROADMAP, AGENTS adapters line, the three skills plus the `postdee-dev` project map, the API banned-name test, and the admin usage report (returned units no longer count in `quotaPostUnits`; new `refundedPostUnits`). Already covered earlier: ARCHITECTURE, API, RENDER_ENVIRONMENT_KEYS, the AGENTS Facebook rule, and the privacy policy (its destination countries already include the European Union, and customer text names provider categories only). Moved to the step 5 pull request because any change outside `apps/api` and documentation starts the 37-minute Mobile CI job: `scripts/check-render-env.ps1` (a prepared patch lists `POSTPROXY_API_KEY`, `POSTPROXY_WEBHOOK_SECRET`, `PUBLIC_API_BASE_URL` and `SOCIAL_GROUP_CLEANUP` as an informational group) and the Dart banned-name test. LAUNCH_CHECKLIST, GO_LIVE, STAGING and PLAY_STORE_LISTING change with the step 8 switch, when their PostPeer steps actually change.
8. **Staging switch** (owner approval for env vars and real posting): finish the sandbox checks in Design §8, set PostProxy env vars, register the webhook, drain PostPeer posts (`SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG`), flip to `postproxy`, reconnect test accounts, run `postdee-publish-e2e` on all four platforms.
9. **Production** (owner approval), then a later PR removes PostPeer code and `POSTPEER_*` variables.

## Owner actions

- Choose the PostProxy plan (Business) and apply `3M20`; create the live API key and give it to Render (env var changes need the owner).
- Answer the rule-2 interpretation.
- Create the 9 store products (Google Play, App Store) for extra sets.
- Approve real-account tests on Staging.

## Tests and checks

- API: unit tests per PR with the fake PostProxy client (connect, return, refresh errors, webhooks with bad/old signatures, duplicate deliveries, outbox retries, idempotency replay, reconciler, every sweeper and deletion rule, account deletion). DB tests opt-in. `npm run test`, `npm run build`, `prisma:validate`.
- Mobile: `flutter analyze`, targeted tests for connect hosts, Facebook Page picker, 10-set UI, purchase sheet, 6-minute edit guard; full suite detached.
- Staging E2E with real accounts after the owner's approval.

## Risks

- Every connected customer must reconnect once (tokens cannot move between providers). We are pre-launch, so this affects test accounts.
- Posts are handed to PostProxy at schedule time, so a plan that ends between scheduling and posting is caught by our sweeper (up to 10 minutes late) rather than at the exact moment.
- PostProxy is young (founded 2026, Berlin). Keep the provider switch and PostPeer code until Production is stable.
- TikTok has no creator info at PostProxy: Direct Post uses fixed public-only options (§7). If TikTok or PostProxy later restricts an account (for example disables comments), PostProxy's failure message is the only signal; real-account checks on Staging still need the owner's approval.
