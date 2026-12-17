# First comment and private note (plan, 2026-12-17)

Status: plan only. Nothing is built. The owner asked for a plan after comparing
Buffer's Instagram "notify me" composer (stickers as reminder notes, product
tags, first comment). Owner decisions are still needed before each round.

## What Buffer does (checked 2026-12-17)

- Notification publishing: stickers (text, music, topics, product tags) are
  reminder notes only; Buffer does not tag products (its help centre says product
  tags are not supported; choosing one switches the post to notification mode).
- First comment: a text posted under the post after publishing.

## Facts checked for PostDee

- Reminder posts today: the finish screen copies the caption, shares the clip
  to Instagram or Facebook, and asks posted / not posted. No note, no first
  comment (`apps/mobile/lib/features/reminders/`).
- A warning when notifications are off already exists
  (`connections_reminder_channels.dart`), and the Home card lists due reminders.
- Per-platform settings already travel in `Post.platformSettings` (JSON);
  PostProxy request bodies are built in
  `apps/api/src/modules/postProxy/postProxyPostMapping.ts`.
- PostProxy (paid plans): `first_comment` is a per-platform parameter for
  Instagram and Facebook (docs show it with Instagram `format: reel`; the
  Facebook example is a feed post, so Facebook Reels need a real test). TikTok,
  YouTube and Threads have no such parameter, but the comments API can create a
  comment on a published post (`POST /api/posts/:post_id/comments`); TikTok can
  also pin a comment, and TikTok comments need a profile connected on or after
  2026-09-30.
- PostPeer (free plan): no first-comment parameter on create; a separate
  `create_comment` call covers Instagram Business, Facebook Page, YouTube and
  Threads (not TikTok) and costs one PostPeer credit per comment.
- Instagram personal accounts cannot tag products, so no product-tag field.

## Round 1: note and first comment for reminder channels

Scope: Instagram personal, Facebook profile, Facebook group (reminder kinds).

- Composer (phone and website): when a reminder channel is selected, two
  optional boxes: "first comment" and "note to self". One of each per post,
  shared by the reminder channels in that post.
- Finish screen: the note shown at the top; after the caption and clip step, a
  "copy first comment" button. Home reminder card may show the note.
- API: store both on the post (optional fields, older apps unaffected);
  editable while the post is scheduled, like the caption.
- Copy in all seven languages; privacy policy (th + en) lists the two texts as
  stored post content.
- No outside service, no credits. Fully testable on the emulator.
- Size: small to medium. Ships to Staging under the standing authorization;
  Production waits for the reminder-channel rollout and owner approval.

## Round 2: automatic first comment for Instagram professional and Facebook Page

- Paid plans (PostProxy): send `first_comment` with the post (one step).
- Free plan (PostPeer): separate call after publishing, one PostPeer credit per
  comment. Owner decision: include or not (default: not in this round).
- If the comment fails while the post succeeds: show it on the post with a
  "copy first comment" fallback.
- Needs a real-account test on Staging (public post on an Instagram professional
  account and a Facebook Page): owner approval first.
- Size: medium.

## Round 3: TikTok (with pin), YouTube, Threads

- Paid plans only: after the post is published (webhook or sync), create the
  comment; on TikTok also pin it.
- Comment length limits differ per platform; the composer warns by the strictest
  selected channel (TikTok limit to be confirmed).
- Failure and retry handling for the second step.
- Real-account tests per platform: owner approval first.
- Size: medium to large.

## Not planned

- Product-tag box, separate sticker buttons, Instagram Stories, and a per-post
  "notify me instead" switch for professional accounts (revisit after real-phone
  tests of reminder channels).

## Defaults chosen (owner does not need to decide)

- One first comment and one note per post, shared by its channels; per-channel
  comments later only if asked.
- The note is never copied into the caption or posted.
