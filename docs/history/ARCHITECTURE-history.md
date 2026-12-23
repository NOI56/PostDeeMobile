# ARCHITECTURE history

Dated delivery records that used to sit at the top of the root
[ARCHITECTURE.md](../../ARCHITECTURE.md), newest first. They were moved here on
2026-11-13 so ARCHITECTURE.md describes only the current architecture.

- This is a history log, not the current architecture. For the current
  architecture read the root ARCHITECTURE.md and [AGENTS.md](../../AGENTS.md).
  The "Retired Features" table in `AGENTS.md` wins over anything recorded here.
- The record text is unchanged. Section names a record mentions refer to
  sections that are still in the root ARCHITECTURE.md, and paths written in
  backticks are relative to the repository root. Only link targets were
  re-based to this folder so the links still open.
- Add each new dated delivery record at the top, directly under this note, in
  the existing style: `## <Feature> (<YYYY-MM-DD>, <status>)`.

## Copies that know what they were made from (2026-12-23, local candidate)

- The Store link's copy on a device names the published page it was made from,
  and the website keeps the request ids of a send it got no answer for. Both
  replace a guess ("this copy is newest", "that send failed") by a question to
  the server. See the Store link and reminder channel entries in the root
  ARCHITECTURE.md.

## Owner tickets of writes that never leave PostDee (2026-12-23, local candidate)

- The full code check found that every signed-in write kept its owner ticket
  after an unexpected failure, not only the ones that may have reached a social
  platform. After 120 minutes such a ticket stops account deletion until an
  operator releases it. Writes that can only change PostDee's own data now
  always release theirs; posts, connections, captions and unknown routes keep
  the old rule. See "Owner operation review" in the root ARCHITECTURE.md.

## Review fixes for the preview wait and phone verification (2026-12-21, mobile)

- After reviewing Codex's PRs #741 and #745: the smooth preview copy no
  longer tells the seller the phone cannot play the clip, and its wait offers
  "ดูคลิปเดิมเลย". A phone number paste that is too long now says why it
  stayed out, and deleting always works. The 65-second wait for the SMS
  provider pauses while PostDee is off screen.
- The owner checked the OPPO A15 with build 2033: previews play smoothly.

## Channel selection across plans (2026-12-21, mobile)

- On Create post, TikTok audience options appear below the connected
  channels. Next scrolls to the question and the seller chooses the audience
  explicitly. Public-only connections still use their fixed visibility.
- Connect channels uses the same order for Instagram and Facebook account
  types across plans. The server's locks and reminder availability still
  determine which actions a member can take.

## Playable original after a preview copy fails (2026-12-20, local candidate)

- The preview used to open a broken optional copy twice and show an error.
  It now returns to the playable original, keeping its HDR view choice and
  the one-copy limit even when the original needed a second try.
- Widget tests cover opening and playback failures. The Android preview
  benchmark can also exercise a missing copy with the native player.

## Smooth video on the OPPO A15 (2026-12-19, local candidate)

- Build 2031 opened the owner's clips on the OPPO A15, but they stuttered.
  Five error reports from that phone (build 2030) changed the diagnosis below:
  its chip refused every clip, a 442x958 one too, while answering that it
  supports them, so clip size was not the cause. Build 2031 then played them
  with Android's software decoder.
- Likely cause, not yet proven on that phone: on Android 10 the chip cannot
  start on the ImageReader Flutter draws video on, the fault Flutter already
  goes around on Huawei phones. `VideoSurfaces` in PostDee's copy of the player
  gives MediaTek phones on Android 10 a SurfaceTexture instead, on every
  screen that plays a clip.
- When the software decoder still has to play an H.264 or HEVC picture larger
  than 1280x720, the preview makes its small copy (clips up to 60 seconds),
  and the error report `preview_software_decoder` says what the chip answered.

## Clips an older phone's video chip refuses (2026-12-18, local candidate)

- The owner's OPPO A15 (Helio P35, Android 10) still showed
  "ยังเปิดคลิปไม่ได้" on build 2030. On a Galaxy A12 with the same chip the
  published player fails on every clip larger than 1080x1920 (1080x2400,
  1440x2560, 4K) and on every 10-bit clip. Which clip the owner used is
  unknown, so this is the likely cause, not one proven on that phone.
- `apps/mobile/third_party/video_player_android` tries the phone's other
  decoders; `post_video_preview_light_copy.dart` makes a small copy to watch
  when that is not enough. The posted clip never changes.

## Channels set up when chosen (2026-12-17, local candidate)

- Owner decision 2026-12-17: choosing TikTok, YouTube or Facebook on the
  channels step sets it up at once on every plan, with a toast that leaves by
  itself, instead of a settings sheet opening on Next.
  `uploader_channel_ready.dart` (a part of `uploader_screen.dart`) runs after
  a channel tap, "select all", a channel set and an account set, and silently
  after the connections load: it applies this device's remembered answers
  once per account (as review does), answers YouTube's made-for-kids and
  realistic-AI questions "no" when unanswered, and for TikTok Direct Post
  reads the account's details (`_loadBoundTikTokOptions`), keeps the post's
  interaction choices within what the account allows, records TikTok's music
  declaration and sets the consent intent. Where the connection is not
  `directPostPublicOnly` (PostPeer, the free plan) TikTok asks only who can
  view in `tiktok_audience_quick_sheet.dart`, which pops on the answer;
  closing it leaves Next to open the full sheet as before. Review shows
  TikTok's declaration ("เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok")
  in place of "confirmed". No API or stored-data change.
