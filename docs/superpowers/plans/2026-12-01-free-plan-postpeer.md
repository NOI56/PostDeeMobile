# Free plan on PostPeer, paid plans on PostProxy (plan, 2026-12-01)

Status: plan only, approved by the owner as a direction ("วางแผนเลย"). No code yet.

## Why

- PostProxy bills every profile group for its whole lifetime, also while it is
  empty (PostProxy support, 2026-12-01). A free (`BASIC`) member who connects
  costs one group per month: about 33-70 THB at today's tiers ($2 to $1.25
  per group, $0.97 from 500 groups on Enterprise), even with no posts.
- PostProxy also said that connect/disconnect or delete/recreate cycles made
  only to avoid charges are pricing abuse and may get the account suspended.
  So the free plan cannot recycle PostProxy groups.
- PostPeer bills per post (1 credit per platform post) and allows unlimited
  connected accounts. A free member posts at most 3 times a month, so a free
  member costs about 1 THB a month there (Starter: about $23/month billed
  yearly for 2,000 credits; Standard: about $30 for 6,000 credits and 150
  YouTube uploads/day).

Owner decisions so far (2026-11-30 and 2026-12-01):

- Free members post through PostPeer, to **TikTok and YouTube Shorts only**.
- Paid members (Starter, Pro, Business, admin trials) post through PostProxy.
- Right after a purchase the app opens Connect channels and explains, in plain
  words and without naming any provider, that the plan moves the member to a
  better posting service and they connect again.
- PostDee's own TikTok app is saved at both providers (BYOK), so TikTok's
  consent page says PostDee on both. YouTube BYOK is a later step (below).

## Current state (main 310542c1)

- One global `SOCIAL_PUBLISHER` (`disabled | mock | postpeer | postproxy`).
  Staging runs `postproxy`; Production runs `disabled` (closed test).
- `SocialConnection.provider` (`POSTPEER | POSTPROXY`) and `Post.publishProvider`
  exist. `PlatformPublish.deliveryProvider` exists (direct TikTok work).
- Unique keys: one account per platform per set
  (`userId, platform, setNumber`) and one row per platform account
  (`platform, externalAccountId`). A member therefore cannot hold a PostPeer
  row and a PostProxy row for the same account at the same time.
- In `postproxy` mode, PostPeer rows read `reconnectRequired: true` (PR #291),
  the scheduler runs the PostProxy outbox instead of the due-post loop, and
  legacy PostPeer posts fail. After a rollback with the PostProxy key kept,
  the due-post loop (PostPeer) runs and the PostProxy work runs beside it
  (`runSideWork`). Both pipelines can already run in one process.
- `BASIC`: 3 post units a month, no scheduling (`canSchedulePosts`), no AI
  captions, one account set. So a free member never has scheduled posts to
  move when the plan changes.
- PostProxy group cleanup: rule 3 deletes a free member's groups after 30
  idle days; `paidPlanEndCleanupScope = 'every_set'` (one line) deletes every
  set of a member whose paid plan ended, after the 7-day grace.
- PostPeer BYOK: the TikTok app is chosen per connection
  (`GET /v1/connect/{platform}?appId=`); callback
  `https://api.postpeer.dev/v1/connect/tiktok/callback`. Our
  `postPeerConnectClient.createConnectUrl` has no `appId` yet.

## Design

### One posting provider per member

A single function decides which provider a member uses now, for connecting,
listing, readiness and posting:

- Paid plan (purchase or admin trial) → `POSTPROXY`.
- `BASIC` while the member still has a PostProxy group (the 7 days after a
  paid plan ended) → `POSTPROXY`, so a downgrade keeps working until cleanup.
- Any other `BASIC` member → `POSTPEER`.

Rows of the other provider read `reconnectRequired: true` with a new
`reconnectReason: "plan_changed"`, so the app can explain why. A post's
channels therefore always share one provider; no post is split across
providers.

### Free plan platforms

With the switch on, `BASIC` may connect and post only to `TIKTOK` and
`YOUTUBE_SHORTS`. Instagram and Facebook answer a new
`403 PLAN_PLATFORM_NOT_INCLUDED` on connect and on `POST /posts`, and the
connections list marks them `planLocked: true`. Older app builds keep working:
the error carries an English message and the existing upgrade prompt.

### Upgrade (BASIC → paid)

1. The purchase lands (RevenueCat resync or webhook) and the member's provider
   becomes `POSTPROXY`. Their PostPeer rows read `reconnectRequired`
   (`plan_changed`); posting to them is refused with the existing
   reconnect-required answer.
2. The app's purchase success opens Connect channels with an explanation card
   and the usual "เชื่อมต่อใหม่" buttons. TikTok through our own app may
   approve without asking again; YouTube shows Google's page.
3. A successful PostProxy connect replaces the PostPeer row (same unique key).
   The PostPeer integration is then disconnected, but only after the revoke
   test below proves it does not end the new PostProxy grant (same TikTok
   app). Until then it is left in place (PostPeer charges nothing for it).

### Downgrade (paid → BASIC)

1. Paid access ends. For 7 days the member keeps their PostProxy channels and
   can post (free limits apply), as today.
2. Cleanup, with `paidPlanEndCleanupScope = 'every_set'` while the switch is
   on, deletes every PostProxy group after the grace, with the existing
   warning 3 days ahead. The removal push gets new copy for this case:
   connect TikTok/YouTube again to keep posting for free.
3. The member then connects through PostPeer. Instagram and Facebook stay
   locked until they buy a plan again.

This is a plan change, not a cycle to avoid charges: groups are deleted
because the member no longer pays for them.

### Posting

- New posts take `publishProvider` from the member's provider (all target
  connections share it).
