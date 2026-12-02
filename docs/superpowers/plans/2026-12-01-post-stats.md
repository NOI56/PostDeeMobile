# Post stats on Home (plan, 2026-12-01)

Status: plan only. The owner asked for it ("เขียนแผนเลย") after choosing the
Home design. Social post analytics is listed as retired in `AGENTS.md`
(2026-11-01). The first pull request that builds this also updates that table
(restored as "post stats", paid plans only).

## What the member sees

Owner decisions of 2026-12-01:

- **Home keeps the "ทำโพสต์ต่อ" card** (draft or new post) on top.
- **The always-visible "เชื่อมต่อแล้ว N/4 ช่องทาง" card goes away.** In its
  place:
  - A small warning bar, shown only when a channel needs attention (reconnect
    required, cleanup warning, nothing connected yet). It links to Connect
    channels.
  - **Stats card, design B (compact):** "ยอดวิว 7 วันล่าสุด", one large
    number, a change badge against the 7 days before (▲/▼ %), a 7-day bar
    chart (one bar per day), and one small row with likes, comments and
    shares. "ดูทั้งหมด" opens the stats screen.
- **Stats screen:** 7 or 30 days (90 days added 2026-12-02, offered when the
  server lists it in `ranges`; each post still counts its first 30 days). Totals split by app (TikTok, YouTube,
  Instagram, Facebook), then the member's posts ranked by views, each with its
  four numbers. A short note says each app counts views its own way.
- **Post detail:** the four numbers per channel under each delivery result.
- **Free members** see a teaser card in the same place ("ดูว่าโพสต์ไหนปัง",
  masked tiles, "ดูแพ็กเกจ"). Stats are a paid-plan benefit (Starter, Pro,
  Business, admin trials). A member who stops paying sees the teaser again;
  their stored numbers stay until account deletion.
- Every new string in th, en, vi, tl and ja. No provider names.

## What counts

- Only posts PostDee published through PostProxy (`publishProvider
  POSTPROXY`). Free members' PostPeer posts and older posts on the account
  are not counted (importing old posts is a later step).
- Metrics per platform post: views, likes, comments, shares. Missing ones
  show "—":

  | Platform | Views | Likes | Comments | Shares |
  | --- | --- | --- | --- | --- |
  | YouTube Shorts | yes | yes | yes | no |
  | Instagram Reels | yes | yes | yes | yes (raw stats) |
  | Facebook Page Reels | yes (`post_media_view`) | yes (reactions: like) | yes | yes |
  | TikTok | after the scopes below | same | same | same |

