# Trim to fit — 2026-11-22

## Request

The owner asked (2026-11-22) what happens when a clip is longer than a channel
allows. Platforms do not trim a clip that arrives through their publishing API:
they refuse it (Instagram Reels, Facebook Reels, TikTok Direct Post) or, for
YouTube, publish a long video instead of a Short. PostDee blocked such a channel
and offered splitting only. The owner then asked for this flow:

- When Next leaves the clip step and the clip is too long for some channels, a
  warning lists them and offers **ตัดให้อัตโนมัติ** (keep the start of the clip
  up to each limit) or **เลือกช่วงเอง** (a TikTok-style part picker).
- Only the copy sent to that channel is cut. Channels that fit keep the whole
  clip, the original file never changes, and post units are unchanged.

## Update 2026-11-23: start from the length card, no prompt on Next

The owner found the warning on Next confusing and asked for it to go. Now:

- Next on the clip step goes straight to the caption step. A channel that is
  still too long stays red on the clip step's length card and keeps its
  duration line on the channels step, where a tap still offers trimming.
- The length card ("ความยาวคลิปที่แต่ละช่องทางรับได้") shows a tonal
  **ตัดคลิปให้พอดี** button under its rows while any channel on the card is
  too long and has no part. It covers every channel on the card, connected or
  not, so no red row is left after a trim. The owner picked this position
  (option A) from three rendered options.
- The sheet (`showVideoTrimChoiceSheet`) is titled **ตัดคลิปให้พอดี**: the
  over-length channels with "รับได้ไม่เกิน m:ss นาที", then two choice tiles,
  **ตัดอัตโนมัติ** and **เลือกช่วงเอง**, the channels that keep the whole
  clip and the note that the original stays. Its quiet "แบ่งเป็นหลายตอนแทน"
  link was removed on 2026-12-07 (owner decision): the clip step's long-clip
  box already has its own **แบ่งเป็นหลายตอน** tile right beside the trim
  tile. "ยังไม่ตัด" is gone; closing the sheet changes
  nothing. Both choices stay on the clip step.
- Each trimmed row on the card shows "ส่งช่วง {start}–{end}" and **แก้ช่วง**,
  which opens the trimmer for that channel.
- The clip step's split card ("คลิปยาวเกิน N ช่องทาง" with a filled
  "ดูแผนแบ่งคลิป" button, above the length card) felt big and cramped. The
  owner kept splitting and picked option A of three renders: one quiet
  tappable row under the length card, **แบ่งเป็นหลายตอน**, "แบ่งคลิปยาวเป็น
  หลายตอน แล้วโพสต์ทุกช่องทางได้ในครั้งเดียว ตั้งแคปชั่นและเวลาได้เหมือนเดิม"
  (or the check-the-earlier-send note while one is pending, the row then
  disabled). Keys `uploader-clip-split-prompt` / `uploader-clip-split-open`
  are unchanged.

## Update 2026-12-06: one box above the length card, connected channels only

The owner found both ways out hard to see (the trim button sat under five
channel rows and the split row under the card) and asked for them at the top,
with the card limited to the member's own channels and a first-time
explanation. This replaces the two positions chosen on 2026-11-23:

- The length card lists only the connected channels, in its own order; with
  none connected (or while the list is unknown) it lists all five. Its two
  notes follow their rows: the TikTok draft note shows with the TikTok row and
  the Shorts black-bar note with the YouTube Shorts row.
- **ตัดคลิปให้พอดี** and **แบ่งเป็นหลายตอน** sit side by side in one box
  directly above the card (`LongClipActions`, `long_clip_actions.dart`), under
  the heading "คลิปนี้ยาวเกิน N ช่องทาง". Each tile keeps one line that says
  what it does ("โพสต์ช่วงเดียว" / "โพสต์ครบทั้งคลิป"). The box shows only
  while a listed channel is too long and has no part; the tiles stack when
  they do not fit side by side. The card no longer has a button and
  `clip_split_prompt.dart` is gone. Keys `video-duration-trim-to-fit`,
  `uploader-clip-split-prompt` and `uploader-clip-split-open` moved to the
  tiles.
- "Trim video to fit" now trims the listed (connected) channels only, and the
  split tile shows only when a listed channel is too long.
