# First comment and private note (plan, 2026-12-17)

Status: rounds 1 to 3 shipped to Staging on 2026-12-17 (PR #731 to #734;
the owner asked for round 3 before the real-post test, "ทำขั้นตอนที่3ก่อนเลย",
which now covers every channel at the end). The comment checks, TikTok pin
and the not-posted push were built on 2026-12-18 at the owner's request
("ทำอันนี้เลย"). The owner asked for a plan after comparing Buffer's Instagram "notify
me" composer (stickers as reminder notes, product tags, first comment).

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

As built (2026-12-17):

- One first comment per post, shared with the reminder channels; at most 2,196
  characters everywhere (PostProxy's Instagram limit). The note stays
  reminder-only.
- Paid plans only: the API adds `first_comment` to PostProxy's Instagram and
  Facebook Reel parameters. `GET /social-connections` marks the Instagram and
  Facebook Page connections `firstCommentEnabled` where the member posts
  through PostProxy, and the app shows the box only then. A post that carries
  it but would go through PostPeer is refused (`409
  FIRST_COMMENT_NOT_AVAILABLE`), never sent without it. The free plan is not
  included (default kept).
- PostProxy reports no result for the comment (no webhook, no field on the
  post), so a failed comment cannot be detected yet and the "copy first
  comment" fallback on the post is not built. The real-account test checks
  that the comment appears.
- The comment cannot be edited after the post is created in this round (the
  scheduled-post caption editor still edits the reminder channels' texts).

## Round 3: TikTok (with pin), YouTube, Threads

- Paid plans only: after the post is published (webhook or sync), create the
  comment; on TikTok also pin it.
- Comment length limits differ per platform; the composer warns by the strictest
  selected channel (TikTok limit to be confirmed).
- Failure and retry handling for the second step.
- Real-account tests per platform: owner approval first.
- Size: medium to large.

As built (2026-12-17): PostProxy's reference now has `first_comment` on
TikTok (Direct Post only, `disable_comment: false`, at most 150 characters,
posted once TikTok finishes moderation, profiles connected on or after
2026-09-30), YouTube (after processing, not when comments are off, e.g. made
for kids) and Threads (at most 500 characters, a reply right after
publishing), so round 3 uses the same parameter as round 2 and no comments
API call. The box's limit is the smallest of the chosen channels' (150 with
TikTok, 500 with Threads, else 2,196); a longer text blocks the send with a
message. Pinning on TikTok is not built: it needs the comments API after
TikTok's moderation (a `comment.created` webhook subscription or a polling
job), a later step for the owner to approve, as is reporting a comment that
failed (`comment.failed`).

### Comment checks and TikTok pin (2026-12-18)

The owner asked for both later steps on 2026-12-18. Neither needs a PostProxy
webhook subscription: the API polls PostProxy's per-post comment list on its
existing PostProxy scheduler, starting a few minutes after the platform row
is published (TikTok later) with growing gaps, until 6 hours after publishing
(48 hours on TikTok, whose moderation comes first). PostProxy's reference
does not say whether its own `first_comment` is listed as an outgoing comment
or only once synced from the platform, so a comment whose text matches counts
either way. A matching comment that is `published` or `synced` marks the
first comment as up, and on TikTok the API pins it (and checks
`platform_data.pinned`, re-pinning at most three times). A `failed` one
pushes the member "the first comment did not go up". None found by the
deadline pushes "check your first comment" instead, because the API cannot
tell a missing comment from one the list never showed. A profile or post
whose comments cannot be listed (405/404/422) is left unchecked without a
push. Post detail shows the first comment with a copy button and one result
line per channel. Other people's comments are read only to find the member's
own and are never stored.

## Not planned

- Product-tag box, separate sticker buttons, Instagram Stories, and a per-post
  "notify me instead" switch for professional accounts (revisit after real-phone
  tests of reminder channels).

## Defaults chosen (owner does not need to decide)

- One first comment and one note per post, shared by its channels; per-channel
  comments later only if asked.
- The note is never copied into the caption or posted.
