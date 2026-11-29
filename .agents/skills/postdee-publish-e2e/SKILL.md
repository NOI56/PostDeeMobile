---
name: postdee-publish-e2e
description: Run and record a controlled real-account PostDee publishing test through PostPeer or PostProxy on Staging for TikTok, YouTube Shorts, Instagram Reels, or Facebook Page Reels. Use when the owner asks to prove that posting actually works; mock or unit-test checks do not need this.
---

# PostDee real publishing test

A real post reaches a real social account and may be visible to the public. Treat every step that uploads, posts, or deletes as an outward action.

## Get authorization first

Before any upload, have the owner confirm in chat:

- the environment (Staging only; Production is out of scope),
- the exact accounts, channel, and Page to use,
- which platforms and which modes (below),
- whether a public post is allowed at all.

If Staging has `SOCIAL_PUBLISHER=disabled`, publishing routes answer `503 SOCIAL_PUBLISHING_UNAVAILABLE`. Switching it on is a Staging variable change with its own approval (see `postdee-staging-deploy`); switch it back afterwards if the owner asks.

## Prefer the least public mode

| Platform | Least public first | Public |
| --- | --- | --- |
| TikTok | `INBOX_DRAFT` (lands in the creator's inbox) | `DIRECT_POST` works only where `TIKTOK_DIRECT_POST_ENABLED=true` on the service (Staging pins `true`; Production stays `false` until the provider's TikTok audit approval is recorded and the owner approves) |
| YouTube Shorts | `private`, then `unlisted` | `public` |
| Facebook Page Reels | `PAGE_DRAFT` | `PUBLISH` |
| Instagram Reels | none; every Reel is published (share-to-feed is optional) | always |

Check the current modes in `apps/api/src/modules/posts/platformSettings.ts`. Facebook always goes as a Reel (`contentType: 'reel'`); a Page feed video is never a fallback.

### With `SOCIAL_PUBLISHER=postproxy`

The modes and evidence differ when Staging runs the PostProxy publisher:

- TikTok accepts only `INBOX_DRAFT` (sent as `upload_as_draft`) until PostProxy exposes TikTok creator info; `DIRECT_POST` is refused.
- Facebook Page Reels publish immediately: PostProxy has no Page draft, so `PAGE_DRAFT` is hidden and refused. A Facebook test is always public on the Page.
- Accounts connected through PostPeer must be reconnected first; readiness reports them as needing a reconnect.
- PostProxy holds the schedule. The post stays `QUEUED` until the scheduled time, and each platform's result arrives by signed webhook (`POST /webhooks/postproxy`), so a missing result can mean the webhook is not registered. A scheduled post can be edited until 6 minutes and cancelled until 5 minutes before its time.
- A platform post that never reached the platform returns its post unit once; check that the quota goes back for it and is not returned twice.

### Direct TikTok (not testable from the app yet)

Publishing TikTok through PostDee's own TikTok app (`TIKTOK_PUBLISHER=direct`, `apps/api/src/modules/tikTok`) exists on the API (`API.md`, "Direct TikTok publishing"), but the Mobile step of `docs/superpowers/plans/2026-11-26-direct-tiktok-publishing.md` (step 4) is not built yet, so it cannot be tested from the app yet.

## Run

1. **Baseline:** the deployed Staging SHA, the app build installed (APK hash; see `postdee-android-build`), the account's plan and remaining post quota, and the connected accounts shown in Connections.
2. **Readiness without side effects:** `GET /social-connections/publishing-readiness` and `GET /publishing/readiness` with the user's token. Reading readiness must not create PostPeer profiles or repair connections.
3. **Fixture:** a short 9:16 test video whose SHA-256 you record. The caption starts with an identifiable tag such as `[STAGING TEST] PostDee <date>`.
4. **Submit once** from the app, selecting only the approved platforms and modes. Do not tap again on a slow response; the stable `clientRequestId` makes a replay return the same post, and you should verify that instead of creating a second post.
5. **Evidence:** the post's status through `GET /posts/:id` (`QUEUED` → `PUBLISHING` → `PUBLISHED` / `PARTIAL_PUBLISHED` / failed), each platform's result and provider post ID, the post visible on the platform in the expected mode, the quota change (counted once), and the app's result screen.

A server send attempt or a `PUBLISHED` status alone is not delivery; the post must be seen on the platform. A draft or private post must not be described as public.

## Clean up

Deleting a post on a social platform is permanent. List what was created and ask the owner whether to remove each item and who removes it. Restore any temporary Staging switch you changed with approval.

## Record

By default, add a newest-first dated section to `docs/STAGING.md` in its existing style (Thai), as the real PostProxy posts of 2026-11-24 and 2026-11-25 were recorded (the 2026-11-25 section for main `417ca171`): candidate SHA, CI run, overall status (PASS, FAIL, or BLOCKED with the stopping point), Production status (unchanged), APK and fixture hashes, device, each attempt with time, caption, mode, and result, and what remains unverified.

Only a long multi-attempt report gets its own file, `docs/testing/results/<YYYY-MM-DD>-<topic>.md` following `2026-08-10-social-publishing-pixel8.md`, with the same evidence, linked from that `docs/STAGING.md` section.