- The first time an account has a clip that is too long for a connected
  channel, with both tiles usable, a guide dims the screen, redraws the box
  over the real one and explains both actions (`LongClipGuideLayer`). Unlike
  the caption step's guide it can be closed: "เข้าใจแล้ว" closes it, and a tap
  on either tile closes it and runs that action. It is remembered per account
  on the device (`long_clip_guide_store.dart`) and cleared with the account.

## Update 2026-12-06: channels come before the clip

In the same change the owner moved the channels step to the front: the seller
walks channels, clip, caption, review. For trim to fit this means:

- The length card, the box, its count, "trim video to fit", the "fits" line in
  the trim sheet, the split offer and the first-time guide follow the
  **chosen** channels. With none chosen they follow the connected ones, and
  with none connected all five (`_lengthGuidePlatforms`).
- Next on the clip step still shows no prompt. While a chosen channel is too
  long and has no part, Next stays on the clip step and shows that channel's
  message; the box on the same step is the way out. Before this change the
  channels step, which came after the caption, was where that message
  appeared.
- Entering review checks the clip again, so a channel added later that the
  clip is too long for takes the seller back to the clip step.
- Since the device check of 2026-12-06 that message names the box's tiles
  ("เลือก “ตัดคลิปให้พอดี” หรือ “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่",
  or the one tile offered) instead of telling the seller to deselect the
  channel, and Next on the clip step returns straight to the review check
  when that check is what sent the seller back.

## Update 2026-12-07: no length warning or trim on the channels step

The owner decided that the channels step is only about choosing channels and
their settings; trimming and splitting are chosen on the clip step. This
replaces the channel-row behaviour of the 2026-11-22 design (item 4 below)
and the "duration line on the channels step, where a tap still offers
trimming" of the 2026-11-23 update:

- A channel row shows no red length line, no "แตะเพื่อตัดให้พอดี", no
  scissors or block icon, for a clip that is too long or too short. It ticks
  and unticks like any other connected channel, and a tap never opens the
  trim sheet.
- A trimmed channel's row no longer shows "ตัดเหลือ …" or **แก้ช่วง**. The
  part shows on the clip step's length card ("ส่งช่วง …" with **แก้ช่วง**)
  and on review, is kept when the channel is unticked and ticked again, and
  is still what is sent.
- "เลือกทั้งหมด" and saved channel sets choose every connected channel,
  including those the clip is too long for.
- The clip step's Next and the review check still stop a chosen channel that
  is too long (or too short) and has no part. Review's length notice now
  offers "แก้คลิป", which goes to the clip step, instead of "แก้ช่องทาง".
- Unchanged: the clip set composer's row for a channel with no prepared clip,
  the saved clip set editor's locked rows (it has no clip step), and the
  website composer.

The numbered flow below is the 2026-11-22 design; item 1 is replaced by the
2026-11-23 update, the button and split-row positions and the step order
by the 2026-12-06 updates, and item 4 by the 2026-12-07 update.

## What the seller sees

1. **Clip step → Next.** If a considered channel is over its limit and has no
   part yet, `showVideoTrimChoiceSheet` lists each such channel with its limit,
   the channels that can use the whole clip, and the choices: trim
   automatically, choose the part yourself, split into parts instead, or not
   now. Considered channels are the post's own channels (selected plus
   unconnected draft channels) or, when there are none, the connected ones.
   The sheet is asked once per clip, length and channel set; closing the
   trimmer or cancelling the split plan is a step back, so the next Next asks
   again. Never in clip-set modes, while busy, or once trimming is locked.
2. **Trimmer** (`VideoTrimScreen`): a preview that loops the chosen part, a
   strip of nine stills across the whole clip, a window with start/end handles
   (48 dp) that can also be dragged as a whole, one-frame nudges, readouts with
   tenths of a second, channel chips and a "same part for every channel"
   switch. A part is never longer than the limit minus 0.5 s, never shorter
   than the channel minimum (or 1 s), and never outside the clip.
3. **Clip step status.** The duration guide and warnings show a trimmed channel
   as fitting ("ตัดเหลือ {length}").
4. **Channels step** (replaced 2026-12-07: the row shows no length state or
   trim; see the update above). A trimmed channel is selectable and shows
   "ตัดเหลือ {length} ({start}–{end})" with **แก้ช่วง**. An over-length channel
   without a part keeps its duration line, adds "แตะเพื่อตัดให้พอดี", and a tap
   offers trimming for that channel (then selects it); "not now" leaves it
   unselected. When trimming is locked or unavailable the row is untappable as
   before.