- With the switch on, the scheduler runs the due-post loop for `POSTPEER`
  posts and the PostProxy work beside it (the rollback wiring, made the
  normal mode). `failLegacyPosts` stays off for PostPeer posts of free members.
- TikTok options: PostPeer answers creator info (`postPeerTikTokClient`);
  PostProxy answers fixed options (later its new creator-info endpoint).
  `POSTPROXY_TIKTOK_PRIVATE_ONLY` and an unaudited TikTok app mean Only me on
  both providers until TikTok's review passes.

### Configuration

- `SOCIAL_FREE_PLAN_PUBLISHER` = `off` (default) or `postpeer`. Valid only
  with `SOCIAL_PUBLISHER=postproxy` and a `POSTPEER_API_KEY`; anything else
  fails startup. Off keeps every answer as today.
- `POSTPEER_TIKTOK_APP_ID` (optional): the PostPeer BYOK app id passed as
  `appId` on TikTok connects. Unset uses PostPeer's own TikTok app.
- Both go into `apps/api/.env.example` (Codex, because `.env*` reads are
  blocked for Claude) and `docs/RENDER_ENVIRONMENT_KEYS.md`.

### Cost guard

- An hourly check of the PostPeer credit balance and YouTube uploads today,
  with an admin console card and a push to owners below a threshold.
- If PostPeer refuses for credits or its YouTube daily cap, free posts get a
  clear "try again tomorrow" message and their post unit is refunded (same
  rule as PostProxy refusals).

## Work, in pull requests

1. **API foundation** (inert while the switch is off): config and startup
   checks; the provider-per-member function; connect routing (PostPeer flow
   for free, PostProxy for paid, `appId` for TikTok); `planLocked` and
   `PLAN_PLATFORM_NOT_INCLUDED`; `reconnectReason`; tests first. API contract
   in `API.md`.
2. **API publishing and cleanup**: `publishProvider` per member; scheduler
   wiring for both pipelines; cleanup scope `every_set` while on; new removal
   copy (th, en, vi, tl, ja); PostPeer credit guard and admin card; refunds
   on PostPeer refusals.
3. **Mobile**: lock Instagram/Facebook for free members (Connect channels,
   composer, onboarding) with an upgrade prompt; after purchase open Connect
   channels with the explanation card; downgrade notice; copy in th, en, vi,
   tl and ja; no provider names.
4. **Docs, legal, store**: `ROADMAP.md`, `ARCHITECTURE.md`, `README.md`,
   history records; Basic's benefits in `docs/TERMS_OF_SERVICE.md` and `.en.md`
   and `docs/PLAY_STORE_LISTING.md`; privacy policy (both languages) still
   names categories only, and the internal provider register lists PostPeer
   again.
5. **Staging switch** (owner approval for each env var and secret): PostPeer
   key, BYOK app id, `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`; then the
   real-account tests below.
6. **Production** (owner approval): only after Staging passes, PostPeer plan
   bought, and Production publishing is switched on at all.

## Outside the code (owner or with the owner's OK)

- Buy a PostPeer plan sized for the free members (Standard covers about
  1,000 free members at 6 credits each a month).
- Add `https://api.postpeer.dev/v1/connect/tiktok/callback` to PostDee's
  TikTok app (Production and the Sandbox) and save the TikTok keys at
  PostPeer (the owner pastes the secret).
- YouTube BYOK is not part of this plan: Google OAuth verification needs
  ownership of every redirect domain, and the providers' callback domains are
  not ours. Ask both providers how their YouTube BYOK customers pass Google
  verification before starting it. Until then YouTube shows the provider's
  name on Google's page.

## Tests

- API: provider choice for every plan and the downgrade grace; connect routing
  and `appId`; platform lock; reconnect reason; no mixed-provider post;
  scheduler runs both pipelines; cleanup scope; credit guard; account deletion
  still cleans both providers.
- Mobile: locked rows and composer; purchase → Connect channels with the
  card; downgrade notice; copy catalogs (the Japanese test included).
- Staging, real accounts (owner approval, `postdee-publish-e2e`): free
  TikTok and YouTube connect and post now; upgrade → reconnect → paid post;
  downgrade → grace → cleanup → PostPeer connect; the revoke test (disconnect
  at PostPeer after the PostProxy reconnect, then post through PostProxy).

## Risks and open questions

- **Revoke across providers:** both providers use the same TikTok app. If a
  PostPeer disconnect revokes TikTok's grant for that app, it also ends the
  PostProxy connection. Test before disconnecting anything.
- **Same account at two providers:** PostProxy rejects an account connected
  in another of its groups; PostPeer and PostProxy appear to share a backend
  (PostProxy's own TikTok connect used `api.postpeer.dev`). Test that a
  member can move an account from PostPeer to PostProxy and back.
- **PostPeer YouTube daily cap** is shared by all free members; the cost guard
  covers it, a larger plan raises it.
- **Two providers to run:** outages, API changes and support double. The
  rollback is the switch: `SOCIAL_FREE_PLAN_PUBLISHER=off` sends every new
  connect to PostProxy again (free members then cost a group each).