- It also runs silently when a draft is restored; `_setUpChannel` folds that
  automatic change into the saved and autosaved snapshots when the post had
  no unsaved edit, so it neither autosaves nor prompts on leaving. It skips
  clip sets (`clipGroupEditor`, `_clipCaptionComposer`), a post whose media
  was already uploaded and sent (`_activeDraftUploadedMedia`, so recovery
  still matches each part's earlier request), and any moment
  `_platformSettingsSheetOpen` is set (a sheet opened during the
  remembered-settings read stayed usable only this way). PR #725.

## Reminder channels (2026-12-16, local candidate)

- New REMINDER provider that never calls a posting service: reminder channels
  are `SocialConnection` rows with `provider = 'REMINDER'` and `accountKind`
  on the existing Instagram and Facebook platforms (no new `Platform` value);
  reminder posts carry `publishProvider = 'REMINDER'` and rows
  `deliveryProvider = 'REMINDER'`. `modules/reminders/` (runner, routes,
  post routing) and `modules/notifications/reminderNotifier.ts` push once at
  the due time behind a compare-and-set; the member's answer finishes each
  row; 7 days without one expires it. Additive migration
  `20261216120000_reminder_channels` (`SocialConnection.accountKind`,
  `Post.unitFree`, `PlatformPublish.memberNotifiedAt`/`memberConfirmedAt`/
  `memberResult`, `DeviceToken.capabilities`). Switch `REMINDER_CHANNELS`
  (default `off`). API in PR #718.
- Mobile: `features/reminders/` (finish screen, Home and post cards, clip
  downloader into the kept-work folder `reminder_clips`, statuses), the
  account type sheet's reminder page and name sheet, Connections rows, the
  composer split (`uploader_reminder_channels.dart`,
  `web_composer_reminder_split.dart`), push wiring moved from
  `postdee_shell.dart` to `shell_push_wiring.dart`, and the native
  `ReminderShare.kt` MethodChannel with its own FileProvider
  (`reminder_share_paths.xml`) and `<queries>` for Instagram, Facebook and
  Facebook Lite.

## AI captions look at the first 10 minutes (2026-12-15, local candidate)

- Owner decision 2026-12-15: AI captions look at the first 10 minutes of a clip at most, up from 5 (2026-12-12). `aiCaptionMaxSourceSeconds` is 600, so the Standard sound file and the Smart preview stop at `-t 600`, the stills spread over the first 10 minutes, a small clip is sent whole up to 10 minutes, and a split set is windowed only when its clip is over 10 minutes. The windows of a split set still share 5 minutes (`aiCaptionWindowsMaxSeconds`, at most 30 s a part), exactly as before: their joined preview cannot be stopped at a size without leaving later parts unseen, and 10 minutes of busy pictures with sound could pass the AI media limit.
- Measured on desktop FFmpeg the same day: the Smart preview (mpeg4 `-q:v 5`, 1 fps, 480 px short side) took 78-113 kbps of picture on five real long clips (phone camera, CapCut export, screen recording, two test clips), about 9,750-14,100 bytes a second; a 600 s preview with encoded sound was 10.7-10.9 MB. The API accepts 15,000,000 bytes of caption media in all, and the uploader allows a whole clip 13,500,000 beside its stills. FFmpeg's `-fs 6000000` on a 600 s preview gave a 6,085,157-byte file holding the first 339 s that decoded cleanly, so `-fs` overshoots by the index, about 1.5%.
- To keep every file inside that budget with a look twice as long: new `aiCaptionPreviewMaxBytes` (13,200,000) and `captionPreviewPictureBytesPerSecond` (14,000, the top of the measured range) in `caption_media_limits.dart`; new `captionPreviewAudioCopyBudget(lookSeconds)` in `caption_audio_copy.dart` (the smaller of 8 MiB and 13,200,000 minus 14,000 a second, never below 0), exactly 8 MiB for any look up to about 343 s and 4,800,000 bytes at 600 s. The whole-clip Smart preview copies the clip's sound only within that budget for its look, and stops writing at `-fs 13200000`, so a very busy clip shows the AI a little less than 10 minutes instead of failing as `emptyOutput`. The split-set preview copies the windows' sound file only when it is within the budget for the windows' length and otherwise encodes it inside the preview (16 kHz mono, 64 kbps); it has no `-fs`, because parts are described by their place on the joined media and a cut-off file would leave later parts unseen. The older 360 px proxy is unchanged.
- Not changed: the caption time limits (60 s Standard, 90 s Smart), the 30 s per-part cap, the Standard sound copy budget (12 MiB, all or nothing), FFmpeg quality settings, any customer text, and the server.
- Known cost: a clip over 5 minutes takes about twice as long to prepare on the phone and costs about twice as much AI input. The 12 MiB Standard copy budget now covers 10 minutes at up to about 167 kbps, so louder sound on a clip over 5 minutes is encoded instead of copied (256 kbps beyond about 6:30 of look, 320 kbps beyond about 5:15); inside the Smart preview, a 128 kbps track is copied up to about 7:20 of look and encoded beyond it. Not checked on a phone or Test Lab yet.

## A push when a platform drops a connected channel (2026-12-15, local candidate)

- New `modules/postProxy/postProxyProfileWebhooks.ts` (handlers for
  `profile.disconnected` and `profile.connected`, merged into the PostProxy
  webhook map in `app.ts` whenever a PostProxy client exists) and
  `modules/notifications/socialConnectionDisconnectedNotifier.ts`. The state
  lives in `SocialConnection.providerDisconnectedAt`; the store gained the
  optional `findPostProxyConnectionByProfileId` and `setProviderDisconnected`.
  Mobile routes the new push type to Connect channels.

## Split sets show the AI the start of every part (2026-12-12, local candidate)

- Owner decision, the same day as the 5-minute look: a split set made from a clip over 5 minutes would otherwise give opening lines only to parts starting in the first 5 minutes, and none at all when one such part is left. The AI now sees the start of every part, joined: the 5 minutes shared evenly, at most 30 s a part (`captionPartWindowSeconds`, `captionPartWindows`), so 10 parts get 30 s and 30 parts 10 s. Overlapping parts (channels split differently) keep their own windows.
- `CaptionAudioExtractor.extract(windows:)`: copyable AAC is copied up to the last window, then cut with an FFmpeg concat list (cutting the clip itself would start each window's sound at the video keyframe before it); other sound is read per window (`-ss`/`-t` inputs joined by the `concat` filter) and encoded. `CaptionVisualProxyExtractor.extract(windows:, windowsSound:)` decodes the concat list (keyframes only only when keyframes are at most 1.2 s apart) and copies the windows' sound. `FfmpegClipFrameExtractor.call(windows:)` spreads stills over the joined windows. `CaptionWindowMedia` (`NativeCaptionWindowMedia`) bundles the three for the uploader, injectable for tests.
- `_composerCaptionParts` sends part ranges on the joined media; still times are on it too. `_CaptionPreparation.windowsKey` keeps prepared media from being sent for other parts.

## Edited clips and chosen covers survive Android's cache purge (2026-12-12, local candidate)

- After PR #653 moved picked clips out of the cache, its review named clip editor exports as the same gap: `FfmpegClipEditExporter` wrote every export under `Directory.systemTemp` (Android `code_cache`), and Create post kept the file as its clip until a save copied it into the draft. On a nearly full phone Android emptied that folder about once a minute, so the edit was lost.
- Exports now go to `<app support>/clip-edit-work/postdee-clip-edit-*` (`clipEditExportFolder`; constructor `exportRoot` and `supportDirectory` replace `temporaryRoot`). `_purgeStaleExports` keeps its 24-hour age rule and its rule that a folder holding one of the project's sources is never removed, and now also never removes a folder this app run made.
- Chosen covers (and the preview poster, same processor) go to `<app support>/cover-work/postdee-cover-*` (`createCoverWorkDirectory`, 24 hours), because the draft save inside Save and Post fails with "Cover image is unavailable." when the cover file is gone.
- New `kept_work_directory.dart` (`keptWorkRoot`, `createKeptWorkDirectory`, `keepWorkForThisRun`, `removeStaleKeptWork`) holds the rule `createClipSplitWorkDirectory` already used; the split work now goes through it unchanged, except that one unreadable folder no longer stops the sweep of the others. Because Android no longer clears these folders, `UploaderScreen.initState` also sweeps stale export and cover leftovers once per app run (`removeStaleClipEditExportsOncePerRun`, `removeStaleCoverWorkOncePerRun`), found by the branch's `/code-review medium`.
- Left in the OS cache on purpose: short-lived work files (caption audio and visual previews, frame stills, cover strips, calendar cover frames, server thumbnails) and the send's prepared files, which a send checks (`stillOnDisk`) and makes again when gone. Android clears `code_cache` on an app update, so old exports there need no migration.

## Faster AI caption media and the 5-minute look (2026-12-12, local candidate)

- Test Lab (`postdee-bench-20261212-020033`, Galaxy A10, realme C11, Galaxy A06, Galaxy A25) timed each part of the caption preparation. FFmpeg's AAC encoder took most of it (14 s for 60 s of sound on the realme C11, 6 s on the Galaxy A10), in both the Standard sound file and the Smart preview; the keyframe probe took 2-5 s and timed out at 5 s on two phones, which then decoded every frame; Media3 made the Smart preview slower on 3 of 4 phones and up to 10x larger, so it was dropped; and four 4K still decodes at once ran the 2 GB Galaxy A10 out of memory.
- `caption_audio_copy.dart`: one FFprobe media read decides whether the clip's own AAC track (mono or stereo, known size) is copied: up to 12 MiB for the Standard sound file, 8 MiB inside the Smart preview (8 MiB and 4 MiB while the look was 3 minutes). A copy that fails or holds no sound is encoded as before.
- Keyframe probe: CSV listing (`-of csv=p=0`, `parseCaptionKeyframeListing`) without printing it to the device log, 8 s limit (was 5 s). A first version wrote the listing with FFprobe's `-o`; Test Lab (`postdee-bench-20261212-025404`) then showed clip split and post-file FFprobe checks failing on all four phones, because FFmpegKit's FFprobe kept the output file for later reads. The sound check now runs after the keyframe probe, not beside it.
- `clip_frame_extractor.dart`: clips above 1080p take their stills one at a time with `-threads 2`.
- Owner decision: AI captions look at the first 5 minutes at most (3 minutes at first, widened to 5 the same day after the owner saw Staging cost about $0.016 for a 5-minute Smart caption; `caption_media_limits.dart`, `-t 300` on the sound file and preview, stills spread over them, no whole-clip upload of a longer clip, split-set opening lines only for parts starting inside them).
- Test Lab after the fixes (`postdee-bench-20261212-033702`): all 19 steps passed on all four phones, no FFprobe check failure. Standard sound 0.5-2.6 s (encoded: 1.9-12.9 s); Smart preview 5.6-17.6 s (43.6 s on the realme C11 and 36.6 s on the Galaxy A10 before); 4K preview and stills together 11-36 s with no crash.

## Standard downloads its clip in url mode (2026-12-12, local candidate)

- With `AI_CAPTION_MEDIA_INPUT=url`, the caption route sends the clip as a signed link only for tiers whose primary model is outside the Gemini 1 and 2 families (`captionClipLinks.ts`). Smart on `gemini-3.5-flash-lite` keeps the link; Standard on `gemini-2.5-flash-lite` downloads the clip as in inline mode, because a live probe showed 2.5 reads a linked clip about three times slower (9.8 s against 3.0 s inline), which on Staging started the backup model at the 8 s hedge almost every time.

## Send files made while the caption is written, and smaller uploads (2026-12-12, local candidate)

- Owner question 2026-12-12: posting felt slow because every cut and render waited for Post. New part `uploader_early_render.dart` (`_EarlyPublishRender`, kept beside the state through an `Expando` so `uploader_screen.dart` gains only hook lines) makes a single Android post's files once the seller is past the clip step, for a trimmed part or a whole clip that needs an encode or a channel's own copy. Nothing is uploaded ahead.
- The trimmed send's cut-and-prepare half moved into `_makeTrimSendFiles` (`uploader_trim_send.dart`), used by the send and the early work alike. `_PublishPreparationKey.files` now names the picture fit (`_wholeClipPreparationFiles`, `_trimPreparationFiles`). `_takeKeptPublishPreparation` takes early files after a clip-set prefetch and before a kept "Try again" set (`_takeEarlyPublishRender`, matched without the draft ID and fingerprint, then `_KeptPublishPreparation.rekeyed`); it forwards the send's progress and Cancel to work still running.
- The AI caption goes first (caption media preparing, allowance loading, AI writing); input changes, clip/post/account changes and closing the composer delete the files. Test-only `debugEarlyPublishRenderOnAnyPlatform`; `TestPublishDraftStore` now keeps `pictureFit` like the file store.
- Smaller uploads (owner approval 2026-12-12, "ทำเลย"): new part `uploader_early_shrink.dart` adds a second step to the early work. A main file sent with the clip's own streams (remuxed original, TikTok passthrough, fast cut; `_TrimPreparedFile.reencoded` marks the rest) whose video rate is at least `publishShrinkMinimumRatePercent` (150 %) of the main encode's rate is encoded again with `publishShrinkSpec` (new in `publish_video_plan.dart`: `_mainSpec` at the recommended rate, Instagram's limit when Instagram or Threads takes main) through the same preparer, and used only when it is at most `publishShrinkMaximumSizePercent` (85 %) of the replaced file, lasts as long, keeps TikTok's policy and limit, and passes `_publishFileServes` for every destination taking main. `_EarlyPublishRender` gains `made`, `shrinking`, `shrunk` and `taken`: a send takes `shrunk` when finished and otherwise uploads `made` at once while the shrink stops and deletes itself (`_noteEarlyRenderStopping` keeps new work waiting). Seven more tests in `test/uploader_early_render_test.dart` (whole clip, Post before it is ready, trimmed part, TikTok, near-target rate, close while running, a rejected take waiting for the stopping encode) and seven planner tests.
- With main's Media3 crash guard (PR #645) merged in: early work pauses while the app is hidden, paused or detached (`_earlyRenderAway`, `_pauseEarlyPublishRender`, an `AppLifecycleListener` kept in the slot), because a background kill during a Media3 job counts as a strike; two tests cover leaving the app during a cut and during a smaller encode.

## Media3 crash guard (2026-12-12, local candidate)

- An OPPO A38 crashed in its video encoder during a Media3 split part on Test Lab (2026-12-11), and the `nativeMediaRenderEnabled` kill switch only changes with a release. New `Media3CrashGuard` (`apps/mobile/lib/features/uploader/media3_crash_guard.dart`): `startNativeMediaRender` and `startNativeClipCut` write a running file under the app support folder's `media3-guard/` until the native side answers; `readNativeMediaRenderCapabilities` and both starts ask `allowsMedia3()` first.
- A running file of the same build found at the next start is one strike (`strikes` file, `<build> <count>`); the second strike blocks Media3 for that build on the phone, so renders and splits go straight to FFmpeg. A new build starts from no strikes; files of another build are dropped. Folder or package-info failures leave Media3 on.
- `media3_crash_guard` analytics event (`unfinished_jobs`, capped at 16) when a build is blocked.

## Media3 asks the encoder for the full size (2026-12-12, local candidate)

- Test Lab (2026-12-11, `postdee-bench-20261211-223619`): on an OPPO A79 5G, a Galaxy A10 and a realme C11 every Media3 job fell back to FFmpeg, and the app crashed on an OPPO A38 during a Media3 split part. Their H.264 encoders list only landscape sizes or a 16-pixel grid, so Media3's encoder fallback (with portrait encoding on) shrank 1080x1920 to 816x1440, 594x1056 or 592x1056 and the checks rejected the files; FFmpeg asked the same encoders for 1088x1920 and got it.
- New `Media3EncoderSize.kt`: `keepsExactSize` asks Media3's own `EncoderSelector.DEFAULT` and `EncoderUtil.getSupportedResolution` whether some encoder keeps the exact size; only then does the video encoder keep `setEnableFallback(true)`. `SplitEncoderFactory` keeps the sound encoder's fallback on. `MediaRenderer.kt` decides off the main thread before building the Transformer and logs refusals (codec names and sizes); its preflight rounds codec sizes up to the codec's alignment. `ClipCutter.kt` applies the rule to transcoded parts; copy mode is unchanged.
- Test Lab after the fix (`postdee-bench-20261211-234320`, billed to the Production Firebase project with the owner's approval): all five phones 9/9, the four phones above on Media3 for every job at 1080x1920, no crash; Galaxy A06 unchanged.

## Scissors on split parts removed (2026-12-11, local candidate)

- Owner decision: PR #634 is reverted. `uploader_clip_group_part_edit.dart`, `ClipEditorLengthLimit` (`ClipEditorRequest.lengthLimit`), `clipGroupMemberVideoSaveRequest`, `clipGroupMemberSettingsForNewVideo`, `_ClipCaptionComposer.savingPartId` and the four strings in `postdee_copy_split_part_edit.dart` are gone. `_buildPreparedClips` (the part list, no buttons) lives in `uploader_clip_group_parts.dart` so `uploader_screen.dart` does not grow back. Parts are still adjusted on the split screen through `clip_split_part_editor.dart`.

## EP in split clip set captions instead of part numbers (2026-12-11, local candidate)

- Owner decision: nothing the seller cannot see or delete is added to a part. `_sendingClipPartNumbers` and the review's numbering are gone; a part posts its draft as it is. `_recoverClipGroupMember` asks first for that and, on `IDEMPOTENCY_KEY_REUSED`, once more with the numbers builds 2026-12-10 to 2026-12-11 added (`ClipPartNumbering.apply`, kept for that lookup only). The composer saves `numberPartsInCaptions` off unless a part may have been sent.
- An accepted AI caption for the whole set that brought lines turns separate captions on (`_applyComposerPartOpenings(openPartCaptions:)`; undo turns them off and restores the channel captions). `_ClipCaptionComposer.partText` writes "EP 2 <line>" over the channel caption while the set has lines; `withoutOpening` strips any of the app's heads when a set is read back.
- New `CaptionEpisodeMemoryStore` (`features/captions/caption_episode_memory_store.dart`): per account on the phone, on by default, learned on reaching review from the numbered parts' texts (`learnedClipPartEpisodes`), cleared with the account. Not part of the caption style examples, which learn whole captions and not per-part text.

## Landscape picture switch beside the clip card (2026-12-11, local candidate)

- Owner pick "C" after APK 12322: the two-tile `PictureFitChoice` card becomes `PictureFitSwitch`, a small vertical switch placed by `_withPictureFitSwitch` on the right of the centred clip card. Its ends draw the clip's first-frame still (`_pictureFitFrame`, never a chosen cover); tap or drag changes `_pictureFit`. The old heading and question are its semantics label, so no copy changed.
- `PostVideoPreviewScreen.pictureAspectRatio` carries the composer's square-pixel upright shape (`_clipPictureAspectRatio`) to the full-screen preview, which used `VideoPlayerValue.aspectRatio` (the stored shape) and so played a 400:81 clip squeezed upright, whole or filled. The clip-set part preview still uses the player's shape.

## Scissors on each split part (2026-12-11, local candidate)

- Owner request: scissors on each part in "คลิปที่แบ่งไว้" open the clip editor on that part and save its new file in place.
- `ClipEditorRequest.lengthLimit` (`ClipEditorLengthLimit`) gives the editor a fit line and a Next check without a section, so every change is exported. `_UploaderClipGroupPartEdit` (`uploader_clip_group_part_edit.dart`, which now also builds the "คลิปที่แบ่งไว้" card moved out of `uploader_screen.dart`) saves it with `clipGroupMemberVideoSaveRequest`, after checking that the part's clip did not change and the part was not sent, then reloads the set. `_ClipCaptionComposer.savingPartId` shows a spinner on the row meanwhile.

## Simpler caption page for split clip sets (2026-12-11, local candidate)

- Owner request: remove the part-number switch and the opening-line fields from a split set's caption step, keep the AI's per-part lines so parts do not read alike, and hide the main caption while separate captions are on.
- `_ClipCaptionComposer.partNumbers` is now always on unless a part may have been sent; the switch, the line card and `postdee_copy_part_numbers.dart` are removed. Lines stay in the composer's controllers and `ClipGroupDraft.partOpenings`; an AI undo puts the previous lines back (`openingsBeforeAi`).
- With separate captions each numbered part's text is the channel's caption under its line (`ClipPartNumbering.withOpening`, `_composerOpenings`); a set read back strips it (`withoutOpening`) to find the channel caption and to tell the seller's own text apart. `ClipPartNumbering.apply` adds only the number for separate captions, so an edited line is not added twice. Sets sent with separate captions by build 12321 or earlier relied on the line being added at sending; only Staging builds had the lines.

## Landscape clips can fill the screen (2026-12-10, local candidate)

- Owner request: when a clip is landscape, let the seller choose between the whole picture with black above and below (picture 1, the default for a seller who never chooses) and filling the vertical screen with the middle of the picture (picture 2, left and right edges cut), as TikTok's own editor offers.
- `PublishPictureFit` (`whole`, `fill`) in `publish_video_plan.dart`; `planPublishVideos(fit:)` plans a filled landscape clip as a 1080x1920 picture whose specs carry `cropToFill`. FFmpeg cuts the middle in square pixels before scaling (`publishSquarePixelsFilter`, `publishFillCropFilter`); Media3 gets the same cut as `MediaRenderItem.crop` from the probed upright size (`publishFillCropFractions`). Without TikTok, `_preparePublishFiles` still encodes that main instead of remuxing.
- The clip step shows `PictureFitChoice` (two small 9:16 screens drawn from the clip's own still) in place of the old landscape note; the clip card and the full-screen preview show the fill. Drafts store `pictureFit: "fill"` only when chosen; split parts, clip set edits and the group list carry it; the media fingerprint hashes it only when "fill".

## Clips are never squeezed when their shape is misread (2026-12-10, local candidate)

- Owner report: a landscape game recording posted to Facebook Reels and YouTube Shorts came out squeezed into 9:16. The Facebook file (1080x1920) held an 864x1920 picture between 108-pixel bars, exactly the portrait plan for a source read as portrait 1080x2400. A file stored as 1080x2400 in 400:81 pixels (a 2400x1080 picture) reproduces it with today's FFmpeg filter; Media3 widens such pixels itself and stretched the result into the planned box.
- Probes (`readPublishMediaMetadata`, `readTikTokVideoMetadata`, `displayOrientedVideoDimensions`) now size clips in square pixels from `sample_aspect_ratio`, before the rotation; `PublishMediaMetadata`, `TikTokVideoMetadata` and `PublishVideoSource` carry `pixelAspectRatio` (null = square; written to saved receipts only when set). A non-square source never passes through and always gets a prepared main. The picker does not ask the video player for such a file (the player reports stored pixels).
- Publish renders fit instead of stretch when the decoded shape differs from the plan by more than 1% (`publish_picture_shape.dart`, Media3 `fitWhenShapeDiffers` / `ShapeKeepingResize`); split parts too. Cover frames and the clip editor's FFmpeg export draw non-square pixels square first. For correctly read clips the FFmpeg output was checked byte-identical to the old filter.

## Part opening lines in clip-set captions (2026-12-10, local candidate)

- After its number, each part of a split set gets one short opening line that the AI writes with the set's caption from what that part's time range holds (`parts`, `selectedFrameSeconds` and `partOpenings` on `POST /captions/generate-from-clip`, no extra credit). Saved per part with its time range (`ClipGroupDraft.partOpenings`, `clip_part_openings.dart`), editable on the caption step (`uploader_clip_part_openings.dart`), and added at request level by `ClipPartNumbering` like the number.

## Part numbers in clip-set captions (2026-12-10, local candidate)

- New `features/uploader/clip_group_part_numbers.dart`: `clipGroupPartNumber`, `clipPartMarker`, `captionScriptLanguage` and `ClipPartNumbering`, which numbers a part's request (`_createPostWhileLocked` through `_sendingClipPartNumbers`) and its receipt lookup the same way, with one retry of the lookup without numbers on `IDEMPOTENCY_KEY_REUSED` for parts sent by earlier builds. `ClipGroupDraft.numberPartsInCaptions` stores the switch. Drafts and the shared caption are unchanged; see "Part numbers in clip-set captions" in `ARCHITECTURE.md`.

## TikTok App Secret for ad measurement (2026-12-10, local candidate)

- TikTok's Android SDK 1.7.1 signs each event upload (`X-TT-Signature`, HMAC-SHA256 keyed by the `TTConfig` access token); `TikTokAdMeasurement.kt` passed `null`, so uploads carried an empty signature. It now passes the App Secret from Events Manager (`TIKTOK_APP_SECRET`, 16 to 128 letters, digits, `_` or `-`) through the `start` call of `com.postdee.postdee_mobile/ad_measurement`, and both the Dart side and the Kotlin side stay off without it.
- `tool/postdee-production.ps1` refuses a `TIKTOK_APP_ID` without a well-formed `TIKTOK_APP_SECRET` (its message never repeats the value) and clears the secret when the ID is empty; store builds start at 2022 because 2021 is published.

## Release review fixes (2026-12-10, local candidate)

- Scheduled publishing reads the plan with a 24-hour renewal grace for a paid period (or renewing extra set) still `ACTIVE` past its stored end (`workers/scheduledPublishPlan.ts`, `subscriptionStore.readStoredSubscription`, `extraAccountSetStore` grace, `readScheduledPublishLimit`); group cleanup and post stats keep the plain read.
- PostProxy reconciler: one early result read 10 minutes after acceptance for rows due more than 30 minutes later.
- Post allowance: `MonthlyPostUnitReturn` (returned units counted in the month they were returned) and `Post.freeWelcome` (welcome-grant posts outside a paid month's count).
- Mobile composer: an AI caption result is stored with a single-post draft (optional manifest key `aiCaptionResult`, manifest version unchanged), background autosave also covers an open clip-set caption composer, and opening another draft over unsaved changes asks first.

## TikTok ad measurement in Android store builds (2026-12-10, local candidate)

- Owner decision: run TikTok App Install ads, so TikTok must see installs,
  sign-ups and purchases. `apps/mobile/android/.../TikTokAdMeasurement.kt`
  wraps TikTok's App Events SDK 1.7.1 (JitPack, repository limited to
  `com.github.tiktok`) plus the Play Install Referrer library;
  `lib/core/monitoring/postdee_ad_measurement.dart` decides when it runs.
- Off unless an Android store build sets `TIKTOK_APP_ID`
  (`production.local.json`, checked by `tool/postdee-production.ps1`);
  Staging, iOS and the website never run it. It starts after a signed-in
  member passes the 18+ confirmation (`AgeConfirmationGate.onAdultMember`),
  adds `Registration` for a new account and `Purchase` after a Google Play
  purchase (`store_purchase_ad_measurement.dart`), never calls `identify()`,
  and asks the SDK to leave automatic purchase and screen/tap tracking and its
  own metrics off.
- The manifest keeps `com.google.android.gms.permission.AD_ID` (removed on
  2026-11-24); the Privacy Sandbox permissions stay removed and Firebase
  Analytics still does not read the ID. Privacy Policy 1.4 describes it.
- No API change and no migration. Play's Advertising ID and Data safety
  answers must change before the first bundle built from this change is sent
  for review.

## Schedule-ahead days 10 / 15 / 30 (2026-12-09, local candidate)

- The plan table `maxScheduleAheadDaysByPlan` now allows Starter 10 days, Pro
  15 and Business 30 (Starter 14 and Pro 30 before). The billing status and
  the `SCHEDULE_LIMIT_EXCEEDED` body send the member's number as
  `maxScheduleAheadDays`, and the app prefers it over its own table, so a
  later change of days needs no new app build.
- Accepted schedules keep their time; no data migration.

## Business monthly post limit and extra account set caps (2026-12-09, local candidate)

- `apps/api/src/modules/subscriptions/subscriptionEntitlements.ts`:
  `monthlyPostUnitLimits.BUSINESS` is 700 (owner decision 2026-12-09; it was
  `null`, unlimited, since 2026-11-24) and the new
  `maxExtraAccountSetsByPlan` (Pro 1, Business 5, Starter and Basic 0) with
  `readMaxExtraAccountSets`.
- `subscriptions/socialAccountSetLimit.ts` caps counted bought sets by the
  plan's cap as well as by 10 sets in total; `billing/extraAccountSetRoutes.ts`
  adds `readExtraAccountSetBuyingCap` (lower of the effective and purchased
  plans' caps) and the `PLAN_LIMIT` reason.
- No database migration and no new environment variable. Production needs an
  owner-approved API deploy; installed app builds already read the server's
  numbers for quotas, and a new app build is needed to show the new plan lines.

## Capacity alert push mode (2026-12-07, local candidate)

- `apps/api/src/modules/capacity/capacityAlertPush.ts`: the owner's choice of
  which capacity alert levels are pushed to the team's phones (`ALL`,
  `PROBLEM_ONLY`, `OFF`), with a memory store and a Prisma store on a second
  `AdminCapacitySetting` row (id `alertPush`; migration
  `20261207110000_admin_capacity_alert_push_row`). It is not part of
  `CapacitySettings`, so a rollback to older code cannot make the strict
  `global` row read as the starting values.
- `capacityAlertMonitor.ts` takes `readPushMode` from that store (wired in
  `app.ts` to the same store the admin capacity routes save through) and
  skips a level the mode does not allow before claiming it.
- Support chat: `memberMessageView` fills `body` with an emoji stand-in for
  sticker and picture messages so app builds from before PR #470 do not show
  an empty bubble; nothing is stored differently.
- App: `features/notifications/admin_console_link.dart` opens the admin
  console from a `team_capacity_alert` push.

## Free plan welcome grant (2026-12-07, local candidate)

- New table `FreeWelcomeGrant`: one row per phone number (`phoneHash`, an
  HMAC-SHA256 of the normalized E.164 number under an HKDF subkey of
  `REVENUECAT_WEBHOOK_AUTH_TOKEN`) and per account (`userId` unique, set to null
  on account deletion so the row outlives the account).
- The Basic allowance is the grant window `[startedAt, expiresAt)` instead of
  the UTC calendar month; welcome AI caption usage sits in
  `RealClipCaptionUsage` under `monthKey` `free-welcome`.
- The Privacy Policy discloses the code kept after deletion (sections 2, 4
  and 8).

## Exact cuts of B-frame clips on Media3 (2026-12-06, PR #511)

- `ClipSegmentProbeResult.videoReorderFrames` carries FFprobe
  `has_b_frames` from the source probe (`clip_segmenter.dart`).
- `FastClipSegmenter` (`fast_clip_segmenter.dart`) keeps it on
  `_NativePlan.reordersFrames`. For such a source, `_nativePart` asks Media3
  for a transcoded part or piece 0.5 s past its end
  (`_reorderedEndPadSeconds`) unless it ends at the source's end. `_cutBack`
  then cuts it to its range by a stream copy, once more shorter if it still
  runs over, and `_verifyNative(cutBack: true)` decodes its tail. A failed
  cut back is `check_failed`, so the part goes to the next engine.
- Why: Media3's clipping stops at the first sample past the end in decode
  order, which dropped the B-frames shown just before the cut. The part
  failed the length check and the split fell back to FFmpeg
  (`docs/DEVICE_BENCHMARK.md`).
- Unchanged: stream copies, FFmpeg, HDR, iOS, and the clip editor's
  multi-piece export (`MediaRenderer.kt`).

## Plan sales limits and capacity alerts (2026-12-04, local candidate)

- New module `apps/api/src/modules/capacity/`:
  - the owner-saved settings (`AdminCapacitySetting`);
  - the per-member sales rules and counts (`planSales.ts`);
  - the capacity checks, their source and the report reader;
  - a 15-minute alert monitor started by `server.ts`. It claims each push in
    `AdminCapacityAlert` before it sends `team_capacity_alert`.
- `app.ts` builds one plan-sales service and gives it to:
  - the billing routes (`planSales`, `businessPlanOffered`, the readiness
    codes);
  - the extra-sets member reader (`SALES_CLOSED`);
  - the admin extensions (`AdminExtensionDeps.capacity`).

  Member routes fail open when the settings cannot be read.
- The admin console gains the "capacity and sales" page and capacity rows on
  the health page.
- The module list in ARCHITECTURE.md was corrected against the tree: 33
  tracked module directories.
- Plan: `docs/superpowers/plans/2026-12-04-plan-sales-limits-and-capacity-alerts.md`.

## Spanish and Portuguese, Staging only (2026-12-03, Staging)

- `postdee_ui_languages.dart` registers `es` and `pt` with
  `selectable: AppConfig.isStagingBuild`. Their catalogs are split into a
  main file plus `_create` and `_account` parts so no file passes the
  3000-line budget. The website front page adds them only when the host is
  the Staging site or a local host (`web/index.html` sets
  `data-staging-languages`; `site/site.js` removes the picker entries
  elsewhere and refuses a saved `es`/`pt` choice).

## Website front page (2026-12-03, local candidate)

- `apps/mobile/web/index.html` picks a mode in a head script before paint:
  `/app` and `/app/...` boot Flutter through `flutter_bootstrap.js` with hash
  routes; any other path shows the `#site` front page, whose script, styles
  and copy live in `apps/mobile/web/site/` and which loads no app code.
  Cloudflare Pages' `index.html` fallback serves `/app/`, so the deploy needs
  no extra folder or rule. Language and the signed-in check read the app's
  own browser storage without writing to the sign-in store.

## Unused uploads (2026-12-03, local candidate)

- The managed-upload sweep releases completed uploads no post names, 7 days
  after completion, into the existing released-file cleanup
  (`unusedUploadRelease.ts`, cursor `unused-upload-release`, index on
  `ManagedUploadSession(status, completedAt, id)`), and logs
  `Unused uploads released`. The composer's `uploader_publish_refusals.dart`
  part file handles `UPLOAD_MEDIA_EXPIRED` (drop the receipt, save the
  draft) together with the two idempotency refusals moved out of
  `uploader_screen.dart`.

## Audit run-4 rounds 2 to 4 (2026-12-03, merged in PR #465, on Staging and Production)

- ก2, API: `publishScheduler.ts` starts `runSideWork` (the PostProxy work) on every poll beside the due-post round, each with its own single flight (`activeSideRun`), also while the due-post loop is paused; `drain` waits for both. Slow PostPeer publishes of free members no longer delay paid PostProxy posts.
- Config item 7, API: a PostProxy `403` never pauses anyone (`postProxyPublishing.ts`; Sentry operation `postproxy.forbidden`). The refused post backs off on its own and fails as reconnect required only after five `403`s (other failures not counted) and once another group's create went through after its first `403`; the evidence is kept in memory. This replaced a first rule from the same round that read the member's group after a `403`: that rule could pause every call again and again when the read was refused too, counted earlier timeouts toward the five, and failed every paid post when PostProxy refused only writes for the whole account.
- ก7, API: `postProxyPostSync.keepDeliveredPost` keeps a post one platform already received (`isDeliveredRow`: `PUBLISHED`, or `FAILED` and not refundable), cancels its waiting rows with refunds and settles it (Sentry `postproxy.sync.keepSettle`); `DELETE /posts/:id` answers `409 POST_ALREADY_PUBLISHED`. `cancelPost` and `removePlatform` refuse such posts and platforms, and the Prisma `remove` / `removePlatform` add a `platformPublishes: { none: … }` condition, so transfers and rollbacks never remove a delivered result either.
- ต8, API: `publishingReadinessRoutes.ts` checks a ready Facebook row's saved Page against its profile's placements (one lookup per profile per request, a found Page remembered for 10 minutes per instance, at most 5,000 entries).
- ต13, ต15, config item 8 and the retry, API: unpaged post lists are capped at `legacyPostListMaxPosts` (2000); the schedule guard walks its 10-minute cycle one batch of 50 per poll with `postProxyScheduleGuardBatchPauseMs` (30 s) between batches; `postProxyConnectionFlow.ts` sets aside listed profiles naming another group (warning `SOCIAL_POSTPROXY_PROFILE_GROUP_MISMATCH`, a count only) and keeps profiles without a group id for every step (leftover cleanup, completing, transfer) because PostProxy sending `profile_group_id` is not confirmed live, logging how many lacked it as info (`SOCIAL_POSTPROXY_PROFILE_GROUP_MISSING`, a count only, never ids) so the rule can be tightened later; post creation retries `P2010` `40001`/`40P01` like `P2034`. ต2: server and app both strip every leading `#` from a Threads topic.
- Mobile: Store link images are sized on the web by decoding once (`link_in_bio_image_size.dart`, ก3); a Firebase background handler keeps pushes in `BackgroundNotificationInbox` for the signed-in account and the list absorbs them on load and on resume, de-duplicated by `messageId` (ก4); schedule pickers use `features/shared/calendar_days.dart` (ก5); clip-split work folders made in the current run are never swept as leftovers (ต3); toasts with a button get `postDeeActionToastDuration` (10 s) and `persist` defaults to false (ต6); notification history saves times in UTC (ต7).
- ต14, API: `processPublishJobForPost` takes `sendThrownFailurePush`; the in-process scheduler answers no until a provider call started, retries a pre-provider failure up to 3 times and sends the single `FAILED` push itself when no retry follows (`publishFailurePush.test.ts`). `publishOwnerOverlap.test.ts` guards that the due-post loop and the PostProxy side work never block each other through the owner lifetime runner. The delete route also answers `409 POST_ALREADY_PUBLISHED` (empty `cancelledPlatforms`) for a waiting post of the other publishers that the Prisma store keeps.
- Round 4, Mobile: a legacy draft's watermark flag is kept on save and send (`_watermarkOnDraftIds`, ต4); clip-set and split-original saves clamp `updatedAt` to the last save (`ClipGroupDraft.savedAt`, ต10); the next-part prefetch checks a `setStopped` flag after its draft read (ต11) and renders with `showStatus: false` (ต12); Post detail and Calendar show the kept message for `409 POST_ALREADY_PUBLISHED`.
- Not in this change: ก6 (cleanup of uploads no post used) waits for an owner decision (draft PR #464); ต1 and ต5 were judged as designed.
- Compatibility: no schema change, no migration and no environment variable. Deploy the API first; installed app builds read the post again after the new `409`, and older notification history (local times without an offset) still loads.

## Audit run-4 top fixes (2026-12-03, merged in PR #463)

- ส1, Mobile only: drafts and clip sets remember their account set. An optional `accountSet` is stored in a single draft's `manifest.json` and in the clip-set journal (format versions unchanged; older files have none and post through the current choice), copied from a draft to the clip set and parts split from it, and kept out of `publishMediaContentFingerprint`. `uploader_account_sets.dart` posts a reopened draft and every part of a clip set (also on resume) to that set; a removed, locked or inactive remembered set blocks sending with a notice naming it and never falls back to the primary set; a started clip set cannot change its set and stops with `ClipGroupAccountSetUnavailableException` before uploading. While account sets are off the remembered set is ignored and posts carry no `accountSet`, as before. See "Account sets" in the root ARCHITECTURE.md.
- ส2, API and Mobile: account deletion no longer stalls behind a retained owner operation ticket. Mutating GET/HEAD reads always release their ticket, `SOCIAL_CONNECTION_FAILED` releases too, and a ticket older than 120 minutes (`ownerOperationReview.ts`) makes `GET /account/deletion-readiness`, `DELETE /account` and operator deletion answer `409 ACCOUNT_DELETION_NEEDS_REVIEW` before any consent or `DELETING` write (Sentry operation `account.deletionReview`). Operators list and, with `--confirm`, release stale tickets with `npm run owner-operations` (`scripts/owner-operations.ts`, `ownerOperationsCli.ts`; local checkout, `DATABASE_URL`, needs `tsx`). The app shows its own message for the new code (`postdee_shell.dart`). See "Owner operation review".
- ส3, Mobile only: the Store link API client reads saved button destinations with the editor's rule (`core/models/link_in_bio_destination.dart`, matching the server's `readLinkInBioUrl`), so a profile with a `mailto:` or `tel:` button loads in the editor again.
- ก1, Mobile only: upload PUTs (legacy and each multipart part) time out only after 60 seconds without body progress, or 180 seconds (or the body's own send time, if longer) without an answer after the last byte (`api_upload_deadline.dart`); on the website a part gets 180 seconds × the 3 parts in flight.
- ต9, API only: the Sentry operation allow-list (`monitoringOperations`) lists every dotted operation name the API reports, and `sentryOperationTags.test.ts` scans `src/` so a new name cannot lose its tag again.
- Compatibility: no schema change, no migration and no environment variable; the draft and journal formats stay readable by this and earlier builds. Deploy the API first, then ship the app; an older app shows its generic deletion error for the new `409`.

## Admin member search, member notes and unified history (2026-12-03, merged in PR #462)

- Admin console batch 3 on the extension mechanism. `adminActionLog.ts` adds one `AdminActionLog` table for completed admin actions without an audit table of their own; `app.ts` builds one recorder and gives it to `registerAdminConsole` (`actionLog`, best effort for the built-in store page takedown, incident and Dot switch routes) and to `createAdminExtensions` (`AdminExtensionDeps.actionLog`: best effort for cost settings saves, same transaction for notes, fail-closed for the member export).
- Three extensions: advanced member search and CSV export (`adminDirectory.ts`, `adminDirectoryStore.ts`, `adminDirectoryRoutes.ts`, `web/admin-directory.js`, `web/admin-directory.css`; one typed Prisma where clause, keyset paging on the new `User(createdAt, id)` index, capped counts, export in keyset batches); internal member notes (`adminNotes.ts`, `adminNotesStore.ts`, `adminNotesRoutes.ts`, `web/admin-notes.js`; a per-member advisory lock keeps the 100-note limit); and the unified history (`adminHistory.ts`, `adminHistoryStore.ts`, `adminHistoryRoutes.ts`, `web/admin-history.js`, `web/admin-history.css`; three sources read in one snapshot and merged at read time without comparing ids in JavaScript).
- `web/admin.js` gains the member-panel registry `globalThis.PostDeeAdminMemberPanels` (the notes panel is the first) and a `csv` option on the page `api` helper; the sidebar scrolls when the menu is taller than the window. Owners see 16 menu entries, viewers 14. `scripts/admin-preview.ts` and `scripts/admin-preview-directory.ts` (14 invented members) serve the new pages from memory. Opt-in database suites `adminDirectoryDatabase.test.ts`, `adminNotesDatabase.test.ts` and `adminHistoryDatabase.test.ts` (`ADMIN_TEST_DATABASE_URL`). On 200,000 synthetic members every search page answered in under 1 s, a 6,667-row export took about 2 s and an over-limit export was refused well under 1 s. Deployment order: the additive migration `20261203100000_admin_notes_action_log` runs before the API starts; no environment variable and no Mobile build.

## Admin revenue, growth and system health pages (2026-12-03, local candidate)

- Three read-only report pages on the admin extension mechanism, each split into a pure file without a clock, a store with a memory source and a Prisma source (one read-only RepeatableRead snapshot through `readSnapshot`, every query bounded by `asOf`), a route file and a page script: the owner-only "รายได้" (`adminRevenue.ts`, `adminRevenueStore.ts`, `adminRevenueRoutes.ts`, `web/admin-revenue.js`), and for owners and viewers "ตรวจสุขภาพระบบ" (`adminHealth.ts`, `adminHealthStore.ts`, `adminHealthRoutes.ts`, `web/admin-health.js`) and "การเติบโต" (`adminGrowth.ts`, `adminGrowthStore.ts`, `adminGrowthRoutes.ts`, `web/admin-growth.js`). The health page is named "ตรวจสุขภาพระบบ" so it is not confused with "สถานะระบบ", the customer service notice page; it reads only PostDee's own database.
- `createAdminExtensions` now builds one cost settings store and passes it to the cost and revenue extensions, and `adminCosts.ts` exports `netOfVatAndStoreFee` and `extraSetsPriceThb`, so the revenue page prices with what the owner saved on "ต้นทุนและกำไร". `navigate()` in `web/admin.js` scrolls the window back to the top when another page is opened. `scripts/admin-preview.ts` serves the three pages with invented figures. Each page has a pure, a route, a `node:vm` page and an opt-in database test (`ADMIN_TEST_DATABASE_URL`). No table, migration, environment variable or Mobile change.

## Admin console extension points and the cost and profit page (2026-12-02, local candidate)

- New admin features plug in without growing `adminRoutes.ts` or `admin.js`: an `AdminApiExtension` (`apps/api/src/modules/admin/adminExtensions.ts`) gets the authenticated, role-checked `/admin/api` router after every built-in route, and a browser page is its own classic script `web/admin-<name>.js` registered on `globalThis.PostDeeAdminPages` and loaded by a script tag in `web/admin.html` before `admin.js`. The asset route and `scripts/copy-admin-assets.mjs` accept `admin(-[a-z]+)?.(js|css)`. Tests drive the shipped scripts in `node:vm` through `adminBrowserHarness.mts`.
- The first page is the owner-only "ต้นทุนและกำไร" (`adminCosts.ts`, `adminCostStore.ts`, `adminCostRoutes.ts`, `web/admin-costs.js`): an owner types the month's bills once and the page splits them by recorded usage into cost per member and plan, estimated net revenue, profit and break-even. Settings live in the new one-row `AdminCostSetting` table; usage is read in one read-only snapshot with one grouped query. Deployment order: the additive migration `20261202120000_admin_cost_settings` runs before the new code starts, and older code ignores the table. No environment variable and no Mobile change.

## Clip sets sent on the single-post send page (2026-12-02, local candidate)

- Owner decision: a clip set and a single post are sent on the same page, and the review never changes while sending. `_sendClipGroupOnPublishScreen` (`uploader_clip_group_send.dart`) pushes `PublishFlowScreen` for both set entry points (the composer's review step and a saved set's review route) and runs `_submitSavedClipGroup` as its publish operation: each part's own `PublishFlowProgress` (new `onPublishProgress`) becomes one bar for the set with `PublishFlowProgress.partLabel`; accepted posts (new `onAccepted`) feed the done view's `PublishFlowSetResult` rows (`publish_flow_set_result.dart`); a set with parts not received throws `_ClipGroupSendIncomplete` into the page's failure view (`describeError`, `readErrorNote`), whose Try again resends the rest. `ClipGroupReviewScreen(showsSendProgress: false)` keeps its review layout instead of the send art and results list. Waiting for a part's files made ahead now reports the preparing stage. Mobile only; no API change.

## Watermark renderer deleted (2026-12-02, local candidate)

- The automatic watermark, retired earlier the same day, no longer has any code on the send path: `watermark_video_processor.dart`, `_applyAutoWatermark`, `shouldApplyPostDeeWatermark`, `PublishFlowStage.applyingWatermark` and `ClipSegmentRequest.endsMayExceedSource` are gone, so main is made from the seller's clip and trim to fit cuts the seller's clip. `PublishDraft.watermarkEnabled` stays in the draft format and in the media fingerprint for drafts saved by earlier builds. Mobile only; the readiness check now runs before the video is prepared or uploaded, as before.

## Three upload parts at once (2026-12-02, local candidate)

- Owner request for faster posting without uploading ahead of time. The app's multipart upload sends up to three parts side by side (`_sendMultipartParts`, `multipartPartConcurrency = 3`) instead of one after another; the first cancel or failed part fires the shared cancel watch so the parts beside it close at once, the session is aborted, and that first failure is the one reported. Progress sums every part's bytes. Mobile only; the API, its rate limits and the upload contract are unchanged.

## Next clip of a set prepared during the upload (2026-12-02, local candidate)

- Owner request (faster posting, method 2). A clip set used to send one clip at a time, with each clip's preparation (TikTok's constant-frame-rate file, a 1080p copy, a remux) waiting for the clip before it to finish uploading. Now the next clip's whole-clip files are made as soon as the current clip starts uploading (`_ClipPrefetch`), under the clip's own `_PublishPreparationKey`; its send reuses them only on an equal key. Mobile only; no API change.

## Every posted file at most 1080p class (2026-12-02, local candidate)

- Owner decision: short videos are shown at about 1080p on every destination, so a 1440p or 4K clip is no longer uploaded as a 4K main plus a 1080p compact copy. `publishMainSize` caps every prepared main at 1080p class, `isPublishVideoPassthroughEligible` refuses sources above it, and `planPublishVideos` prepares such a source even without TikTok; the remux-only request encodes it (original or a stream-copied cut). One file now serves all channels, YouTube included. Mobile only; no API change. The web composer still uploads the original.

## Threads as a fifth destination (2026-12-01, local candidate)

- New `THREADS` platform (additive enum migration `20261201110000_threads_platform`) through PostProxy only; the app adds it everywhere, sends the `X-PostDee-Platforms: THREADS` capability header, gives Threads its own caption field (500 characters) and an optional topic prefilled from the first hashtag, and enforces the 5-minute limit in trim to fit.

## Post stats on Home (2026-12-01, local candidate)

- Social post analytics, retired on 2026-11-01, returns as post stats for paid plans behind `POST_STATS_SYNC` (default `off`): an hourly sync of PostProxy insights into `PlatformPublish` and `PlatformPublishStatsDay`, two new routes, `stats` on post detail and `subscription.postStats`. `/analytics/summary` and `canUseAnalytics` stay retired for older builds. The app swaps Home's connected-channels card for a warning bar plus the stats card (or a teaser for free members), adds a stats screen and per-channel numbers on post detail.

## Free plan on PostPeer (2026-12-01, local candidate)

- `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` (default `off`, PostProxy mode only) routes each member to one posting provider: paid plans and admin trials to PostProxy, `BASIC` to PostPeer (TikTok and YouTube Shorts only). Reason: PostProxy bills every group for its lifetime and treats connect/disconnect cycles as pricing abuse (2026-12-01), PostPeer bills per post. Both connect flows and both publishing pipelines run in one process; the app locks Instagram and Facebook for free members and asks paid members to connect again after a purchase.

## Empty PostProxy groups deleted soon (2026-12-01, local candidate)

- PostProxy support said on 2026-12-01 that a profile group is billed for its
  whole lifetime, also while it holds no profile. The pricing page's footnote
  says otherwise, and the code had relied on that footnote.
- `modules/postProxy/postProxyGroupCleanup.ts`, rule 5: a group with no
  profile whose set has no saved PostProxy account (an abandoned connect, or
  every account disconnected) is now due once a later run confirms it empty
  (the existing 30-minute double read), instead of after 14 days. Groups of
  sets that still have a saved account keep the 14 days, and a group the
  member is connecting into is still left alone. No schema change.
- `modules/socialConnections/postProxyConnectionFlow.ts`: a group a connect
  created but did not keep (a lost save race) has no record, so the sweep
  never sees it; a failed delete of it is now reported
  (`postproxy.connect.unkeptGroupDelete`, log code
  `SOCIAL_POSTPROXY_UNKEPT_GROUP`) instead of being ignored.
- PostProxy also said that connect/disconnect or delete/recreate cycles made
  only to avoid charges are pricing abuse, so the free plan cannot recycle
  groups; only groups that are no longer needed are deleted.

## iPhone result sounds (2026-11-28, local candidate)

- `ios/Runner/AppDelegate.swift` registers a `ResultSounds` plugin on the
  implicit engine. It answers `com.postdee.postdee_mobile/result_sounds`
  (`play`, `sound: success|failure`), which until now had a handler only on
  Android, and plays through System Sound Services
  (`AudioServicesCreateSystemSoundID`, created on first play). It never
  changes the shared audio session, which video_player sets to `.playback`.
- The Runner's Copy Bundle Resources phase bundles
  `android/app/src/main/res/raw/post_result_success.wav` and
  `post_result_failure.wav` by reference (`sourceTree = SOURCE_ROOT`) rather
  than keeping a second copy.
- No API, schema or push change; on the Dart side only a comment changed.
  Checked by the macOS iOS build only; no real-iPhone check.

## iPhone in-app connect sheet (2026-11-28, local candidate)

- `ios/Runner/AppDelegate.swift` registers a `SocialConnectAuthSession`
  plugin on the implicit engine: a method channel that starts
  `ASWebAuthenticationSession` (one at a time, https on the trusted domains,
  return schemes `postdee` and `postdee-staging` only) and calls back `ended`,
  and a Flutter scene delegate that swallows `postdee(-staging)://social-connect/return`
  so Flutter deep linking never sees it.
- Dart: `SocialConnectAuthSession` tracks whether the sheet is open; the
  connections screen ignores lifecycle changes while it is open and refreshes
  on `ended`. `launchSocialConnectUrl` tries an installed app, then the sheet,
  then the external browser.
- API: `SocialConnectReturnTarget` adds `ios` and `ios-staging`, mapped by
  `postPeerReturnUriByTarget` to the existing app return URLs.

## Files of deleted posts (2026-11-22, local candidate)

- `PostStore.remove` releases every file of the deleted post into
  `ReleasedPostMedia` (one row per owner and key) in the serializable owner
  transaction that deletes the row; it never calls storage.
- `createPostMediaRetentionSweeper` gained two phases after its post phases:
  retry claimed released files, then settle files released more than 24 hours
  ago under the owner lock (`KEPT` when a post still names the key, else
  `CLAIMED`, delete, record `purgedAt`). Shared run rules: each key deleted
  once per run, no new claims after a failure, counts-only logs.
- `retryOwnerSerializationConflict` now also retries raw-query serialization
  failures and deadlocks (`P2010` with `40001`/`40P01`). Before this, parallel
  real-PostgreSQL suites failed on them (3 of 4 runs locally); after, 4 of 4
  passed.

## Publish worker reads the current platform list (2026-11-16, API code)

`processPublishJobForPost` in `apps/api/src/workers/publishWorker.ts` re-read
the claimed post for its caption and per-platform settings, but still took the
platform list and account targets from the queue data. When
`postStore.removePlatform` dropped a platform from a still-queued multi-platform
post because its social account moved to another member or left, an older job
still tried that platform: the publisher's own revalidation blocked the send,
so nothing reached a wrong account, but the platform was recorded as `FAILED`
and the post ended `PARTIAL_PUBLISHED` although every remaining platform
succeeded. The worker now also takes `platforms` and `platformTargets` from the
claimed post and fails closed when it has no platforms. This mattered for a
short race with the in-process scheduler, whose polled copy can be seconds to
minutes old, and for every such post under BullMQ, whose job data is written at
enqueue time. The plan-ended path still records `PAID_PLAN_REQUIRED` for the
job's platforms, because it deliberately makes no extra read inside the owner
lifetime. Queue job listings can still show the removed platform. No route,
body, environment variable or migration changes.

## Trusted hop count set to 2 (2026-11-15, API code)

`app.ts` now sets `trust proxy` to `2` instead of `1`. The `Proxy chain shape`
lines from Staging (deploy `dep-dbsu5im7bikc73cggr50`, main `1180d525`) showed
2, 3 and 4 `X-Forwarded-For` entries for a normal request and for one and two
forged entries, always with a private socket peer, `resolved` 1 and the
edge-reported client at position 2: Render's load balancer is the socket peer,
the edge network adds one entry, and the caller sits second from the right
with forged entries further left. With one trusted hop `request.ip` was the
edge's changing address, so the API-wide, `/auth`, `/ai-edits` and
`/admin/api/*` limiters were shared by customers; they now count per caller
address, and the signed-in limiters still count per account. No route, body,
environment variable or migration changes, and installed apps are unaffected.
Production is suspended and was not measured; its first deploy must show
`resolved` equal to the `cf-connecting-ip` position. Callers behind one shared
public address still share the address-keyed limits. The measurement is
recorded in `docs/history/API-history.md` under the same heading.

## Rate limits per account (2026-11-15, API code)

`modules/security/rateLimit.ts` keys a limiter by the signed-in account when
`response.locals.authUser` is set and by the client address otherwise, can
leave requests uncounted through `counts`, and reports the first refusal of a
key's window through `onLimited` (by default a `Rate limit trace` log line
without the key). `runInOrder` runs handlers as one. In `app.ts` the limiters
for uploads, AI captions, social connections and RevenueCat resync moved from
`router.use(<prefix>)`, where they ran before authentication and could only
see `request.ip`, into the authentication step of
`createAccountAwareAuthMiddleware`: token check, limiter, then the owner
mutation lock and active-account check, so a refused request does no account
work. Store-link images and support chat already ran their limiter after
authentication and became per account through the key change alone.
`modules/security/proxyChainCheck.ts` logs the shape of the forwarding chain
(entry count, private or public kinds, where `request.ip` and the
edge-reported client sit) at most 8 times per process and never an address.
`trust proxy` stays `1`; the API-wide, `/auth`, `/ai-edits` and `/admin/api/*`
limiters stay keyed by address. The measurement behind this change is recorded
in `docs/history/API-history.md` under the same heading.

## Phone verification country list (2026-11-15, Mobile code)

`features/auth/phone_verification_countries.dart` holds the launch countries
(ISO code, dial code, names in the four interface languages, an example and a
loose mobile pattern). `readPhoneVerificationInput` turns a local number or a
`+` number into E.164 and reports a `+` code outside the list separately;
`normalizePhoneVerificationNumber` keeps its old signature and defaults to
Thailand. The screen's country button and sheet use the shared sheet and press
widgets. Firebase's SMS region policy is the server-side gate for the same list.

## Paywall period badge and Staging Test Store plan changes (2026-11-14, merged as main `76960bd9` via PR #167, 2026-11-15)

Found on Pixel_8 after a RevenueCat Test Store purchase of Starter yearly
(APK 12167): the bought card showed a disabled "Switch to yearly" because the
app could not tell the period, and a Business upgrade was refused because the
change path accepted only the device store. Fix: an unknown period marks both
cards of the billed plan as current; Staging builds with a Test Store key
(`test_`) accept Test Store subscriptions as bought in the device store
(release builds never do; entitlements from two stores stay ambiguous).
On Pixel_8 (APK 12172) the Test Store also turned out to report no ownership
type, now accepted for Test Store entitlements only; with that the app shows the
bought Starter yearly as current and offers "Switch to monthly", but the Test
Store refuses every product change on Android (`PurchaseNotAllowedError`), so
real changes still need Google Play internal testing.
Reference: the RevenueCat flow section of the root `ARCHITECTURE.md`.

## Account sets (2026-11-14, branch claude/account-sets)

- **Why:** the owner wants "account 1/2/3" like separate shops, each with its
  own four channels, and one set per post, instead of picking an account per
  platform (PR #155).
- **What:** `SocialConnection.setNumber` (unique per member, platform and set),
  `SocialConnectAttempt.setNumber`, and the `SocialAccountSet` table for names
  and the active choice. Locks are computed per set from the plan limit at read
  and publish time. Posts still bind one account per platform through
  `platformTargets`, all from one set.
- **Open:** the Staging check that one PostPeer profile keeps two accounts of
  the same platform.

## Yearly billing option (2026-11-14, merged as main `e9b84b52` via PR #158, API Live on Staging)

- **Why:** owner decision to offer Starter, Pro and Business yearly next to
  monthly (yearly reference price = 10 × monthly). The API only knew the
  monthly ids, so a yearly product would have fallen through to the
  entitlement fallback, and Starter/Pro checkouts on Android used a plain
  purchase that would start a second, parallel subscription.
- **What:** `subscriptionProductCatalog.ts` maps monthly and yearly product
  ids (with or without a Google Play `:<base_plan_id>` suffix) to
  `{ plan, period }` for the webhook and the subscriber policy. With a
  subscriber client, the webhook reconciles `PRODUCT_CHANGE`, `EXPIRATION`
  and plan-mismatch events from a fresh snapshot. Mobile
  `StoreSubscriptionService.startSubscription` handles all six products with
  immediate upgrades and deferred period switches/downgrades; the paywall shows
  a Monthly / Yearly switch only when the yearly products load.
- **Unchanged:** quotas per UTC calendar month, non-expiring add-on credits,
  `GET /billing/subscription`, Business sale gate, the monthly-only legacy
  direct-store path. No schema or migration. Delivery (pull request, commit,
  Staging deploy and APK) is recorded below.

Delivered: PR #158 merged as main `e9b84b52` (tree identical to PR head `0db6de59`, CI run 43583470745 green); API deploy `dep-dbs3hqrrjlhs73d2i5j0` Live on Staging 2026-11-14 10:34:35 UTC, no migration. No APK built yet; store products not created yet. Details in `docs/STAGING.md`.

## Several accounts per platform (2026-11-14, branch claude/multi-account-per-platform)

- **Why:** the owner wants Pro to connect 2 and Business 3 accounts per
  platform, one chosen account per post.
- **What:** `SocialConnection` is no longer unique per member and platform;
  `activeSelectedAt` records the member's active choice. Store reads rank the
  accounts (`compareSocialConnectionRank`); locks are computed from the plan
  limit at read and publish time. Posts keep binding one account per platform
  through the existing `platformTargets` snapshot. Everything stays off until
  `SOCIAL_MULTI_ACCOUNT_ENABLED=true`.
- **Open:** a Staging check that one PostPeer profile keeps two accounts of the
  same platform; customer copy (Paywall, Terms, store listing) waits for it.

## Deletion evidence retention (2026-11-14, merged as main 139c6ce5, Live on Staging)

- **Why:** the Privacy Policy draft (section 8, both languages) promises that
  account-deletion evidence is kept no more than three years; nothing pruned it.
- **What:** `src/modules/account/deletionEvidenceRetention.ts` holds the fixed
  1,092-day rule and `createDeletionEvidenceSweeper`. `UploadSessionStore`
  gained `pruneDeletedOwners` (Prisma: one bounded `deleteMany` of `DELETED`
  markers without operations or a deletion run; memory: no-op) and
  `AdminAccountDeletionStore` gained `pruneCompleted` (`COMPLETED` rows only).
  `createApp` builds the sweeper with any database and shares one admin
  deletion store with the console; `server.ts` starts it and drains it on
  shutdown.
- **Unchanged:** no route, field, error code, environment variable, schema or
  migration. Readiness, the publish scheduler and the deletion saga are
  untouched.

## Compact clip-set review (2026-11-14, merged as main b184232e)

- **Rows and sheets:** the embedded `ClipGroupReviewScreen` renders one timing
  card plus `ClipGroupReviewPartRows`; each part's `PublishSchedulePanel` and
  `PublishReviewSummary` moved into a bottom sheet that edits the review's state
  directly and rebuilds from a notifier bumped on every state change.
- **Whole-set helper:** `showClipGroupScheduleFillSheet` returns UTC times from
  a first time and a spacing; the review re-checks them (future, plan window,
  same parts) and stores them as ordinary per-part schedules.
- **Unchanged:** saving, confirmation, quota checks and `ClipGroupSubmission`.
  `PublishSchedulePanel` gained an optional `scheduledBody` slot and a public
  `PublishSchedulePickerChip`; single-clip callers are unaffected.

## Per-channel schedule for a single clip (2026-11-14, merged as main 0c0df424)

- **One upload, one post per channel:** the single-post pipeline runs once up
  to the upload receipt, then `POST /posts` is called per pending channel with
  `clientRequestId` `<draft submissionRequestId>:<PLATFORM>` and the same media
  keys. No API or schema change.
- **Draft record:** optional `platformSchedulePlan` in the draft manifest
  (per-channel UTC times, accepted channels with post ids, a started flag), no
  manifest version bump. It is saved before the first channel request and after
  each accepted channel, so retries, recovery and a new attempt touch only
  channels not yet accepted.
- **Lock:** the switch cannot change once sending has started, a channel is
  accepted, or an upload receipt exists, because the combined post and the
  per-channel posts use different request ids.

## Age confirmation gate (2026-11-13, merged as main 19ff902f)

- **Local-first:** the app decides from a per-account record on the device and
  never waits for the server to let a member through. The server record exists
  so another device does not ask again and the provider keeps the time of the
  declaration.
- **Where it sits:** `PostDeeShell.build` shows it after the login gate and
  before onboarding. A decision is applied only while the account and the
  captured session still match, so a late answer for an earlier account cannot
  let the current one through.
- **Server:** `User.ageConfirmedAt` is written with a conditional update inside
  the owner transaction, so the first confirmation wins and an account that is
  being deleted cannot be written or recreated.
- **Compatibility:** an older API answers 404; the app then keeps the
  confirmation on the device only for that run.

## Four-language UI and copy boundaries (2026-11-13, merged as main 0cf48616)

One selectable-locale registry normalizes `fil` to `tl`; existing feature helpers
use explicit app-owned copy catalogs with preserved named placeholders. Unknown
messages and user-authored content remain raw. Known notification pairs can
round-trip through all four UI languages without changing receipt/read identity.
UI language remains separate from AI output, and the same locale reaches dates,
draft labels and device registration. No schema, dependency or provider flag
change. See the [work record](../superpowers/plans/2026-11-13-vietnamese-filipino-ui.md).

## TikTok Direct Post server switch (2026-11-13, merged as main c04635f8)

- **One switch, three enforcement points:** `TIKTOK_DIRECT_POST_ENABLED` is read
  once into the server configuration and passed to the publishing options
  route, the post creation route and the publish worker. Each of them treats a
  missing value as off, so a wiring mistake closes Direct Post instead of
  opening it.
- **Why the worker checks again:** a Direct Post accepted while the switch was
  on may still be queued or scheduled when it is turned off. The worker fails
  that TikTok delivery before any provider call. It never changes the member's
  choice into a draft or another audience.
- **How Mobile learns it:** the TikTok entry of the connections list carries
  `directPostEnabled`. A missing field reads as off, so an app talking to an
  older API hides the choice.
- **Scope:** only the complete member-chosen Direct Post settings are gated.
  Draft delivery and the legacy two-field `DIRECT_POST`/`SELF_ONLY` shape of
  older posts are unchanged.

## Social account ownership and transfer (2026-11-12, local candidate)

- **Ownership rule:** one social account still belongs to one PostDee member at
  a time.
- **Moving an account:** a member who completes OAuth for an account another
  member holds may move it to themselves after confirming in the app.
  `POST /social-connections/transfer` re-reads the attempt and the provider
  integrations, then calls `SocialConnectionStore.transferConnection`. That call
  locks both owners and, in one Serializable transaction, consumes the nonce,
  replaces the holder's connection with the caller's and inserts a
  `SocialConnectionTransfer` row.
- **Afterwards (best effort):** the route removes the previous holder's PostPeer
  integration. `createPendingPlatformPostCanceller` (posts module) removes or
  trims the holder's queued posts for that platform. `createSocialConnectionMovedNotifier`
  (notifications module) sends a localized push.
- **If a cleanup step fails:** publish-time target revalidation still stops the
  holder's old posts.
- **Notice:** the holder sees a 30-day `movedAway` notice on that platform's
  status.

See `API.md`, "Social account transfer".

## Mobile integration (2026-11-12)

Clip parts use accurate input seeking and a 1–6 Mbps source-based bitrate. Only
disposable encoded parts may move into the file draft store; full-length members
copy their retained source. Group membership updates replace the current manifest
without rewriting media, with the existing full-save fallback for legacy stores.
Encoded parts keep their aspect ratio and an even output size with a short side
at most 1080 pixels. Original files and full-length destinations are unchanged.
FFmpeg progress files provide display-only, monotonic duration-weighted progress;
verification must finish before a part counts as complete. Saving remains a
separate indeterminate phase. Progress listeners must not fail an encoding batch.

The integrated UI/error/repost ports retain the same uploader and owner-bound
services. Optional haptics or notification setup must not change publication
success. Fresh post-credit checks apply before new uploads, while existing upload
receipts retain their idempotent recovery path. Post-again creates a new explicit
intent, keeps editable captions/settings and requires fresh platform consent.
It refreshes the previous result before selecting only failed destinations;
an unconfirmed previous result requires an explicit warning. The new composer
has no old media, upload key, request identity or schedule. Selecting its first
local video retains seeded shared/channel text and explicit blanks. The shell
returns to its normal destination after completing that new intent; cancelling
returns to the original detail screen.

Home shows the spendable post-credit total while Account retains the monthly
and purchased breakdown. Uncaptioned draft cards use their local save time;
captions remain titles even if they resemble file names. Optional haptics honor
reduced motion, catch unsupported-platform errors and indicate acceptance only
for QUEUED/PUBLISHING/PUBLISHED/PARTIAL_PUBLISHED results. The notification
permission request is detached from publishing and remains owner/session-bound.
No new API shape, manifest version, dependency or database migration is introduced.
PR #84's combined source passes full Mobile/API CI. Guarded APK 12141 is installed
on Pixel_8. Native Calendar, cancelled post-again and local 4K splitting checks
pass; the split outputs are verified H.264 1080×1920 at 30 fps. Shared Clip/Caption
navigation and Facebook's part editors remain intact. The emulator's low-space
picker cache was reclaimed during the initial long planner check; restoring the
QA fixture and saving through the existing UI allowed the successful split check,
without a source change. Exact evidence, original-data hash comparisons, the
unverified native publishing/notification flows and completed merge status are in
`docs/STAGING.md`. Mobile CI and iOS pin Flutter 3.44.1 / Dart 3.12.1 to match the
validated workspace instead of following a moving stable channel.
See [the integration record](../superpowers/plans/2026-11-12-pending-mobile-integration.md).

## Unified composer and caption pricing (2026-11-12)

The uploader owns one caption toolbar, settings sheet and per-channel target
chooser for normal videos and prepared split sets. Split sets retain their
durable journal/media/receipt identities while selection is separate from the
immutable prepared destinations. Review and per-part scheduling stay inside the
four-step uploader. Existing member submission/recovery remains the delivery
pipeline; removing an extra screen must not remove its safeguards.

Prepared sets support steps 0–3 in the existing `UploaderScreen`; Back from
Caption returns to Clip instead of exiting. Clip shows the original and prepared
parts without replacing or splitting that original again. Per-part cover editing
remains in Review. Progress readiness reads prepared members rather than applying
the original video's duration to every destination. Normal and prepared captions
share the category dropdown and fixed platform order, without a shared-caption
counter list. Length validation remains unchanged. Embedded Review reuses
`PublishSchedulePanel`, `PublishReviewSummary` and the uploader action bar while
retaining per-part schedules, account/receipt locks and durable request identities.

The owner's follow-up restores the existing platform-first caption categories
inside both normal-video and prepared-set caption pages. A platform with multiple prepared clips shows
its part editors; an unsplit platform keeps the ordinary single editor.
Member overrides use the existing per-draft platform-caption maps, while shared
AI results remain defaults for members without an override. Legacy custom part
captions and explicit blanks survive switching modes and reopening. This does
not add a journal version, API field or database migration.

Normal videos retain all four caption values while rendering only the selected
editing category. Category navigation is UI-only; it does not change AI targets,
publishing destinations or form snapshots. Validation reveals the affected
category and leaves the shared draft optional in separate mode. PR #81 was the
previous category delivery. PR #83 adds the shared layout with full checks green.
APK 12140 is installed on Pixel_8; native checks confirm returning between Clip and
Caption in the same uploader, retained text and Facebook's three part editors in
one category. All eight temporarily offloaded videos were restored and 84 app JSON
hashes matched before opening the app; sign-in and 12 drafts remain available.
Native Review scheduling could not be entered with this account's zero connected
channels; widget tests cover it. The Staging API still uses the existing
`4fd447c8` deployment, with no contract or migration change in this follow-up.

Restricted or empty selections use local journal v2; all prepared destinations
remain v1-compatible. The new reader validates both versions. Do not downgrade
Mobile while selected-target v2 journals exist: an old parser rejects v2, but
legacy recovery can restore a v1 backup or expose members as ordinary drafts.

Caption cost is a server-authoritative per-generation tier price: Standard 1,
Smart 2. Optional pricing capability/request metadata lets new Mobile confirm
the exact price while the API accepts installed clients' exact historical
quotes and charges the lower new price. No schema migration is needed. Deploy
API before Mobile. See [the implementation plan](../superpowers/plans/2026-11-11-unified-caption-wizard.md).

## Parent-uploader caption scopes (2026-11-06, Staging APK 12118)

The current local follow-up keeps the prepared-set caption composer in the
existing parent `UploaderScreen` State, using its real `_currentStep == 1`
caption page, header and navigation. `uploader_clip_group_composer.dart`
coordinates the owner-bound journal, retained source and member drafts without
turning the backup into a single-post delivery. `ClipGroupReviewScreen` remains
the later per-member review, timing, consent and final-confirmation boundary;
its existing submission/checkpoint/recovery pipeline remains authoritative.

`ClipGroupCaptionSelector` derives All and available owned-member choices.
A full-length choice requires an owned source backup and measured source
duration; matching the final part endpoint alone is insufficient after manual
cuts. The backup itself is excluded. Platform labels come from each member's
immutable planned set, with All showing the union, not a Cartesian product of
clips and channels. Same-range members still share the planner's deduplicated
media; affected-channel mode may mix full-length and split delivery members.

Shared, per-clip and per-platform captions retain their distinct inheritance
and override state. Map presence distinguishes an explicit blank platform
override from fallback. Scope changes must preserve input and owner/context
validation; accepted or unresolved receipt intents remain locked. The whole AI
section starts collapsed and manual generation keeps its existing source,
language, cost, preview and undo boundaries. No implicit provider operation is
added by selecting a scope or opening the composer.

Existing draft/journal formats and server contracts remain in use; no database,
API, entitlement or environment migration is required. Final runtime `37b182ef`,
from verified `main e4004355`, also derives the footer destination count from
the real prepared-set targets. Full analysis is clean (18.2s); a fresh full
Mobile run passes 5,607 tests / 13 opt-in skips, zero failures, in 12m23s.
Exact-source APK 12118 is installed with unchanged UID/storage and all 171
current private files byte-identical before/after update, including unchanged
original 57 JSON manifests and 48 media files. Earlier `e7fa4a57` / APK 12117
native split/save/reopen and override proof remains attached to that source;
the fresh 12118 native acceptance boundary is recorded separately in the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md).
Earlier APK 12116 checks below remain historical evidence for the preceding
group-owned caption route. No new main merge, push or API deploy occurred;
live AI, store purchase and social publishing are outside this verification.

## Prior group-owned caption route (2026-11-05, Staging APK 12116)

`ClipGroupReviewScreen` remains the owner of group state, the shared controller,
saving, navigation and submission. Familiar create-post chrome and a compact
split summary wrap the existing `UploaderScreen` shared-caption editor; this
does not turn a group into a standalone single-post form. Keep the same editor
alive through the read-only range sheet and Next/Back, including its manual
AI, style/language context and current input. Per-member caption/AI, cover,
channel and inheritance actions remain reachable through the explicit manager
and later review steps. Per-clip times still precede final confirmation.
Owner/busy/receipt/context validation and the journal/publishing pipeline remain
in place. The normal uploader order is unchanged. No API, schema, entitlement,
environment or migration change. Mobile checks and emulator acceptance pass on
Staging APK 12116; source remains local. Exact evidence is in the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## App-language delivery context (2026-11-05, local candidate)

App language (`th`/`en`) is request context, separate from caption output choice
and detected speech. A shared API normalizer strips regions, falls back to
English for unsupported values, and preserves absent values as legacy. Device
registration persists nullable language in both stores. A shared push helper
groups each owner's tokens by language and settles each delivery/cleanup
independently; legacy null tokens keep Thai. Existing data payloads and account
deletion cascade remain unchanged.

Mobile language changes refresh only an already registered token with a current
signed-in session binding, using the existing serialized synchronization and
late-session cleanup. Known publish/support-reply messages localize in both
directions; unknown stored text stays intact. Every clip-caption request carries
the current app language. It changes only Automatic's final fallback and default
prompt wording; explicit output language, evidence priority, grounding and
credit handling remain intact. Missing app language retains the old Thai prompt.

Migration `20261105010000_device_token_language` is additive with no backfill.
Apply migration/API before Mobile; no flags, environment or dependency changes.
Local validation and delivery limits are in the [work record](../superpowers/plans/2026-11-05-multi-country-push-caption-language.md).

## Explicit source ranges for split parts (2026-11-05)

`ClipSplitPlan.create(segmentOverrides: ...)` accepts optional per-channel
source intervals at normalized microsecond precision. The automatic part count
and channel duration rules remain authoritative; ranges must be ordered,
non-overlapping and inside the source. Gaps are intentional omissions. In
`sameParts`, one override applies to every selected channel and conflicting
overrides fail closed. Unchanged planning and legacy first-boundary inputs stay
compatible. The UI exposes this only for multi-part destinations, preserving
the full-video meaning for unsplit destinations and existing saved groups.
The same validated intervals drive preview, grouped-file deduplication, native
encoding and existing local group source-range fields. No local schema or API
change, and no source file rewrite. AI still reads the full retained original
when invoked from the shared-caption editor.

## Clip editor route boundary (2026-11-05)

`UploaderScreen` is body content, including when `fullScreen` enables its exit
handling. The shell and separately pushed clip-member routes must supply their
own themed `Scaffold` and `SafeArea`. The shared-caption editor is embedded in
`ClipGroupReviewScreen` and inherits its Material surface; do not wrap that
embedded instance in another Scaffold. The 12111 fix adds the shell only at
the member route boundary. No data or publishing contract changes.

## Posting usability follow-up (2026-11-05, Staging APK 12110 checked)

The Mobile composer reuses existing validation when opening review. AI result
reuse is ephemeral and bound to the current owner/media/writing context; reopening
valid choices does not call upload/generation or change quota rules. It requires
explicit Apply and retains manual-edit/undo/session protections.

Group list display metadata comes from validated owner-bound journals while
retaining the original `PublishDraft` payload for resume and recovery. Submission
activity is presentation-only. Accepted receipts stay separate from actual
delivery outcomes; per-item status opens the existing post-detail loader and its
platform-specific next steps. No persisted manifest, API or database migration.
Analysis, the complete Mobile suite and native emulator checks for `3e52737a`
are recorded in the [work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## Shared caption language catalog (2026-11-04, local candidate)

`shared/caption-languages.json` snapshots the 109 documented general-use text
languages with localized labels, aliases and permissible script families.
`scripts/generate-caption-languages.mjs` emits static TypeScript and Dart data;
the generator's validation and CI `--check` prevent API/Mobile drift without
introducing a runtime network dependency or another catalog endpoint.

The provider resolves canonical output codes (including `mni-Mtei`) independently
of source-speech detection, sends a readable language name/code to writing and
audit, and checks obvious script mismatches using the catalog's writing systems.
Those guards do not identify languages sharing a script or certify model quality.
The Mobile picker searches labels/codes locally, preserves explicit choices in
drafts, and protects cancelled/obsolete selections and busy generation states.
Existing quota/refund, platform validation and clip-duration guidance are retained.
API precedes Mobile; no schema or environment change.

## Shared-caption-first clip sets (2026-11-05, Staging APK 12109 checked)

The uploader's approved inline card opens a pure duration plan and source-range
preview. `ClipSplitPlan` derives balanced ranges from the existing platform
duration rules, supports affected-channel and common-part modes, and groups
equal ranges into at most 64 file/draft jobs. An unknown TikTok Direct maximum
cannot be substituted with the inbox-transfer ceiling.

After confirmation, the uploader persists the original form as a local draft.
`FfmpegClipSegmenter` writes new H.264/CFR30 outputs, retains audio as AAC when
present, probes each result and scopes cancellation to its own native sessions.
It seeks on the input before decoding each part and picks a source-following
video bitrate capped at 6 Mbps (2026-11-11).
`ClipSplitDraftService` moves verified results into new owner-bound drafts
(full-length destinations copy the source), retains the source and rejects
changed source files or obsolete sessions. It tags the original through an
in-place manifest update instead of re-copying its video, falling back to a full
save for stores or manifests that cannot do that.
Reusable publishing choices, including Facebook Publish/Page draft and AI
disclosures, survive; per-media confirmations, upload receipts, covers and
scheduled times do not transfer to the new part intents.

`ClipGroupDraft` adds an owner-bound version-1 local journal alongside existing
drafts. Optional group ID/source-role fields keep draft manifest version 3 and
legacy reads compatible. Group writes share the owner's serialized store queue
and compare revisions; immutable membership preserves independent submission
IDs, source intervals and planned destinations. The original remains stored and
is hidden as a source only for a valid group. Manifest projection repairs missing
tags and leaves orphan/conflicting records visible as ordinary drafts.

`ClipGroupReviewScreen` opens with the shared caption expanded and the existing
AI panel directly inline. The user must explicitly start generation. Shared AI
resolves the full retained `group.sourceDraftId`, never a first part, and cannot
rewrite the original backup. Compact member rows retain caption overrides,
member AI editing and cover/channel actions; switching back to shared inheritance
requires confirmation. Shared edits skip custom/accepted intents and are locked
against unresolved receipts. Existing quota/style/undo/fallback behavior remains.

Optional `ClipGroupCaptionContext` stores guidance and canonical `auto`/109-code
language preferences in the version-1 journal. Old journals omit it and read as
null; unrelated copies preserve it. The existing journal byte cap applies, and
completed groups cannot rewrite context. Auth/session, group revision and source
identity guards discard stale asynchronous AI results before applying changes.

Schedules retain separately remembered desired dates/times. Switching to immediate
delivery clears effective child schedules while retaining desired times; there
is no interval rule. Child editors lock media/destination membership and bind
to the opening auth lifecycle. Group intent is checkpointed before member saves,
and the final set requires explicit confirmation.

`ClipGroupSubmission` serializes existing single-post operations. Fresh quota,
readiness, media and consent checks remain authoritative per clip. Accepted post
ID/status/effective schedule are persisted by revision before child deletion;
partial completion never rolls back an accepted post. Unknown results recover
the original intent first. Explicit Not Found can retry the same request ID and
receipt after fresh review; lookup errors and expired unknown schedules do not
issue a new POST.

Preparation failures roll back only untouched, unaccepted new groups/drafts and
report residual IDs. Source tag/untag writes preserve the latest source metadata.
Edited or accepted groups survive cleanup failure. Process termination can leave
partial local drafts; inspect Drafts before retrying. No cross-process batch
transaction, backend/schema/environment/entitlement change or retired AI-editor
restoration is introduced. Variant 2 source `54b222638` builds on `cffe7191` and
verified `main` `8a340638`; final analysis, full Mobile suite and guarded APK 12109
build/install passed. Native direct caption landing, custom/shared propagation,
context-only Back saving and force-stop/restart passed. All 22 older JSON files
and the new source manifest/video hashes stayed unchanged. The work record
separates current proof from APK 12108's earlier grouped review and APK 12104/12105 splitting
evidence remain historical. Live AI, native paid scheduling, real publishing,
iOS and physical phones remain unverified. No API/provider/credit-rule change,
migration, bootstrap change, merge or push is included. See the
[work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## Caption language preference (2026-11-04, local candidate)

Caption requests add an optional validated output-language code. The media
evidence pass continues to transcribe/detect the source independently; the
caption-writing and grounding-audit passes share the resolved output preference.
Explicit translation does not replace the source transcript or weaken factual
grounding. Omitted/automatic requests retain the existing speech-first behavior.
The response context separates detected speech from selected output language.

Mobile keeps the choice in the uploader state and local draft, sends it for both
shared and per-platform generations, and protects pending results when inputs
change. Credit accounting, user scope, cleanup and existing fallback behavior
are retained. No persisted server model or migration is added; API precedes
Mobile. See the [work record](../superpowers/plans/2026-11-04-caption-output-language.md).

## Clip duration guidance (2026-11-04, local candidate)

`platformVideoDurationRule` supplies both the uploader guide and Mobile duration
validation. Missing measurements remain unknown; final outgoing-media preflight
and TikTok preparation/Direct revalidation retain their existing checks.
TikTok inbox transfers use the PostDee 600-second ceiling. Direct Post uses the
smaller of the creator maximum and that ceiling; advisory reads never provide
privacy choices or posting consent.

A separate read-only creator-limit cache is scoped to the auth lifecycle,
connection identity/revision and request generation. Connection refresh and
session changes clear it; late responses cannot populate another account.
Resume refreshes the advisory limit, failures offer retry, and content edits do
not invalidate account capabilities. The actual Direct Post flow still loads
and validates fresh provider options independently before sending. No database,
API contract, environment or server-side probing changes are introduced.

## Package Test Store activation (2026-11-04, Staging)

The initial activation configured RevenueCat Test Store and four Staging
overrides only; its 02:37 Thai-time API source was `2893dabd`, without schema or
migration changes (30 migrations). The APK tested in that round was 12101
(`322c02c0`), with billing/config/model code identical to the documentation
baseline `16fe7742`; this task did not reinstall.
Business uses its subscription entitlement; consumables use immutable receipt
grants and do not unlock membership. Closing sales must preserve receipt
recovery, Business-aware readers and grant snapshots. Production and code
defaults are unchanged. Native Business and all three top-ups, including repeat
Small, passed server-confirmed sandbox acceptance; refunds, interrupted recovery
and real-store replacement remain unverified. A later APK 12103 readback against
Staging API `927a3020` confirmed 550/300 retained credits after an additional
Large purchase and final subscription expiry. A delayed sandbox renewal webhook
had successfully extended Business earlier; no grace policy was added.
See the [delivery record](../STAGING.md#package-test-store-activation-2026-11-04).

## Scheduled-caption mutation and publish snapshot (2026-11-03, local candidate)

The additive caption route uses the same owner-operation and per-post mutation
guards as rescheduling. Both repositories compare owner, `QUEUED` status,
schedule and update version atomically before replacing caption/settings. Only
caption and YouTube-title keys are merged; no new database column or migration
is required. Public posts expose an additive update version for concurrent clients.

BullMQ data remains a scheduling/target snapshot, but its caption/settings copy
is no longer authoritative for sending. The shared worker reads owned persisted
caption/settings after the successful publish claim and takes one coherent
snapshot. Caption edits cannot succeed once the row is `PUBLISHING`. The same
boundary covers memory polling, including edits between poll and claim. Failure
to load the claimed owned row fails closed. Existing retry/recovery, target,
TikTok and Facebook Reels behavior remains in place. API precedes Mobile.

## Theme membership projection (2026-11-03, local candidate)

Store-link styling separates authored data from effective rendering. The
stored appearance is retained across subscription expiry; a copied Simple
projection is used when active paid or admin-trial membership is absent or
unavailable.
Text, links and owned images remain user content. Public rendering resolves
membership for the owner from an internal owner/profile snapshot, without
exposing the owner identifier or using visitor subscription headers.

The subscription API exposes an additive premium-theme capability. It follows
the effective plan, so an active admin trial enables it (changed 2026-11-12;
before that only a purchase did). Consumable banks and development plan headers
cannot enable it. Selection/publication
and Mobile application use the same Simple-free/non-Simple-paid boundary,
including legacy theme IDs. Existing premium styling may be retained during
content edits, but a new or changed premium style requires access. Legacy
catalog conflict handling and image lifecycle protection remain in place.
Membership restoration changes the effective view, not the saved design.
Expired explicit style retention validates the current row synchronously in
memory or inside a Prisma Serializable transaction. The validator is internal
and never part of request JSON or stored profile data.
No schema migration, automatic deletion or hosted rollout is part of this change.

## Combined Staging integration (2026-11-03, Staging Live)

The owner-approved combined source is Live on Staging at `bd096ea3`, preserving
`6c7ff068` package/top-up behavior and catalog-4 3D/Cartoon readers while adding
Business-aware readers and posting-readiness UX. All 30 migrations are applied;
the API rollout preceded the APK 12096 update. Business and replacement-tier
sales retain default-off code, with environment values unchanged and actual
Dashboard values unread. Native billing/store activation remain pending.
After Business rows exist, rollback must retain Business-aware readers and the
enum; do not down-migrate or delete purchases. Production is unchanged.
See [delivery evidence](../STAGING.md#ux-การโพสต์และแพ็กเกจ-business--3-พฤศจิกายน-2026).
Dated preparation records below retain their original scope.

## Premium storefront category (2026-11-03, local candidate)

Catalog version 5 adds the `premium` category (twenty designs) on five
premium-only compositions: `crest` (full-width picture fading into the page,
avatar on its edge, diamond ornament), `cameo` (avatar in the middle of the
picture), `portal` (arched window, avatar on the sill), `atelier` (avatar and
name on the left) and `vitrine` (framed picture, avatar beside the name). Link
finishes are plate, gilded, notched, hairline, stitched and pearl. Public CSS
is `linkInBioPremiumStyles.ts`; native widgets are
`link_in_bio_premium_scenes.dart`; both share one geometry table. Pictures are
SVG written as code in `scripts/premium-storefront-art/` (original, no text,
fonts or third-party assets, enforced by `scenes.test.mjs`) and bundled as
byte-identical PNGs for API and Mobile. The classic `luxury` category stays in
the catalog for saved pages and is no longer listed. See the
[premium plan](../superpowers/plans/2026-11-03-premium-storefront-templates.md).

## Cartoon storefront category (2026-11-02, second set 2026-11-03, local candidate)

Catalog version 4 adds the `cartoon` category (twenty designs) on seven
cartoon-only compositions: `banner` (cropped full-width drawing, overlapping avatar),
`beside` (transparent drawing beside the avatar), `signboard` (the logo hangs as
a shop sign over the drawing), `panels` (framed comic panel, avatar panel and
caption box), `chat` (bubble cluster, name in a bubble, alternating bubble
links), `stage` (the avatar in the middle of the drawing) and `pinboard` (the
logo as a pinned photo). Cut link shapes (arrow, flag, pixel steps) draw their
shadow on the list item and keep keyboard focus visible there. Public CSS is `linkInBioCartoonStyles.ts`; native widgets are
`link_in_bio_cartoon_scenes.dart`; both share one geometry table and link
edges. Drawings are SVG written as code in `scripts/cartoon-storefront-art/`
(original, no text, fonts or third-party assets, enforced by
`scenes.test.mjs`) and bundled as byte-identical PNGs for API and Mobile. See
the [cartoon plan](../superpowers/plans/2026-11-02-cartoon-storefront-templates.md).

## Additional Business subscription (2026-11-02, local candidate)

An additive `SubscriptionPlan.BUSINESS` enum value feeds the shared subscription
entitlements: 400 post units and 220 AI caption credits each UTC month, and
50 persistent Link-in-Bio rows per account. Authoritative API publish admission,
Mobile DTO parsing and draft capacity all support 50. Scheduling and visual
caption access inherit Pro. Purchased and temporary trial plans use the same
new value; lower trials cannot reduce purchased Business rights.

RevenueCat subscriber snapshots prioritize Business over Pro and Starter and
reconcile active rights after lifecycle events. Real Business checkout and
recovery use RevenueCat; both API readiness and Mobile SDK dispatch fail closed
for the legacy direct Store bypass. That bypass lacks the authoritative native
current-status/grace/refund contract needed for this new product. Existing
Starter/Pro direct paths retain their behavior. Exact store identifiers and native quotes
identify checkout items. The server's default-off Business offer flag and a
plan-specific readiness echo protect against opening checkout against old APIs;
restore and receipt fulfillment remain independent of sale visibility. Existing
post/caption accounting and immutable consumable grant snapshots are unchanged.

A Business-specific gateway capability validates current SDK ownership for both
fresh buys and upgrades, without changing the legacy generic purchase adapter.
Android upgrades supply the unambiguous old product and Store price proration;
iOS retains same-group replacement after checking current Store ownership.
Cross-store, shared, multiple or stale memberships fail before purchase and
require reconciliation, with no fallback that could create a second membership.

The additive enum/paid-trial constraint migration precedes all new Prisma/API
readers, then compatible
Mobile and separately approved sandbox/store activation. Old Mobile readers do
not understand Business or 50-link payloads, so activation requires compatible
builds; rollback must retain Business-aware readers once these rows exist.
Business is a provisional name, not an approved marketing decision. The earlier
`5fa8965` Staging preparation excluded Business; the owner now authorizes the
combined candidate's merge, push and Staging delivery. Verification and actual
deployment readback are still required before reporting success.

## Package categories and immutable top-up grants (2026-11-02, consolidated draft)

The paywall separates Main plans and Add-ons without changing plan products.
For catalog v3, each offer owns its sale state; the legacy scalar flag cannot
override disabled replacement offers. Loading, errors, owned balances and pending
recovery retain the Add-ons content, while a completed empty disabled catalog
shows a localized empty state. Only these paywall safeguards are taken from
pending PR #50; its auth/home/profile/shell/uploader changes are excluded.

An append-only server product registry maps the new 40/25, 90/50 and 190/100
packs to distinct consumable SKUs. The historical 100/50 product keeps its
meaning. Receipt identity remains store/environment/canonical transaction,
bound to its original owner and product. First delivery freezes
`postUnitsGranted` and `aiCaptionsGranted` in memory and PostgreSQL; duplicate
confirmation/webhook deliveries and refund tombstones preserve the snapshot.
The migration defaults historical rows and late old writers to 100/50 and adds
quantity constraints plus a trigger preventing grant edits.

Grant readers sum the frozen quantities and count actual transactions. Existing
post allocations and caption usage still consume their separate banks after
monthly quota, including lifetime spend and refund deficits. New catalog fields
are additive to the legacy scalar response. Mobile resolves each selection and
localized quote by SKU while retaining one account-wide unfinished purchase and
its exact receipt namespace across product changes and app restarts.

New-tier sales are gated off by default. Migration/API rollout must finish on
every instance before new Mobile and different-sized SKU sales. An old
count-based reader is no longer a safe rollback after those purchases exist.
No hosted change is included. See the [consolidation record](../superpowers/plans/2026-11-02-packages-consolidated.md).

## Second 3D storefront set (2026-11-02, local candidate)

Catalog version 3 adds ten 3D scenes on five new compositions: `showcase`
(full-bleed banner, overlapping avatar), `neon` (inset glowing banner),
`split-art` (art beside the avatar), `tile-grid` (paired tile links) and `slab`
(art shelf below the name). Public CSS lives in `linkInBio3dSceneStyles.ts`
and native widgets in `link_in_bio_3d_scenes.dart`; both share the same fixed
geometry table and link materials, while the original ten keep their rules.
Artwork is rendered procedurally by `scripts/3d-storefront-art/` (WebGL ray
marching, no third-party assets) and bundled byte-identically for API and
Mobile. Route serialization now compares each template's release with the
client's catalog header. See the
[second-set plan](../superpowers/plans/2026-11-02-3d-storefront-second-set.md).

## Caption evidence and request lifetime (2026-11-01, Staging API delivered)

The real-clip Gemini provider separates multimodal evidence extraction from
text-only caption writing and a final evidence audit/repair. Pure audio cannot contribute visual observations;
seller guidance and style samples never become product facts. All three stages
share a bounded, cancellable lifetime. The route owns cancellation/refunds and
media admission, and validates generated text using publishing constraints.
Evidence is request-local: no transcript cache, new database model or additional
retention is introduced. User credit costs remain per selected channel.

Mobile reuses retained media-preparation helpers to make a bounded visual proxy
when large clips lack extractable audio; this does not restore retired editing.
Shared-caption preview/selection/undo follows the existing owner, source and
text-staleness guards. Fallback leaves current text intact. API first, then
Mobile, with no schema migration or new environment variable. See [implementation
and verification](../superpowers/plans/2026-11-01-caption-quality-reliability.md).
Staging runs `604ecad7` with unchanged schema/environment; English live quality,
native proxy preparation and hosted end-to-end acceptance remain pending.
Production is unchanged. See the [delivery record](../STAGING.md).

## Preserved-work integration (2026-11-01, main / Staging API delivered)

Storefront readability stays in the existing HTML renderer and native preview
helpers, including the ten 3D compositions. Publishing contrast uses existing
theme colors and an opaque label fill without changing result transitions.
Push diagnostic categories pass the existing final Sentry allowlist; Mobile's
gateway owns separate work/prompt deadlines while preserving session binding.

The existing secure-custom-tabs channel additionally attempts a trusted HTTPS
URL in a non-browser Android app on API 30+. Older/unsupported cases retain
Custom Tab and external browser fallback; iOS uses universal-links-only first.
The asynchronous fallback chain remains bound to its initiating owner,
operation and mounted screen. Nonce completion remains authoritative, with no
URL rewriting/logging, WebView, new permission or provider integration.
The API is Live at `449b4657`; Mobile source is integrated, with APK installation
and native acceptance pending. See [implementation and evidence](../superpowers/plans/2026-11-01-pending-work-integration.md).

## 3D storefront presentation (2026-11-01, local candidate)

`shared/profile-templates.json` version 2 generates the API and Mobile catalogs.
It appends ten `dimensional` templates using `clay`, `paper-stack` and `frosted`
compositions, while preserving the original 100 entries. The picker exposes
only Minimal (20) and 3D (10). Native widgets and public CSS apply material
depth; fixed PNG header artwork is bundled identically for API and Mobile.
Real store text, links, logos, covers, fonts and colors remain separate editable
data. The rendering path needs no WebGL, external scripts or third-party fonts.

Appearance persistence stays version 1 JSON with existing fallback theme IDs;
there is no database migration. Exact catalog-header negotiation gives new
clients dimensional IDs while legacy GET/POST/DELETE responses use a null ID
fallback without rewriting storage or public rendering. Exact legacy fallback
replay preserves 3D. An edited or stale ambiguous fallback returns
`409 LINK_IN_BIO_APPEARANCE_CONFLICT` before profile/image writes, so an older
app cannot silently remove a newer design. Known classic template IDs,
distinct legacy themes and catalog 2 null selection remain explicit replacements.
API delivery must precede Mobile.

Basic/Starter/Pro keep their existing 2/7/20 active-link limits. Public published
pages remain unauthenticated; owner management and image ownership checks remain
authenticated. Fixed same-origin artwork and the existing script-free CSP remain
the resource boundary. Final verification and delivery remain pending in the
[3D implementation plan](../superpowers/plans/2026-11-01-3d-storefront-templates.md).

## System failure recovery (2026-11-01)

The Mobile push gateway keeps a recovered serialized queue for background
sync, while an explicit bell request receives its own registration failure.
Only the initiating account may see that failure. The gateway, not the shell,
bounds a bell request: 10 seconds of app work, excluding the time the user
spends on the system permission prompt (bounded separately at 2 minutes).
Channel requests retain
typed errors for locale-aware recovery copy; publishing sanitizes errors
before storing pending draft status. No API contract, persistence, publishing
retry, entitlement or feature-flag change is required.

The API candidate reports a batch with a non-dead-token FCM rejection through
the existing monitoring boundary as `notifications.delivery`. It uses a fixed
error and no raw provider error, token, recipient or message data; a
`push_error` tag keeps only allowlisted Firebase SDK codes (else `other`). Expected
uninstalled/invalid tokens still return as cleanup candidates; resolved
multicast failures do not become new exceptions or publishing retries.

Custom Sentry workflows notify the owner about error/fatal issues and Staging
availability. The readiness monitor is external to the API process and checks
`/ready`; customer service notices remain administrator-published and use the
API. Push remains best-effort with session-only history. The configured service
account must also have FCM send permission in the target Firebase project.
See the
[configuration and verification record](../superpowers/plans/2026-10-22-sentry-monitoring.md#system-failure-recovery-follow-up--2026-11-01).

> **Retired features (2026-11-01):** AI video editing / auto editing (editor,
> subtitles, music and sound effects, beat sync, editing minutes), Groq, AI Clip
> Review, social post analytics and its secondary entry points, and the Home
> monthly views/likes cards are out of the active product. `/ai-edits/*` answers
> `410 AI_EDITING_RETIRED` unless `AI_EDITING_ENABLED=true`; the retained
> editing modules are compatibility code, not current architecture. Sections
> below that describe them are history. The canonical list is in `AGENTS.md`
> under "Retired Features" and wins when an older section disagrees.

Social post analytics retirement removes Mobile dashboard routes/actions and
Pro/onboarding claims. The legacy authenticated `GET /analytics/summary`
returns `410 ANALYTICS_RETIRED` without reading subscription or metric stores;
`canUseAnalytics` remains in subscription JSON as `false` for every plan.
Retained stores and metric columns support historical account cleanup and
existing `PlatformPublish` delivery records. Publishing, schedules, drafts,
Firebase app telemetry and error reporting retain their existing behavior.
No migration or environment change is needed. Roll out Mobile removal before
or together with API retirement; older clients then receive the explicit
retired response. This is a local candidate, not a deployment receipt.

## Dot support helper (2026-10-28, phase 3 local candidate)

`apps/api/src/modules/supportBot` adds an AI first responder to the support
chat. After `POST /support/chat/messages` stores a member message, the route
calls a per-member `createSupportBotScheduler` (one run at a time, one
re-run for messages sent meanwhile). `createSupportBot` checks the provider
and the cached global `SupportBotSetting`, the thread's `botEnabled`, and the
daily cap; loads a minimal context (`serviceIncidentStore.active`, plan,
last five posts with `adminPublishFailure` reasons); scrubs the last 20
messages; and calls the provider (`createOpenAiSupportBotProvider`: chat
completions, JSON reply `{reply, handoff}`, no tools). The write goes
through `SupportChatStore.replyAsBot`, which stores only if the answered
message is still the newest and the bot is on, inside the owner-locked
transaction, and runs under `runWithOwnerLifetime`. Failures become a fixed
handoff. A handoff only sets `teamRequested` (the thread stays `WAITING_TEAM`
through later Dot replies); Dot stays on until an administrator switches it
off, because the team may be one person. `src/monitoring/sentrySignals.ts`
derives the Sentry organization/region/project from `SENTRY_DSN` and, with
`SENTRY_SIGNALS_TOKEN`, searches recent unresolved issues per area using the
safe tags `sentryMonitoring.ts` attaches (operation, platform, route). The
cached snapshot feeds Dot's context (fixed Thai labels only) and the admin
status tab (titles and links, plus a button to draft a notice). Mobile shows
Dot bubbles, a typing hint and a "talk to the team" button; the admin console
shows the global and per-thread switches and a team-requested marker.

## Support chat (2026-10-28, phase 2 local candidate)

`apps/api/src/modules/supportChat` keeps one conversation per member:
`SupportThread` (keyed by `userId`, cascades from `User`) and
`SupportMessage` (client-made UUID ids, `MEMBER`/`TEAM` sender, `authorId`
only on team replies). `SupportChatStore` has memory and Prisma adapters; the
Prisma writes run in `runActiveOwnerTransaction`, so nothing lands for an
account being deleted, and a duplicate id replays the stored message. Member
routes (`/support/chat`) sit behind the account-aware auth middleware; the
admin console reuses its session/origin checks, lets viewers as well as
owners reply, runs replies inside `runWithOwnerLifetime`, and calls a
best-effort `createSupportReplyNotifier` (generic push with `userId` and
`type: support_reply`) only when a reply is newly stored. Paging uses opaque
`(createdAt, id)` cursors so polling returns only newer messages. Mobile's
`SupportChatScreen` (pushed from Profile) polls every 5 seconds while open and
the app is foreground, merges by id, never advances the cursor from its own
sends, and reuses `HomeServiceStatusBanner` for known issues.

The 2026-10-29 admin alert candidate adds a created-message receipt to member
writes while keeping `postFromMember` and the public message response
compatible. The receipt also carries the thread status the write replaced
(read inside the owner-locked transaction) and the thread's bot switch. The
route invokes the best-effort administrator notifier after the response only
when a created message moves the thread into `WAITING_TEAM` and the in-app bot
will not answer it; follow-ups while waiting and duplicate-id replays do not. The notifier deduplicates owner/viewer UIDs,
uses their registered devices and the existing Firebase push sender, and sends
generic text with `type: support_new_message` and the recipient administrator
as `data.userId`. A handoff without a new member message sends no extra push.
Delivery is not a durable queue; the pending count remains the team's source
of outstanding conversations. The existing Mobile tap behavior opens the app.

`GET /admin/api/support/pending-count` uses the existing admin authentication,
owner/viewer role gate and rate limit. The store counts all `WAITING_TEAM`
threads independently of inbox pagination or search; the response contains
only `{count, checkedAt}` and is private/no-store. The web navigation polls
it every 30 seconds while visible and on login/resume, separately from view
and open-thread refreshes, so a badge update preserves reply drafts and
filters. Hidden/logout sessions abort reads; stale responses cannot update a
later session. Failed reads keep the prior count with a stale indicator.
No schema migration or new environment setting is required.

## Service status notices (2026-10-28, local candidate)

`apps/api/src/modules/serviceStatus` owns customer-facing outage notices.
`ServiceIncidentStore` has a memory adapter (local/tests) and a Prisma adapter
over the new `ServiceIncident` table (no User relation; stage is a checked
string, `resolvedAt` is set exactly when the stage is `RESOLVED`). Creates are
idempotent by a browser-made UUID and run serializable so at most five notices
stay open; updates use an optimistic `version`. The store is created in
`createApp` from the shared Prisma client and passed to both the public
`GET /support/status` route and the admin console (`incidents` view and
owner-only `POST /admin/api/incidents`). Mobile reads it through
`PostDeeApiClient.loadServiceStatus`; `HomeServiceStatusBanner` sits under the
Home header, refreshes on entry, resume and pull-to-refresh, renders nothing
when there is no notice, and keeps its last known notices on a failed read
without counting as a failed Home refresh.

## Uploader post-quota presentation (2026-10-25, follow-up candidate)

The clip-selection step renders a compact post-quota strip even with no clip
selected, loading on composer entry. A dedicated optional
`UploaderScreen.loadPostQuota` loader returns
the existing `SubscriptionStatusResult`; its default uses the session-bound
client's `loadCurrentSubscription` / `GET /billing/subscription`. It stays
separate from imperative `loadSubscription` preflight calls, so background
refreshes do not consume operation-loader sequences. There is no new quota
endpoint, DTO or local ledger.
Monthly limit/used/remaining fields describe included post units. A paid tier's
nonempty `addonPostUnits` bank gets a short separate line, while
`availablePostUnits` keeps the server's existing usable-total semantics. Basic
phone-verification gates remain authoritative and receive explanatory copy.

Reads capture owner/session, request identity and clip scope, reusing the
existing caption-session listener rather than adding another auth listener.
Load on entry with an empty or handed-in clip; refresh for selection/reselection,
resume, auth-session
changes, successful in-composer subscription resync and post acceptance/failure
or recovery while the composer remains open. Billing/phone changes are observed
on the next supported refresh. Late replies cannot
write into a different session, clip or superseded request. Render a numeric
strip only when monthly limit/used/remaining fields are all valid. Loading,
absent values and failures remain distinct from a known zero and offer retry. The existing
GET's legacy canonical-user preparation is retained; this UI does not make it
a new read-only contract or introduce checkout, AI, upload or publish work.

Preserve the four-step wizard, quota/phone submission guards, one post unit per
destination, monthly-first nonexpiring purchased credits and the pending
caption-per-channel work. No plan/price, backend, schema, migration, provider or
flag change. The follow-up requires a new Mobile build and installation/update;
Render API deployment alone does not change this Flutter screen. Candidate
verification is tracked in the
[post-quota strip plan](../superpowers/plans/2026-10-25-post-quota-strip.md).

## Caption credit accounting per channel (2026-10-25, implementation candidate)

The clip-caption route derives `requestedCredits` from its validated `platforms`:
one credit for each of 1–4 unique supported destinations, or one for an omitted
list/shared result. The legacy keyword route remains one credit. New Mobile
shows the derived selection cost in its existing action and sends it as
`expectedCredits`; a multi-platform request without matching confirmation
returns `409 AI_CAPTION_COST_CONFIRMATION_REQUIRED` before reservation or
provider work. Legacy shared/one-platform requests may omit the confirmation.

Memory and Prisma stores reserve a credit batch atomically with the current
owner/month and retained add-on bank. They allocate included monthly credits
first, then purchased credits, preserving the existing one-row-per-credit
ledger without a migration. A balance below the complete cost returns `429
AI_CAPTION_QUOTA_REACHED` with actual remaining quota and `quota.requiredCredits`; it
creates no partial debit and calls no provider. Concurrent requests cannot
overspend the same balance.

One provider generation operation still produces the requested set. Failure,
fallback or incomplete output releases every row of that request's batch
atomically; other requests' records remain untouched. Success quota metadata
adds `requestedCredits` and `chargedCredits`; the latter is zero after a
successful full refund and otherwise equals the request cost, alongside the
existing `charged` boolean. Successful generation remains charged when a user
dismisses the preview or when stale-result guards decline to apply its text.

Coordinate API/Mobile release. Old multi-platform clients must update instead
of silently spending more than their fixed one-credit label; new Mobile can
quote multiple credits against an older one-credit API. Plan limits/prices,
add-on packs, provider configuration, flags and publishing remain unchanged.
This candidate has no deployment claim. See the
[credit-per-channel plan](../superpowers/plans/2026-10-25-caption-credit-per-channel.md).

## Compact caption quota boundary (2026-10-25, visibility follow-up candidate)

The pushed composer reads `GET /captions/quota` on entry and app resume. The
authenticated, non-cacheable read combines the effective plan, shared UTC
monthly usage and existing nonexpiring add-on bank without reserving a use.
Paid total availability includes the bank even when new purchases are disabled;
Basic retains its bank but has no available generations. Monthly limits, trials,
refunds and generation's existing atomic reservation rules remain authoritative.

Mobile presents the validated monthly balance, actual plan, usage and remaining
bar in both shared and advanced modes, including Basic. Visibility follows a
valid snapshot rather than paid eligibility. Basic keeps its zero monthly
allowance and recorded historical use, with a small Starter/Pro access hint;
its bank is not presented as spendable and AI generation remains paid-only.
Units remain credits. A paid user's nonempty bank gets a short conditional
credit line; generation is disabled when known total availability
cannot cover the selected cost. Loading or failed reads do not fabricate a
balance. Owner/request guards reject stale
reads, while successful generation updates quota independently of text edits or
advanced-preview acceptance. Errors and a pending refund recount trigger a
read refresh; manual editing and posting remain separate from AI quota.

This ports only the approved presentation to current main, preserving the
wizard, selected-platform generation, preview/apply/undo and owner boundaries.
Deploy the additive API before the new Mobile build; an old API's `404` shows
unavailable/retry rather than zero. No schema, migration, provider or flag
change belongs to this feature. This visibility follow-up requires a new
Mobile build/install; changing the Render API alone does not update Flutter UI.
Verification and delivery status are in the
[quota-strip plan](../superpowers/plans/2026-10-25-caption-quota-strip.md).

## Per-channel duration boundary (2026-10-25, local candidate)

The Mobile candidate uses available source duration for early warnings at video
pick, prefill and draft restore. Each connected channel evaluates its own limit:
Facebook Page Reels 3–90 seconds, YouTube Shorts at most 180, Instagram Reels
3–900, TikTok Inbox at most 600 and Direct at most min(600, fresh creator limit).
An incompatible unselected row cannot be added. Selected incompatible rows stay
removable and block Next/confirmation; Select all adds compatible channels only
without clearing earlier selections. The client never trims or deselects silently.

Source hints are not proof of the rendered upload. Unknown hints do not pass a
check; final outgoing-file verification remains authoritative locally, including
unknown-metadata rejection for YouTube/Instagram/Facebook and existing TikTok
preparation/Direct validation. Inbox does not acquire Direct creator permissions.
Reusing a cached TikTok Inbox upload requires positive, finite recorded duration
at most 600 seconds. Missing or over-limit proof blocks a new submission while
retaining its receipt and original request ID. Inspect/recover the original work
before starting again; do not silently render, reupload or resend it.
Owner/account freshness, manual consent, cached receipt/fingerprint binding,
accepted-request recovery before new guards and original request IDs remain
unchanged. Existing accepted schedules are not reinterpreted by this UI change.
No backend/schema/flag change is introduced. Mobile tests, analysis and Staging
APK12052 build/package/signature checks pass; installation/runtime remain unverified. The
[2026-10-25 source review](../superpowers/plans/2026-10-15-platform-publish-preflight.md#per-channel-duration-alerts--2026-10-25-local-candidate)
does not prove real-account PostPeer delivery.

## Local post-preview boundary (2026-10-24, local candidate)

The review summary uses one nullable `onPreview` action beneath the thumbnail,
which remains visible but disabled without a clip callback. The thumbnail can
invoke the same callback. Clip/caption edit links are removed from this summary;
channel editing and the wizard's existing Back navigation remain intact.

The uploader captures only selected destinations, effective captions, connected
display identities, the resolved/custom YouTube title, cover and watermark
metadata, then passes that local snapshot to the existing video-player route.
Its approximate per-platform presentation uses the actual local clip. It does
not call AI/upload/publish APIs, run FFmpeg or change quotas. Cover support and
watermark notes describe capabilities rather than promising identical platform
rendering or a burned-in preview watermark.

The current TikTok portrait presentation uses a bottom gradient with real
identity/caption, bounded expansion and a decorative heart/comment/save/share
rail without fabricated counts. `เสียงจากคลิป` identifies the clip audio without
inventing song metadata. Narrow/enlarged-text/landscape layouts retain safe
fallbacks. Preview-only volume runs from 0–100%; slider dragging stages the
displayed value and commits to the native player on release. Mute restores the
last audible level. Tab changes and local retry retain that playback setting,
while command timeout, owner and lifecycle guards remain authoritative. Neither
system volume nor exported/published media is edited.

Metadata-bearing local previews bind to the captured sign-in lifetime and
revoke media/metadata access after account changes. Plain local clip playback
without post metadata retains its existing behavior; authenticated temporary
owned-post network playback keeps its existing ownership/lifecycle fences.
Publishing validation, settings, schedule and queue boundaries are unchanged.
This needs no API/schema/dependency/configuration change relative to refreshed
main `6afe4d6` (runtime `342470f`). Its Facebook provider mapping, settings and
actual-media checks remain intact; this preview uses generic Facebook wording
without a provider acceptance claim. One named Sentry reporter-forwarding unit
fixture removes its default SDK integrations through the public test API and
has a 20-second bound; production monitoring remains unchanged. Tool-only `CI=true` and
`FLUTTER_SUPPRESS_ANALYTICS=true` bypass the verified Windows WMI analytics
startup block without SDK, OS-service or runtime changes. Full Mobile validation
passes **2,867 tests / 6 skipped**, plus **150** Staging checks, **187** API
regressions/typecheck, analyzer (16s) and **10** real-font visual checks.
Staging APK **12049** builds with eight complete-source and packaged-environment
checks passing and is installed with unchanged package UID/storage. Android's
framework restarted during launch. After manual sign-in, the existing draft's
native playback/pause/seek and volume 100% → 36% → mute → 36% → 62% are verified.
Back preserves its clip, empty caption, zero destinations and one draft without
saving or changing fields. An initial transient pause error recovered on later
explicit resume/pause; its cause is unconfirmed. Current Home shows Free and
only YouTube connected, so latest TikTok/Instagram native tabs and restoration
of the earlier Pro demo draft are unverified. Earlier 12048 TikTok native and
final visual tests remain separate evidence. The feature remains local, without
main/push/cloud deployment. Earlier verification history is in the
[implementation record](../superpowers/plans/2026-10-24-publish-post-preview.md).

## Immersive post-preview presentation (2026-10-24, local APK 12051)

Only routes carrying `postPreview` use the full-bleed presentation. The player
retains the native video's natural aspect ratio without cropping and exposes
canvas tap play/pause, a central paused-play affordance and a top speaker action.
The old bottom seek/replay/time/volume controls are absent from this path; plain
local and authenticated temporary-network clip playback keeps its existing UI.
Speaker controls are an inline, on-demand playback-only panel rather than a
second Navigator route; they do not alter the system mixer or export audio.

`PublishPostPreviewPane(immersive: true)` fills the available canvas and overlays
selected-platform chips, the selected channel's effective caption/identity and
YouTube title, and an inert social rail without fake counts. With no destinations
it renders the shared caption and generic rail without inventing an identity.
Captions retain bounded expansion/scrolling for narrow, enlarged-text and
landscape layouts. Cover, capability, watermark and approximate-appearance notes
remain accessible through compact controls. The information panel is inline in
the pane, pauses/cancels pending playback when opened and consumes its own taps.
It is removed with the preview when the owner session is revoked, including ABA
transitions, so explanatory metadata cannot outlive its owning route.

The latest working baseline is `8872f0e`, preserving nine incoming API-security/
documentation commits. Those commits introduce no Mobile or schema change;
hashes of all ten candidate Mobile runtime/test files are identical before and
after the refresh. The historical 12049 baseline is recorded separately above.

The existing owner/lifecycle/timeouts, disposal, actual-media and publishing
boundaries are unchanged. No API/schema/dependency/configuration or backend
migration is needed. Before the cosmetic follow-up, 12050 full Mobile validation passes **2,880 tests /
6 skipped** (9m26s), analysis has no issues (16.7s) and joint preview checks pass
**76** (10s). Fresh-baseline API static/build checks and **206 tests in 11 files**
pass; their scope is distinct from historical 12049's 187 checks. Final **163**
Staging checks (58s) and **15** exact-color visual checks (4s) also pass. APK
**12050** builds (44.2s), with eight complete-source and packaged-environment/
Firebase checks matching. Installed 12050 retains UID/storage, the active account
and existing draft. Native generic immersive play/pause, absent bottom controls
and inline volume 100% → 34% → mute → 34% pass. The draft has no destinations or
caption, so connected TikTok-tab acceptance is not established. Initial startup
ANR recovered after one app-only restart; the cause is unconfirmed. Follow-up
**12051** conditionally uses `SystemUiOverlayStyle.dark` only for
`POSTDEE_STAGING_BUILD` with a light outer theme. Dark Staging and normal
immersive routes retain light icons for their dark status surface. Light/dark
player tests cover this cosmetic distinction. Final 12051 player checks pass
**44** (5s), Staging checks pass **165** (11s) and analysis finds no issues
(11.8s). The final information-panel integration verifies pause/no automatic
resume; it changes tests only, so the verified APK runtime remains identical.
APK 12051 builds (93.9s), with all eight complete-source/package/Firebase checks
matching, and installs with the same UID/storage. Its approximately 45-second
cold start reaches Home without another app-only restart. Native play/pause/
replay, volume 100% → 34% → mute → 34%, canvas dismissal of the volume panel,
information open/close with paused state, readable Staging status icons and
Back to unchanged review all pass. The preview is left paused. The actual clip
is landscape/letterboxed with zero destinations and an empty caption; connected
TikTok tabs and native iOS remain unverified. The subsequent user instruction
authorizes `main/push` for this verified UI; the handoff adds no runtime changes
and needs no backend deployment.
Historical 12049 results above retain their stated platform/account limits.
Record final evidence in the
[preview implementation record](../superpowers/plans/2026-10-24-publish-post-preview.md).

## Shared wheel time picker (2026-10-24)

`features/shared/postdee_time_picker.dart` provides a 24-hour Flutter
`CupertinoPicker` presentation for uploader schedule time and Calendar
rescheduling, replacing their `showTimePicker` calls. Separate looping hour and
minute wheels return a confirmed `TimeOfDay`; Cancel/dismissal returns no change.
The caller retains its selected date, existing time or uploader 18:30 default.
Wheel wrap does not carry into the other column or advance/reverse the date.

Callers keep the device-local date/time composition and downstream API client's
UTC serialization. Existing future/rolling-instant checks, Starter 14-day/Pro
30-day limits, plan/monthly quota rules, owner/auth guards and queue mutation
boundaries remain authoritative. This adds no API contract, database, migration,
provider or backend runtime change. Uploader also binds the pending choice to
the captured auth session and draft generation, rejecting an old result after
an account A-to-B-to-A change. Candidate tests, analysis and exact-source APK
12046 pass. The user authorized main/push; installation and native acceptance
remain pending. See the
[scope and checks](../superpowers/plans/2026-10-24-wheel-time-picker.md).

## Social connection admission boundary (2026-10-23, review candidate)

Batch 2 replaces profile-only import with a durable, single-use attempt. The
authenticated connect route snapshots provider integration IDs and creates a
10-minute, owner/platform/profile-bound nonce. Only its SHA-256 hash is stored.
Before the snapshot, it deletes the platform's leftover integrations: any
integration in the user's own PostPeer profile that is not the saved
connection and is not already being deleted by an explicit disconnect in this
instance. PostPeer confirmed (2026-10-25) that integrations are saved before
the redirect and keep their id when the same account reconnects, so a leftover
from an abandoned attempt would otherwise sit in every later baseline. A
failed delete aborts the attempt with 502.
`SocialConnectAttempt` has one row per user/platform, a unique nonce hash and a
cascading User foreign key. Starting a new attempt replaces that platform's old
one; expiry is checked at admission and rows remain bounded to four per user.
Mobile keeps the raw nonce in memory within the current owner's screen and
submits it only to authenticated refresh. A browser/deep-link return remains
a refresh hint, never ownership evidence.

Refresh can admit exactly one new integration matching an unexpired attempt;
nonce consumption and connection write share a serializable, active-owner
transaction. Database constraints enforce unique `(platform, externalAccountId)`
for non-null external IDs and globally unique `postPeerAccountId`; collisions
roll back nonce consumption and map to a non-identifying 409. Memory stores
perform equivalent uniqueness and one-use checks without an intervening await.
Existing lifecycle fences prevent durable mutations for deleting owners.
Ordinary refresh snapshots exact saved identities before awaiting PostPeer and
uses conditional reconciliation so stale results cannot mutate a newer link.
It cannot import unbound integrations or silently replace external identities.
Explicit disconnect captures account/nonce together before provider cleanup
and conditionally retires only that snapshot after success, preserving newer
connections/attempts and leaving local state intact when provider cleanup fails.

The migration includes a locked duplicate guard; the separate preflight query
is read-only. Neither resolves ownership or deletes records. Hosted database
duplicate inspection remains blocked by Staging's external access restriction
and Production suspension. Migration/API must precede Mobile, and older Mobile
cannot complete new links without the nonce. Existing listing/publishing remain
compatible. No target database was migrated and no dashboard or deployment was
changed for Batch 2.

This boundary does not attest the consenting human behind a forwarded provider
URL. Stable external identifiers, signed completion state/browser binding,
profile isolation and fresh integration IDs on reconnect remain provider-owner
validation requirements. Missing external IDs still allow the provider-ID
constraint, but cannot detect the same physical account represented by different
provider IDs. Lost in-memory nonces or reused IDs intentionally fail closed.
See the [scope, RED evidence and release gates](../superpowers/plans/2026-10-23-social-linking-security-batch2.md).

## Compact caption AI presentation (2026-10-23, Staging delivered)

The advanced uploader keeps its generation state and request pipeline while
presenting the target selector as a uniform two-by-two grid. The compact header
`ให้ AI ช่วยเขียน` exposes a `สไตล์` action for existing clip guidance and the
full saved writing-profile controls. Those values retain their current owner,
draft and request boundaries rather than becoming a second profile system.
The helper is `เลือกช่องทางที่ต้องการ`; the single generation action shows
`สร้างแคปชั่น · N เครดิต` for the selected channel count and is disabled for
an empty target set. Separate select-all, clear-selection and cost rows are
removed from this panel. Selected
targets retain the normal surface and use a green outline without a checkmark;
the accessible selected state remains intact.

All four manual editors, local target persistence, selected-only preview/apply/
undo, stale-result checks and publishing destinations remain independent and
unchanged. The original fixed one-credit label/accounting is superseded by the
2026-10-25 contract above. The original presentation release had no API, data
contract, schema, migration, quota or backend runtime change. Source
`4a1c0f9` is on main; installed Staging APK 12045 preserves account/storage.
The outline-only follow-up has local light/dark, semantics and Staging suite
coverage plus partial native selection checks. Earlier compact-panel full-suite
and staged-guidance Cancel/reopen checks remain historical evidence. The
then-deployed API supported that presentation without an API change. The later
pricing change requires coordinated delivery. See its
[scope and acceptance](../superpowers/plans/2026-10-23-caption-ai-compact-panel.md).

## Selective caption-generation boundary (2026-10-23, Staging Live)

The uploader retains four manual platform-caption editors while keeping a
separate `Set<SocialPlatform> aiCaptionPlatforms` for generation intent. That
set starts empty, accepts 1–4 supported selections before an explicit request,
and is independent of selected publishing destinations. Only the selected
targets enter the existing real-clip request's `platforms` list. Preview and
application merge just those variants into current caption drafts; selective
undo restores those previous values without replacing unselected captions.
Account/clip, selection, mode and selected-caption edit checks reject stale
results. Unselected-caption edits during generation remain available and survive
application and undo.

`PlatformPublishSettings` includes the set in value equality and local-draft
round trips, retaining it through mode changes and reopening. Optional
`aiCaptionPlatforms` draft metadata serializes supported values in stable order;
legacy drafts default to empty. Post/recovery API settings and reusable
channel/account defaults exclude the metadata. Effective caption delivery,
YouTube titles and existing TikTok consent invalidation keep their boundaries.

The selection release's deployed endpoint already accepted a subset. Its
fixed one-credit reservation rule is superseded by the 2026-10-25 per-channel
contract above; ownership/plan/cleanup boundaries remain in place. The
selection follow-up had no backend runtime, database,
migration, provider integration, credential or configuration change. Combined
checks pass 2,787 Mobile tests, 2,504 API tests, static/schema checks and 28
Staging-configured widget smoke tests. APK 12043 builds with the expected
package, Firebase project, API URL, monitoring release and selector confirmed.
Feature `dab94fb` is merged/pushed with passing Backend/Mobile CI. Its exact
source was redeployed to Staging at the user's request, retaining the existing
one-instance PostPeer publisher, Prisma-backed in-process scheduler, empty
backlog guard and 22 existing migrations/no pending. No runtime setting changed.
APK **12043** is installed with UID/data preserved. Emulator smoke verifies
default-empty targets, one-target mode retention and real local-draft target
restoration after a cold restart; the account and Pro usage remain unchanged.
iOS no-codesign CI also passes. Actual AI generation/publication remains
unverified; no AI credit, purchase or post was consumed by smoke. See the
[implementation record](../superpowers/plans/2026-10-23-caption-target-selection.md).

## Advanced platform-caption boundary (2026-10-23, Staging Live)

The existing uploader owns two local caption modes. Shared mode keeps the
original editor; advanced mode hides it and presents four platform editors.
The first activation copies shared text into the new fields, and later mode
switches preserve both sets of edits. Draft `PlatformPublishSettings` retain
`usePlatformCaptions` and `platformCaptions`; reusable account/channel defaults
exclude those clip-specific values. Only enabled advanced overrides for selected
destinations are serialized into publishing settings. Automatic YouTube titles
resolve against the YouTube effective caption, preserving explicit custom titles.

The server uses `platformSettings.<platform>.caption ?? post.caption` as the
effective caption through new-post validation and provider delivery. Existing
`Post.platformSettings` JSON snapshots, normalization and immutable-intent
comparison carry the optional field, including queued/recovered submissions.
YouTube permits an explicit empty/whitespace override, normalized to `''` and
preserved through nullish fallback as an empty description. Missing overrides
still use shared text; TikTok, Instagram and Facebook reject empty overrides.
YouTube's existing title and required-settings guards remain enforced.
There is no new column or migration, and clients without overrides retain the
shared-caption behavior. Facebook retains the `FACEBOOK_REELS` key and now
requests Page Reels only through `contentType: 'reel'`; real-account E2E remains
pending.

Explicit advanced AI generation adds optional `platforms` to the real-clip
caption endpoint. One provider operation produces the selected
`platformCaptions` map while retaining base result fields. Under the 2026-10-25
contract, an atomic batch reserves one credit per selected channel. The
configured primary model's existing transient retry behavior stays intact.
Every requested variant must be valid; an incomplete set uses a labeled
template fallback and releases the whole batch when supported. Templates use
editable placeholders rather than inferred clip facts. Owner/media cleanup,
paid access and quota fences remain at their existing boundaries.

Mobile previews all four results before applying them. Request identity,
account/clip ownership, mode and edited text guards prevent stale asynchronous
results replacing current input; dismissing the preview preserves original text.
Applying a set retains a local undo snapshot; restoring it also invalidates
TikTok confirmation only if that destination's effective caption changes.
Staging API `a391bc4` was deployed before installing APK 12042; the verified
Mobile source tree is unchanged by the release's API-only follow-up. That
follow-up retries only failed Serializable owner transactions on `P2034`, up to
six attempts with positive jitter and at most 1,145ms of backoff. Owner locks,
deletion fences and external-operation lifetimes remain unchanged; provider or
queue actions are not replayed. Installed-client subscription reads pass, while
actual AI generation and destination publication remain separate acceptance; see
[scope, tests and release gates](../superpowers/plans/2026-10-23-platform-captions.md).

## Optional Sentry error boundary (2026-10-23, candidate verified)

This candidate pins `@sentry/node` to `11.8.0` and `sentry_flutter` to `9.30.1`.
The existing CocoaPods path is retained. Reporting is enabled only by a valid
project `SENTRY_DSN`; empty configuration preserves current runtime behavior.
`SENTRY_ENVIRONMENT` is a deliberate deployment label (`development`, `staging`
or `production`), independent of Node's production optimization mode. Optional
`SENTRY_RELEASE` carries a safe source/build identifier. API and Mobile use their
own Sentry projects and configuration; no DSN or authentication token is tracked.

The Node reporter is initialized before creating the app/scheduler, with explicit
request/error boundaries and handled publisher/provider/scheduler reports. The
optional standalone worker initializes the same reporter. Capture and transport
failures are contained; final flush is bounded. Reporting observes failures and
never changes response shapes, retries, receipts, quota or publication outcomes.
No Express auto-instrumentation, tracing, breadcrumbs or log export is enabled.
The only automatic fatal integration is `onUncaughtExceptionIntegration`;
Node's default unhandled-rejection path remains intact, including named errors
and fatal exit. A separate Sentry rejection handler is not installed. Both the
event sanitizer and final Node transport rebuild allowlisted error envelopes.

Flutter startup wraps the existing application runner with a single-start
guard. Invalid/absent configuration leaves Sentry disabled; SDK setup failure
falls back before starting the app, without launching it twice. Successful
Sentry startup owns Dart/Flutter error reporting and disables duplicate Firebase
Crashlytics Dart hooks only. Existing native Crashlytics collection stays enabled
whenever Firebase monitoring is available, even when Sentry is enabled. With
Sentry disabled/unavailable, Crashlytics owns Dart `FlutterError` and
`PlatformDispatcher` hooks as before. Firebase Analytics, Auth and FCM remain
connected. Safe handled API 5xx reports contain operation
and status labels only, with no URL, body or exception message.

Both event sanitizers reconstruct an allowlisted event rather than blacklisting
known secrets. Keep bounded error types, safe source locations, deployment/build
labels and fixed operation/status labels; discard raw messages, customer
captions/media, signed URLs, user identifiers, request/provider payloads,
credentials and unknown maps. Mobile reconstructs only bounded technical
contexts: manufacturer/model, OS name/version/build and Dart/Flutter runtime.
Device IDs/names, user records and arbitrary context maps are not retained.
Mobile's final Dart HTTP transport also rebuilds
event envelopes, dropping non-event items, attachments and header baggage.
Performance/tracing, trace propagation, logs, metrics, Replay, screenshots and
view hierarchies are disabled. This does not provide a cross-service trace.

Automatic native SDK initialization, native crash/ANR handling and native scope
sync are deliberately disabled: native envelopes bypass the Dart sanitizer.
Consequently Sentry covers Dart/Flutter errors but does not collect native
crashes/ANRs. The existing native Crashlytics collector is retained without a
new native bridge. Sentry-native collection requires a separate verified native
privacy boundary and device acceptance. Neither retained Crashlytics wiring nor
iOS CocoaPods configuration alone is a new native crash/iOS acceptance result.

No public API/schema/migration changes or new cloud worker are required. The
current deployed publisher remains inside the single API instance. Full API
checks and final-3 Mobile tests/analysis/build/source checks pass. A local API
synthetic error and exact APK12041 production-reporter event reach their own
Sentry projects with matching Staging environment/releases. The guarded
12040-to-12041 update retains QA Pixel_8 UID/data; Home opens, native Crashlytics
collection reads enabled and the debugger detaches with the app still running.
The intermediate APK12040 collector regression is fixed; no native crash was
forced and no new native crash/iOS acceptance is claimed.
Both latest dashboard events lack geography after enabling IP storage
prevention and the advanced `$user.**` removal rule, in addition to application
outbound allowlists and existing default scrubbers. Live entitlement retrieval
and full publish/checkout acceptance are not verified. The user's 2026-10-23
`main/push/deploy` request authorizes main integration, GitHub push and Staging
API activation. Feature `b486ca3` and lockfile-only fix `35512aa` are pushed to
`main`. The first environment-triggered build failed `npm ci`; `35512aa` repaired
that lockfile. Its initial cloud event exposed an empty stack after all unsafe
frames were removed. The minimal API fix `12e0589` omits the stacktrace only
when no safe frames remain, keeping private frames excluded. Its full 2,422-test
API suite and static checks pass, and it was delivered in `dep-dbdcvlmi0phs739c9m20`.
Health/readiness return 200; startup reports 22 migrations/none pending and no
monitoring-init/fatal failure. Only the Sentry release key changed; auto-deploy
remains off. Prior Backend/Mobile CI and unsigned iOS compilation pass; current
CI `39893356044` also passes Backend and Flutter Mobile; the Mobile tree is unchanged.
An isolated Node process in the authenticated Render Web Shell loads only the
deployed monitoring modules and accepts the latest `12e0589` generic event in
Sentry with exact source/environment/release identity and no processing error.
This proves the deployed module,
configuration and network path; it does not load the Express app/server/worker
or force an HTTP failure in the main process. Health/readiness remain 200 and no
SSH key/trust or runtime configuration changes are made by the isolated probe.
The separate deployment's release-key update is recorded above. The iOS build uses
Sentry disabled and does not establish iOS monitoring runtime acceptance. The lock fix
preserves the runtime manifest and optional dependency boundary. Track delivery in the
[work record](../superpowers/plans/2026-10-22-sentry-monitoring.md). No paid plan,
GitHub connection, real publication or purchase is needed for these checks.
The initial `35512aa` event remains accepted-with-warning historical evidence;
the repeated `12e0589` event verifies the API correction. No Mobile code or APK
was rebuilt for this fix. Mobile empty/async-stack metadata handling has not
been live-validated and is not inferred from the API result.

A separately authorized Staging drill verifies an actual uncaught fatal in the
API main process after its existing graceful shutdown drains work. Temporary
`NODE_OPTIONS` instrumentation accepts one private OS signal only after exact
service/source/release/main-process/expiry checks and zero global publish
counts; it does not add a repository endpoint, inspector or new port. The main
PID drains, records an uncaught `RangeError` through the existing Sentry fatal
integration and exits 1. Render restarts the API. This is distinct from the
earlier isolated Node ingestion test and from a crash during active publishing,
which remains untested. No real post/purchase or database write is triggered.

The temporary hook is removed and the original 57-key environment set restored.
Clean deploy `dep-dbdddq3rjlhs73ct61hg` serves `a0540a3`, with the same API tree
as CI-tested `12e0589` and release `postdee-api@a0540a3589bd8760343191993140c92e607af67f`.
Final runtime checks show `NODE_OPTIONS` absent, no armed startup marker,
healthy database/queue and zero queued/publishing/platform counts. The observed
gateway 502 interval is about 33 seconds. Forced HTTP-500 middleware failures,
active-publish crashes, native/iOS acceptance and Mobile empty/async-stack live
metadata validation are not inferred from this drained-process drill.

## Calendar selected-cover reads (2026-10-21)

Calendar continues its full metadata-only `GET /posts` read without
`includeMedia` or `limit`, avoiding the list preview path's 50-post cap. Mobile
retains the existing `coverImageS3Key` and `coverFrameTimeMs` fields and loads
safe media from owned `GET /posts/:id?includeMedia=true` only for selected-day
rows with a stored image or video key. A provided safe cover URL needs no extra
read. An image key takes precedence. Legacy records without an image key may
use the owned signed video URL to extract the saved frame, including zero, or
the first frame at zero when no selection was stored. The video URL comes from
the exact owned read, not arbitrary list metadata. Calendar never creates a video
player. Dart may fetch remote video ranges; FFmpeg writes only a temporary 144 by 256 JPEG, limited
to 512 KiB, with an eight-second deadline, scoped cancellation and cleanup.

The existing native FFmpeg video package lacks TLS. A per-extraction
`CalendarCoverVideoProxy` binds only `127.0.0.1` and a random 24-byte (192-bit) path; FFmpeg
receives only that local HTTP URL. The proxy fixes its upstream to the owned
signed URI, retains Dart's HTTPS certificate validation, refuses redirects and
uses identity encoding. It accepts only GET/HEAD and a single byte range; HEAD
probes use an upstream signed GET with `Range: bytes=0-0`. Streaming with
backpressure shares an 8 MiB/24-request/three-active-request budget per proxy;
it does not write or buffer a full video. Extractor completion, its deadline or
owner/day invalidation closes the proxy and its active upstream work. No native
bridge, new dependency, server endpoint or external cleartext hop is added.

The view/session-bound preview cache deduplicates reads, allows at most three
active read/extraction operations and reuses results through rebuilds and silent
status polling. Changing the selected day/filter evicts rows no longer displayed; manual refresh
recreates the cache. Owner/session changes and disposal reject late results;
inactive/background views do not dispatch queued reads. Failures remain static
placeholders until refresh or eviction, avoiding rebuild retry loops. A legacy
gallery image or text overlay that was never uploaded cannot be reconstructed
from video metadata; the fallback is the saved video frame or its first frame.

The uploader previously uploaded the chosen image only for Instagram/Facebook.
New requests retain the chosen image through the existing cover upload and post
fields on all four supported destinations, including its digest in media
identity. Existing non-Meta upload receipts without an image key keep their
original fingerprint and request identity, avoiding another upload or duplicate
publication during recovery. This does not extend provider thumbnail support.

The compact card uses a 48 by 85.33 logical-pixel 9:16 cover and keeps time,
caption, status, channel chips and the original tap action. No new contract,
dependency, schema or feature flag is needed. The existing
single-post API is available in baseline `8c957ab`; this Mobile follow-up needs
no additional backend deployment. The user authorized main integration and
GitHub push on 2026-10-21; no manual cloud deployment or real publishing was
performed for this release. See the
[work record](../superpowers/plans/2026-10-21-calendar-post-covers.md).

## Owned post observation and UX boundaries (2026-10-21)

`GET /posts/:id` queries the exact authenticated owner/id pair through the memory
or Prisma post store, returns public post/outcome fields and never mutates a post,
subscription, queue or quota. `includeMedia=true` optionally signs that owner's
clip and cover independently. `404 POST_NOT_FOUND` alone means an unavailable
owned record; a generic old-server 404 remains a load failure. Legacy list reads
retain their contract.

Mobile detail keeps its last confirmed snapshot during read failures, offers a
manual status check and polls pending activity only while the route and app are
visible. Account/session changes invalidate late results. Cancellation errors
are reconciled with reads, not additional publish commands. Result and recovery
navigation uses the original post ID. Remote preview reuses the existing guarded
player and does not upload or resume playback automatically.

The subscription snapshot optionally carries `monthlyQuotaResetsAt` from the
same UTC month boundary as included quota. Mobile displays device-local time;
it is neither the billing renewal date nor purchased-credit expiry. Purchased
bank rules and checkout gates do not change. Local notification read markers
remain session-only, with a route to owned post history instead of an implied
persistent notification service. The former lazy analytics entry is retired
as of 2026-11-01.

Deploy the API before Mobile. No migration, dependencies or environment changes.
See the [work record](../superpowers/plans/2026-10-21-ux-review-fixes.md).

## Publishing progress activity (2026-10-20, locally verified and Staging APK installed)

Home's local card-layout follow-up reuses the existing per-post activity scope;
only the sending row presentation changes. It does not create another clock or
change fetching, lifecycle guards or publishing behavior. See the
[Home work record](../superpowers/plans/2026-10-20-home-publishing-feedback.md).

The pending PublishFlowScreen view owns one retained clock for its decorative
orbit and clipped light. Real PublishFlowProgress stage/fraction still controls
the labels, rail and stage summary. App lifecycle, TickerMode and reduced motion
stop/reset activity; changing to an outcome disposes the clock. This is separate
from the post-list sending-status scope. No request, queue, schema, dependency,
flag or environment change. All runtime and non-preview tests in delivery
candidate `5eeb1a7` match the full-suite inputs: 2,488 passed / three optional
skips. The final optional production-widget render fixture passes separately;
analysis and the Staging x86_64 APK12028 build pass. Guarded native update and
signed-in Home preservation pass without sending a real post; motion is verified
with controlled fixtures. Source is integrated into `main` on 2026-10-20 for
authorized GitHub delivery. It requires no server migration or API deployment.
[Work record](../superpowers/plans/2026-10-20-publish-progress-smooth-motion.md).

## Remembered channel settings boundary (2026-10-20, YouTube native restart verified)

Use a separate allowlisted local preference store, rather than replaying complete
draft JSON. Scope values to the API endpoint, stable owner and verified connected
channel; display-name changes cannot transfer preferences. Explicit platform
Save updates reusable defaults. A fresh form reads them on opening settings and
before review, including when optional sheets are skipped. Saved current-form
values and restored drafts take precedence; merely saving a new local draft does
not disable default loading. Guard async work
against changed auth lifecycles, channel bindings and form intent, serialize
writes and invalidate pending work when clearing a deleted owner's preferences.
Bound reads to eight seconds and let explicit saves finish after normal composer
disposal under the captured auth lifecycle.
Same-opening TikTok viewer/interaction/AI edits retain explicit music and branded
acknowledgments. Commercial/brand changes clear them because the declaration
context changes. Opening/loading fresh creator options, switching delivery mode,
or changing account/clip/content still invalidates consent. Saving captures the
final settings in the existing outer consent-intent fingerprint; that fingerprint
and submission/retry guards are unchanged.
No API/schema/dependency/entitlement changes. Full Mobile tests, analysis and
Staging APK12027 build pass on runtime source `5ac9b5b`; the APK is installed.
After login, native YouTube Save and force-stop/restart verify loading the saved
visibility/audience into a fresh composer, without carrying clip-specific
declarations. Native Cancel/reopen preserves the saved audience. Meta coverage
remains automated fixtures. Integrated into `main` with smooth progress on
2026-10-20; existing API contracts and deployment state are unchanged.
See the
[work record](../superpowers/plans/2026-10-18-remember-platform-defaults.md).

## Publishing activity boundary (2026-10-18, Android Staging delivered)

`PostDeePublishingMotion` owns one animation controller per post scope, shared
by the sending badge, indeterminate rail and sending-channel icons in Home,
Calendar and detail (selected variant 3). Ordinary rebuilds retain phase;
stopped sending, disabled animation, reduced motion, disabled `TickerMode` and
background lifecycle stop/reset it. Completed channels use their actual results;
the rail supplies activity feedback without a completion percentage.

Home's 30-second silent refresh uses the existing recent-post loader only while
a loaded post is `PUBLISHING`, the app is resumed, Home is active, its route is
current and its stable owner is still signed in. Owner changes invalidate late
results. Calendar keeps its existing visible `QUEUED`/`PUBLISHING` polling.
Detail received a snapshot in this release; the 2026-10-21 follow-up above adds
single-post observation. No API, schema, dependency, flag,
entitlement or migration changes. Targeted tests pass 145/145; full Flutter
passes 2,437 with two optional previews skipped, and analysis has no issues.
The local tooling blocker was resolved for delivery through opt-in CI Test Store
defines and build number 12026; private configuration and signing keys stay local.
The inspected APK was signed locally and updated on the existing adopted volume.
Home/Calendar/detail/Account smoke checks preserve the account and Pro quota.
Native active-sending/FPS and new provider publication are not inferred from
terminal-post smoke checks. See the
[implementation plan](../superpowers/plans/2026-10-18-publishing-motion.md).

## YouTube automatic-title boundary (2026-10-18, local implementation)

`PlatformPublishSettings.youtubeTitle` retains the raw local choice: empty means
automatic, while a nonempty value is an explicit title that caption edits do
not overwrite. `resolvedForCaption` creates the effective settings used for
validation, review and submission. It derives the first sentence of the first
nonempty line after removing `<`/`>`, capped at 100 Unicode code points. The
sheet shows a live preview, hides the custom input behind
`ปรับชื่อเฉพาะ YouTube`, and resets with `ใช้ชื่อจากแคปชัน`. Draft serialization
keeps the raw choice and reads existing explicit titles without migration.
The 2026-10-23 advanced-caption candidate resolves that automatic title from
YouTube's effective caption when advanced mode is enabled; custom titles stay
explicit across both modes.

The existing nested `platformSettings.YOUTUBE_SHORTS.title` carries the resolved
title through immutable intent, JSON persistence, queue and provider mapping.
The full shared caption remains the description; its existing character/length
guards, all required YouTube declarations, target binding and no-resend recovery
remain enforced. Create, accepted replay and read-only recovery permit an empty
caption only for YouTube-only intent with fully valid explicit nested settings.
Other destinations retain the caption requirement. No top-level API field,
schema, dependency or environment change is introduced. Local automated
verification passes; [results and delivery limits](../superpowers/plans/2026-10-18-unified-platform-settings.md#youtube-title-follow-up-2026-10-18-local-implementation)
include APK12025 build/install on the existing volume and basic Home launch.
Entitlement loading, exact updated API deployment and provider publication remain
unverified. Blank-caption publishing requires the updated API.

## Unified settings and optional Meta disclosure (2026-10-18, Staging delivered)

One Flutter sheet scaffold owns platform/account identity, bounded content-sized
scrolling, keyboard-safe Cancel/Save actions and validation. Platform controls
remain separate. TikTok reads creator capabilities only for Direct, increments
its generation on leaving Direct and clears options/consent before a fresh read.
Owner/account guards still fence asynchronous results and settings acceptance.

Nullable Instagram/Facebook AI-media declarations preserve missing old draft
fields; explicit false and true participate in model equality, draft/request
serialization, server immutable intent comparison and provider mapping. JSON
storage and existing queue adapters retain the optional field without a schema
change. Recovery preserves the accepted original intent and never creates or
resends work. Existing old-shape defaults are unchanged. All publishing processes
need the new parser before Mobile can submit the field. No permissions, plans,
quota, provider-destination or deployment-configuration change is introduced.
Source `866f0e3` is merged/pushed to main and Live on Staging deploy
`dep-dba2oieq1p3s73a3g6qg`, with health/readiness HTTP 200 and exact-source
Backend/Flutter CI `39089186176` and unsigned iOS CI `39089186129` passing.
Staging uses an in-process memory publishing queue with no separate worker, so
the API rollout updates its publishing process. Android **12024** is installed
after the authorized emulator storage recovery, with the original UID and
adopted volume preserved through a guarded reinstall and cold boot. A separate
16 GiB encrypted private volume was added; the existing internal data disk was
not resized. The installer now pins the package's current mounted volume and
rejects unknown storage/UID/version state instead of migrating or clearing data.
After cold boot, native Home retains the account and two drafts, and local
draft-video playback completes. The compact TikTok Inbox sheet was checked
read-only with Cancel; other new native dialogs/publication are not claimed.
The separate installer/tool follow-up has local validation; it is not covered
by the earlier source-866f0e3 CI and does not require another API deployment.
Other environments must update every publishing process before Mobile. Real
connected-account publication and iOS device delivery remain unverified; see
[scope and verification](../superpowers/plans/2026-10-18-unified-platform-settings.md).

## Administrator and trial-access boundary (2026-10-18, Staging enabled)

The existing Express service serves semantic HTML/CSS/ES-module admin assets at
`/admin`, following its public HTML delivery convention. This deliberate choice
avoids another frontend framework/build pipeline or hosting service. A separate
loopback-only memory-fixture preview is available for UI QA and never uses live
credentials. Production configuration cannot enable preview authentication.

Admin authentication uses Firebase Admin with revoked-token checks, explicit
Owner/Viewer UID allowlists, recent authentication for writes, fixed-origin JSON
requests, rate limits, CSP, no-store and memory-only browser tokens. Ordinary
Firebase users have no admin access. The console does not expose provider tokens,
raw provider failures or video storage URLs and cannot publish/retry/delete posts.

Staging source/migrations are deployed and both feature flags are enabled with
the Firebase Admin credential installed. The dedicated verifier uses
`roles/firebaseauth.viewer`; this credential is not suitable for enabling Firebase
user deletion or FCM. The existing deletion-off/mock-push settings are preserved.
The temporary project key-creation and later key-upload exceptions were each
reverted to inherited enforcement and the owner's temporary Organization Policy
Administrator role was removed after each operation. A locally generated key's
public certificate was uploaded; the unavailable original key was deleted.
The CSP permits Firebase's Google popup helper at `https://apis.google.com`,
without wildcard, unsafe-inline or unsafe-eval script execution. Manual Chrome
owner sign-in and all seven live read-only data views pass, including search,
post filters and trial-form validation/review/cancel. Real trial writes, nonempty
CSV export and live ordinary-user denial remain separate acceptance checks.

The UX follow-up only changes presentation: Thai stored-result labels,
neutral member inspection before explicit trial actions, and view-specific empty
states. It preserves routes, enum filters, auth/CSP, trial commands, paid-access
separation and database schema. Draft delivery is not labelled publication, and
missing outcome data remains unconfirmed. Source `50fba5e` is Live in
`dep-dba5im61egvs739eoteg`, with API/Flutter CI `39100690775` successful.
HTTP/readiness, exact JS/CSS hashes and the existing owner's overview/post reads
pass. Fresh owner sign-in into the new UI remains a separate check; no trial or
paid-access write was made during deployment.

`AdminTrialAccess` stores one current expiring trial per existing User;
`AdminTrialAudit` stores append-only command intents and before/after snapshots.
Both cascade on target account deletion. Owner UIDs are deployment configuration,
not self-service database roles. A grant uses target lifetime admission plus the
existing active-owner row lock inside a Serializable transaction, optimistic
versioning and UUID/hash replay checks. Trial and audit commit or roll back together;
deleted-owner markers are never revived. Local validation failures do not retain
ambiguous external-write blockers because this path makes no external mutations.

The subscription factory decorates paid stores with the higher valid trial plan
for both API and publishing workers. RevenueCat continues to own paid entitlements;
trial expiry/revocation never edits the receipt, purchased plan or usage. This local
ledger avoids promotional-entitlement/paid-overlap ambiguity and requires no new
RevenueCat grant credentials. Trial access flags must be consistent on API/workers.
Billing DTOs distinguish effective `plan` from `purchasedPlan`. Mobile store
confirmation uses paid access only, including Starter purchases/restores beneath
a Pro trial. The API requires an explicit compatible purchase-confirmation
protocol during trial upgrades and preserves legacy paid resync semantics;
ordinary AI recovery reloads effective capabilities.
Closing the console flag does not revoke trials; turning off the trial flag does.

Queries return bounded projections and stable pagination. The usage-accuracy
update uses short read-only RepeatableRead transactions for related projections.
Set-based report aggregates replace per-member queries; summary/total cover the
whole filtered cohort while rows/CSV remain paged. The new console starts with all
accounts explicitly; omitted API scope retains legacy latest-trial behavior.
Latest-trial scope intersects UTC date filters. Quota units,
recorded delivery outcomes and reserved AI usage are distinct; delivery outcomes
are current stored states, not transition-event statistics. No online-user signal
or provider-cost reconciliation is introduced. Manual and 60-second visible-page
refresh are single-flight reads, paused during editing/member/trial/CSV workflows;
errors preserve confirmed values and timestamps. Each request sees a new snapshot,
so pagination across requests is not a frozen export. No quota, trial or publishing
write behavior changes. This API/asset-only update needs no migration or Mobile
installation. Source `fc457b2` is merged/pushed to main and Live on Staging
`dep-dba64iqjnfac73egt8i0`; exact-source API/Flutter CI, health/readiness,
source-matching assets, fresh owner login and all-account report reads pass.
The existing memory scheduler restarts with the API; its empty-backlog guard
remains enforced. No separate worker code, schema, flag or dependency changed.
The local concurrency/load evidence and remaining acceptance limits are tracked
in the [usage accuracy plan](../superpowers/plans/2026-10-18-admin-usage-accuracy.md).
Reports do not claim that all activity was trial-caused or that a current paid
plan is a conversion. Unit cost estimates are optional operator input, not provider invoices. Operational setup and
limits are in [the admin guide](../ADMIN_CONSOLE.md).
Fresh migration-only databases also receive the Shopee/Lazada Platform enum values
already declared in the baseline schema, via an idempotent reconciliation migration.

## Channel publishing preflight boundary (2026-10-15, Staging delivered)

Mobile checks caption rules before a new upload, loads channel-readiness when
opening channels and rechecks before upload and before post submission. Local
owner/generation/connection/revision checks prevent an in-flight response from
being applied to a replaced account. Explicit reconnect or missing publishing
permission blocks submission; successful unknown metadata is labeled unverified.
Only an old API's 404 enables the compatibility fallback; provider failures block
new submissions. Readiness is an observed snapshot, not a future permission grant.

The new authenticated backend GET uses the existing stored owner profile and
read-only integration listing. It bounds time, pagination and payload size and
rejects redirects; only verified boolean capability/reconnect fields are retained.
It checks current owner/profile/target binding before returning safe DTOs. GET
errors are captured inside the owner lifetime so they release normally, preserving
the stronger retention used for ambiguous external writes. It creates no profile,
post, upload, queue item, account repair or external permission grant.

Caption rules run again at the API boundary and before the provider publisher;
accepted idempotent recovery remains before new-request validation. Media checks
remain client-side: a bounded, session-owned FFprobe reads the final upload file,
including a watermark/TikTok render, without depending on global completion events.
Metadata is retained optionally in the fingerprint-bound upload receipt. Old
unproven receipts are preserved and blocked rather than discarded/re-uploaded;
unknown post requests retain their original request ID. A separate owner-bound,
read-only POST can recover an already accepted original intent before new guards,
using legacy settings compatibility and the normal redacted post DTO. It never
creates, reserves quota or enqueues/repairs a queue item; a recovered FAILED post
stays FAILED. Ordinary connection lists and readiness now share opaque revisions
for all platforms. No schema/dependency/env change is introduced. Tested source
`2e86634` is merged/pushed to main and Live on Staging
`dep-db8focbrjlhs73bs5s90`; the API-first rollout then installed Android **12023**
without clearing login or the two local drafts. Exact-source Backend/Flutter and
unsigned iOS CI pass. Runtime activation keeps the empty-backlog guard enforced;
authenticated account/readiness reads and Home refresh pass. Existing connected
TikTok/YouTube capabilities remain explicitly unverified; Instagram/Facebook
are disconnected. Connected-account publication and iOS device checks remain
separate from this release. Earlier TikTok sections record their own deliveries. Details:
[implementation record](../superpowers/plans/2026-10-15-platform-publish-preflight.md).

## TikTok Direct Post boundary (2026-10-15, Staging delivered)

The authenticated publishing-options route resolves the owner's stored TikTok
integration and proxies PostPeer creator-info with a timeout and bounded,
strictly validated response. It creates no profile, post, upload or queue item.
An opaque SHA-256 revision binds owner and immutable target account identity;
local connection ID alone is insufficient because an upsert can retain it while
replacing the provider account. Options and connection-list responses are private
and non-cacheable.

Mobile loads current options for the TikTok sheet, requires a manual privacy
choice and consent, and rechecks before preparation/submission. Restoring a draft
or changing the owner, connection or publishing content invalidates consent and
capability freshness. New Direct settings are persisted in the existing JSON
snapshot and every field participates in immutable intent comparison. The API
validates the revision/current capabilities before committing new work; the worker
revalidates before the one provider CREATE, so delayed jobs cannot silently use
changed privacy, interactions or accounts. Duration is derived from Mobile media
metadata and checked against min(creator limit, 600s); the platform still validates
the uploaded media itself.

The worker maps only documented provider options; consent/revision fields are
internal. A final selected Direct result needs a real video reference or Direct
receipt, never an Inbox/messages URL. Missing proof is reconciled through bounded
GET on the original provider ID; ambiguous outcomes do not cause another POST.
`LIVE` describes publication to the selected audience, with privacy retained in
the snapshot. Existing Inbox, legacy private TikTok, other destinations, quota,
owner deletion boundaries, native media preparation and idempotency remain intact.

Source `5681602` is Live on Staging deploy `dep-db8ep7brjlhs73e46qc0`, followed by
the data-preserving Android 12022 update. Health/readiness, the enforced empty
backlog startup guard and the logged-in account-bound options UI pass. The memory
queue/PostPeer configuration and all 18 applied migrations are retained, with no
new migration, environment change, prior-post repair or Production change. This
read-only UI check does not prove provider audit/public approval or actual Direct
publication. API must precede Mobile rollout in other environments. iOS CI
`38757735448` passes the unsigned build and artifact checks; iOS device rollout
and real publication remain unverified. See
[the feature record](../superpowers/plans/2026-10-15-tiktok-direct-post.md).

## TikTok Inbox CREATE/GET boundary (2026-10-15, Staging delivered)

CREATE may provide a published parent and successful platform summary without
the selected status/Inbox ID documented in canonical GET. The injected documented
shape exposes a mapper gap; absence of the real historical CREATE payload means
that the later incident's exact response shape is not proven. The narrow
follow-up treats a published requested INBOX_DRAFT summary with selected success
but missing selected status/ID as needing bounded
read-only confirmation using the genuine CREATE provider ID, never as DRAFT proof
or permission to resend. Canonical selected-platform receipt validation and ID
binding remain mandatory. Failure/pending, target, owner and duplicate-post guards
remain; no phone-gate UX, native preparation, schema, flags or quota change is
made. Regression-first tests reproduce 21 failures; all 102 publisher and 1,981
API tests, typecheck/build, Prisma checks and two compiled smokes pass. Independent
review finds no blocker. Source `e191ed7` is on main and Live on Staging deploy
`dep-db8dr449v7es738gr9vg`, after exact-head CI `38747979249` passes both jobs.
Health/readiness pass twice, with 18 migrations/no pending and the empty-backlog
guard verified. The separate guarded two-row repair/readback preserves all five
unresolved markers; APK12021 Calendar/detail confirm `ส่งเป็นร่างแล้ว`. No provider
resend or new APK is included. User-side Inbox/public posting is unverified.
The earlier completed repair stays separate. Receipt:
`docs/superpowers/plans/2026-10-15-tiktok-inbox-create-confirmation.md`.

## TikTok Inbox receipt boundary (2026-10-15, Staging delivered)

PostPeer's completed Inbox jobs can report `published` while TikTok returns an
Inbox publish receipt. The publisher must interpret that selected-platform
receipt against immutable requested INBOX_DRAFT intent, retain the genuine
PostPeer post ID, and produce DRAFT delivery semantics. It must not infer a
public video from a messages URL or promote an Inbox receipt to Direct Post.
Failure/pending precedence, exact account targets and duplicate-post boundaries
remain intact. No queue, database, mode, package or native-media change is
required. Already FAILED receipts need a separate guarded reconciliation rather
than another publish call. All 1,947 API tests, typecheck/build, Prisma checks
and compiled worker smoke pass. Source `7a55fe8` is merged/pushed to main, with
exact-head CI `38741265826` passing Backend API (119 files / 1,947 tests) and
Mobile (2,252 tests/analysis). Staging deploy `dep-db8d6gss728c7391ajp0` is Live
at that source with health/readiness HTTP200, 18 migrations/no pending and the
empty-backlog guard retained. The separately verified one-time historical repair
updates only its parent/selected TikTok receipt to PUBLISHED/DRAFT. Exact owner,
intent, provider and version checks, row locks, Serializable isolation and
independent readback preserve quota and all five unresolved operation markers;
they are neither drained nor expired. Calendar/detail confirm `ส่งเป็นร่างแล้ว`
without error. No provider resend, environment/configuration, Production or
installed APK12021 change is included. User-side TikTok Inbox/public posting
remains unverified. Evidence:
`docs/superpowers/plans/2026-10-15-tiktok-inbox-delivery-status.md`.

## TikTok native session completion boundary (2026-10-15)

Firebase's background FlutterEngine registers another FFmpeg plugin instance.
The pinned plugin stores session-completion callbacks globally, so a UI job's
event may target a background instance with no Dart subscriber. TikTok's native
adapters now pre-create each session, expose its ID-scoped cancellation, and
await the per-session MethodChannel execute result. Android's executor and
iOS's dispatch queue perform native work off the UI thread. No global callback
replacement, artificial delay, or Firebase lifecycle change is needed.
Encoding and validation share expected even dimensions within TikTok's 360–4096
range. Only upload copies resize proportionally; impossible aspect ratios fail
before encoding. The local v2 preparation receipt retains the explicit recovery
boundary for old uploads. The bounded futures, H.264/AAC CFR30, actual decoded
frames, draft ownership, immutable IDs, and Calendar remain intact. Analysis and
all 2,252 Mobile tests pass. The final helper passes six native two-engine cases,
cold startup and scoped cancellation; the exact APK's configuration/startup and
the user-emulator update to 12021 are verified. The retained draft reaches review
with TikTok selected. These native checks do not verify public publication. The
earlier account check showed Free 0/3 and an unverified phone; existing free-plan rules
require phone verification. The native source is included in the main/Staging
delivery above; its installed APK12021 and native verification stay unchanged.
The native fix itself requires no API migration or configuration change. Evidence:
`docs/superpowers/plans/2026-10-15-tiktok-native-session-completion.md`.

## Calendar activity and TikTok media boundary (2026-10-15, Staging delivered)

`CalendarPostResult` extends the existing general post summary with nullable
schedules and optional owner metadata. Calendar fetches unfiltered owner-scoped
`GET /posts`; its compatibility adapter retains the strict scheduled DTO for
legacy callers. Immediate/partial results open the existing detail screen,
while only actual queued schedules expose mutations. Existing owner, lifecycle,
refresh, local-time conversion, and motion boundaries remain in force.

The uploader prepares TikTok-selected media after the watermark decision and
before upload. A scoped FFmpeg session produces H.264/AAC constant 30 FPS, and a
separate stream probe validates codec, rates, dimensions, duration, and audio.
The output probe also decodes a bounded two-second prefix and checks its actual
frame count; declared stream metadata alone cannot prove usable video. Android
keeps H.264 SPS/PPS through `extract_extradata` without the global-header setup
that flushes the encoder after EOS. iOS uses `h264_videotoolbox` without these
Android-specific flags.
Failed, cancelled, or invalid output stops before remote upload. Native sessions
are bounded and cancel individually; temporary outputs do not replace source
media. The logical source fingerprint and request ID remain stable. Local upload
receipts additionally record the preparation policy; an incompatible legacy
receipt is retained behind the existing explicit-new-attempt confirmation.

Provider failure handling exposes one fixed TikTok frame-rate message through
the existing error string, with no raw provider body or identifiers in public
output/logs. Schema, subscriptions, destination modes, and deployment flags are
unchanged. Source `0f2941b` is merged/pushed to main. After Backend/Mobile CI
`38725833299` passes, Staging deploy `dep-db8bdj2vcj2c738t2ke0` is Live. The
single-instance postpeer/memory runtime retains its empty-backlog startup guard;
18 migrations have none pending and health/readiness return HTTP200. No
Production deployment or real social retry is part of this delivery.
See `docs/superpowers/plans/2026-10-14-tiktok-media-and-calendar-activity.md`
for exact verification, native limitations, and delivery state.

## Main integration boundary (2026-10-13, completed)

The canonical main pointer is fast-forwarded from `c4e52201` to verified feature
head `be7732f6a14f9f91e6eda4a39179b30c385427ab`, then pushed normally after
exact-head CI `38386971185` passed. The committed tree is identical to the
tested feature head; its difference from Staging Live `7b0c51d` is seven docs
only. No runtime/schema/config/dependency patch, new APK/migration run or
Production deployment. Local generated/QA files remain unchanged. Staging stays
Live/auto-deploy disabled; Production API/database stay user-suspended with no
new deploy observed. Historical Oct12 “no main merge” receipts are retained.
Plan: `docs/superpowers/plans/2026-10-13-main-motion-audit-integration.md`.

## Mobile motion audit boundary (2026-10-12, Staging delivered)

Shared press/skeleton lifecycle guards settle interrupted feedback, respecting
reduced motion and parent tickers. Home keeps only the current hero controls and
releases its thumbnail decoder in background; Calendar and composer selections,
entrances/results settle without stale replay. BioMotionSurface distinguishes
initial/explicit entrance enable from guard/dependency refresh and preserves
requested ambient motion. Static chooser thumbnails and all 100 templates remain.
Keep native hit targets, semantics, data/owner guards and all business contracts.
Whole-preview per-frame rebuild cost is unproven and is not refactored here.
Final source passes 2,058 Flutter tests and analysis (No issues, 8.6 s); exact
Staging x64 4016/8016 build/install and safe native navigation/preview lifecycle
checks pass with account/shop data retained. Debug emulator Flutter.Frame samples
are diagnostic, with no controlled before/after comparison; physical-device
60/120 FPS and populated-content profiling remain unverified. No API/schema/config/
dependency/backend change or new migration. Combined source
`7b0c51d71090e5c080182daa8630d5b90e6d3d49` is pushed to
`origin/codex/audit-system-fixes`; CI `38249605630` passed both jobs/2,058 Mobile
tests/analysis14.2 s. CI APK build/upload was skipped; installed8016 is unchanged.
Render `dep-db6d96vavr4c73b21o2g` is Live at 19:39:44 GMT+7; 16 existing
migrations/no pending and health/readiness HTTP200. Disabled publishing/memory
queue remain; post-Live Home→Shop→Account→Home retains data. No main merge or
second source deployment for the docs-only receipt; retain initial8015 proof.
Plan: `docs/superpowers/plans/2026-10-12-mobile-motion-smoothness-audit.md`.

## Bottom navigation finite motion boundary (2026-10-12, Staging delivered)

The shell-owned follow-up retains the 260 ms running dot and native dock
controls. Four ordinary icons gain a 36 dp mint halo at .12 alpha without shadow,
finite 220 ms selection scale 1.08/two-pixel lift/color feedback and icon-only
native press scale .9→1 over 80/180 ms. The 84 dp controls/semantics remain stable;
the center green action keeps its blank visible label, no dot and existing pulse.
Lifecycle/parent-ticker/reduced-motion guards settle controllers without replay;
mounted cancellation guards protect disposal. No new request, persistence or
business callback; existing shell/route/owner state remains. No API/schema/
config/dependency/migration change. Initial dock-only source passed 1,979 Flutter
tests and analysis, including 13 new cases; exact APK4015/8015 was installed then.
Native four-tab feedback/composer return preserved data; motion/accessibility/
disposal paths use fixtures. Combined source `7b0c51d` passes CI `38249605630` and
is Live through `dep-db6d96vavr4c73b21o2g`; current installed8016 and 2,058-test
audit proof remain separate from initial8015. No main merge. Plan:
`docs/superpowers/plans/2026-10-12-bottom-nav-ui-motion.md`.

## Account finite UI motion boundary (2026-10-12, Staging delivered)

An Account-owned helper adds lifecycle/active/parent-ticker motion scope, passive
press feedback and finite 220 ms/six-pixel entrances. Keep the stable existing
ListView/children mounted once; provider rebuilds must not replay the entrance.
Navigator overlays listen to the origin notifier with coalesced post-frame
updates and safe listener disposal. Reduced motion keeps native controls working
while finite feedback settles. Preserve existing ProfileScreen ownership and
generation guards and its tab/paywall-return/current-route resume subscription
refresh; the new presentation observer adds no fetch. Existing email/phone,
billing, settings, delete/sign-out and package contracts remain. No API/schema/
config/dependency/migration change. Shared press mounted/dispose
guards prevent held-control cancellation from updating unmounted state. Final
source passes 1,966 Flutter tests and analysis, including 29 new Account cases;
exact Staging x64 APK 4014/8014 is built/installed with the retained account.
Native edit/connections/paywall browse, setting-sheet close, help and tab-return
checks retain account/settings/scroll without mutations. Motion/accessibility/
owner and positive business paths use controlled fixtures; no native verification,
purchase, delete or sign-out action is claimed. Combined source
`904a3f89c3601a1fac28eedfaf8781434b19bd49` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38205149761` passed both jobs
with 1,966 Mobile tests. Render `dep-db66eh8473hc73dabfcg` is Live at 11:53:11
GMT+7; 16 existing migrations/no pending and health/readiness HTTP 200. Publishing
stays disabled and queue memory; no schema/config/dependency change or main merge.
Installed 8014 and post-Live account/shop values are retained. Identity comes
from CI/Render checkout, not health responses. Plan:
`docs/superpowers/plans/2026-10-12-account-ui-motion.md`.

## Shop-link finite UI motion boundary (2026-10-12, Staging delivered)

The approved mobile follow-up adds finite press/section/category/drag feedback
inside the current manager and appearance controls. A current-only 220 ms
fade/six-pixel entrance must avoid duplicate outgoing forms, controller ownership
or actions. Reduced motion, lifecycle, `TickerMode`, hidden tabs and drag guards
stop effects. Preserve the existing owner-scoped serialized autosave and image
protection queue; view/motion changes introduce no persistence or API triggers.
Explicit publishing and confirmed-URL actions remain. Public preview effects,
100-template catalog, backend/schema/configuration/dependencies and migration
requirements are unchanged. Drag overlays listen to their origin ticker via a
coalesced post-frame update; listener swap/disposal and current-only controls are
covered by 22 new motion cases. The earlier Shop-only source passed 1,937 Flutter tests and
analysis. At that Shop release, exact Staging x64 APK 4013/8013 was installed with retained account/shop
data; native read/browse/cancel/navigation checks pass. Mutation/Save/Apply/
publication paths use controlled fixtures. Combined source `904a3f8` passed CI
`38205149761` and is Live via `dep-db66eh8473hc73dabfcg`; installed 8014 is retained.
Post-Live Shop has the two original links/confirmed URL with no mutation.
The Shop-only local receipt remains distinct from combined external checks. See
`docs/superpowers/plans/2026-10-12-shop-link-ui-motion.md`.

## Guided create-post presentation boundary (2026-10-12, Staging delivered)

The approved guided revision stays inside the existing four-step composer and
its state/controller owner. Compact AI controls retain explicit generation,
style/profile learning, review and fallback rules. Destination names come from
the existing confirmed connection identities; clip facts come only from known
local metadata. Connection loading adds owner/request generation guards so a
stale response or its `finally` cannot overwrite/finalize a newer lookup. Review
identities are withheld while loading, after errors or for an owner mismatch.
The motion lifecycle observer does not initiate a fetch on resume. The sticky
confirmation summary projects existing step/selected-channel state without
creating a post or changing readiness checks. Date/time remains in the shared
review and schedule panel.
Home press feedback and keyed current-only step entrance must preserve native
gestures, semantics and hit targets, unmount outgoing controls immediately, and
stop for reduced motion, disabled `TickerMode` and background state. Drafts,
cover handling, account isolation, scheduling and retry/result paths retain
their existing ownership. No backend/API/schema/dependency/environment change
or migration is required. The progress-only connector follow-up adds three thin
decorative lines and pending-circle outlines without hit/semantic actions.
The latest feedback adds field focus/inline required-caption error,
an accessible wait state tied to the actual AI operation/full returned caption
and a 2.2-second saved check only for a verified explicit local Save. Snapshot,
owner/generation and foreground guards invalidate stale saved feedback; manual
edits/late AI/fallback rules remain. No autosave/provider request is introduced.
The final rapid-save guard exits on busy/AI state before clearing feedback
generation, so a rejected duplicate cannot invalidate the first save's check.
Final feedback has 10 new tests; guard/save tests pass 86/86, the full Flutter
suite passes 1,915/1,915 and analysis passes. At that composer release, APK
4012/8012 was installed with the retained account; native blank-caption inline error/focus/keyboard is verified,
then reset to a clean empty caption step without writing data. Prior
187/187, 1,914/1,914 and native 8011 validation are pre-guard receipts; wait/save
outcomes use fixtures. Three test helpers wait explicitly for pending AI while
preserving assertions.
The preceding connector source passed all 1,905 Flutter tests and analysis;
Staging APK 4010/8010 was installed with the same signer and retained session.
Native clip/caption checks showed connectors/outlines and changes without invented
completion. Prior 8009 four-step/blocked-confirmation checks remain a separate
receipt; positive identity/metadata/schedule/AI and motion/narrow/large-text cases
use widget fixtures. The earlier user-selected form was not saved/discarded by
the agent; installation followed the user's return to Calendar.
Authorized source `430f82ad1c493b5a8bcf1f51b007e2a7604dae1e` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38200231563` passed Backend
and Mobile. Local 8012 was unchanged in that delivery; no remote APK build was requested. Render
specific-commit deploy `dep-db65d08473hc73d6fp50` is Live at 10:41:35 GMT+7
on the existing Staging service. Its 16 existing migrations have none pending;
health/readiness return HTTP 200 with database/queue ready. Social publishing
stays disabled and the memory queue is unchanged; no main merge is performed.
Render SOURCE/checkout and CI checkout establish identity, not health responses.
The earlier Calendar/Home deliveries are separate receipts. See
`docs/superpowers/plans/2026-10-12-create-post-guided-ux.md`.

## Calendar compact boundary (2026-10-12, Staging delivered)

The implemented compact-list view projects existing scheduled-post results into
week/month periods, selected-day counts and all/four-platform filters. Week is
initial; if today has no post, the existing first on/after-today selection in the
current month is retained. Display
grouping uses local time; terminal results retain actual `publishedAt` with the
existing scheduled-time fallback. Calendar passes a date-only selection through
shell into the existing composer; it does not override a restored draft's
schedule or submit a post. Date/time, entitlement and publishing checks stay in
the existing scheduling flow. Refresh preserves loaded data and selection,
surfaces retryable failures and rejects stale owner/mutation results. Existing
visible/foreground-only 30-second queued/publishing polling, queue actions and
read-only terminal details remain. This revision adds no API, schema, provider,
dependency or configuration. The composer passes its clock into the schedule
panel and normalizes it to local time, keeping policy and relative labels
consistent; the default remains `DateTime.now`. Authorized SHA `3368f4d` is
pushed and exact-source CI `38187776818` passes 1,883 Flutter tests, analysis and
Backend checks. APK 4007/8007 installs with the same package/signature and
retained data/session; post-deploy native verification is a Home cold launch. Full native
Calendar/date-handoff/Free-guard/refresh checks belong to the preceding 8006
revision. Positive queue/partial/mutations remain fixture-based for this empty
account. Exact-source Render deploy `dep-db62jdvlot8c738l37q0` is Live at
07:30:34 GMT+7 on 2026-10-12. Its 16 existing migrations have none pending;
`/health` and `/ready` return HTTP 200. No migration is added, and the existing
memory queue plus disabled social-publishing/publisher mode remain. Evidence:
`docs/superpowers/plans/2026-10-11-calendar-ux.md`.

### Calendar motion boundary (2026-10-12, Staging delivered)

Calendar reuses `PostDeePressFeedback` and `PostDeeSkeleton` from Home.
Presses scale briefly to .97 and restore without changing gesture ownership,
semantics or hit targets. Selection surfaces transition over 160 ms and the
week/month grid uses a 220 ms `AnimatedSize`. A keyed current-only subtree
enters over 180 ms with opacity and an eight-pixel translation; its identity
includes owner generation, day, platform filter and initial-load state.
Outgoing content is unmounted rather than retained by an `AnimatedSwitcher`,
so stale owner/day post controls cannot remain actionable during a transition.
Initial-load skeletons replace the loading notice while preserving its accessible
loading label; silent refresh retains confirmed content and selection.
Calendar gates tickers by active/foreground state and sets selection/entrance
durations to zero for reduced motion or a disabled `TickerMode`. Disabled
resizing uses a static grid instead of a zero-duration `AnimatedSize`, avoiding
a Flutter 3.44 layout assertion when the grid changes height. Existing request/mutation
guards, polling, date handoff and scheduling/package rules are unchanged. No
API, schema, migration, environment setting or dependency is added. Authorized
source `df8df1d` is pushed; exact-source CI `38189859822` passes 1,891 Flutter
tests, analysis and Backend checks. Render deploy `dep-db6327ajnfac73c7vr90`
is Live at 08:02:20 GMT+7; 16 existing migrations have none pending and
health/readiness return HTTP 200. At that Calendar release, local Staging APK
4008/8008 was installed with its account; the later guided revision updates the
local APK. Social publishing/publisher stay disabled and the existing memory
queue remains. Post-Live native refresh preserved the selected date/filter and
account state without saving or publishing. This receipt is separate from the preceding release;
see `docs/superpowers/plans/2026-10-11-calendar-ux.md`.

## Home next-action boundary (2026-10-11, Staging delivered)

Home uses the existing shell navigation and full-screen composer. A continuation
action opens the latest explicitly saved publish draft only for its current
stable UID; creating a post remains available without a social connection.
The draft store remains device-local. The compact plan row retains the existing
subscription refresh/generation protection and never assumes Free after a failed
read. Existing authenticated loaders supply the four-supported-platform
connection summary, earliest future `QUEUED` scheduled post and store-link
publication state. Unknown/error states expose retry without inventing empty
data, ready-to-publish credentials or a published public page. Recent-three
previews keep owner-only signed media and the shared partial/unknown delivery
interpretation. Section refreshes discard stale owner/session responses,
avoid new hidden activity loads and keep failures isolated so one unavailable
section does not block creating a post.

This revision changes mobile presentation/composition, not API contracts,
entitlements, schema, provider activation, dependency locks or environment
configuration. The white/mint/green concept is a design reference with sample
data, not a live-account receipt. The base revision's local full Flutter/API suites, analysis,
API build and Prisma checks pass. The exact-source Staging x86_64 APK (build
4003, installed version code 8003) preserves the account and three existing
drafts. Native Home, blank composer, saved-draft resume, Connections, empty
Calendar and existing shop editor navigation pass without saving or publishing.
Future-queue/partial-outcome behavior is tested with fixtures; active paid
purchase/publishing is outside this read-only check. These are pre-delivery
local receipts. The pushed feature source `ce89a0e464517f87f5902dd8ab32c764f2e67a72`
passes exact-source CI `38125004499` and is Live through Render deploy
`dep-db5kk4h42hec739a7gg0`. The 16 existing migrations have none pending;
`PUBLISH_QUEUE=memory` and disabled social publisher/startup mode stay unchanged.
Post-Live health/readiness are 200 with database/queue ready. Version 8005
refreshes successfully with the same session/Free 0/3/connections 0/4;
CI skips APK build/upload and the local Staging debug/Test Store APK remains
installed. No new migration is required; main and Production are untouched. See
`docs/superpowers/plans/2026-10-11-home-ux.md`.

The approved motion follow-up uses the “พร้อมภาพปก” preview variant. The saved
draft hero uses its real full-width cover, then a local video first-frame
fallback: initialize `VideoPlayerController.file`, mute, pause and seek zero;
never call play. A five-second deadline and decoder errors leave the static
placeholder. Owner/draft/file identity and active/foreground state guard late
frames; inactive/background/replacement/dispose releases the controller. This
does not use FFmpeg, write a file, upload media or fetch a network preview.
The selected preview uses a fixed 120 logical-pixel height and `BoxFit.cover`;
cropping is intentional to keep the draft hero compact rather than preserving
the entire video's aspect ratio. Metadata wraps and actions stack when needed
for narrow layouts or large text. The header notification button exposes an
enabled semantic tap action alongside its existing gesture handler.
The next required form step comes from existing draft fields; manifest version
3 has no saved current wizard-step field. Shared press feedback preserves the
child's actions/semantics/hit area and disables scaling for reduced motion;
skeletons honor reduced motion, `TickerMode` and active state. Home
pull-to-refresh awaits and coalesces subscription, recent posts, local drafts,
connections, upcoming posts and the profile-link read, preserving current
content and known empty results while refreshing.
Success/error announcements stay tied to the resulting section states and
current owner; late responses cannot claim success for a newer session. This
follow-up adds no contract, schema, provider, dependency or configuration change.
The final follow-up Flutter suite passes all 1,863 tests in 2m54s; version 8003
evidence above belongs to the base revision. Intermediate version 8004 covers real empty Home/pull/
press/navigation. Frozen-source version 8005 is built and installed, with clean
analysis and native notification-button/pull/create-and-close checks passing
without saving or losing the current session.
The current follow-up emulator has no draft;
positive draft/cover cases use fixtures under the existing read-only QA scope.

## Audit fix boundary (2026-10-09)

Based on verified main `c4e5220`, the audit patch keeps provider activation and
package limits unchanged. A streamed source-media fingerprint plus an atomic
local upload receipt makes draft replay media-aware; accepted legacy posts with
no fingerprint require exact storage-key matching. Auth restore runs after the
UI starts and is bounded, with session-generation checks discarding late reads.
Notification registration is scoped/rebound on account changes, old token
unregistration is caller-scoped, and push owner/post ids survive cold-start taps.
Profile draft preferences are UID-scoped; legacy migration requires a matching
nonempty email instead of accepting another account's email-less session.

The store service retains an in-flight SDK purchase/restore after the UI wait
deadline. Rechecking shares that future and backend receipt confirmation;
account changes invalidate its ownership. Product-price loading has a cancelable
screen deadline and ignores stale responses. Failed caption-provider requests
release the exact usage row, preserving concurrent requests' charges.
Shop previews pause while hidden; local autosave is serialized and owner-scoped,
and protects new image references before local persistence. Two additive schema
migrations require API-first rollout. Staging API `9f0b729` is Live with all 16
migrations applied and none pending; actual provider/browser return, cold
callback and direct live route checks remain separate gates. Detailed constraints
and verification:
`docs/superpowers/plans/2026-10-09-system-audit-fixes.md`.

## Pending-work integration boundary (2026-10-08)

The main UI cleanup is delivered at `b1f793c`. Source integration
`36dbaccb1d23ee46f9c970f2fdd8fff3d32b01d0` is pushed/on main; exact-source CI
`37754460435` passed Backend API and Flutter Mobile. This integration keeps
the current dock/running dot and full-screen composer while adding owner-only
Home previews and backend lifecycle hardening. No schema, dependency lock,
provider activation or Render topology changes are part of this integration.
Evidence/delivery: `docs/superpowers/plans/2026-10-08-integrate-pending-main-work.md`.

The same API/runtime is Live on Staging at source
`9baa18c3483b2abd9b6f0ac619e74c00e15cbec6`, deploy `dep-db3m2g59fdbs73ecbib0`
on 2026-10-08. Runtime health/readiness, authenticated empty-owner contracts and
separate R2 delivery/range/cleanup pass without changing the existing topology
or configuration. The owner has zero posts; nonempty Home/two-owner isolation
and provider/crash/scale gates remain unverified. Full evidence is in the plan.

- Home requests the latest three posts with `includeMedia=true`. Media signing
  is opt-in, capped at 50 rows, owner-key checked and bounded per object. Prefer
  the cover and fall back to the clip only when no safe cover URL is available.
  Mobile uses a muted paused frame with an eight-second initialization deadline
  only on active Home, disposes it when hidden and retains the play placeholder
  if older APIs/media fail. No storage objects become publicly readable.
- Account-aware authentication retains the local owner mutation/deletion barrier
  and active-owner checks. Mutating `GET`/`HEAD` social/billing reads normalize
  case/trailing slashes, and upload-status reads enter the same barrier because
  they can reconcile state. The guard drains through response completion even
  if deletion starts during a read. Main already prepares relational Users in
  individual routes after their own validation/quota gates; preserve that
  behavior without duplicate generic preparation. Managed uploads use their
  existing separate owner transaction.
- `/ready` combines two-second single-flight read-only DB/queue checks and
  reports unavailable during shutdown or unresolved interrupted publication.
  `/health` remains process liveness; publishing readiness remains config-only.
  Readiness is not proof of a live provider, storage or independent worker.
- Shutdown marks readiness unavailable, stops scheduler claims and HTTP intake,
  drains active publishing/requests, then closes queue/database resources within
  a 30-second deadline. Startup recovery finalizes interrupted rows only from
  complete saved terminal platform receipts; uncertain rows stay untouched and
  are never automatically requeued or resent.
- Per-route limit keys use Express trusted-proxy `req.ip` and IPv6 `/56`
  grouping. Counters and owner coordination remain process-local. Persisted
  scheduled posts survive in Prisma, but memory execution is still tied to one
  API process. Keep one instance until shared mutation/claim-and-drain barriers,
  shared rate limits and separate-worker failure evidence exist.
- Staging identity is an explicit build define, displayed in a separate 18 dp
  strip outside action hit areas. Production defaults off. The Windows launcher
  resolves exact `main`, environment/local Android SDK paths and the common
  workspace Flutter SDK, then uses the existing validated Staging helper and
  ignored Test Store overlay. `-ResolveOnly` has no build/device/UI side effects.

`docs/superpowers/plans/2026-07-17-scaling-roadmap.md` is future planning only.
It must not enable BullMQ workers, more API instances, Groq, AI editing or new
statistics providers from a user-count assumption.

## Profile Page Boundary (2026-10-05)

Profile link replaces the AI editing navigation entry. AI caption generation
remains in Upload; editing modules are retained compatibility code and do not
have an active mobile entry point or editing-minute offer.

Since 2026-10-24 (security Batch 3) the API registers the AI editing routes
only when `AI_EDITING_ENABLED=true`. By default `/ai-edits/*` answers `410
AI_EDITING_RETIRED` and the edit-plan, sound-effect and visual-plan providers are
not constructed, so no direct caller can spend ElevenLabs or Gemini editing
work. The transcription provider is still built because the legacy
real-clip caption fallback can use it, and the AI-edit usage store is still
built so account deletion clears historical rows. Real-clip captions dedupe
and type-check frame keys, cap each frame at 5 MiB, stream every download
against its byte limit, and allow two clip-caption requests per instance to
hold media at once (`503 AI_MEDIA_BUSY` otherwise).

The 2026-10-30 local admission follow-up shares that counter with legacy
transcription, acquires a slot before reservation/provider work, and releases
it in `finally` after success, failure or quota denial. Gemini reserves its
existing credit cost before downloading; existing fallback and exact-reservation
refund behavior remain. The owner-operation router recognizes `AI_MEDIA_BUSY`
as a pre-provider rejection and releases its deletion ticket, while retaining
the fence for unknown remote outcomes. No schema, entitlement, media limit or
provider configuration changes are needed.

The Android launcher resolves the canonical main worktree, binds the requested
AVD to its actual serial, and rechecks that identity before install, force-stop
and launch. `-OpenOnly` uses the existing package without the build/update path;
the existing APK identity is independent of the newest main source. Launcher
mutex and UID/storage checks remain in place. Fake-bridge workflow regressions
cover serial replacement while builds or package checks are in progress.

The 2026-10-06 bottom-navigation revision presents Home, Calendar, Create post,
Store link, and Account while retaining the existing shell indices and
callbacks. Visual button order maps to indices 0, 3, 2, 1, 5; Create post (2)
now opens `/create-post` above the shell instead of selecting a retained
uploader. IndexedStack slot 2 is empty, so no hidden uploader initializes its
draft/connection loads. The full-screen composer hides the dock; closing it
retains the previous tab, and Calendar Add uses the same entry point.
The former Analytics index 4 is retained only as an empty compatibility slot
after its 2026-11-01 retirement, with no secondary route or selected navigation
dot. Navigation labels are localized separately from screen
headings; the center Create post name remains accessible and in its tooltip,
while a 15 dp spacer replaces its visible label. The corrected opaque dock is
full width, paints through the bottom safe area, and has rounded 24 dp top corners
with no external gutters, shadow or outline border. Its 84 dp control area
contains the 76 dp layout plus an 8 dp raised-action reserve. Keep `extendBody`
and the 116 dp content-overlap allowance for existing footer compatibility.
A shell-local system overlay annotation supplies matching status- and navigation-icon
brightness; on target SDK 36 the Flutter surface painted behind the system
inset supplies its background color. This presentation change adds no API,
schema, package, authentication, or publication behavior.

The existing Express service owns both authenticated profile management and
the public HTML page at `/p/:slug`. A LinkInBioProfile row belongs to one User,
has a globally unique slug, and cascades away when the account is deleted.
Since 2026-10-24 a released slug is not recycled at once:
- A rename or account deletion writes a `LinkInBioSlugReservation` row (slug
  key, nullable `ownerId`, `releasedAt`, `reservedUntil` = 30 days later) in
  the same transaction as the profile change.
- The table has no User relation. Account deletion nulls `ownerId`, so the old
  link stays protected without keeping the owner's id.
- A claim of a new slug runs in one transaction. It rejects brand and system
  names, then reads the profile holding that slug before reading the
  reservation. Because a rename commits both rows together, one of those two
  reads always sees a rename that finished before the claim started. An
  expired or own reservation is then removed with a conditional delete
  (`reservedUntil <= now OR ownerId = claimant`). If a concurrent reclaim and
  rename re-reserved the slug after the read, nothing is deleted and the claim
  fails with `409` instead of removing that fresh reservation (Codex review
  2026-10-25). Real-PostgreSQL coverage is in
  `linkInBioSlugReservation.database.test.ts`.
- Each owner keeps at most three reservations, newest first, so repeated
  renames cannot squat on names. The answer is the existing
  `409 LINK_IN_BIO_SLUG_TAKEN`, so Mobile needs no change.
The repository follows `POST_STORE`: Prisma for durable deployments, memory
for local scaffolding only. Publish atomically saves a snapshot of enabled
custom links. Local unsaved draft changes never change that public snapshot.
Local drafts are scoped to the signed-in user, and tab state resets when the
account changes. The old unscoped draft is retained locally rather than
silently assigned to another signed-in account.

The client constructs a public URL from the configured API origin and the
validated `/p/:slug` path returned by the server. It never trusts request Host
headers or a placeholder domain. Public pages expose store names/link titles
and destinations explicitly published by the owner, not account identifiers,
authentication email/tokens, or disabled links. Owner-chosen email/telephone
contact destinations are public. All user copy is HTML-escaped. Destinations
must be absolute HTTP(S) without credentials, a single plain ASCII `mailto:`
address without query/fragment/percent encoding or multiple recipients, or
`tel:` with an optional leading `+` and 7–15 digits. HTTP(S) outgoing links use
noopener/noreferrer; contact schemes invoke the visitor's handler without a
new tab. Other schemes and malformed contacts are rejected. The server does not
fetch destination URLs. A restrictive Content Security Policy and no-store
responses keep page execution and stale publication state bounded.

This first version has no external analytics provider, click counters, custom
domain, or scheduled-link mutation. Deployment must migrate the API database
before enabling publication on the shipped mobile build.

Profile customization is an additive, versioned appearance snapshot on
LinkInBioProfile (`appearance JSONB`, nullable for legacy rows). The server
normalizes presets and accepts only known fonts/icons/button shapes and exact
six-digit hex colors; it never accepts CSS or HTML. Clients that omit the entire
appearance object retain the current saved settings. Packages keep equal
customization rights and one page each. The 2026-10-26 shop-link change
limits new additions and the next publish to Basic 2 / Starter 7 / Pro 20,
while retaining the 20-link hard compatibility ceiling.

The server derives the additive `subscription.maxProfileLinks` capability
through the existing effective-plan resolver, including active valid trials
and Basic fallback for expired paid access without another valid entitlement.
Every profile publish/update checks the authenticated owner's current limit
against the enabled-link request before changing the stored public snapshot;
an over-limit payload returns `403 LINK_IN_BIO_LINK_LIMIT_EXCEEDED`. Production
does not trust a client/header tier override. The 403 includes the effective
`plan`, `maxProfileLinks` and `requestedLinks`; an unavailable entitlement
returns `503 LINK_IN_BIO_ENTITLEMENTS_UNAVAILABLE` without publishing.
Downgrades preserve the previous public snapshot until the owner explicitly
publishes a permitted subset.

Mobile counts all locally stored links, including disabled links, for additions
and refreshes entitlement before opening Add, confirming an addition and
publishing. Legacy over-limit drafts remain viewable/editable/reorderable;
deletion, disabling and publishing a permitted subset remain possible, with no
automatic pruning. Verification errors block new additions and publication,
not local editing of existing content. A successful older subscription response
without `maxProfileLinks` uses the client 2/7/20 mapping; a failed read is not
permission. Deploy API first so older Mobile receives the safe limit rejection.
No schema migration, dependency, provider or appearance-version change is
introduced by this change. API commit `f4f39922` is live on Staging and Mobile
build 12060 is installed on the test Emulator; see the checks and remaining
live-auth/store/Production acceptance limits in
`docs/superpowers/plans/2026-10-26-shop-link-plan-limits.md`.

The mobile draft keeps the same appearance contract, plus disabled links, in
owner-scoped preferences. Choosing/resetting a theme changes style defaults;
content/images are retained. Uploaded draft images do not mutate the published
snapshot. Fonts are bundled locally in Flutter and served by the existing API
under a filename whitelist, with license notices in `apps/api/assets/profile-fonts`.
Public CSS uses nonce styles, self-only fonts/images, and no scripts.

The 2026-10-07 theme expansion extends appearance version 1 with
`pink|garden|cards` and optional validated `effects` (background/entrance/featured
booleans plus `none|hearts|flowers|sparkles` stickers). Existing theme defaults
stay still; new presets enable gentle entrance/decorations. The renderer uses
CSS keyframes and fixed decorative vectors with reduced-motion rules without
adding script permissions. Flutter uses disposable animation controllers
obeying TickerMode/MediaQuery. The 100 original logo assets and
40px visible geometry remain shared. Cards render existing link fields with
`เปิดลิงก์`, not product objects. No schema/entitlement/provider change is required;
ship API before Mobile and update old mobile versions before they read new IDs.
Local verification, successful exact-commit CI and completed Staging delivery
on 2026-10-07 are recorded in
`docs/superpowers/plans/2026-10-07-profile-themes-motion.md`.

The template-category revision adds nullable `appearance.templateId` to version
1. A single authored catalog generates allowlisted TypeScript/Dart definitions:
five categories × twenty header/link-treatment combinations, palettes and
decorative variants. Legacy null/omitted IDs retain the seven existing theme
renderers; known IDs select equivalent CSS/Flutter layout primitives. Preset
selection preserves content/images and per-link overrides, and preview/apply
is local until explicit publishing. Pause controls are removed on both
surfaces; owner effects and OS reduced motion remain. No database migration or
provider is introduced. API/catalog must ship before the mobile chooser: the
earlier API silently discards `templateId`. Older clients sending a complete
appearance without that field can clear a new selection; update them before
editing new-template profiles and avoid rolling back the API after use. This
order was followed for the 2026-10-07 Staging delivery of
`fc087c4119cd46503c569879e61cddf99e402fb2`: exact-commit CI, API Live, then
the matching Android APK. A read-only running-service check normalized/rendered
all 100 templates; account data and existing drafts were preserved. See
`docs/superpowers/plans/2026-10-07-profile-template-categories.md`.

The 2026-10-26 Mobile picker candidate filters selectable templates to the
twenty `minimal` entries (`เรียบง่าย`) and hides the other category controls
and legacy-theme chooser. This is a presentation filter in `BioThemePicker`;
the shared catalog, generated definitions, all 100 template IDs, seven legacy
theme IDs, native/public renderers and API validation remain intact. Existing
drafts and saved appearances retain their selected IDs when the picker opens;
only an explicit preview/apply changes the appearance. No automatic conversion,
migration, configuration, dependency or entitlement change is introduced.

The subsequent 2026-10-07 Pinterest-inspired revision is **Live on the Staging API**.
The user keeps all fifteen A1–E3 short-page samples and expands them to one
hundred choices. `shared/profile-templates.json` now supplies twenty distinct
allowlisted `layout.composition` values per category; the former five-header/
four-button combinations describe the released initial implementation, not
the new structural-variety criterion. Stable hundred IDs, appearance version 1,
seven legacy theme renderers, owner content/images and custom styles remain.
The API/public renderer and Flutter composition renderer read the same generated
catalog. Chooser thumbnails reuse the real native composition with deterministic
sample content, disabled tickers and shared decoded-image caching; the selected
preview uses the owner's draft. Apply/cancel and publication boundaries remain.

Eight built-in ImageGen raster decorations are bundled in
`apps/api/assets/profile-decorations` and
`apps/mobile/assets/images/profile_decorations`. The new read-only public
`/profile-decorations/:file` uses a fixed PNG filename allowlist, `image/png`,
`Cache-Control: public, max-age=86400` and nosniff. It introduces no remote fetch,
Pinterest call, arbitrary filename/storage access, script or CSP expansion.
Raster art supplies paper, leaf and photograph details; real text, links,
platform marks and layout geometry remain code/native elements. These assets
are distinct from the unchanged hundred brand marks and privately owned images.
No database migration, credentials, provider or dependencies are added; pages
stay short link pages. The new renderer/assets must precede the matching Mobile
delivery. Local checks pass: 1,555 API and 1,499 Flutter tests, analysis,
builds/schema checks, all hundred public pages at 320px and twenty native
compositions. Owner filled-button radius, image-backed surface panels and
custom-colored paper/glass surfaces retain public/native parity. The exact
Staging debug APK above belongs to local acceptance before integration. The
initial integrated source `9c7fa74` includes the newest Account UI (`main` `ebc9c47`) and
the previously Live four-step composer (`550f73a`), with blob/delta audits
confirming all three systems are preserved. CI `37623591224` passes 1,555 API
and 1,556 Flutter tests; Render `dep-db342ek9v7es73astung` became Live with fourteen
existing migrations and none pending. Compiled-module fixtures verify catalog,
assets, legacy behavior and route headers without database/provider requests.
The matching Android APK was built by opt-in Actions run `37627939566` from
exact `9c7fa74`, using Flutter 3.47.6 / Dart 3.13.5 after all checks passed.
The tracked example matches all nine local Staging configuration values. The
downloaded APK was re-signed with the existing local debug key and installed
in-place on emulator-5556; installed bytes match the signed artifact and
account/draft/preferences were verified unchanged immediately after installation.
Provisional native navigation QA is complete with account/draft/Flutter
preferences retained. It exposes shop-logo cropping in non-square frames.
The follow-up applies centered `contain` to uploaded logos in the hundred
composition previews and public pages only; cover/background-photo cropping,
initials and frame/color rules are preserved. Corrected source
`ae65b9d5eacddf6f9cf000bdb4efb44b4e82b3e0` passes exact-source CI
`37633935019` (104 API files / 1,556 tests, Flutter analyze / 1,559 tests and
Staging APK build) and is Live on `dep-db35c71srm7s73e5sf1g`. Compiled fixtures
confirm 100 centered contain-fit logos, cover cropping, stable IDs and eight
PNGs. The matching verified/re-signed APK is installed in place on emulator-5556
with stored account/draft/preferences unchanged immediately after installation.
The `9c7fa74` receipt above is historical. Public Staging browser/owned-image,
iOS and physical-device checks remain unverified.
Signing keys/private JSON stay local. The default CI path keeps
its existing checks and does not build APKs. The historical `fc087c4` receipt
applies to the prior release only; current evidence is in the plan linked above.

The 2026-10-06 platform-mark refinement uses byte-identical bundled PNGs for
YouTube, Shopee, Lazada, LINE, TikTok, Instagram, Facebook, Messenger, WhatsApp
and Google Maps in the mobile
manager/preview and public renderer. Known marks use transparent 40 x 40 slots
with explicit trusted source bounds for all ten assets. One uniform scale
fits the visible bounds' longest side to 40, then centers them; aspect ratio and
original colors remain intact, with no hover filter on the artwork. The image
element may extend beyond its slot to omit transparent source margins; no
visible colored or white content is clipped. Full-canvas app icons retain
contain fitting, and all seven original PNG bytes remain unchanged.
Existing domain recognition and explicit icon overrides select marks; unknown
HTTP(S) links use the website vector; mailto/tel use email/phone vectors, while
manual generic-link overrides remain. Flutter's shared `BioPlatformLogo` widget
loads local assets, and public `GET /profile-platforms/:file` serves only ten
allowlisted files from `apps/api/assets/profile-platforms`, independent of
private profile-image storage. It returns PNG/nosniff with a one-day public
cache; no vendor URL is fetched and `img-src 'self'` remains unchanged.
The background correction replaces only YouTube's white-canvas asset with the
original official transparent PNG and removes the added white frame fill.
Public YouTube images append `?v=2` to bypass cached artwork; the allowlist,
remaining six PNGs and original white artwork within marks remain unchanged.
The subsequent normalization changes only display geometry; asset URLs, cache
policy, authentication and storage boundaries remain unchanged.
Titles retain the accessible link names, with decorative images excluded from
semantics. API/assets deployment changes marks on already-published snapshots
without republishing; there is no database schema migration.
Provenance, verification and delivery status are recorded in the asset README
and `docs/superpowers/plans/2026-10-06-profile-platform-logos.md`.

The contact expansion extends the icon allowlist and safe destination schemes;
its API/assets must be deployed before the new Mobile build, because an older
API rejects the new values. Existing HTTP(S) destinations, icon values, profile
storage and appearance snapshots remain compatible. Strict domain/path rules
recognize Messenger/WhatsApp/Google Maps; Google domains require known map paths,
and lookalike domains remain website icons. Mobile title suggestions are local,
preserve custom titles and never fetch metadata or call AI. The mobile destination
field normalizes a raw single email address or a raw phone number (optional `+`,
7–15 digits) to an explicit contact scheme before local save and API publication.
The API accepts only the explicit schemes. Three added brand
assets are derived from official-source artwork and share the same visible-bound
geometry used by the original seven. Website/email/phone are code-native vector
icons, not PNG assets. This adds no provider call, SDK/dependency, environment
flag, database schema/migration, paid service or account-connection permission.

The 2026-10-07 global expansion supersedes the earlier ten-file catalogue with
100 brand assets: the original ten PNG bytes and 90 new destination marks.
`shared/profile-platforms.json` is the common source for IDs, names, aliases,
countries, strict domain rules, source provenance, SHA-256 values and visible
bounds. `scripts/generate-profile-platforms.mjs` generates TypeScript and Dart
catalogues; its `--check` mode validates the 100 unique IDs, generated output,
PNG hashes/byte parity across API/Mobile and audited bounds. Runtime code reads
the generated local catalogue; it does not fetch website metadata or vendor
logos. The API icon allowlist contains 100 brand IDs and the five existing
`auto|link|website|email|phone` values. The public asset route admits only the
100 corresponding PNG filenames, independent of private owner-image storage.

One mobile picker searches platform names, aliases and country associations
without exposing 100 choices in a long dropdown. Automatic destination matching
can suggest the platform name for an empty title; custom titles and manual icon
overrides remain intact. Matching uses exact/dot-suffix hostname boundaries,
with the existing Messenger and Maps path rules preserved. The curated services
are not a statistical popularity ranking and do not add social connections,
publishing, analytics, payments, messages or paid-provider integration.
Original source backgrounds, white artwork, colors and proportions remain
intact in the shared 40 x 40 normalized slots; no extra white badge is added.
Safe HTTP(S)/mail/tel validation, publication ownership, appearance settings,
all package rights and the 20-link limit remain unchanged. No migration,
dependency or environment flag is added. Ship API/assets before the new mobile
build because older APIs reject the new icon IDs. Verification/release status
is tracked in `docs/superpowers/plans/2026-10-07-global-profile-platform-logos.md`.

The mobile profile UI opens an internal link manager for new, unpublished and
published profiles. Shop identity and separate information/appearance/preview
actions sit above Add link and editable cards. Information, theme and review
remain separate views. The visible footer keeps Save draft separate from review
and its explicit Publish/Update action; a confirmed publish returns to the
manager. Draft previews read the local draft, while public URL actions use only
the confirmed server profile. That manager revision leaves the public layout
and appearance contract unchanged; the platform-mark refinement only replaces
its generic brand symbols.

Link order remains the local `customLinks` array order, including disabled
links; enabled state remains a set of stable link IDs. Drag ordering and the
existing up/down menu change that same array. The mobile draft retains its
20-link hard compatibility ceiling; the 2026-10-26 implementation allows new
additions only below the current plan's 2/7/20 stored-link limit without
trimming legacy content. Publish filters enabled links in order and enforces
the current plan limit, then merges the
server-normalized values by ID without dropping disabled links or optional
styles. Disabling/deleting a featured link clears its featured reference.
View navigation, editing and opening/collapsing advanced settings do not save
or publish. Existing owner checks, late-load protection and uncertain-publication
guards remain; a local save failure after confirmed publication cannot turn
that server result into an unknown outcome. Collapsed form fields retain input
and still validate; errors reopen the affected controls. The dock and 116 dp
content-overlap allowance remain. This UI change adds no server field, migration,
configuration, entitlement rule or provider call. The full Flutter suite,
analysis, Staging debug build and native Android emulator checks pass; evidence
and remaining limits are recorded in
`docs/superpowers/plans/2026-10-06-link-manager-ui.md`.

LinkInBioImage stores user/slot/key/size metadata with a cascading User relation.
The mobile picker decodes/resizes images to PNG; the API checks its PNG structure,
dimensions (maximum 1280 per side) and bytes (maximum 512 KiB). The API puts bytes
into the existing private R2/S3 bucket using bounded signed requests. Mock mode
keeps bytes only in memory and is not production storage. Only registered images
owned by the publisher can enter an appearance snapshot. Authenticated previews
use `/link-in-bio/image`; public `/p/:slug/images/:slot` proxies the current
published reference without exposing storage keys, signed URLs or owner IDs.
Unpublishing/renaming/account deletion invalidates those public image routes.

Logo selection first opens an owned drag/zoom crop dialog. The circular preview
and square PNG export use the same source rectangle; export is bounded to 512
pixels per side and uses the existing normalizer. The cloned image keeps encoding
alive after dismissal, while the captured dialog route must still be current
before returning bytes or displaying an error. Existing session guards reject
late upload results after an account change. See
`docs/superpowers/plans/2026-10-13-shop-logo-position-main.md`.

Image mutations are serialized per owner inside the current single API instance,
in addition to the account-deletion barrier. Metadata is capped at 20 legacy
and 20 managed images per owner, and upload routes share the existing upload
rate limit. Cleanup runs on
upload/publication, removing only managed images older than 24 hours that are
neither saved profile references, protected device-draft references nor the
newest image per slot. Legacy images remain to protect unknown offline drafts.
The transition retains at most 20 legacy plus 20 managed images. Inactive accounts are not
background-swept; account deletion removes all media and metadata. Cleanup errors
after confirmed publication do not turn that publication into a failure. Before
horizontal scaling, replace the process-local image lock with a durable owner
lock/transaction and add scheduled orphan reconciliation.