5. **Review.** Each trimmed channel shows "ส่งช่วง {start}–{end} ({length})",
   plus a note when the cover frame lies outside its part (the nearest frame in
   the part is used).

## How it is sent

- `ChannelTrimPlan` (`channel_trim.dart`) is kept per draft (`channelTrimPlan`
  manifest key, optional, tolerant reader) and cleared when the clip changes.
  Read through a normalizing getter: same clip, channel still over its current
  limit (TikTok Direct Post uses the account limit), valid part. Every duration
  gate counts a channel with a part as its part's length.
- At send time each distinct part of the sent channels is cut from the
  post-watermark file in one segmenter call (display size passed for sideways
  phone recordings): clip split's `FastClipSegmenter` (2026-12-02), held to
  `ChannelTrimCutPlan`. A part may be stream-copied (at the clip's own rate, up
  to Instagram's 25 Mbps) or made on the video hardware only when the result
  needs no render for its channels that FFmpeg's constant-rate part would not
  (`planPublishVideos`, checked before the cut and again on the part made);
  otherwise FFmpeg makes it on its own, as before. TikTok passes a file through
  only at an exact constant rate, so a TikTok part from a variable-rate phone
  recording stays FFmpeg's; a cut from a watermarked copy always does. Copies,
  joins and hardware parts get their index at the front. A cut TikTok receives then goes through TikTok
  preparation; the whole clip is TikTok-prepared only if TikTok gets it whole.
  The whole clip is uploaded only when some sent channel uses it. Every file is
  probed and checked against only the channels that receive it.
- The draft receipt records every upload with its part (`videoRange`,
  `additionalVideos`), saved before any post request; a retry reuses an upload
  only for the same part and preparation policy. Old receipts read unchanged.
- One post carries one video key, so two or more channels with any trimmed part
  are sent as one post per channel at the shared time through the separate-posts
  code (request id `<base>:<PLATFORM>`, started/accepted checkpoints), even with
  the separate-schedule switch off and on every plan; the plan carries a
  `trimSplit` marker so a restored draft does not turn the switch on. One channel
  alone is a combined post with its own file. Once files are uploaded the mode is
  fixed; a change that would need another file asks for a new submission.
- A trimmed post sends `trimmedMediaContentFingerprint` (source fingerprint +
  part) for server retry matching, its cover time shifted into the part, and for
  TikTok Direct Post the TikTok file's duration. Post tiles take the still from
  the source at the matching time.
- No API, schema or server change. Clip sets never use a trim plan.
- QA follow-up (2026-11-22): the watermarked copy can be a few frames shorter
  than the original the ranges were checked against, so the trim cut passes
  `endsMayExceedSource` and a range ending up to 0.25 s past the copy's end is
  cut to its end (clip split stays strict). A send or recovery keeps a saved
  TikTok Direct Post part while the account limit is unknown on the screen
  (`_channelTrimSendRangesFor`), instead of falling back to PostDee's 600 s
  ceiling and losing the part.

## Verification

- New tests: `channel_trim_test`, `channel_trim_send_test`,
  `publish_draft_trim_store_test`, `uploader_trim_send_test`,
  `uploader_trim_flow_test`, `video_trim_choice_sheet_test`,
  `video_trim_screen_test`, `video_trim_languages_test`, plus additions to
  `video_duration_guide_test` and `post_thumbnail_store_test`.
- Changed expectations: four existing tests asserted that an over-length row has
  no tap action. They now tap it, dismiss the trim offer with "not now", and
  check the channel stays unselected (`uploader_duration_alerts_test` ×3,
  `uploader_channels_english_test` ×1). Since 2026-12-07 these tests expect
  the row to tick and the clip step to stop the channel instead, and
  `uploader_channels_no_length_test` covers the rule per platform.
- Offline renders of the sheet, trimmer (light, dark, 360 dp at 2.0x), channel
  rows and review were checked by eye.
- Not yet checked: a real phone (FFmpeg cut of a watermarked or sideways clip,
  TikTok preparation of a cut), and a real-account post of a trimmed part.

## Known limits

- The trimmer assumes 30 fps for frame nudges (the source frame rate is not
  passed yet).
- In the review step the cover capability notice already overflows at 360 dp
  with 2.0x text when a cover is set (existing, unrelated to trimming).