- "7 days" means views (and likes, comments, shares) gained in the last 7
  days, from our daily snapshots: the sum over the member's posts of
  (today's total minus the total 7 days ago). The bar for a day is that day's
  gain. The badge compares with the 7 days before. A post's first snapshot
  counts in full on its day.
- Numbers refresh a few times a day, not live. The card shows "อัปเดตล่าสุด"
  time.

## Data source (PostProxy)

- `GET /api/posts/stats?post_ids=` returns every snapshot for up to 50 posts.
  `platform_post.insights` webhooks announce new numbers.
- Insights are included in the PostProxy plans; no extra cost.
- **When PostProxy reads new numbers** (Alex, 2026-12-01): first one hour
  after publishing, then every 2 hours for the first 48 hours, every 6 hours
  until the end of the first week, then once a day until day 30. Every update
  sends `platform_post.insights`. After day 30 the numbers stop changing.
- **TikTok through PostDee's own app (BYOK)** gets the same set of stats as
  PostProxy's own app (Alex, 2026-12-01). Whether our TikTok app needs the
  `video.list` and `user.info.stats` scopes for it was not answered; the
  second-review steps below assume it does, and the Staging check confirms.
- The current webhook subscription (Staging) has no `platform_post.insights`.
  Version 1 polls on the same rhythm (below), so no PostProxy setting has to
  change. Adding the webhook later (owner's OK, PostProxy dashboard) makes
  the numbers arrive at once; the poll then only fills gaps.

## API (`apps/api`)

1. **Schema (additive migration):**
   - On `PlatformPublish`: `comments`, `shares` (Int, default 0), `statsUpdatedAt`
     (`views` and `likes` already exist).
   - New `PlatformPublishStatsDay` (`platformPublishId`, UTC `day`, totals of
     the four metrics at the last read that day; unique per row and day;
     cascades with the post).
   - Account deletion keeps working through the cascade.
2. **Client:** `getPostStats({ postIds })` in `postProxyClient.ts` and the fake.
3. **Sync job** (in-process, hourly, behind `POST_STATS_SYNC=off|on`,
   default `off`):
   - Reads, in batches of 50 ids, the published PostProxy posts of members on
     a paid plan that are due by PostProxy's rhythm: every 2 hours up to 48
     hours old, every 6 hours up to 7 days, once a day up to 30 days. Older
     posts are not read again.
   - Writes the latest totals and the day row. A provider-wide failure stops
     the run.
   - Bounded batches with a stored cursor (as group cleanup does). It never
     touches TikTok direct rows.
4. **Routes:**
   - `GET /post-stats/summary?range=7d|30d` returns totals, the per-day series,
     the change against the previous range, per-platform totals, `updatedAt`,
     and `available: false` with a reason for free members (`PAID_PLAN_REQUIRED`).
   - `GET /post-stats/posts?range=` returns the ranked posts.
   - `GET /posts/:id` gains additive `stats` per platform.
   - `/analytics/summary` keeps answering `410 ANALYTICS_RETIRED`, because
     builds older than 2026-11-01 expect its old shape.
   - The legacy `canUseAnalytics` stays `false`, for the same reason. A new
     billing status field `postStatsEnabled` tells the app.
5. **Entitlements:** `canViewPostStats(plan)` covers the paid plans and trials.
6. **Tests first:** the delta maths (first snapshot, missing days, a counter
   that goes down), plan gating, sync batching and failures, and the cascade on
   account deletion.
7. **Docs:** the `API.md` contract; the new `POST_STATS_SYNC` key in
   `docs/RENDER_ENVIRONMENT_KEYS.md` and `.env.example` (Codex).

## Mobile (`apps/mobile`)

New code in new files, not in the giant files listed in `file_size_budget_test.dart`:

- `home_stats_card.dart` (design B and the free teaser);
- `home_channel_warning_bar.dart` (shown only with a problem), replacing
  `_buildConnections()` in `home_activity_section.dart`;
- `post_stats_screen.dart` (the detail screen);
- a stats row in post detail;
- API client methods in a part file.

Loading, empty ("โพสต์แรกผ่าน PostDee แล้วตัวเลขจะขึ้นที่นี่") and error
states are part of the work. Widget tests and copy catalog tests, the Japanese
test included.

## TikTok (second review)

The first TikTok review goes with the 4 current scopes (owner decision,
2026-12-01). After it passes:

1. Add `video.list` and `user.info.stats` to PostDee's TikTok app (Production
   and the Sandbox), and tick them again on PostProxy's BYOK page.
2. Record a demo that shows the stats screen, then submit the change.
3. Existing TikTok members approve again: Connect channels shows a short
   "อนุญาตเพิ่มเพื่อดูสถิติ TikTok" prompt. New members get all six scopes.
4. Comments, custom cover images and commercial music for TikTok through
   our own app need TikTok **Business API** access for that app (Alex,
   2026-12-01), a separate application to TikTok. Stats do not need it.

## Docs, legal, store

- `AGENTS.md`: retired table updated (post stats restored for paid plans;
  `/analytics/summary` stays retired); `ROADMAP.md`, `ARCHITECTURE.md`,
  `README.md`, history records.
- Privacy policy (th and en, same change): we read post performance numbers
  (views, likes, comments, shares) of posts published through PostDee from the
  platforms through an external posting service, keep them until account
  deletion, and show them only to the member.
- Terms and `docs/PLAY_STORE_LISTING.md`: stats as a paid-plan benefit.

## Order and rollout

1. API PR (flag off), 2. Mobile PR, 3. Docs/legal PR, 4. Staging:
   `POST_STATS_SYNC=on` (owner approval for the env var) and a check with the
   real test posts already on Staging, 5. Production with the owner's
   approval once Production publishes through PostProxy, 6. TikTok scopes
   after the first review.

## Risks

- **Definitions differ:** each app counts a "view" differently. The stats
  screen says so; totals across apps are indicative.
- **Private posts:** YouTube private or unlisted test posts get few or no
  views; Staging checks need public posts on Instagram or Facebook.
- **Freshness:** the first numbers appear about an hour after publishing,
  then follow PostProxy's rhythm above. The card shows the last update time,
  and a post newer than an hour says "ตัวเลขจะขึ้นในอีกไม่นาน".
- **Growth:** one row per published platform post per day for 30 days is
  small. The sync stops reading a post after 30 days.
