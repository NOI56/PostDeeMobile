# PostDee Mobile

## Legal summaries match public posting (2026-12-23)

- The Terms and Privacy summaries in all seven languages no longer offer
  private, unlisted or Facebook draft posts (gone since 2026-12-15) and carry the
  date of version 1.5, 24 December 2026. A test keeps the old choices out
  (`test/legal_document_screen_test.dart`).

## Four smaller faults from the full code check (2026-12-23)

- Home and All posts: back in the app more than an hour after a scheduled
  post's time, the post kept saying "waiting". Coming back now reads the posts
  once whenever a waiting post's time has passed since the last read, however
  long ago, also when another page was on top; a read that failed is tried
  again. The repeating timer otherwise keeps its one-hour limit
  (`post_status_recheck.dart`).
- Clip editor: play pressed again after the end could start at the second
  piece. Android reports "buffering" while the player still stands at the end,
  which read as the first piece having ended. The editor now ignores the
  player until its seek is done. The exported clip was always right.
- Website bell: it opens the list and never asks for the browser's permission,
  because the website cannot deliver a push notification; a support message
  does not ask there either. The empty list says so and points to All posts,
  and the support chat no longer promises a notification there. Phones are
  unchanged.
- Wide website: a scheduled post's panel has "เลื่อนเวลา" (Reschedule), with
  the phone Calendar's rules, messages and pickers, which open as centred
  dialogs. Both use `lib/features/posts/post_reschedule.dart`, which also asks
  the server whether the post moved when the answer to the change got lost.
- Checked with widget and unit tests that failed before the fixes. The first
  two reach phones only with a new app build; not tried on a real phone.

## Fixes from the full code check, app and website part (2026-12-23)

- Owner: "แก้เลย" to the nine findings of the check. The server part is PR #783
  and must be deployed before a build or website that carries this part.
- Free AI captions: after the first welcome caption the screen showed 0 credits
  and a button to the plans while four were left. The welcome credits stay.
- A time per channel: taking channels off until one was left sent the post at
  once. It now goes at that channel's own time (`_keepLastChannelTime`).
- Website on an iPhone: the sign-in page put "Sign in with Apple" first, which
  always failed there. A browser on an iPhone is no longer taken for the iPhone
  app (`PostDeeLayout`), also for the store names on the plans page.
- Store link: a device with an older copy could publish it over a newer page.
  A copy remembers the page it was made from. Without edits of its own it
  follows the newer page; when both changed, the seller chooses which to keep
  before anything is published (`link_in_bio_page_versions.dart`).
- Website, a send whose answer got lost: the clip could go out twice. The page
  keeps every send it got no answer to with the form: its names, words, time,
  account set and the size of its clip. It asks the server about them when it
  opens and, unless Post only tries the same again, before anything leaves. It
  says that the post arrived, or which channels it was not sent to, before the
  next one goes out, and leaves only the rest on the page. A post the server
  holds as failed is told as failed and can be sent again. While the server
  cannot say, what may be the same post waits; any other one goes out under a
  name of its own (`web_composer_open_send.dart`,
  `web_composer_form_and_sets.dart`). A form brought back after a closed tab
  now has its posting time too; before, it came back as "post now".
- Disconnecting a channel says what happens: its scheduled posts are not sent,
  their credits come back, and connecting again does not bring them back.
- Reminder posts: Home lists every one that waits for the seller, the phone's
  Calendar opens them, a member with only reminder channels is no longer told
  that nothing is connected, and the clip's download says when the phone is
  full instead of stopping at 100%. On Pro and Business they count no post
  credit on the website and in clip sets either (`postCreditsCharged`). A clip
  too long for a reminder channel gets "trim to fit" and "split into parts",
  and the free plan is no longer told that reminders are free.
  Posts that read the same there, such as the parts of one split clip, stand
  together in the order they were made, so part 1 is posted first.
- Checked with widget and unit tests, and the website in Chrome against the API
  running on the same computer with made-up accounts: lost answers, the same
  clip with corrected words, another clip with the same words, a half-sent
  scheduled post, one store page changed on two devices, and the sign-in page
  as an iPhone's browser asks for it. Then the app on a separate simulated
  Android phone against the same API: a free member's credits after the first
  AI caption (5, then 4), the last channel's own time up to the scheduled post,
  a disconnect that ends a scheduled post and gives its credit back, a store
  page changed on another device, and a 2:05 clip split for a Facebook group,
  both parts waiting on Home behind 30 newer posts and opened from Calendar.
  With 3.5 MB free the clip's download said that the phone is full. Not yet
  seen on a real phone or a real iPhone.

## The website's logo is the app's P (2026-12-23)

- Owner: "แก้มุมซ้ายบนให้หน่อยทำไมไม่เป็นโลโก้เรา". The word-mark files
  (`postdee_logo.png`, `postdee_logo_dark.png`) still had the old green tile
  with a paper plane, while the app icon, splash and phone sign-in use the P.
- Both files now have the P from `postdee_mark.png` (made solid, in the
  lettering's green) beside the same lettering; on dark, "Dee" is the app's
  vivid green as on the phone sign-in. Half the old size in pixels, so they
  load faster. Shown on the front page (top and footer), the wide sign-in page
  and the website's sidebar. The phone app does not use these files.

## The website says an Android phone is needed for now (2026-12-23)

- Someone with only an iPhone could sign up on the website and then not post:
  the phone check and the plans are in the mobile app, which is on Android
  only. The front page did not say so. Owner: "โอเคตามนั้น" to the wording.
- One line under the start buttons in all seven languages (`hero.android` in
  `web/site/copy.js`). Take it out, with the "เร็วๆ นี้" boxes, when the app for
  iPhone is on the App Store.

## The website's front page can be light or dark (2026-12-22)

- Owner: "ทำให้มีมืดสว่างหน่อย". The app already had both; only the front page
  was always white.
- A moon / sun button in the top bar, beside the language menu. The choice is
  the app's own setting (`flutter.postdee_theme_mode` in the browser), so the
  front page, the sign-in page and the app always agree. A first visit is
  light even on a dark device, because that is how the app opens.
- Dark is the app's soft near-black with plain greys. The colours are tokens
  at the top of `web/site/site.css`: a light list on `#site` and a dark list on
  `html[data-theme="dark"] #site`. Light looks the same as before.
- The head script sets `data-theme` before anything is drawn, and the app's
  loading page is dark for someone who chose dark, so neither flashes white.
- Top bar: the start button wraps to two lines only where it does not fit
  (Filipino on phones), and the section menu hides a little earlier in Spanish
  (1320 px), Portuguese and Filipino (1240 px). Those three scrolled sideways
  on some window widths before.
- Checked in Chromium: seven languages at 49 widths from 320 to 1920 px, text
  contrast in both modes with axe-core and a script, the button by mouse and
  keyboard, and going on into the app. Not seen on a real phone or in Safari.
- Then on phones (owner: "ได้" to fixing it first): the green band, the channel
  row and the footer have their space above and below again (the side padding's
  short form had removed it). The calendar picture shows each clip above its
  time up to 980 px and the stats picture has two numbers per row on phones;
  both had text outside its box. All older than the dark mode.
- Not changed: the Terms and Privacy pages and `/tokushoho` still follow the
  device's own setting.

## Failures say what happened and what to do (2026-12-22)

- Owner: asked whether any failure stays silent or reads as developer talk,
  then "เริ่มแก้เลย" to the list found by reading the code.
- Connect channels: coming back from TikTok or Facebook without finishing says
  so, and a link that failed keeps the other channels on screen
  (`connections_unfinished_connect.dart`). The "account moved" push opens this
  screen.
- Create post: a send names a lost connection, a full phone or a missing cover;
  a split set names each part's reason; error boxes scroll into view
  (`uploader_failure_messages.dart`). A video render that fails is checked for
  a full phone before another try (`isStorageFullAt`).
- Website: when the automatic half of a mixed send is accepted and the reminder
  half is not, the page says so, unticks what was sent, and the same button
  sends only the rest.
- Post details: "Post now" shows the platform's daily limit, and reads the post
  again when the answer was lost. "Post again", post links, copy buttons and
  deleting drafts report their failures.
- Friendlier wording in all seven languages (`postdee_copy_clear_failures.dart`).
- Checked with widget and unit tests only; not yet seen on a phone.

## The website shows where to get the mobile app (2026-12-22)

- Owner: the website had no download button; Android should go to the
  download page and iPhone should say "เร็วๆ นี้".
- Cause: the front page's Google Play links had waited hidden for the store
  page to open (launch audit 2026-12-08, B24). The page is public now.
- Looked at first: Duolingo (two plain two-line buttons), Canva and Grab (a
  QR code for computers), Metricool and Buffer (page end and footer).
- Front page (`web/index.html`, `web/site/`): a "ดาวน์โหลดบน Android /
  Google Play" button beside an unclickable "แอปสำหรับ iPhone / เร็วๆ นี้" under
  the start buttons, in the computer-and-phone section with a QR code for the
  same address (hidden on phones), and under the plans; the footer has the
  Google Play link. `PLAY_STORE_URL` in `site.js` is gone: the links have
  their address in the page. Seven languages.
- Sign-in page on the website: visitors on Android phones get the "ดาวน์โหลด
  แอปจาก Google Play" button in every build (`postDeePlayListingIsPublic` is
  true), and on an iPhone the note ends with "แอปสำหรับ iPhone จะมาเร็วๆ นี้".
- Also fixed: on phones the closed language menu was as wide as "Português
  (Brasil)", so the front page scrolled sideways (97 px in Filipino). It
  shows only its globe there.
- The QR code was decoded back to the store address by a separate script; it
  has not been scanned with a real phone.

## Dark mode is soft near-black, not green (2026-12-22)

- Owner: the green dark mode looked odd. Shown the old look, a soft near-black
  and a pure black side by side, the owner picked the soft near-black.
- Cause: every dark surface, border and grey text was tinted green, and so were
  the surface colours Material derives from the green seed (dialogs, menus,
  switches, pickers), so the brand green did not stand out.
- Now (`app_theme.dart`): a flat `#0A0A0A` page, `#121212` bottom nav,
  `#181818` cards and plain greys. Green stays on buttons, links, selected
  choices and success tints. New tokens `AppTheme.sheetScrim` and
  `AppTheme.videoStage` replace the green-black literals behind floating cards,
  the two create-post guides and the cover editor. Light mode is unchanged.
- `test/app_theme_test.dart` fails when a dark neutral carries a tint, and
  checks that text reads at 4.5:1 or better on every dark surface.
- Looked at as offline renders of the real screens (the four tabs, onboarding,
  create post, captions, clip split, post preview, pickers, dialogs, the
  delete-account card). Not yet seen on a phone.

## Notices are clip cards (2026-12-22)

- Owner 2026-12-22: the app's pop-up notices looked plain and a little odd.
  Five styles were shown as samples and the owner picked number 3, the clip
  card, for every notice.
- One card for all of them (`lib/features/shared/postdee_notice_card.dart`):
  plain surface, soft shadow, no tint and no border, starting with a picture
  of what the message is about, with a green check or a red cross on its
  corner. `AppTheme.toastInfo/Success/Error/Warning*` are gone; the card uses
  `noticeCard`, `noticeShadow` and `noticePartialFill`.
- Bottom messages (`postDeeToast`) take `icon:` or `picture:`. All of the
  app's calls give one: the post's clip for caption, time and cancel messages,
  the channel's logo on Connect channels and Create post, the member's picture
  after a profile edit, and a link, letter, calendar or bell elsewhere. The
  card rises into place, stays at most 560 dp wide on the website, and a long
  button label moves under the message.
- The post result at the top reads the post when the push arrives and shows
  the clip, "ส่งครบ 4 ช่องทางแล้ว" or "ส่งได้ 3 จาก 4 ช่องทาง", the caption and
  each channel's logo with its mark. It waits at most 0.9 seconds for the
  post, then shows the push's own text and fills the rest in. The push's text
  also stays when the member has something to do: finish a draft in TikTok, or
  check a channel whose result could not be confirmed (that channel is shown
  without a mark, never as failed).
- The clip editor's own small notice uses the same card and mark.
- Four new texts in all seven languages (`postdee_copy_notice_card.dart`).
- Tests: `test/postdee_toast_test.dart` (every call must give a picture or an
  icon), `test/postdee_toast_app_font_test.dart`,
  `test/post_result_banner_test.dart` (with the post, late, unread, replaced,
  every language at 320 dp with 1.0x, 1.3x and 2.0x text, and the words).
- Device check on the Pixel_8 or the POCO: not yet.

## Website pages adopt competitors' strengths, batch 2 (2026-12-22)

- Owner request 2026-12-22 ("ทำชุดถัดไปที่ยังไม่ได้ทำต่อเลย"): the next
  items of the same study, website only and UI only. No API change.
- Post details: a post opened from Home, Calendar or a notification shows in
  a right-hand panel over the dimmed page (`web_post_panel_route.dart`),
  like All posts' own panel, instead of a 760 px phone page. A click
  outside, Escape, the close button or browser Back closes it. After "post
  now" or "cancel" it stays open and shows the new status. Narrow windows
  and the phone app keep the pushed page.
- Create post: the website page header with "ปฏิทิน / สร้างโพสต์"; the
  account's saved channel sets as chips above the channels (choose only;
  saving, renaming and deleting stay in the mobile app, and a set never
  carries post settings); "ให้ AI เขียนจากคลิป", because the web AI does read
  the clip; and the caption and channels come back after an accidental tab
  close (`web_composer_form_memory.dart`: this browser, per account, never
  the clip or TikTok's choices, removed after sending or leaving on
  purpose).
- Home: "เชื่อมต่อ" or "เชื่อมต่อใหม่" on a channel, and the needs-attention
  strip when it names one channel, opens Channels and starts that channel's
  connection as its own button there would (`openWebChannelsToConnect`,
  `connections_initial_connect.dart`).
- All posts and Home's table: a failed row says why in one line under the
  caption. Post details and the tables read the same list
  (`post_channel_failure_copy.dart`); a generic failure adds no line.
- Calendar: in the week view, an empty day from today on has a dashed
  "+ เพิ่มโพสต์" slot.
- Sign-in: one line says the website posts and schedules, while phone
  verification, trimming and plans are in the mobile app. The website's
  first intro slide names five channels (its picture still shows four
  logos). The sidebar has a language row above the account. The plans page
  says prices show in the member's own currency in the store.
- New text in all seven languages (`postdee_copy_web_*_batch2.dart`;
  Vietnamese, Filipino, Japanese, Spanish and Portuguese by AI, not reviewed
  by native speakers).
- Tests: `test/web_post_panel_test.dart`, `web_composer_batch2_test.dart`,
  `web_home_connect_test.dart`, `web_calendar_posts_batch2_test.dart`,
  `web_sign_in_account_batch2_test.dart`. No real account was connected.
- Left for later: a web address per page, dragging a post to another day,
  previews per platform, a renewal date, a warning before a channel
  expires, and a QR code for the Store link.

## Playing across a cut in the clip editor no longer hitches (2026-12-22)

- Owner report 2026-12-22 (phone screenshot of the clip editor with a split
  clip): playing in the editor hitched a little at the cut, while the finished
  clip played smoothly.
- Cause: at every seam the editor sought the player to the next piece's start,
  and noticed the seam only at the player's next position report (ten a
  second), so up to a tenth of a second late. Where the next piece carries
  straight on (a split), the picture stepped back and waited for the seek.
- Now (`clip_edit_playback.dart`): a seam a split left plays straight through,
  with no seek. Before any other seam (a part cut out between two pieces, or
  an added clip) the next piece's player waits at its start, paused, with its
  picture drawn: the other clip's own player, or a second player of the same
  clip, which takes over and leaves the first as its spare. Playing moves on
  the frame the seam is due, from the play line's per-frame estimate
  (`ClipEditPlayheadGlide.ahead`), not at the next report; the estimate is
  used only once two reports show the player moving and it is not buffering,
  so a player still starting is not cut short. A waiting player that is not
  ready in time, or a spare the phone draws in software while the clip's own
  player uses the video chip (or whose decoder it does not report, checked
  once its picture is drawn), falls back to the seek. There is one spare at
  most, only while the edit plays; it goes when playing stops.
- Also fixed: the editor's player load handed `whenComplete` the load itself to
  wait for, so a Play pressed before a clip's player had opened never started.
  Now it starts once the clip has opened, and only the latest Play counts.
  When the next clip still opens at a seam, the clip before it stops there
  instead of playing on past its end, and the next one starts once. A trim by
  the screen reader's handle actions stops playing, like every other edit.
- No new text. Tests: `test/clip_edit_playback_test.dart`,
  `test/clip_edit_spare_players_test.dart`, the "where the
  player is now" cases in `test/clip_edit_playhead_test.dart`, and the
  "playing across a seam" cases in `test/clip_editor_screen_test.dart` (split,
  cut-out part, added clip, players still opening or starting, a pause while
  a spare opens or waits, a spare drawn in software or with an unreported
  decoder, a piece with its own crop, a screen reader trim).
- Device check on the Pixel_8 or the POCO: not yet.

## Website pages adopt competitors' strengths (2026-12-22)

- Owner request 2026-12-22: a page-by-page study of competitors' websites
  (`reports/เทียบหน้าเว็บ PostDee กับคู่แข่ง.md`, local), then "adapt their
  strengths, UI/UX only". A before/after mockup of each page was drawn on a
  design canvas and the owner said to go ahead with it.
- Laptop windows (1280-1366 px) keep two panes where they used to stack:
  Home's side column, Calendar's day panel, All posts' details panel and
  the Store link preview. A 1024 px window still stacks.
- Every destination page has the notifications bell at the right end of
  its header (`web_page_header.dart`), not only Home.
- Home: a "ต้องจัดการ" strip lists channels to connect again and posts that
  failed in the last 7 days, each with one outlined button
  (`web_home_attention_strip.dart`); the failed tile keeps only its number.
  A new account's first-post card shows two numbered steps, connect first
  and then create, with the free plan's phone line under the second. The
  post stats card from the phone sits in the side column for plans that
  have it. Thumbnails are 34x60.
- All posts: status tabs and "ล้างตัวกรอง (N)" (`web_posts_filters.dart`);
  a row sent to several channels opens in place with one line per channel.
- Calendar: hover "+" on a day from today on, channel logos on chips,
  clearer waiting/sending/sent/failed tones, remembered month or week
  view, and the time zone line.
- Create post: drag a video from the computer onto the page, the button
  says how many channels ("ตั้งเวลาโพสต์ 3 ช่องทาง"), every missing step is
  listed under it, and the schedule shows the time zone.
- Channels: connect buttons are outlined (the Instagram/Facebook group
  card's "เพิ่ม" too, website only); a channel to connect again comes first
  with an amber edge; "เชื่อมไม่ติด?" opens three tips.
- Store link: outlined "+ เพิ่มลิงก์" and a tip while there are no links.
- Account: a time zone row, and the delete section says deleting does not
  cancel a plan bought in Google Play or the App Store.
- New text in all seven languages (`postdee_copy_web_*_polish.dart`,
  `postdee_copy_web_time_zone.dart`; Vietnamese, Filipino, Japanese,
  Spanish and Portuguese by AI, not reviewed by native speakers).
- Tests: `test/web_home_polish_test.dart`, `web_posts_polish_test.dart`,
  `web_calendar_polish_test.dart`, `web_composer_polish_test.dart`,
  `web_channels_polish_test.dart`, `web_store_link_polish_test.dart`,
  `web_account_polish_test.dart`, `web_page_header_bell_test.dart`,
  `postdee_time_zone_note_test.dart`, and the group card's Add in
  `reminder_connect_test.dart`. Drag and drop was not tried in Safari or
  Firefox.

## Shorter first post: credits on review, phone at the moment it matters (2026-12-21)

- Codex reviewed the first-post experience (brief of 2026-12-18). The owner
  chose three of its seven ideas ("เริ่มทำเลย"): items 7, 4 and 1 below.
  Connecting a channel from the channels step, dropping the intro slides,
  a step line on Home's first-post card and moving the notification ask
  were not taken (the last because Android drops the background-send
  progress notice without the permission, and the owner chose the Home
  entry ask on 2026-12-10).
- Credits on review (item 7): a single post's review shows how many post
  credits the send uses out of what the seller can spend now, "ครั้งนี้ใช้ 2
  จาก 5 เครดิตโพสต์", or "เครดิตโพสต์ไม่พอ ครั้งนี้ใช้ 2 มี 1" in amber. It
  counts like the send: one per channel still to send, reminder channels
  free on Pro and Business. A send now shows it in place of the summary
  that repeated the confirm button; a schedule keeps "ตั้งเวลา 3 ช่องทาง" and
  adds the credits on a line below. Business, a phone still to verify, an
  unknown count and a retry whose upload is saved keep the old summary
  (`uploader_review_credits.dart`). A clip set already had its own line.
- Phone at the moment it matters (item 4): a free member whose phone is not
  verified gets a card "รับเครดิตฟรี" with the server's offer ("ยืนยันเบอร์โทร
  เพื่อรับ 5 เครดิตโพสต์และ 5 เครดิตแคปชั่น AI ฟรี ใช้ได้ 30 วัน"), "สิ่งที่เตรียมไว้
  ยังอยู่ครบ", and "ยืนยันเบอร์" / "ไว้ทีหลัง" when they confirm a send (before
  the send screen, or once it closes if only the send's own check found it)
  and when they tap the AI button, which now reads "ยืนยันเบอร์เพื่อใช้ AI ฟรี"
  instead of offering plans. Verifying opens the same phone screen and reads
  both credit counts again; the post stays as it was and the seller sends or
  asks AI again themself. Before, the send stopped with a red line and no way
  to verify there (`uploader_phone_verify.dart`). The first step's box now
  reads "ก่อนส่งโพสต์" / "แพ็กเกจ Basic ต้องยืนยันก่อนส่ง เตรียมโพสต์ไว้ก่อนได้".
  A clip set's send keeps its old message.
- Caption settings guide (item 1): the first-visit guide on the caption step
  has "เข้าใจแล้ว" like the long-clip guide; it closes the guide for that
  account without opening the settings, so a seller who types their own
  caption is not made to open them first (`caption_settings_guide_layer.dart`).
- New text in all seven languages (`postdee_copy_first_post.dart`; Spanish,
  Portuguese, Japanese, Vietnamese and Filipino by AI, not reviewed by native
  speakers).
- Tests: `test/first_post_send_checks_test.dart`,
  `test/caption_settings_guide_test.dart`,
  `test/uploader_separate_schedule_test.dart`. Not checked on a device.

## "Start here" for a seller with nothing connected (2026-12-21)

- Owner request 2026-12-21: a new seller may not know that the tinted
  "ยังไม่ได้เชื่อมต่อช่องทาง" strip on the channels step is where to start.
  Of three drawn options the owner picked C ("แบบ C"): the strip becomes a
  plain card with a green outline and a "เชื่อมต่อ" button, and a dark green
  bubble under it says "เริ่มตรงนี้ก่อน" and what the button leads to
  (choose an app such as TikTok or YouTube, sign in, allow, done once).
- The card (`uploader_channel_status_card.dart`, moved out of
  `uploader_screen.dart`) looks like this only while nothing is connected and
  nothing must be connected again; loading, a failed check, a connected count
  and "เชื่อมช่องทางอีกครั้ง" keep the old strip. The whole card and its button
  both open Connect channels. On a narrow screen or with large text the button
  moves under the text.
- The bubble (`uploader_connect_first_guide.dart`) shows once per account on
  the device: "เข้าใจแล้ว" or opening Connect channels from the card ends it
  (`connect_first_guide_store.dart`, cleared on account deletion). It never
  dims the screen, waits for the saved answer instead of flashing, and skips
  the clip-set editor, a chosen account set with nothing connected (that
  member already knows how) and a signed-out screen.
- Copy in seven languages (`postdee_copy_connect_first_guide.dart`); each
  sentence names the button by its own label. Tests:
  `uploader_connect_first_guide_test.dart`, `connect_first_guide_store_test.dart`;
  other tests treat the bubble as seen through `flutter_test_config.dart`.
- Checked in widget renders (Thai light and dark at 393 dp, 360 dp at 1.3x,
  320 dp at 2x, English, Japanese layout). Not yet seen on a phone.

## Instagram "ส่วนตัว" changes the page in the same sheet (2026-12-21)

- Owner request 2026-12-21: tapping "ส่วนตัว" on the Instagram account type
  sheet slid a second sheet ("เช็กบัญชี Instagram") up over it. Facebook's
  personal profile changes the page inside the same sheet, so Instagram now
  does the same: the five switching steps show in the account type sheet,
  "ย้อนกลับ" returns to the picker (or to the reminder page when it came
  from there), and "เปลี่ยนเสร็จแล้ว เชื่อมต่อ Instagram" goes on as a
  professional account as before. The reminder page's "เปลี่ยนเป็นบัญชี
  มืออาชีพแทน" works the same way. "ดูประเภทบัญชีของฉันได้จากที่ไหน" and the
  hint after an Instagram attempt still open the separate check.
- The steps moved to `lib/features/platforms/instagram_pro_account_steps.dart`
  (`InstagramProAccountSteps`), used by both the type sheet and
  `instagram_pro_account_guide.dart`.
- Owner request the same day: a kind that cannot post automatically now says
  what the seller can do. With reminder channels off (`REMINDER_CHANNELS=off`,
  both servers today) Facebook's personal profile and group read "โพสต์
  อัตโนมัติไม่ได้ ใช้เพจแทนได้", and "ดูว่าแต่ละแบบทำอะไรได้" adds "ถ้าอยากให้
  PostDee โพสต์ให้ สร้างเพจได้ฟรี แล้วเชื่อมเพจแทน". With reminders on, those
  rows and Instagram's personal row read "โพสต์อัตโนมัติไม่ได้ แต่ PostDee
  เตือนให้โพสต์ได้", and the details add "ถึงเวลาโพสต์ PostDee จะแจ้งเตือน
  แล้วส่งคลิปกับแคปชั่นไปที่แอป Facebook (Instagram) ให้คุณกดโพสต์เอง". Seven
  languages (`postdee_copy_connect_account_type.dart`); the old lines left
  the catalogs.
- Tests: `test/connect_account_type_sheet_test.dart`,
  `test/reminder_connect_test.dart`, `test/connections_facebook_page_hint_test.dart`.
  Not checked on a device; customers get it with the next Play build.

## Review fixes: preview wait and phone number (2026-12-21)

- The owner asked for a check of Codex's PRs #741 to #746. Three small gaps
  were fixed; nothing else changed.
- Preview: while a smooth copy of a clip that plays but stutters is made, the
  wait says "คลิปนี้อาจกระตุกบนมือถือเครื่องนี้ กำลังเตรียมตัวอย่างที่เล่นลื่นกว่า"
  instead of saying the phone cannot play it, and "ดูคลิปเดิมเลย" opens the
  original at once (`post_video_preview_screen.dart`). A copy made because the
  original fails keeps its old wording and has no such button.
- Phone number: typing or pasting past the country's length shows
  "เบอร์นี้ยาวเกินไป ตรวจเบอร์และประเทศอีกครั้ง" instead of doing nothing,
  and deleting always works, the `+` of a full number included
  (`phone_verification_screen.dart`).
- SMS wait: the 65-second wait for a first answer from the SMS provider
  pauses while PostDee is off screen (a browser check for robots) and starts
  again on return, so the seller is not told to retry and charged a second
  SMS meanwhile (`_SendDeadline`, `phone_verification_service.dart`).
- New text in all seven languages (Spanish, Portuguese, Japanese, Vietnamese
  and Filipino by AI, not reviewed by native speakers).
- The owner checked build 2033 on the OPPO A15 on 2026-12-21: previews play
  without a stutter, so the SurfaceTexture change below works on that phone.
- Tests: `test/post_video_preview_unplayable_clip_test.dart`,
  `test/phone_verification_screen_test.dart`,
  `test/phone_verification_english_test.dart`,
  `test/phone_verification_service_test.dart`. Not checked on a device.

## Smooth preview on the OPPO A15 (2026-12-19)

- The owner's OPPO A15 opened its clips with build 2031 but played them with
  a stutter: its video chip refused every clip and Android's software decoder
  stood in. `VideoSurfaces` (PostDee's copy of `video_player_android`) now
  draws video on a SurfaceTexture on MediaTek phones with Android 10, where
  the chip is expected to work again. Not proven on an A15 yet.
- If software still has to play a large H.264 or HEVC clip of up to 60 s, the
  preview shows its small copy instead of a stutter
  (`preview_video_decoder.dart`). If this copy fails, the preview reopens
  the playable original without making another copy. Other screens play
  the clip as it is.
- Tests: `test/post_video_preview_unplayable_clip_test.dart`,
  `test/video_player_spare_decoder_test.dart`, `VideoSurfacesTest.kt`.

## The cover picker looks the same for every channel (2026-12-19)

- Owner request 2026-12-19: "เลือกหน้าปก" showed its "พรีวิว" button and the
  dimmed bands at the top and bottom only when TikTok or Instagram was among
  the post's channels (since 2026-12-11), so without them the preview looked
  like it had gone missing. Both now show whatever the channels are.
- The notice under the timeline still names only the chosen channels, because
  it says which of them really use the cover.
- File: `lib/features/uploader/cover_editor_screen.dart`. Test:
  `test/cover_editor_profile_preview_test.dart` (every channel on its own).
  No new text and no API change. Not checked on a device.

## Clips that would not open in the preview on older phones (2026-12-18)

Branch `claude/preview-video-chip`. The owner sent a screenshot from an
older Samsung: "ดูคลิป" and the review's "พรีวิว" showed "ยังเปิดคลิปไม่ได้",
while the POCO played the same flow. The preview swallowed the player's
error, so nothing said why; the phone was not available to read its logs.

- **Likely cause.** Since 2026-12-12 the composer cuts, renders and shrinks
  files on the phone's video engine while the seller writes the caption,
  and kept doing so when a preview opened. A budget phone may not open one
  more decoder while that render holds the engine. A clip beyond the
  phone's decoder (4K or 10-bit HDR from another phone) is the other
  suspect; the new report tells the two apart.
- **What changed.** Opening either composer preview stops the work made
  ahead, as leaving the app does, and the clip opens once it has stopped
  (8 s at most); closing the preview lets the work start again
  (`uploader_early_render.dart`, `uploader_video_preview.dart`). A local
  clip that does not open is tried once more by itself, in the texture view
  if the HDR platform view failed, before "ยังเปิดคลิปไม่ได้" shows.
- **Readable failure.** "ลองอีกครั้ง" was dark on the black preview (the
  app's outlined button colours won); it is white with a white outline, and
  the failure text keeps clear of the post mock-up's side icons.
- **Error report.** A clip that still cannot open, or stops while playing,
  is sent once per preview to Crashlytics as a non-fatal
  `preview_open_failed` with fixed technical labels only (attempts, timeout,
  view, HDR, whether other video work had to stop, and the player's failing
  part, `format_supported`, codec, size, frame rate and bit depth). The
  phone's model and Android version come with every crash report. No path,
  file name, caption or free text is sent. Online previews of sent posts are
  unchanged and not reported.
- **Checks.** New tests in `test/post_video_preview_screen_test.dart` (the
  second try, a timed-out first try, a pressed retry, the white button, the
  side icons on a 360 dp phone, waiting for other video work and its 8 s
  limit, the HDR view fallback, the report and when none is sent),
  `test/post_video_preview_problem_test.dart`,
  `test/postdee_handled_problems_test.dart`,
  `test/postdee_firebase_monitoring_test.dart` and three in
  `test/uploader_early_render_test.dart` (a cut and a smaller encode stop
  while the preview is open, the clip waits for them, and both start again
  after). The two composer tests failed on the code before this change.
- **Not done.** Not checked on the Samsung or any real phone; whether the
  report shows a busy engine or a clip beyond the phone is unknown until a
  report arrives. A light preview copy for clips beyond the phone was not
  made.

## Channels set up when chosen (2026-12-17)

- Owner request 2026-12-17: TikTok's settings popping up on "ถัดไป: เลือกคลิป"
  confused sellers ("ทำไมอยู่ดีๆ TikTok เด้งขึ้นมา"), so choosing a channel now
  sets it up at once, the same way on every plan, and a toast that leaves by
  itself after 3 seconds says so ("ตั้งค่า TikTok ให้แล้ว", with "แก้ไข" opening
  the channel's settings; "ตั้งค่าช่องทางที่เลือกให้แล้ว แก้ได้ที่ “ตั้งค่าช่องทาง”"
  when several are chosen at once).
- What the app answers for the seller (`uploader_channel_ready.dart`):
  remembered answers apply first; YouTube's made-for-kids and realistic-AI
  questions become "no"; TikTok reads the account's details, keeps comments,
  Duet and Stitch off, nothing commercial or AI-made, and records TikTok's
  music declaration, which review now shows as "เมื่อโพสต์
  ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok" before sending. Facebook publishes
  on the Page as before; Instagram and Threads have nothing to answer.
- TikTok does not let an app choose the audience for the seller, so where
  the account lets the seller pick it (the free plan's connection, which is
  not `directPostPublicOnly`) "ใครดูวิดีโอนี้ได้" appears below the channels
  (`tiktok_audience_choice.dart`). Other channels stay tappable. Next scrolls
  to the unanswered choice. Closing it without an answer leaves Next to open
  TikTok's full settings. Accounts restricted to public posts skip the question.
- Also runs after "select all", a channel set, another account set, and
  silently (no question, no toast) after the connections load and after a
  draft is restored, so a restored draft or "post again" is ready too where
  nothing needs asking. That silent set-up does not count as an edit of an
  opened draft, so leaving it asks nothing and nothing is autosaved.
- It never runs on a clip set (each part keeps its own settings), never on a
  post that was already uploaded and sent (checking its earlier result must
  find every part with the settings it was sent with), and never changes
  settings while a channel's settings sheet is open (a sheet opened during
  the remembered-settings read would otherwise go stale).
- Copy in seven languages (`postdee_copy_channel_ready.dart`). Tests:
  `uploader_channels_first_test.dart` is the spec; other tests turn the toast
  off through `debugChannelReadyToasts` in `flutter_test_config.dart`.
- Checked on the Pixel_8 emulator with Staging profile build 12346
  (`e1ddc903`, sha256 `357cb626…`) on a Pro account: TikTok and YouTube each
  showed their toast, which left by itself; "แก้ไข" opened YouTube's settings
  with both answers "ไม่ใช่"; a Facebook profile reminder channel showed no
  toast; Next went straight to the clip step; review showed TikTok's
  interactions off and the music declaration, and YouTube's two "no"
  answers. Nothing was sent. The free plan's audience question and a
  Facebook Page were not seen on a device (that account has neither).

## Sign-in emails and SMS codes follow the app language (2026-12-17)

- Owner request 2026-12-17 (step 1 of "look more professional by email").
  Firebase writes the password reset email, the email verification email and
  the phone sign-in SMS code. The app never told it the member's language, so
  every member got the project's template language, English.
- Start-up now calls `followAppLanguageInFirebaseAuth`
  (`features/auth/firebase_auth_language.dart`) once Firebase is ready. It
  sends the interface language to Firebase at once and on every change:
  `th`, `en`, `vi`, `fil` (for `tl`), `ja`, `es-419` and `pt-BR`. A refused
  update is silent: the message still goes out in the template language.
- The sender name, the "From" address and the public-facing name that
  Firebase puts in each email and SMS are console settings, not app code;
  see `FIREBASE_SETUP.md`, "Email and SMS templates".
- Tests: `test/firebase_auth_language_test.dart`. Not checked on a device
  or with a real email or SMS.

## Reminder channels for Instagram personal and Facebook profiles or groups (2026-12-16)

- Owner request 2026-12-16 ("ทำระบบ IG กับเฟซ"), plan
  `docs/superpowers/plans/2026-12-16-reminder-channels.md`. No provider can
  post to an Instagram personal account, a Facebook personal profile or a
  Facebook group, so the member adds one as a reminder channel
  ("ช่องทางแจ้งเตือน") and posts it by hand when PostDee reminds them. Shown
  only while the connection list says `reminderChannelsEnabled`, which follows
  the server switch `REMINDER_CHANNELS` (on in Production since 2026-12-21),
  so installed builds saw nothing new until the owner turned it on.
- Connect: on the account type sheet, Instagram "ส่วนตัว" and Facebook
  "โปรไฟล์ส่วนตัว" / "กลุ่ม" open a page that says PostDee cannot post there
  automatically, offers "ใช้การแจ้งเตือนให้โพสต์" and keeps the automatic way
  out (switch to a professional account, or connect a Page)
  (`connect_account_type_reminder.dart`). On the free plan the sheet opens for
  Instagram and Facebook too. Every plan lists professional before personal
  on Instagram, and Page, profile, then group on Facebook. Free accounts can
  use reminders, and locked automatic rows link to the plans. The name sheet
  (`reminders/reminder_channel_name_sheet.dart`, 1 to 60 characters, "ชื่อนี้
  แสดงเฉพาะใน PostDee ไม่ต้องเข้าสู่ระบบ") saves it; a slot that already holds
  an automatic account, or a locked set, gets its own message.
- Connections (phone and website): a reminder channel shows its name, kind
  ("Instagram ส่วนตัว", "โปรไฟล์ Facebook", "กลุ่ม Facebook") and a "แจ้งเตือน" ("Reminder")
  badge, with rename and remove; removing it warns that waiting posts will not
  be reminded and get their credit back. If notifications are off, the row
  says to turn them on (`connections_reminder_channels.dart`).
- Create post: reminder rows have no settings ("แจ้งเตือนให้โพสต์เอง"). A
  choice of reminder channels only is one post; a mix with automatic channels
  is sent as one post per channel in one send group at the shared time, one
  upload (`uploader_reminder_channels.dart`); the website sends the automatic
  channels and the reminder channels as two posts
  (`web_composer_reminder_split.dart`). The free plan cannot schedule, so its
  reminder posts remind at once.
- At the post time a `post_reminder` push arrives (routing moved from
  `postdee_shell.dart` to `shell/shell_push_wiring.dart`); the push, its entry
  in Notifications, the post detail card (`reminder_post_card.dart`) or the
  Home card ("มี N โพสต์รอคุณโพสต์เอง", `reminder_home_card.dart`, the
  backstop when notifications are off) opens the finish screen
  (`reminder_finish_screen.dart`). Per channel: the caption with copy,
  "คัดลอกแคปชั่นแล้วเปิด Instagram/Facebook", which downloads the clip
  (`reminder_clip_downloader.dart`, kept-work folder `reminder_clips`, kept
  after an answer so the app can finish uploading, stale after 8 days), copies the caption and hands the clip
  to the app (`reminder_share_channel.dart` + `ReminderShare.kt`; fallbacks:
  save to the gallery under Movies/PostDee and open the app, then the phone's
  share menu), then "โพสต์ใน ... แล้วหรือยัง?" with "โพสต์แล้ว" and "ยังไม่ได้
  โพสต์" (confirmed, since the credit does not come back). The website and
  iPhone show the caption and "open PostDee on an Android phone".
- Statuses (`reminder_status.dart`, `post_status.dart`): waiting for the time
  ("รอเวลาเตือน"), waiting for you ("รอคุณโพสต์"), "คุณโพสต์แล้ว", "ไม่ได้
  โพสต์", "หมดเวลาโพสต์" (no answer in 7 days), "ส่งการแจ้งเตือนไม่ได้"
  (credit returned) and "โพสต์แล้วบางช่องทาง". Nothing reads as published before
  the member's answer. Server errors have their own messages
  (`api_error_message.dart`).
- Copy in seven languages (`postdee_copy_reminders.dart` plus its Japanese,
  Spanish and Portuguese maps); customer text names only Instagram and
  Facebook. The app sends `REMINDER` in `X-PostDee-Platforms` and
  `capabilities: ["reminders"]` to `POST /devices`
  (`api_client/api_reminders.dart`).
- Checks: `test/reminder_api_client_test.dart`,
  `reminder_connect_test.dart`, `reminder_composer_test.dart`,
  `reminder_finish_screen_test.dart`, `reminder_share_channel_test.dart`,
  `reminder_status_test.dart` and `reminder_channels_preview_test.dart`
  (local renders of the sheets, Connections, the finish screen and the Home
  card in `artifacts/reminder-channels-2026-12-16`).
- Not verified: the hand-off into the real Instagram and Facebook apps on a
  phone (Instagram's Feed/Reels chooser, the Facebook composer and groups,
  Facebook Lite), the FileProvider on real devices, a real reminder push, and
  iPhone (no hand-off built). Needs the API from PR #718 deployed first.

## Instagram and Facebook ask the account type first (2026-12-16)

- Owner request 2026-12-16, after trying a competitor app whose connect step
  explains professional, personal and Facebook-Page accounts. Mockups were
  approved from `test/connect_type_picker_preview_test.dart` (now a capture
  test of the real sheets; renders in
  `artifacts/connect-type-picker-2026-12-16`).
- Connect or Reconnect on Instagram Reels or Facebook Reels (Connections, phone
  and website) opens `connect_account_type_sheet.dart` instead of the connect
  guide. Instagram: "มืออาชีพ" goes to Instagram's own sign-in, "ส่วนตัว" opens
  the professional-account steps (`InstagramProAccountGuidePage.steps`), and
  "ผ่าน Facebook" (only while the server sends `facebookLoginAvailable`) goes
  to the Facebook sign-in. Facebook: "เพจ" connects; "โปรไฟล์ส่วนตัว" and
  "กลุ่ม" explain that PostDee posts only to Pages, with a create-page link. A
  "ดูว่าแต่ละแบบทำอะไรได้" toggle shows what each kind does; account set 2 or
  later shows the use-another-account note. TikTok, YouTube Shorts and Threads
  keep the connect guide.
- The after-failure hint's own-login and professional-check buttons now go
  straight to Instagram's sign-in (the seller already chose). Copy in seven
  languages (`postdee_copy_connect_account_type.dart`); the replaced guide
  notes and their copy were removed.
- Reminder posting for personal Instagram and Facebook profiles or groups is
  planned in `docs/superpowers/plans/2026-12-16-reminder-channels.md`; the
  personal rows get their reminder choice only when that ships.
- Checked: `test/connect_account_type_sheet_test.dart` and the updated connect
  tests, guards and copy catalogs, `flutter analyze`. Not checked on a phone.

## Website Home in two columns (2026-12-16)

- Owner request 2026-12-16 (a screenshot of the website Home): the page looked
  confusing and out of proportion. Three layouts were drawn on a design
  canvas; the owner picked "แบบ 3" ("เอาแบบ 3 เริ่มเลย").
- Wide windows now show a main column and a 340 px side column
  (`web_home_page.dart`). Main column: the three post numbers (waiting, sent
  and failed in the last 7 days) in one card split by hairlines, then the
  latest posts table. While the account has no posts the numbers give way to
  a first-post card (`web_home_first_post_card.dart`: the phone Home's
  "เริ่มโพสต์แรกของคุณ" title and "สร้างโพสต์แรก" button beside the shared
  clip-and-channels art, no gray line), and the empty table only says where
  posts will appear. Side column: Up next (hidden before the first post), a
  channels card with each channel's state (`web_home_channels_card.dart`:
  "เชื่อมต่อแล้ว", or an outlined "เชื่อมต่อ" / "เชื่อมต่อใหม่" / "จัดการ" that
  opens the Channels page) in place of the "connected x / y" tile, and the
  store link card, which now says "not created" or "not published" once (the
  badge) with one button.
- Below a 1000 px body the side column moves under the main column. The
  page frame (white header bar, left-aligned body up to 1320 px) is the same
  as every other website page. No new copy: every text already had its seven
  languages.
- Checked: `test/web_home_page_test.dart` (21), the website test files,
  guards and copy catalogs; the built website on a simulated server
  (`E:/PostDeeWork/sim-stack-tools`) at 1600, 1366 and 1024 px, Thai and
  English, a new account and one with posts.

## Instagram through Facebook, and connecting on a computer (2026-12-16)

- Owner request 2026-12-16, after a POCO M6 Pro test showed the Instagram
  app taking over Instagram's sign-in page and a look at how competitors
  connect: offer Instagram's second way in, and point phones to the website
  when connecting there fails.
- The Instagram guide shows "เชื่อมผ่าน Facebook" under Continue, with a note
  that it is for an Instagram account linked to a Facebook Page the seller
  manages, only when the connection list says `facebookLoginAvailable`
  (members connected through PostProxy). It asks the API for the link with
  `instagramLogin: "facebook"`.
- After an Instagram attempt that ends without an account, the hint offers
  "เชื่อมผ่าน Facebook" (no second guide); after a Facebook attempt it says
  the account must be a professional one linked to a Page and offers
  "เชื่อมผ่าน Instagram" (through the guide). The phone app's Instagram and
  Threads hint also says to sign in to the same PostDee account on a computer
  at postdee.app (staging.postdee.link in Staging builds) and connect there.
  The website does not show that line.
- New copy in all seven languages (`postdee_copy_instagram_sign_in.dart`).
  Tests: `connections_instagram_sign_in_hint_test.dart`. Not yet tried on a
  phone or against real PostProxy.

## Odd Thai wording fixed across the app (2026-12-16)

- Owner request 2026-12-16, after "ตัดต่อต่อ": check the whole app for text
  that reads oddly like that. All 3,188 Thai texts in `lib/` were read (a
  doubled-word scan plus a read-through by area).
- Fixed: doubled or stammering words ("ระบบเข้าสู่ระบบ", "พร้อมกัน พร้อม",
  "ยกเลิก ยกเลิก", "เวลาโพสต์ โพสต์นี้", "เชื่อมต่อ เชื่อมต่อ", "ไม่ได้ ยังไม่ได้",
  "PostDee PostDee" in the terms summary); wrong words ("ลดลง" for shrinking a
  file, "ปิดรับซื้อ" for "not on sale", "7 วันนี้", "ล้างที่เลือก", "เล่นตอนนี้",
  "ตั้งเปลี่ยนแพ็กเกจ", "เชื่อมต่อบัญชีใหม่" for reconnect, "เริ่มคลิปใหม่" for
  replay, "ย้อนกลับ" for the clip editor's undo, now "เลิกทำ" like the rest of
  the app); broken sentences (the TikTok ratio error, "ยาวเกิน 1 ช่องทาง",
  "ได้ในจัดการ", "ตอนหนึ่ง…", the credit shortage run-on, "hook" in the AI
  consent); the privacy summary line that read as if PostDee did not keep
  account sets (Thai and English now say it keeps them and does not keep
  passwords, as `docs/PRIVACY_POLICY.md` says); the free plan's leftover
  credits line now names Business too (all seven languages), since Business
  uses leftover credits from 2026-12-09; the AI caption sheet no longer says
  "ทั้ง 4" when Threads makes five channels possible.
- Thai changed only: the English text and the other languages stay, except
  the leftover-credits line and the privacy line. Error texts that drafts or
  clip sets may have saved keep their old Thai key in
  `publish_submission_localizations.dart` and `clip_group_localizations.dart`,
  so saved messages still translate.
- Left for the owner or later (wording taste, not wrong): mixed terms such as
  ฉบับร่าง/ร่าง, ปก/หน้าปก, พรีวิว/ตัวอย่าง, แชต/แชท, and "Inbox" or
  "Paid partnership" kept in English where TikTok's own Thai screens differ.

## Confirm card buttons: one line each, centred, above the phone's buttons (2026-12-16)

- Owner report 2026-12-16 (two POCO screenshots of the clip editor's
  "ทิ้งการตัดต่อนี้ไหม" and "ใช้คลิปนี้กับทุกช่องทางไหม" cards): the button
  "ตัดต่อต่อ" repeats "ต่อ", and the green "ใช้กับทุกช่องทาง" broke into two
  lines hugging the left edge of its button.
- Causes: the Thai label for "Keep editing" was "ตัดต่อต่อ"; in the shared
  confirm card (`postdee_status_sheet.dart`) a wrapped label kept the default
  start alignment, and `PostDeeBalancedWrap` then moved the narrower
  balanced text to the left; the two buttons always shared one row unless the
  screen was narrow and the text large.
- Now: the clip editor's two cards say "แก้ไขต่อ", as the caption editor
  already does (the English key "Keep editing" and the other languages are
  unchanged). In every confirm card the labels are centred; the buttons sit
  side by side only while both labels fit on one line, otherwise each takes
  the full width, the secondary above the primary. The card also keeps clear
  of the phone's own navigation buttons or gesture bar
  (`MediaQuery.paddingOf(...).bottom`): on the POCO's 3-button navigation the
  buttons were drawn over the bottom of the card.
- Tests: `test/postdee_status_sheet_test.dart` (side by side, stacked,
  centred, above a 3-button inset); three of the four fail on the old card.
- Device check: see the entry below this one when done.

## Dragging the frames feels smooth (2026-12-16)

- Owner report 2026-12-16 (screenshot of the clip editor's strip): dragging
  the frames back and forth did not feel smooth; the owner wants it smooth
  on every page with a frame slider.
- Causes: every seek of a drag made the phone's player flush its decoder and
  decode again from the keyframe; the clip editor redrew the whole screen on
  every move of the strip; while playing, the strip moved only when the
  player reported its position (ten times a second), so it stepped.
- Now: on Android, drags (the clip editor's strip and trim handles, the
  cover picker's slider, the trim screen's handles) seek with ExoPlayer's
  scrubbing mode on (`VideoScrubbing.kt`, `video_scrubbing.dart`): the
  decoder keeps running between seeks and the sound is skipped; the finger
  lifting, or Play, turns it off and lands on the exact frame. A player
  without it seeks as before. The clip editor redraws only the clock while
  the strip moves (unless the piece, the split button or the loading still
  changes), and its play line glides every frame between the player's
  reports (`clip_edit_playhead.dart`).
- `VideoScrubbing.kt` reads `video_player_android`'s private player map by
  name; `VideoScrubbingTest` fails if a plugin update moves it, and
  `proguard-rules.pro` keeps the name in store builds.
- No new text. Tests: `test/clip_edit_seek_test.dart`,
  `test/clip_edit_playhead_test.dart`, a playing case in
  `clip_editor_screen_test.dart`, a drag case in `video_trim_screen_test.dart`,
  `VideoScrubbingTest.kt`; on phones `integration_test/frame_scrub_benchmark_test.dart`
  (`docs/DEVICE_BENCHMARK.md`).
- Device check on the Pixel_8 or the POCO: not yet.

## Frame strips under every slider fill faster (2026-12-16)

- Owner report 2026-12-16: the small frame pictures under the sliders (the
  cover picker's "เลือกหน้าปก" strip, the clip editor, the split screen and
  the trim screen) appeared slowly, one by one.
- Cause: every picture was a fresh FFmpeg run that opened the clip again and
  decoded from the last keyframe up to the exact time; the cover picker read
  its ten pictures one at a time, left to right.
- Now (`video_strip_stills.dart`): on Android the phone's own video pipeline
  (Media3 `FrameExtractor`, `VideoStills.kt`) keeps the clip open and works
  beside FFmpeg, three pictures at a time; a strip picture may come from the
  keyframe nearest its time (FFmpeg `-noaccurate_seek`); strips fill from the
  middle outwards and a cover tile still loading shows the nearest loaded
  picture; pictures read once are remembered (400, per account and clip
  version), so a screen opened again fills at once. A clip the phone's
  pipeline cannot read (HDR, for example) goes to FFmpeg, and a stalling
  phone turns it off for the app run. The crop screen's still stays exact.
  iOS and the website keep FFmpeg only.
- Measured on Firebase Test Lab (`docs/DEVICE_BENCHMARK.md`, 2026-12-16):
  the picture shapes match FFmpeg on the clip-shape matrix (rotation,
  squeezed pixels, screen recordings); the phone pipeline ignores a
  front-camera mirror flag.
- No new text. Tests: `test/video_strip_stills_test.dart`, new cases in
  `clip_editor_screen_test.dart`, `cover_editor_profile_preview_test.dart`,
  `calendar_legacy_cover_frame_test.dart`, and `StillRequestTest.kt`.
- Device check on the Pixel_8 or the POCO: not yet.

## Unused code, copy and files removed (2026-12-16)

- Owner request 2026-12-16 ("มีอะไรที่ฉันเคยออกแบบหรือทำไว้แล้วไม่ได้ใช้งานแล้วควรลบไหม"),
  then "ลบกลุ่ม A เลย": remove what nothing reaches any more and customers
  cannot see. Every item was re-checked with a search before deletion.
- Copy: 183 English keys no screen uses were removed from every catalog (the
  master list with Vietnamese and Filipino, Japanese, Spanish, Portuguese),
  2,975 → 2,792 keys; mostly the old "account set" wording and older "·"
  phrasings. Keys built at runtime (step counters, "in {count} days",
  publish progress, cover add/change/remove, character counters, "Uploaded
  {sent} of {total}") stay.
- App code: the unreachable clip-set caption selector, the add-on purchase
  path for new buys (sales retired 2026-11-24; the catalog, pending, retry and
  confirm path for already-paid purchases stays), the retired analytics
  summary client, `listScheduledPosts`, the onboarding step art widget and
  about twenty test-only helpers; the native `isAvailable` clip-cutter call
  Dart never made. `InMemoryAddonPendingStore` moved to
  `test/support/in_memory_addon_pending_store.dart`.
- Bundled files: `Prompt-Black.ttf` (weight 900 is not used) deleted; the
  store launcher icon moved out of the app bundle to
  `apps/mobile/store_assets/postdee_launcher_icon.png`; a duplicate
  `google_g_logo.png` pubspec line removed. The app bundle is about 670 KB
  smaller.
- Kept on purpose (AGENTS.md "Retired Features"): the templates screen and
  client, `growth_tool_settings_store.dart`, the Media3 logo overlay, legacy
  draft fields, the add-on confirm path, and every API answer older builds
  rely on.
- `file_size_budget_test.dart` ceilings lowered: `postdee_copy_ja.dart` 5,200,
  `postdee_copy_uploader.dart` 3,800.

## Every channel is finished on the channels step (2026-12-16)

- Owner request 2026-12-16 with three Staging screenshots: TikTok's settings
  were saved on the channels step, yet review showed "ตั้งค่า TikTok ยังไม่ครบ"
  (music agreement not confirmed) and sent the seller back to the channels
  ("ตรวจสอบบัญชี TikTok และตัวเลือกการโพสต์อีกครั้ง"). The owner wants every
  channel set completely before the clip, and never to come back.
- Cause: the channels-step TikTok sheet left TikTok's agreements for review
  (`agreementsAtReview`), and every clip, caption, cover, time or channel
  change cleared TikTok's answers (`_clearTikTokFreshness`), because the
  consent covered the clip and caption. Picking another clip also reset
  every channel to its reusable answers.
- Now: `PlatformPublishSettings.channelStepMessage` asks TikTok's whole
  validation (who can view, agreements, account details), so the TikTok
  sheet on the channels step asks the music and Branded Content agreements
  too and opens once. TikTok's consent covers only TikTok's own choices
  (`_tikTokConsentIntent`); clip, caption, cover, time and channel changes no
  longer clear it, and reopening the sheet keeps the ticks while the
  account's details are the same. The account is still read again when the
  post is sent (`_revalidateTikTokDirect`), and a different TikTok account,
  a restored draft, a channel set, a sign-in change or changed details ask
  again. Picking another clip keeps every channel's answers; a typed YouTube
  title goes back to following the caption. The unused "agreements at
  review" copy is gone from every language catalog.
- Tests: channels-first, TikTok Direct Post, separate schedule, caption
  submission, public posting and remembered-settings suites updated to the
  new rule. No API change.
- Emulator check 2026-12-16 (Pixel_8, profile x86_64 APK 12334 from
  09f3c127, sha256 ce19d09e…, Staging, Pro member): TikTok's sheet on the
  channels step showed the music line and saved once ("โพสต์ตรง · ทุกคน");
  clip, caption, review went through with no TikTok sheet and review read
  "ข้อกำหนดการใช้เพลง TikTok: ยืนยันแล้ว"; replacing the clip, editing the
  caption, switching to a schedule and changing its time, and reopening
  TikTok's settings then closing them unsaved all kept TikTok ready (YouTube's
  title followed the new caption). Nothing was posted. A replaced clip keeps
  TikTok's AI-content and brand answers, which review lists before Confirm.


## Home stops offering a clip set that was fully sent (2026-12-16)

- Found in the real Staging test of PR #689 (`docs/STAGING.md`, 15-16 Dec):
  after both parts of a scheduled split set were taken and published, Home
  still showed "ทำชุดคลิปต่อ / ถัดไป: ตรวจทั้งชุด" for the set's kept source
  clip. It opened only the set's results, so there was nothing to continue.
- `ClipGroupDraftListEntry.isFinishedGroup` is true when the set's valid
  record says every active part was accepted
  (`ClipGroupDraft.isComplete`). Home (`home_activity_section.dart`) skips
  such a set and shows the next draft, or no draft card.
- The composer's drafts sheet is unchanged: a finished set can still be
  opened there to see its results, and deleted with its source clip.
- No new text. Still open: the set's results page shows "เข้าคิวแล้ว" for
  parts already published, because it knows only that PostDee took them.
- Tests: three cases in `test/home_activity_section_test.dart` (a finished
  set gives Home to an older draft; a finished set alone leaves no card; a
  set with a part still to send keeps the card).
- Device check: not yet.

## Checks of unreleased work on the emulator and a simulated server (2026-12-15)

- Owner request 2026-12-15: test the work merged since the last store build
  (2023) before the next one, without real accounts or real posts.
- **Black bars on phones (entry below), Staging 12333.** Profile APK
  `--build-number=8333`, x86_64, from `main` ee5cebd4, SHA-256
  `5c589d813d304794f3f52e8bd53d3c90cc1fe0c929c84e15eeaa46b3802c601c`,
  installed over 12332 on the Pixel_8 emulator with the guarded updater
  (UID 10197 kept, the 23 drafts and the sign-in kept; the installed file had
  that hash before and after the round). The test clip with bars baked into
  a 720x1600 frame (`qa1215-09-baked-letterbox-portrait.mp4`), which never
  got the switch on 12332, now shows "เห็นภาพครบ" beside the clip; "เต็มจอ"
  fills the clip card, the full-screen preview and the cover picker's frame
  with the picture and no bars. Nothing was sent. With `/data` about 95%
  full, the install needed Android's storage reserve
  (`sys_storage_threshold_max_bytes`) at 100 MB for the install only (200 MB
  was refused, because the 137 MB APK is copied in before the 201 MB size
  check); it was put back to unset right after.
- **Preview during a call (2026-12-14 and the sent-post entry below),
  Staging 12332** (`main` 94590d0a). An incoming call made on the emulator
  (`adb emu gsm call`, answered) holds the sound: a sent post's video still
  opens; play keeps the picture still and after about 6-7 s the app says the
  clip did not play and to hang up and play again; after hanging up, play
  and the seek bar work. Not checked: a chat app's floating call window on a
  real phone.
- **Simulated server.** The API from `main` 19acdfce ran locally with mock
  sign-in, memory stores and `SOCIAL_PUBLISHER=postproxy` pointed at a small
  stand-in for the posting service on localhost (kept outside the
  repository); the website was built from the same commit with mock sign-in
  for a Pro member, and TikTok, YouTube and Instagram were connected through
  the stand-in.
  - Channel disconnected (entry below): a signed `profile.disconnected` event
    from the platform marked Instagram "ต้องเชื่อมต่ออีกครั้ง"; Home showed
    2 of 5 channels and named Instagram, the channels page showed
    "ต้องเชื่อมต่อใหม่ก่อนโพสต์" with Reconnect, and Connect channels offered
    to connect it again. A disconnect PostDee made itself, an account of
    another environment, the wrong platform and an account still active
    changed nothing; a wrong signature was refused (401); a
    `profile.connected` event brought Instagram back. The push itself was not
    seen: the website has no push and Staging's push is a mock.
  - Instagram professional account check (entry below): both answers, the
    five step cards and the tips page work on the website; connecting stopped
    at the dialog before the outside page.
  - Accounts to connect again in create post (PR #660, 2026-12-13): the
    website's create-post page shows Instagram with no switch,
    "ต้องเชื่อมบัญชีนี้ใหม่ก่อนโพสต์" and "เชื่อมใหม่". The phone's create-post
    screen, which PR #660 changed, was not checked on a device (the emulator
    has no room for a second build pointed at the simulated server); its
    tests passed in the full suite that day.
- Not tested here: the split-set part whose time passed and the Google
  Photos mark, which need a real scheduled post or the phone's own photo
  app.

## Black bars are found on phones too (2026-12-15)

- Found on the Pixel_8 emulator (Staging 12332, main `94590d0a`) before the
  next store build: a portrait clip with black bars baked in never got the
  "เห็นภาพครบ / เต็มจอ" switch, so "fill the screen from a picture between
  black bars" (2026-12-15 entry below) and the cover cut from that picture
  did nothing on phones. The app's FFmpeg build
  (`ffmpeg_kit_flutter_new_video`, FFmpeg 8.1) has no `cropdetect`, so the
  check failed and found no picture; desktop FFmpeg has it, which is why the
  desktop checks passed. A scan of every FFmpeg filter the app's code names
  found no other missing one.
- `readPictureContent` (`picture_content_box.dart`) now uses `bbox`, which
  the app's FFmpeg has: each sampled frame is averaged into 400 rows and,
  apart, into 400 columns (`scale=...:flags=area`, made 8-bit with
  `format=yuv420p`), and `bbox=min_val=24` finds the first and last line
  brighter than black, the same per-line average test and limit
  `cropdetect` used. A line at either inner edge holds part bar and part
  picture and is left out, so the filled picture never shows a dark sliver.
- Desktop FFmpeg 8 on the 25-clip set gives exactly the boxes `cropdetect`
  gave: only the clip with baked bars has them (0.4 from the top, 0.2 of the
  height).
- Tests: `test/picture_content_box_test.dart` (rows and columns reports, the
  edge lines, and a guard that the reader names no `cropdetect`).
- Device check: passed on the Pixel_8 emulator with Staging 12333 (checks
  entry above).

## Every post goes out public (2026-12-15)

- Owner decision 2026-12-15 ("แก้ตามนั้นเลย"): sellers do not post drafts
  or private videos, so every post goes out public on all five channels,
  the same on the free and the paid plans.
  - YouTube is always public. The visibility menu is gone from the phone's
    and the website's YouTube settings (`YouTubePublicAudience`,
    `youtube_public_audience.dart`); made-for-kids and the AI-media answer
    are still asked, because YouTube requires them.
  - TikTok posts directly whenever the server offers Direct Post: the
    "ส่งเป็นร่างเข้า TikTok / โพสต์ตรง" chooser is gone. The inbox draft is
    left only as the way out while Direct Post is closed. The paid plans'
    accounts stay fixed to public; the free plan's accounts still choose who
    can view each post themselves, because TikTok's rules for its posting
    API forbid choosing it for them.
  - Facebook always publishes on the Page; the Page-draft choice is gone and
    the settings say the clip is published right away.
  - Instagram and Threads already had no choice.
- `PlatformPublishSettings.withPublicPosting` turns any older choice public:
  a remembered setting, a channel preset, a restored draft or "post again"
  that asked for a private or unlisted YouTube video, a Facebook Page draft
  (or no Facebook choice) or, while Direct Post is open, a TikTok draft. The
  composer applies it after every state change (part file
  `uploader_public_posting.dart`, which also took the existing switch back
  to the TikTok draft when Direct Post closes), so drafts and requests agree;
  the website applies it to its starting settings. Recovery of a post that
  was already sent still repeats exactly what was sent.
- The channels step's Next (owner decision 2026-12-13) now stops only where
  something cannot be preset: TikTok's settings for every post (who can view
  on the free plan, comments, duet, stitch, commercial and AI labels) and
  YouTube's two answers until this device remembers them. Facebook,
  Instagram and Threads go straight on to the clip. TikTok's agreements still
  wait for review, because they cover the clip and caption.
- The settings sheets' "this device remembers" lines no longer mention who
  can view or the publishing method, in all seven languages.
- No API change: the server still accepts drafts and private videos from
  older installed builds. `uploader_screen.dart` shrank by 216 lines; its
  size ceiling went from 11800 to 11500.
- Tests: `test/public_posting_test.dart` (new) and the channels-step tests in
  `test/uploader_channels_first_test.dart`; the TikTok, YouTube and Facebook
  settings, remembered-settings, review, post-again and website tests were
  updated to the public-only rule.

## A split-set part whose time passed can take a new time (2026-12-15)

- From the posting and scheduling review of 2026-12-15. A scheduled part of
  a split set whose upload was kept (its answer was lost, or the seller
  stopped the send) but whose time then passed could never go out: the
  server refuses a past time, the send stopped with "we could not confirm
  the earlier send" every time, its time could not be changed because the
  part had started sending, and every later part waited behind it.
- The part's row now says its time has passed, and its sheet (or its card
  in the saved set's review) says so with "เลือกเวลาใหม่". That button asks
  PostDee about the part's earlier request (the same lookup the send
  makes). Only an explicit "no post for this request" opens that part's
  date and time; its caption, cover, channels and the set's send mode stay
  locked. A part PostDee already has opens nothing and says "Send the rest"
  keeps it; a failed lookup opens nothing and says why. Saved with a new
  future time, the part goes with the same request and its kept upload, so
  it is not uploaded again (`uploader_clip_group_retime.dart`,
  `clip_group_retime.dart`, `allowRetimeAfterUpload` in
  `clip_group_draft_edit.dart`). Each answer is used once and lasts only
  while the set is open. A save (save as draft, or leaving the set) never
  carries a new time that is already past or beyond the plan window: the
  part keeps its old time, shows it again and stays open for a new time
  (`_withUsableRetimes` in `clip_group_review_retime.dart`).
- The send now says "this clip's time has passed, choose a new time" for
  such a part instead of "could not confirm". A part with no upload whose
  time passed says the time passed instead of "details do not match the
  set" (`ClipGroupSubmissionProblem.scheduleTimePassed`), and the review and
  the send no longer call a passed time a plan limit.
- Tests: `test/clip_group_review_retime_test.dart`, new cases in
  `test/clip_group_draft_edit_test.dart`,
  `test/clip_group_submission_test.dart` and
  `test/uploader_clip_group_submission_test.dart` (a lost first answer, the
  time passes, the lookup finds nothing, a new time sends the same request
  and upload once, and the second part follows). Not checked on a phone or
  against the real server.

## A sent post's video and the part trimmer under another window (2026-12-15)

- Owner report 2026-12-15, after the seek bar work: in the Play Store app
  (build 2023) a preview would not play even without a call; tapping changed
  nothing and the play mark stayed. That build refuses taps whenever Android
  reports `inactive` (another window has focus: a call's floating window, a
  chat bubble, a floating app window), which the 2026-12-14 change already
  fixed for the full-screen previews.
- Two more clip viewers still treated that state as leaving the app: a sent
  post's "watch" read refused to run (the member got "the video preview is
  not ready"), and the part trimmer ("เลือกช่วงคลิป", still used where the
  clip editor is not) paused its clip. Both now use
  `postVideoStillOnScreen`; the sent post reads the server again only when
  the app comes back from leaving, not each time a window comes and goes.
- Tests: `preview_focus_window_test.dart` (fails on the old code); the
  post detail and trim suites still pass.
- Checked on the Pixel_8 emulator during a simulated call (checks entry
  above), not on a real phone with a chat app's floating window; customers
  get it with the next store build.

## The cover of a post filled from a picture between black bars (2026-12-15)

- Owner request 2026-12-15 ("แก้เลย"), the leftover of the section below: a
  post that fills the screen from the picture between black bars baked into
  a portrait clip sent the picture's middle as its video, but its chosen
  cover (the image Instagram, and Facebook as a best effort, show) was
  still the whole frame's 9:16 cut, bars included.
- The send now makes the cover it uploads from the chosen frame with the
  same cut as the video: `CoverImageRequest.pictureContent` crops the
  picture (`pictureContentCropFilter`) after the square-pixel step and
  before the 9:16 cover crop. The picture is the one the send's files were
  filled from (`_PublishFiles.pictureContent`, from the plan's
  `PublishVideoEncodeSpec.fillContent`; a trimmed send takes it from any
  part, since every part fills from the whole clip). That cover is made for
  the upload only (`uploader_cover_upload.dart`) and deleted after it; the
  chosen cover itself stays the whole frame's cut, because the seller may
  switch back to "เห็นภาพครบ". When the cut cannot be made, the chosen cover
  is sent: a cover with bars is better than no post. A legacy imported
  cover image is never cut. TikTok takes only a frame time, which already
  matched.
- What the seller sees matches: with "เต็มจอ", the cover picker's preview,
  the clip card, the review thumbnail, the full-screen preview's cover and
  the channel settings sheet show the chosen cover cut the same way
  (`ChosenCoverPicture`, with the picture mapped into the cover by
  `pictureContentInCover`).
- Checked on desktop FFmpeg 8 with clip 09 of the 25-clip set: the app's
  command made a 1080 x 1920 cover of the picture's middle with no bars;
  the whole frame's cover keeps bars above and below the picture.
- Tests: `test/picture_content_box_test.dart` (the mapping),
  `test/cover_image_processor_test.dart` (the command),
  `test/uploader_early_render_test.dart` (whole and trimmed sends upload
  the cut cover; "เห็นภาพครบ" and a failed cut send the chosen one),
  `test/uploader_cover_flow_test.dart` (the picker and the card) and
  `test/chosen_cover_picture_test.dart`.
- Not changed: the post's tile on Home and the Calendar is still made on
  the phone from the whole frame. Not checked on a device.

## Fill the screen from a picture between black bars (2026-12-15)

- Owner request 2026-12-15 ("ทำเลย"), item 3 of the 2026-12-14 clip-shape
  check: a portrait clip whose frame holds a landscape picture with black
  bars baked in above and below (a landscape clip saved from another app as
  a portrait video) had no "เห็นภาพครบ / เต็มจอ" switch, and its posts kept
  the bars.
- When such a clip is picked or opened, FFmpeg's `cropdetect` (`bbox` since
  the entry above: the app's FFmpeg has no `cropdetect`) checks two
  frames at five times spread over the clip (each scaled to 400 x 400, the
  result written to a file with `metadata=mode=print`, so no log level can
  hide it) and keeps the smallest box holding every picture it saw
  (`picture_content_box.dart`: `readPictureContent`, kept per file for the
  app run). A box at least 1.1 times wider than tall that leaves at least
  15% of the frame's height to the bars (`widePictureInBars`) gives the clip
  the switch. A bright scene reaching the edges at any of the five times
  means there are no bars.
- "เต็มจอ" then cuts the middle of that picture to 9:16: FFmpeg crops the
  box first (`pictureContentCropFilter`), and Media3 is asked for the same
  cut (`contentFillCrop`). The send reads the picture again for the file it
  sends (a cut part is a new file), so a draft keeps only `pictureFit:
  fill`, as before. The clip card, the switch's small screen and the
  full-screen preview draw the picture's middle (`PictureContentCover`).
  "เห็นภาพครบ" sends the clip as it is. A landscape frame keeps the choice
  it always had.
- The clip card moved out of `uploader_screen.dart` into the part file
  `uploader_video_preview_card.dart`; the file's size ceiling went from
  12000 to 11800 lines.
- Also: when copying a clip down to the video it plays (2026-12-15 entry
  below) fails because an MP4 cannot hold its sound (WMA or A-law in a
  Matroska file, checked on desktop FFmpeg 8), the copy is tried once more
  with the sound made AAC.
- Checked on desktop FFmpeg 8 with the 25-clip set: only the clip with baked
  bars reads as having them (every other clip reads its full frame, the clip
  that turns part way included); the app's filter made that clip 1080 x 1920
  with the picture's middle and no bars.
- Tests: `test/picture_content_box_test.dart`, two composer tests in
  `test/uploader_cover_flow_test.dart`, two send tests in
  `test/uploader_early_render_test.dart`, one in
  `test/played_video_stream_test.dart`.
- The cover image sent to Instagram (and Facebook, best effort) was still
  cut from the whole frame, keeping the bars; fixed the same day (section
  above). Not checked on a device.

## AI captions look at the first 10 minutes (2026-12-15)

- Owner decision 2026-12-15: AI captions look at the first 10 minutes of a
  clip at most, up from 5 (`aiCaptionMaxSourceSeconds` = 600 in
  `caption_media/caption_media_limits.dart`). The sound file, the Smart
  preview and the stills follow it, and a small clip is sent whole up to 10
  minutes. A split set is windowed only when its clip is over 10 minutes, and
  its windows still share 5 minutes (`aiCaptionWindowsMaxSeconds`, at most
  30 s a part) exactly as before, because the joined preview has no size
  stop.
- Every file sent to the AI stays inside the API's 15,000,000-byte media
  budget: the whole-clip Smart preview stops writing at 13,200,000 bytes
  (FFmpeg `-fs`), copies the clip's own sound only while it fits beside the
  pictures of its look (`captionPreviewAudioCopyBudget`: 8 MiB up to about
  5:43, 4,800,000 bytes at 10 minutes), and a split set's preview encodes a
  sound file that is over that budget instead of copying it. Clips of 5
  minutes or less are prepared exactly as before.
- Tests: `test/caption_audio_copy_test.dart`,
  `test/caption_source_windows_test.dart`,
  `test/caption_audio_extractor_test.dart`,
  `test/caption_visual_proxy_extractor_test.dart`,
  `test/clip_frame_extractor_test.dart`,
  `test/uploader_ai_caption_audio_test.dart` and
  `test/uploader_clip_group_submission_test.dart` moved from the 5-minute to
  the 10-minute line, with new cases on both sides of it.
- Known cost: a clip over 5 minutes takes about twice as long to prepare and
  costs about twice as much AI input, and louder sound on such a clip is
  encoded instead of copied. Not checked on a phone or Test Lab.

## The website never fills the caption with the failed-AI template (2026-12-15)

- From the AI caption audit of 2026-12-15. When the AI cannot write a
  caption the API answers `200` with an uncharged template
  ("[เขียนเรื่องที่เห็นจริงในคลิปของคุณที่นี่]") marked `isFallback`. The
  phone composer shows a notice and keeps the caption as it was; the
  website's create-post page did not look at `isFallback`, so the template
  text filled an empty caption box (or was offered as "the AI answer") and
  could be posted.
- The website now does what the phone does: the caption stays as it was,
  the template is never kept as a saved AI answer, and the notice under the
  AI button says the AI could not write this time and that no AI credit was
  used. Both composers build the notice with `captionFallbackNotice`
  (`lib/features/uploader/caption_fallback_notice.dart`, moved out of
  `uploader_screen.dart`), so no new text was needed: the existing copy is
  already in every interface language.
- The website also stopped sending `platforms` with its caption request. It
  has one shared caption and never showed the per-channel captions that
  `platforms` asks the AI to write, so the request now matches the phone's
  shared-caption request (the YouTube title still comes back).
- Tests: `test/web_composer_ai_fallback_test.dart` (empty box stays empty,
  the seller's words stay, both reasons, a charged template, an earlier paid
  answer kept, the notice in all seven languages) and the request check in
  `test/web_composer_ai_caption_test.dart`.
- Not on the Production website until the owner approves that upload.

## A tap on a "channel disconnected" push opens Connect channels (2026-12-15)

- Owner request 2026-12-15: when a platform drops a connected channel's
  sign-in, the API now pushes the member (type
  `social_connection_disconnected`, for example "Instagram หลุดการเชื่อมต่อ")
  and lists that channel as `reconnectRequired` with
  `reconnectReason: disconnected`.
- The app opens Connect channels when the push, or its row in the
  notification list, is tapped (`push_notification.dart`,
  `opensConnectChannels`), and lists it with the attention tone
  (`notifications_screen.dart`). The channel row already shows "ต้องเชื่อมต่อใหม่
  ก่อนโพสต์" with Reconnect, and Home's channel warning names it; nothing else
  changed. The push text comes from the API in the device's language.
- Tests: `test/push_messaging_test.dart`, `test/notifications_screen_test.dart`
  and `test/connections_plan_lock_test.dart` (a `disconnected` reason reads as
  reconnect, not a plan change). Not checked on a device; Staging sends no real
  pushes (`PUSH_SENDER=mock`). The API side and the website were checked
  against a simulated server (checks entry at the top).

## Facebook: a Page is needed, with a link to create one (2026-12-15)

- Owner request 2026-12-15: PostDee posts only to a Facebook Page, never to
  a personal profile, but the Facebook connect guide only said "choose the
  Page", and a seller with no Page who connected got "No Facebook Page was
  shared. Connect again and choose a Page" with no way forward.
- The Facebook connect guide now says a Page that the seller manages is
  needed and a personal profile cannot post, with "สร้างเพจ Facebook" under
  it. After an attempt that shares no Page (or a chosen Page that turns out
  missing), Connect channels keeps the toast and also shows a notice that a
  Page is needed, with the same link; the next connect or refresh clears it.
  The link opens `https://www.facebook.com/pages/create` through the system,
  so the Facebook app takes it when it handles the link (not yet checked on a
  phone), and a new tab on the website.
- The YouTube connect guide's channel note now has "สร้างช่อง YouTube" under
  it too, the same link the no-channel notice already had.
- Files: `lib/features/platforms/facebook_page_help.dart` (link),
  `connections_facebook_page_hint.dart` (notice, a part of
  `connections_screen.dart`), `connect_guide_sheet.dart` (note and links),
  copy in `lib/core/localization/postdee_copy_facebook_page.dart` (seven
  languages).
- Tests: new `test/connections_facebook_page_hint_test.dart` (guide note and
  links, the notice after no Page and after a chosen Page that is missing,
  what clears it, links that cannot open, English, Japanese, words staying
  whole at 393 dp, 360 dp with 1.3x text and 320 dp with 2x text). No API
  change. Not checked on a device.

## Instagram and Threads: the Instagram password is not the Facebook one (2026-12-15)

- Owner question 2026-12-14: sellers who open Instagram through Facebook
  think their Instagram password is their Facebook password, and a seller
  who signed up for Instagram with Facebook may have no Instagram password
  at all. Instagram and Threads (which signs in with Instagram) have no other
  way to connect, so the app explains it plainly.
- The connect guide notes for Instagram and Threads, and the notice after an
  Instagram or Threads attempt that brought back no account, now say: sign
  in with the Instagram username and password, which is not the Facebook
  password (Instagram adds: don't use the Facebook button); and if you
  signed up for Instagram with Facebook or forgot the password, tap "ลืม
  รหัสผ่าน" on that page to set one first. The notice repeats the guide
  note under "ยังเชื่อม … ไม่สำเร็จ". The professional-account check's other
  causes page says the same ("ไม่มีรหัส Instagram หรือจำไม่ได้").
- Files: `lib/features/platforms/instagram_sign_in_help.dart`,
  `instagram_pro_account_guide.dart`, copy in
  `lib/core/localization/postdee_copy_instagram_sign_in.dart` and
  `postdee_copy_instagram_pro_account.dart` (seven languages), and
  "จำ|รหัส" kept on one line in `lib/features/shared/postdee_line_breaks.dart`.
- Tests: `test/connections_instagram_sign_in_hint_test.dart` and
  `test/instagram_pro_account_guide_test.dart` (the new lines, English, and
  the words staying whole). No API change. Not checked on a device;
  customers get it with the next Play build.

## Preview plays during a call and gets a seek bar (2026-12-14)

Branch `claude/preview-play-seek`. The owner sent a screenshot of the
full-screen "พรีวิว" of a clip set part with a Messenger video call running
(its floating window tucked at the screen edge) and said the clip would not
play, and asked for a way to move to any part of the clip.

- **Playing during a call.** Android reports `inactive` while another window
  has focus and the app is still on screen: a call's floating window, a chat
  bubble, the notification shade. The preview counted only `resumed` as on
  screen, so it paused and refused taps then. `postVideoStillOnScreen`
  (`post_video_immersive_frame.dart`) now counts `inactive` as on screen;
  only `hidden`, `paused` and `detached` stop the clip. The split part
  preview and the clip editor use the same rule.
- **A clip that stands still.** Android also refuses a video its sound while
  a call holds the audio, yet the player still reports playing, so the clip
  looked frozen. `PostVideoStallWatch` (`post_video_stall_watch.dart`): when
  a playing clip has not moved for 3 seconds (and is not loading), the
  preview and the split part preview pause it and say "คลิปยังไม่เล่น ถ้ากำลังคุยสายอยู่
  ให้วางสายแล้วกดเล่นอีกครั้ง" (all seven interface languages).
- **Seek bar.** A thin bar along the bottom (`post_video_seek_bar.dart`,
  `post-video-preview-seek`) shows the played time on the left and the
  clip's length on the right. A tap or a drag moves the clip there; a
  playing clip holds still during the drag and plays on from the new moment,
  a paused one stays paused. The caption and the side icons sit above it,
  the play mark hides while dragging and a shown cover gives way to the
  clip. Screen readers hear "เลื่อนเวลาคลิป" with "m:ss / m:ss". This brings
  back seeking that left with the plain player on 2026-11-15, without its
  restart button, time label panel or volume.
- **Every preview the same** (owner follow-up the same day: "ทุกพรีวิว ...
  อยากให้มันเหมือนกัน"). The bar and the call handling are on every clip
  viewer: `PostVideoPreviewScreen` (watch clip, the review's "พรีวิว", a
  clip set part, a sent post), the split screen's "ดูตัวอย่างตอนที่เลือก"
  (moved out of `clip_split_screen.dart` into
  `clip_split_range_preview.dart` as `ClipSplitRangePreviewScreen`; its bar
  counts from the part's own start and stays inside the part), and the
  website's post page preview (`WebComposerPreview`, through
  `PostVideoControllerSeekBar`, with its play button above the bar). The
  clip and cover editors keep their own timelines; thumbnails do not play.
- Tests: `test/clip_split_screen_test.dart` (part bar counts from the
  part, a tap seeks inside it, a call window still plays, a still part shows
  the call message), `test/web_composer_preview_seek_test.dart` (the
  website bar, tap and drag), `test/post_video_preview_screen_test.dart` (a call window keeps
  playback, the on-screen rule, the bar appears once the clip opens and is
  read out, a tap moves a paused clip without playing, a drag holds then
  plays on, a still clip shows the message, a moving clip never does);
  the earlier "no slider" checks in `post_video_preview_english_test.dart`
  and `uploader_post_preview_test.dart` now expect the seek bar.
- Not checked on a phone during a real call; customers get it with the next

## A clip with another video stored before it is copied down to the clip (2026-12-15)

- Owner request 2026-12-15 ("แก้ข้อ 1 เลย"), from the clip-shape check of
  2026-12-14: 25 test clips (`E:/PostDeeWork/clip-shape-matrix` on the
  owner's machine: rotations, non-square pixels, cover art, 1:1 to 21:9,
  HDR, MOV, HEVC, a mirrored front camera, black bars, clips that turn part
  way) run through the app's own readers, plan and FFmpeg filters on a
  desktop FFmpeg 8. One gap was real: a file holding a short picture or a
  one-frame portrait track before the clip. The composer showed the clip
  (since 2026-12-14 it takes the decoded still's shape), but every step that
  makes files used the first video (`0:v:0`) and the posting check read it
  too, so YouTube got the original file untouched and "เต็มจอ" did nothing.
- Right after a clip is picked (both pickers), when its file holds more than
  one video (cover art not counted), the app copies the video it plays and
  its sound into a new MP4 without re-encoding (`played_video_stream.dart`:
  `playedVideoStream` = the longest, then the file's default, then the
  largest; `copyPlayedVideoOnly` writes beside the clip editor's exports, so
  the same cleanup removes it). Every later step then sees one video. A
  failed copy keeps the clip as picked. The picker's size read now reads the
  played video too (`pickedVideoStreams`), not the first.
- Rerun of the 25 clips: the two multi-video files now read 1600 × 720
  everywhere, YouTube gets the 9:16 copy and "เต็มจอ" crops; the other 23
  are unchanged.
- Tests: `test/played_video_stream_test.dart` (stream choice from the two
  real FFprobe readings, ties, Matroska duration tags, the copy's arguments
  and name, one video kept as picked, a failed copy).
- Still open from the check: a file whose pixel shape is only in the H.264
  header (players may differ), black bars baked into a portrait frame (no
  "fill" offered), and a clip that turns part way (shape from its first
  frame). Not checked on a device.

## Landscape game screen recordings keep their shape (2026-12-14)

- Owner report 2026-12-14 with two screenshots: a landscape game screen
  recording ("Screenrecording_2026071…", read as 720 x 1600) had no
  "เห็นภาพครบ / เต็มจอ" switch beside the clip card, and the cover picker
  showed it squeezed upright. The owner added that landscape clips from the
  phone camera work as designed; only game screen recordings do this. The
  clip card's full-frame still (made by FFmpeg) was landscape, so FFmpeg
  decodes the picture as landscape while the clip's header read said
  portrait. The original file was not available, so the exact way the file
  hides its shape was not confirmed.
- The composer now trusts the picture: the full-frame still reports the size
  FFmpeg wrote (`CoverEditorResult.pictureWidth/pictureHeight`, read from the
  JPEG header by `jpeg_image_size.dart`), and when the clip's read size has
  another shape (more than 3% off) it takes the still's shape
  (`videoSizeMatchingPicture` in `publish_picture_shape.dart`: the turned
  size when it fits, else the short side lengthened). The clip then counts
  as landscape: the switch shows, the info line reads 1600 × 720, and the
  cover picker and the full-screen preview draw it landscape. A still of the
  same shape changes nothing.
- The picker's size read (`FfmpegVideoMetadataReader`) now skips a picture
  stored in the file (cover art, `disposition.attached_pic`), as the posting
  check already did; such a picture can come before the video and has the
  phone screen's portrait size.
- Tests: `test/jpeg_image_size_test.dart` (a real FFmpeg still, frame
  headers after other segments, non-JPEG input),
  `test/publish_picture_shape_test.dart`,
  `test/video_picker_service_test.dart`, `test/cover_image_processor_test.dart`
  and `test/uploader_cover_flow_test.dart` (a 720 x 1600 read with a
  1080 x 486 still shows the switch and opens the cover picker at
  1600 / 720).
- Not checked on a device or with the owner's clip. Still open: the posting
  check reads the clip header again when files are made; if it also misreads
  such a clip, "เต็มจอ" would be ignored there (the whole picture is sent, on
  black, never squeezed). Needs the original clip to confirm.

## Instagram: check for a professional account, with drawn steps (2026-12-14)

- Owner request 2026-12-14, after the Instagram password change below: tell
  sellers which channel needs what, teach switching to a professional
  account with tap-by-tap pictures, and say why a connect failed. Instagram
  sends no reason for a failed connect, so the app cannot say for sure that
  an account is personal. The owner looked at three samples
  (`artifacts/ig-pro-guide-samples-2026-12-14` on the owner's machine) and
  picked option 3: ask first, then teach.
- "ดูวิธีเปลี่ยนเป็นบัญชีมืออาชีพ" now sits under the Instagram note of the
  connect guide and under the notice after an Instagram attempt that brought
  back no account (Threads has neither). It opens a sheet that asks whether
  the seller's Instagram profile shows the professional dashboard, on a drawn
  profile with that button ringed in green. "ไม่มีปุ่มนี้" shows five drawn
  steps as sideways cards: profile picture, the three-line menu, Account type and
  tools, Switch to professional account, then a category and Business or
  Creator. "มีปุ่มนี้" lists the other common causes: sign in with the
  Instagram username and password, not the Facebook button; Forgot password;
  choose the professional account. Connect in the sheet continues the guide
  when opened from it, and starts a new Instagram connect (guide first) when
  opened from the notice; closing it changes nothing.
- The pictures are drawn by the app (`instagram_pro_account_art.dart`), not
  screenshots: solid grey shapes, one green ring and tap dot, no arrows or
  lines. Only the button to find is written out, in Instagram's words for
  the app's language. Those words (Thai included) have not been checked
  against the Instagram app in each language yet. The cards drag with a
  mouse on the website.
- Files: `lib/features/platforms/instagram_pro_account_guide.dart` (sheet),
  `instagram_pro_account_art.dart` (drawings), the two buttons in
  `connect_guide_sheet.dart` and `connections_instagram_sign_in_hint.dart`,
  copy in `lib/core/localization/postdee_copy_instagram_pro_account.dart`
  (seven languages).
- Tests: new `test/instagram_pro_account_guide_test.dart` (both answers,
  back and close, English, Japanese, dark mode, and the words staying whole
  and nothing overflowing at 393 dp, 360 dp with 1.3x text and 320 dp with
  2x text); `test/connections_instagram_sign_in_hint_test.dart` (the two
  buttons, Instagram only, and what connecting from each does).
- No API change. Checked on a local website build (checks entry at the
  top), not on a device; customers get it with the next store build and
  website upload.

## Instagram: sign in with the Instagram password, not Facebook (2026-12-14)

- Owner request 2026-12-14, after a tester's screenshot from the Production
  app: on Instagram's sign-in page they signed in through Facebook with
  their Facebook password, and the page stayed on Instagram's "redirecting
  you" spinner. The Production `Social connection trace` lines match it:
  `connect_url_issued` at 07:01:51 UTC, then `no_new_integration` at
  07:02:46 with no `return` line, so the connection service never sent them
  back. PostDee does not pass the connection service's `onboarding` option,
  so the page is its default Instagram Login on instagram.com.
- The Instagram connect guide's second line now says to sign in with the
  Instagram username and password, not through Facebook, because that page
  can get stuck. The notice after an Instagram attempt without an account
  now says to connect again that way and, for a forgotten password, to tap
  Forgot password on that page. Threads keeps the 2026-12-13 lines (its
  sign-in page was not seen to offer Facebook).
- Copy in `lib/core/localization/postdee_copy_instagram_sign_in.dart` (all
  seven languages); wording in `instagram_sign_in_help.dart`.
  `postDeeThaiCompounds` gains "ลืมรหัสผ่าน", "รหัสผ่าน" and "มืออาชีพ",
  which the notice split at 393 dp or at 360 dp with 1.3x text.
- Tests: `test/connections_instagram_sign_in_hint_test.dart` (new Thai and
  English wording; the words stay whole at 393 dp and at 360 dp with 1.3x
  text in the Anuphan font).
- Not checked on a device or with a real Instagram account; customers get
  it with the next store build and website upload.

## AI caption wait art in the separate caption boxes (2026-12-14)

- Owner request 2026-12-14: while AI wrote separate captions (one per
  channel) there was no moving picture, only the small spinner beside
  "รอสักครู่". The moving art from 2026-11-16 (the clip being scrubbed, then
  lines written with a caret) showed only in the empty main caption field,
  which separate captions hide (2026-12-11). The owner looked at a sample of
  three options (`artifacts/motion-samples-2026-12-14` on the owner's
  machine) and picked option 1: the same art inside the channel boxes.
- While AI writes, each channel box it is writing shows that art on its text
  rows, for a single post and for every part box of a split clip set. The
  box's own text fades out while the art plays and comes back when the wait
  ends (before the result sheet opens, so "กลับไปเขียนเอง" leaves the text as
  it was); the text is only hidden, never changed. The label floats and an
  empty box drops its hint. The box keeps its size: the art writes three
  lines in a three-row box (`AiCaptionWaitArt.lineCount`, from the overlay's
  measured rows; the main field still gets four), and the clip fits those
  rows. A split set's part boxes start 250 ms apart
  (`AiCaptionWaitArt.partStagger`).
- A box AI's answer would not change shows no art: a channel AI is not
  writing (switching the channel menu to one keeps the spinner moving), and in
  a split set a part already sent or a part box the seller wrote themself.
  Beside any art on screen the status row's mark stands still, as before.
- Reduced motion shows three still lines with no frames scheduled. No new
  wording; credits, cancelling, the request and the result sheet are
  unchanged. Files: `ai_caption_wait_art.dart` (line count, delay, rows from
  the field), `platform_caption_fields.dart` (`aiWaitStage`,
  `aiWaitPlatforms`, `aiWaitDelay`, `animateAiWait`),
  `uploader_caption_controls.dart`, `uploader_clip_group_composer.dart`.
  Tests: `ai_caption_wait_art_test.dart`, new
  `platform_caption_fields_wait_test.dart`, `uploader_ai_caption_wait_test.dart`
  (the old "per-channel captions keep the spinner" test now expects the art),
  `uploader_clip_group_submission_test.dart`. App only; no API or website
  change. Not seen on a phone yet.

## Help for connecting Instagram and Threads (2026-12-13)

- Owner question 2026-12-13: Instagram and Threads feel hardest to connect.
  The Production `Social connection trace` lines show TikTok and YouTube
  connecting every time, but every Instagram (3) and Threads (2) attempt
  from 2026-12-10 to 2026-12-13 ended `connect_url_issued` then
  `no_new_integration`, with no `return` line: the seller stopped on
  Instagram's own pages and the connection service never sent them back.
  Connect channels said nothing in that case. Those pages open in a browser
  (Android Custom Tab, iPhone sign-in sheet, a new tab on the website),
  where most sellers are not signed in to Instagram, and Instagram connects
  only a professional account; Threads signs in with Instagram and needs a
  Threads profile. Which page each seller stopped on is not known.
- The Instagram and Threads connect guides now carry a quiet amber note
  under the three steps (`connect-guide-instagram-sign-in-note`): Instagram
  says a personal account cannot connect and switching to a professional
  account is free in the Instagram app's settings; Threads says the
  Instagram account needs a Threads profile, made in the Threads app; both
  say to have the Instagram password ready because the page may ask to sign
  in again.
- When an Instagram or Threads attempt comes back without an account that
  can post, Connect channels shows a notice under the summary card
  (`connections-instagram-sign-in-hint`): not connected yet, the same
  account need, and "if signing in fails, tap Forgot password on that page,
  then connect again". It works like the YouTube channel notice: a failed
  link (`SOCIAL_CONNECTION_FAILED`) shows it too and keeps the channels and
  the attempt; on the website only "เชื่อมต่อเสร็จแล้ว" shows it, not a
  glance back at the tab; the next connect, or a refresh that connects the
  account, clears it. Facebook and TikTok keep their quiet return, and a
  failed Facebook or TikTok link keeps "ตรวจสอบช่องทางไม่ได้".
- Code: `instagram_sign_in_help.dart` (shared wording),
  `connections_instagram_sign_in_hint.dart` (part of
  `connections_screen.dart`), `connect_guide_sheet.dart`, copy in
  `lib/core/localization/postdee_copy_instagram_sign_in.dart` (Thai inline,
  English, Vietnamese, Filipino, Japanese, Spanish, Portuguese).
  `_connectAttemptErrorMessage` moved unchanged to
  `connections_attempt_errors.dart` so `connections_screen.dart` stays under
  its 3,000-line budget. The Instagram guide's step 2 broke "ครีเอเตอร์" as
  "หรือค / รีเอเตอร์" at 393 dp, so the word joins `postDeeThaiCompounds`.
- Tests: `test/connections_instagram_sign_in_hint_test.dart` (guide notes,
  the notice for both channels, the failed link, Facebook and TikTok
  unchanged, English, Japanese, a 360 dp phone at 1.3x text, the website's
  two checks and Channels page). `connections_youtube_channel_hint_test.dart`
  now uses Facebook as its "other channel".
- Not checked on a device or with a real Instagram or Threads account;
  customers get it with the next store build and website upload.

## Calendar account card for Pro and Business plans not paid for (2026-12-13)

Branch `claude/calendar-card-trial-plans`. On the owner's POCO (build 2025)
the Calendar showed no account card on a Business plan given from the admin
console: round 1 showed it only to a member who may buy now, and a plan not
bought in the store cannot buy accounts (`TRIAL_ONLY`). The owner asked for
every Pro and Business member to see it ("แก้เลย").

- **Calendar.** With one account that cannot buy, the calendar also reads
  `GET /billing/extra-account-sets` with the sets (`loadExtraAccountSets`).
  When the reason is `TRIAL_ONLY` and the plan in use may hold more accounts
  (`maxBoughtSets > 0`, Pro or Business), the card shows and "เลือกบัญชี"
  ends with "ซื้อแพ็กเกจก่อน แล้วซื้อบัญชีเพิ่มได้" and the line
  "แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้" (key
  `calendar-account-set-plan-first`). On the phone it opens the plans
  (`CalendarScreen.onOpenPlans`, default the plans page) and reads the
  accounts again on return; the website says plans are bought in the mobile
  app. A Starter trial, Basic, Starter, closed sales or a failed read show
  no card, as before. The code moved to `calendar_account_offer.dart`.
- **Connect channels.** The same member's sheet row read "สมัคร Pro
  ขึ้นไปเพื่อซื้อบัญชีเพิ่ม" on Business; it now carries the same two lines
  (`extraAccountsNeedPaidPlan` in `account_set_picker.dart`).
- Tests: `calendar_account_sets_test.dart` ("a plan that may hold more
  accounts but was not paid for") and `connections_extra_sets_test.dart`.
  Not checked on a phone yet.

## PostDee's own clip picker on Android, like TikTok's (2026-12-13)

Branch `claude/in-app-clip-gallery`. The phone's own picker mixes in clips
kept only in Google Photos, which download before PostDee can use them, and
its "กำลังเตรียมสื่อที่คุณเลือก" dialog cannot be reworded by an app. The
owner asked for PostDee's own picker, "คล้ายๆแบบ TikTok แต่...ธีมของเรา",
and to send it for Google's review, after being told Google Play allows the
video permission only when the system picker is not enough for the app's
core function, so a rejection is likely.

- **The grid.** "เลือกวิดีโอ" (Create post) and "add clip" (clip editor)
  open `ClipGalleryScreen` (`features/uploader/clip_gallery/`): the phone's
  videos, newest first, four per row with the length on each, a tap marks
  one (green frame and check) and "ถัดไป" takes it; the title is an album
  menu (`showPostDeeSheet`). It lists only videos stored on the phone
  (MediaStore), so nothing has to download. The chosen video goes through
  the existing copy into the app (`AndroidClipPicker.pickWithGallery`).
- **The phone's picker stays.** "เลือกจากที่อื่น" in the top bar opens it,
  for a clip kept only online. A member who refuses access gets "อนุญาต"
  (or "เปิดการตั้งค่า" once Android stops asking) and the same way out.
  Android 14+ "select photos and videos" access shows a line saying PostDee
  sees only the allowed clips, with "เลือกคลิปเพิ่ม".
- **Native side.** `ClipGallery.kt` (through the clip picker channel):
  `galleryAvailable`, `galleryAccess`, `requestGalleryAccess`,
  `openAppSettings`, `galleryAlbums`, `galleryVideos`, `galleryThumbnail`
  (256 px stills cached in `cache/gallery_thumbs` by media id).
- **Which builds have it.** The permission (`READ_MEDIA_VIDEO`,
  `READ_MEDIA_VISUAL_USER_SELECTED`, `READ_EXTERNAL_STORAGE` up to Android
  12) is in the Staging manifests (`src/debug`, `src/profile`). A store
  build gets it only when built with
  `ORG_GRADLE_PROJECT_postdeeClipGallery=true` (`src/clipGallery`), so an
  ordinary Production build keeps the phone's picker until Google approves
  the declaration (`docs/PLAY_STORE_LISTING.md` §6.2). Without the
  permission `galleryAvailable` is false and nothing changes. iPhone and
  the website pick clips as before.
- Copy in all seven languages (`postdee_copy_clip_gallery.dart`).

Tests: `clip_gallery_screen_test.dart`, `android_clip_picker_gallery_test.dart`
(including the manifest switch).

## Calendar account card for members who can buy more accounts (2026-12-13)

Branch `claude/calendar-account-card`. The owner asked that a Pro or Business
member see on the Calendar that each account can be looked at on its own, and
that new customers learn from the plans what an extra account gives. They
approved a mockup and asked for the account picker to look like Connect
channels' ("เหมือนเชื่อมต่อช่องทาง"). This is round 1; a separate store link
per account (round 2) needs an API and database change and is not here.

- **Calendar.** The account card (number, name, channel logos, "เปลี่ยน ▾")
  also shows with one account while the member may buy another
  (`SocialConnectionList.extraSetsPurchasable`), not only with two or more.
  With one account the calendar still shows every post. While the member may
  buy, the "เลือกบัญชี" sheet ends with "ซื้อบัญชีเพิ่ม" and the line
  "แต่ละบัญชีมีช่องทางและปฏิทินโพสต์ของตัวเอง" (key
  `calendar-account-set-buy`). On the phone the row opens Connect channels
  with its purchase sheet already open (`CalendarScreen.onBuyMoreAccounts`
  from the shell, `ConnectionsScreen.openExtraSetsOnStart`), and the
  calendar reads the accounts again when the member comes back. The website
  calendar shows the same card and its row says to buy in the mobile app.
  Starter and Basic members with one account see no card, as before.
- **Connect channels.** The sheet's "ซื้อบัญชีเพิ่ม" row carries the same
  second line. Opened to buy, the purchase sheet opens once, after the first
  answer shows the member may buy; a member who cannot buy just sees the
  screen.
- **Plans page.** Under "ซื้อบัญชีเพิ่มได้ N บัญชี" on Pro and Business:
  "แต่ละบัญชีมีช่องทาง ปฏิทินโพสต์ และสถิติโพสต์ของตัวเอง" while post stats
  are on, otherwise the line without stats (key
  `paywall-plan-feature-detail-<plan>`). Starter's "cannot buy" row has none.
- **Website front page.** Pro and Business get a last line: buy up to 1 (5)
  more accounts, each with its own channels, post calendar and post stats,
  in all seven languages (`plan.pro.6`, `plan.business.6`).
- Tests: `calendar_account_sets_test.dart` ("buying more accounts from the
  calendar"), `connections_extra_sets_test.dart`, `paywall_business_test.dart`
  and `web_front_page_test.dart`. Not checked on a phone.

## The Google Photos mark stays on the clip card (2026-12-13)

Branch `claude/google-photos-mark-stays`. The owner did not see the
"Google Photos" mark from 2026-12-10 on the POCO. A device check (Play build
2023, a 2:22 clip kept only in Google Photos) showed the detection works, but
the system photo picker downloads such a clip behind its own dialog
("กำลังเตรียมสื่อที่คุณเลือก", about 8 s for 129 MB) before it answers, so
PostDee's preparing card with the mark lasted only 1-2 seconds. The owner
asked for the mark to stay ("แก้เลย"). The picker's own dialog cannot be
reworded by an app.

- The clip step's card keeps the same white mark (cloud and "Google Photos",
  or "Online clip") under the clip's name once the clip is ready
  (`UploaderClipSourceMark`, key `uploader-video-preview-source`). The
  composer remembers the source with the copied file's path
  (`_pickedClipSource`), so the mark shows only while that exact file is the
  post's clip: picking another clip, an edit that makes a new file, or
  opening a draft shows no mark. Clips on the phone still have no mark.
- Not changed: the mark is not saved in drafts, and the picker grid itself
  (Google's screen) cannot carry marks.

Tests: `uploader_cloud_clip_test.dart` (ready card keeps the mark, phone clip
has none, changing to a phone clip removes it, English and Japanese labels).

## Create post: each channel's settings before the clip, all five channels (2026-12-13)

Branch `claude/channel-settings-before-clip`. The owner saw Create post move
from the channels step to the clip step while TikTok still had no "who can
view" (the remembered Direct Post applied on the way out, and its question
waited for review) and asked: "อยากให้ต้องเลือก...ให้มันเรียบร้อยก่อนถึง
จะไปคลิปต่อได้ทุกแอปเลยทั้ง5แอป".

- **Channels Next asks each channel.** After the channels check and the
  remembered settings, the first chosen channel still missing one of its own
  answers opens in its settings sheet on the channels step; saving checks
  the next one. Closing a sheet unsaved stays on the channels step with that
  channel's notice. The header leaves the channels the same way.
- **What is asked there** (`PlatformPublishSettings.channelStepMessage`):
  TikTok Direct Post's who can view (and no "only me" with another brand's
  promotion), YouTube's made-for-kids and AI answers (a typed title must be
  valid; the automatic one follows the caption), Facebook's publish or Page
  draft. Instagram and Threads have nothing that must be answered.
- **Still asked at review:** TikTok's music and Branded Content agreements
  and fresh account details cover the clip and caption, so before a clip is
  chosen the TikTok sheet on the channels step hides those boxes and says
  they come at review, where TikTok's sheet opens again with who can view
  kept. With a clip already chosen (a draft, post again, or back on the
  channels step) it asks them there as before. YouTube's title from the
  caption is checked at review too. Older tests that leave the channels step
  answer its sheets through `answerChannelSettingsSheets`.
- **First clip keeps the answers.** Picking the post's first clip no longer
  resets the per-clip settings (it did, because the clip used to come
  first); a different clip later still clears TikTok's per-clip choices.
- The channel rows' summaries follow the channels step's answers ("โพสต์ตรง ·
  เฉพาะฉัน", YouTube's visibility), and the header's channels check mark
  needs them. The clip set composer and the saved clip set editor still ask
  their parts' settings at review.
- New copy in all seven languages: the TikTok sheet's "คุณจะยืนยันเงื่อนไข
  ของ TikTok ตอนตรวจทาน หลังเลือกคลิปและเขียนแคปชั่นแล้ว"
  (`postdee_copy_tiktok_agreement_at_review.dart`).

## Edited clips and chosen covers survive Android's cache purge (2026-12-12)

Branch `claude/edited-clip-survives-purge`. PR #653 moved picked clips out
of Android's cache after the low-storage purge deleted them mid-post on the
shared Pixel_8 (`/data` about 95% full, a purge about once a minute). Its
review named the clip editor's exports as the same gap.

- **Edited clips.** Every clip editor or preview-scissors export was
  written under `Directory.systemTemp` (`code_cache` on Android), and
  Create post kept that file as its clip until a save copied it into the
  draft. A purge in between lost the edit; the seller saw "ไฟล์คลิปใน
  เครื่องหายไป เลือกคลิปเดิมอีกครั้ง" and had to edit again. Exports now
  live in the app support folder (`clip-edit-work/postdee-clip-edit-*`),
  which Android never purges.
- **Chosen cover.** The cover the seller picks (and the clip's preview
  poster, made by the same processor) was in `code_cache` too, and the
  draft save inside Save and Post refuses a missing cover file ("Cover
  image is unavailable."), so a purge made both fail. Covers now live in
  `cover-work/postdee-cover-*` in the app support folder.
- **Leftovers are still removed.** The app now removes its own leftovers,
  as the split work already did: before the next export (or cover), a
  folder an earlier app run left untouched for 24 hours is deleted. A
  folder this run made is never deleted that way, nor is an export holding
  a clip being edited again. A replaced edit or cover is deleted at once,
  as before. Because Android no longer clears these folders, Create post
  also looks for such leftovers once per app run when it opens, so an
  edited clip does not stay forever when the seller never edits again.
  The shared rule is in `kept_work_directory.dart`, which the split work
  (`createClipSplitWorkDirectory`) now uses too.
- **Left alone.** Short-lived work files (caption audio and previews,
  frame stills, cover strips) stay in the cache. So do the send's prepared
  files: a send already checks them and makes them again when they are
  gone. Android clears `code_cache` on an app update, so old exports there
  need no clean-up.
- **No new text.** Nothing the seller reads changed.
- **Tests.** `clip_edit_export_test.dart` (new group "in the app support
  folder": the export lands there, a stale export from an earlier run is
  removed, this run's export stays however old, an export holding the
  clip being edited stays, opening Create post sweeps once per run) and `cover_image_processor_test.dart` (the
  cover lands in `cover-work` and is removed with its result; stale
  covers from an earlier run go, recent, this run's and other folders
  stay). `clip_split_work_directory_test.dart` still passes unchanged.
- **Not checked on a phone.** No APK was built and nothing was installed
  on the shared Pixel_8.

## Picked clips and paid AI captions survive Android's cache purge (2026-12-12)

Branch `claude/picked-clip-survives-purge`. Seen while measuring AI caption
cost on Staging 12326 (record PR #651): on the low-storage Pixel_8 (/data
about 94% full) Android's `DeviceStorageMonitorService` empties every app's
cache about once a minute ("Failed to free ... on storage device at /data").
`ClipPicker.kt` copied each picked clip into `cache/picked_clips`, so the clip
vanished while the seller was still writing. Budget phones with nearly full
storage hit the same purge, and so does "Clear cache" in the phone's settings.

- **What sellers lost.** Asking AI after a purge said "ไม่พบไฟล์วิดีโอในเครื่อง".
  A purge during the AI request: the server answered and charged (Staging
  trace 21:31:22 UTC, credit 361 → 360), but no choices showed and an earlier
  "AI วิเคราะห์คลิปไม่สำเร็จ …" note stayed. A purge while the choices were open:
  "ใช้แคปชั่นนี้" closed the sheet and left the box empty (Smart, 2 credits,
  21:23:46 and 21:08:01 UTC). Saving a draft said "เลือกวิดีโอจากเครื่องก่อนบันทึกร่าง".
- **Cause of the lost captions.** An AI answer is matched to its clip by the
  clip file's time and size (`_captionInputContext`, `_captionInputFit`). With
  the file gone the match failed, and the answer was dropped without a word.
- **Fix, native.** Copies and stills now live in `files/picked_clips` and
  `files/picked_clip_thumbnails` (`PickedClipCache.inAppFiles`), which Android
  never empties to free storage. The start-up cleanup still deletes copies
  from earlier runs (#433) and now also deletes the old `cache/` folders
  earlier builds left (`PickedClipCache.removeFromCache`). Drafts keep their
  own copy under `files/publish-drafts`, so drafts from earlier builds are
  untouched.
- **Fix, app.** A clip file that vanished since it was last read keeps its
  last-read time and size for that match (`uploader_clip_file_gone.dart`),
  so an answer already paid for still shows and applies. A new answer clears
  the earlier "AI could not analyse" note. With the clip file gone, saving a
  draft, asking AI or sending says "ไฟล์คลิปในเครื่องหายไป เลือกคลิปเดิมอีกครั้ง
  ข้อความที่เขียนไว้ยังอยู่" (all seven languages); choosing the clip again keeps
  the text.
- **Checks.** New `uploader_caption_missing_clip_test.dart` (6, all failed
  before the fix) and 4 new cases in `PickedClipCacheTest.kt` (11 pass).
  `/code-review medium`: no Important findings.
- **Pixel_8.** Profile APK 12327 (`--build-number=8327`, x86_64) from
  57a9b43c (this branch merged with main acbe606d), SHA-256
  729220bbd0b9bfbbb1a29ec4af7e9b94e655f380200d6c8a0f7e1267f5014df3, installed
  with the guarded updater over 12326 (owner OK'd the storage-reserve trick
  again; restored to null), UID 10197, draft JSON fingerprint unchanged.
  The picked 1-minute clip landed in `files/picked_clips` and was still there
  after the purges at 22:32:48, 22:33:49 (during a Standard caption request;
  the choice sheet showed) and 22:34:49 GMT (with the sheet open; "ใช้แคปชั่นนี้"
  filled the box). The draft then saved (23 drafts; this test draft is left
  in the list). Nothing posted.
- **Not done.** A clip edited with the clip editor or the preview's scissors
  still lives in `code_cache/postdee-clip-edit-*`, so a purge can still delete
  it (pre-existing). Copies made during one long app run stay until the next
  start: Android can no longer reclaim them, so a phone that is already full
  answers "phone full" on the next pick instead of losing a clip mid-post.

## Profile picture on the phone, and a TikTok-like cover preview (2026-12-12)

Branch `claude/profile-photo-preview`. Owner request after seeing build
12326 on the Pixel_8: the cover picker's "พรีวิว" should look like TikTok's
(the member's profile picture and name above the grid), and members should
be able to set a profile picture on "แก้ไขโปรไฟล์" that the preview follows.
The owner chose to keep the picture only on the device ("เก็บแค่ในเครื่อง").

- **Profile picture.** Tapping the avatar or "เปลี่ยนรูปโปรไฟล์" on
  "แก้ไขโปรไฟล์" opens the photo picker, then the store link's circle crop
  worded for a profile picture (`LinkInBioLogoCropDialog(profilePicture:
  true)`); with a picture set, a sheet offers a new one or "ลบรูปโปรไฟล์".
  The picture is kept at once (apart from "บันทึก"), as a PNG of up to 512 x 512 and
  at most 512 KB per account: a file under the app's support folder on a
  phone (named by a hash of the account id), the browser's storage on the
  website (`profile_photo_store.dart`). It is never uploaded, so a new
  phone, a reinstall or another browser starts without it. Deleting the
  account removes it with the profile draft.
- **Where it shows.** `ProfileAvatar` (`profile_avatar.dart`) follows the
  store, so the Account card, the Home avatar, the website's sidebar and
  Account page, "แก้ไขโปรไฟล์" and the cover preview change at once;
  without a picture each keeps its initial or person circle.
- **Cover preview.** The picture (88 dp) and the display name sit above one
  edge-to-edge grid row whose first 3:4 tile is the cover; the grey
  placeholder tiles and the trim note are gone (the picker's dimmed bands
  still show the trim).
- **Legal documents.** Unchanged: the picture never leaves the device.
  The privacy policy's list of device-only data does not name it yet.

## Cuts, renders and smaller uploads made while the caption is written (2026-12-12)

Branch `claude/vigorous-napier-80643a`. The owner felt posting was slow:
choices on the clip step that change the video (trim to fit, "เลือกช่วงเอง",
a landscape clip fitted or filled to 9:16, a source above 1080p) were only
saved, and the phone cut and rendered them after Post ("กำลังตัดคลิป...").
On budget phones a 1080p render of 30 s takes 15-27 s and an exact 60 s
cut 26-79 s (`docs/DEVICE_BENCHMARK.md`).

- **What changed.** On Android, once the seller leaves the clip step, a
  single post whose clip must be cut or rendered has its files made on the
  phone in the background (`uploader_early_render.dart`). Post then uses
  them and mostly only uploads; when the work is still running, the send
  page waits for it and shows its percent instead of starting again.
  Nothing is uploaded before Post (privacy policy promise). A clip that
  goes out as it is gets nothing ahead.
- **AI captions first.** Nothing starts while the AI caption's media is
  being prepared or the AI is writing. Work already running is not stopped
  when the seller taps AI.
- **Only the same files.** Post uses the files only when the account, clip,
  channels, trim, picture fit and TikTok limit are unchanged. Any change on
  the steps deletes them at once; another clip, another post, another
  account or closing the composer deletes them too. If anything fails, the
  send prepares as before.
- **Smaller uploads.** After those files are made, a main file that would
  be uploaded at a phone camera's rate (about 17-20 Mbps for 1080p30) is
  encoded again at the recommended upload rate (8 Mbps for 1080p up to
  30 FPS, 12 Mbps above), so the upload is about half as big
  (`uploader_early_shrink.dart`, owner approval 2026-12-12). The picture is
  compressed twice (by the phone, then by the platform, as every upload
  is), which is hard to see at these rates. Post never waits for it: if the
  smaller file is not ready, the usual file goes out at once and the
  unfinished one is deleted, so posting is never slower than before. Clips
  near or below the target rate, HDR, above-1080p and squeezed clips stay
  as they were; each destination's own checks still decide which file it
  takes.
- **Paused in other apps.** Nothing renders ahead while the seller is in
  another app: Android may end PostDee in the background, and the Media3
  crash guard (PR #645) turns the fast engine off for a phone after two
  runs that ended mid-render. A cut or render still running is deleted and
  starts again on return; the usual files already made stay.
- **Unchanged.** The website, iPhones and clip sets still prepare at Post.
- **Checks.** New `test/uploader_early_render_test.dart` (22 tests: reuse at
  Post, Post during a running cut, the clip moving into the draft folder,
  channel and fit changes, no work for a passthrough clip, waiting for AI
  caption media and for the AI, old work stopping before new work, the
  clip editor stopping it, deleted files on close; and for smaller uploads:
  a whole clip, Post before the smaller file is ready, a trimmed part,
  TikTok's file, a clip near the target rate, closing while it runs, and a
  send that waits for a stopping encode before it renders again; leaving the
  app during a cut and during a smaller encode) and
  7 planner tests in `test/publish_video_plan_test.dart`.
- **Not done.** Not checked on a phone: how fast posting feels, battery and
  heat while the seller types, how the smaller files look on each platform,
  and a phone that kills the app mid-render (its half-made file stays where
  an interrupted send's would). Uploading main while the channels' own
  copies still render was not done.

## Cover picker like TikTok's, with a profile preview (2026-12-11)

PR #640 (main 5b07797d), branch `claude/cover-picker-preview`. The owner
showed the cover picker squeezing a landscape test clip (all colour bars
visible, a circle drawn as a tall oval) and asked for a picker like
TikTok's, with a "พรีวิว" button.

- **Cause of the squeeze.** The picker drew the player at the size it
  reports, which is the stored shape. A clip stored 1080x2400 with a 400:81
  pixel ratio (a landscape game recording) showed upright and narrow, while
  the saved cover (square-pixel filter, middle 9:16 cut) was right: the
  seller saw something other than the cover they got. #629 had fixed the
  full-screen preview the same way; the picker was missed.
- **Fix.** The composer passes the clip's square-pixel shape
  (`CoverEditorRequest.pictureAspectRatio`, from `_clipPictureAspectRatio`)
  and the picture fills the 9:16 box from the middle, the same cut as the
  saved cover. A split-set part has no shape passed (parts are made in
  square pixels since #623) and keeps the player's size.
- **TikTok-style picker.** The slider is a strip of ten 9:16 stills with a
  green window over the chosen frame (`cover_frame_strip.dart`); the same
  slider lies over it unseen, so taps, drags, screen readers and keyboards
  work as before. Stills are read by FFmpeg in square pixels with one
  keyframe seek each (`cover_frame_stills.dart`), one at a time after the
  player opened. The 1/8 at the top and bottom that a 3:4 profile tile
  leaves out is dimmed, and "พรีวิว" opens a profile grid mock with the
  cover as its first tile and a note that TikTok and Instagram trim a little
  (`cover_profile_preview_screen.dart`). Both only when TikTok or Instagram
  is among the channels. No cover text or uploaded image (retired
  2026-11-14).
- **Other.** `_openCoverEditor` moved from `uploader_screen.dart` to
  `uploader_cover_editor.dart`. New copy in all seven languages.
- **Checks.** New `cover_editor_profile_preview_test.dart` and
  `cover_frame_stills_test.dart`; local CI on head c42c89e5 (Actions
  blocked): API 6,914 passed, Flutter 10,414 passed, analyze clean.
- **Not done.** Not checked on a phone. The clip editor's own strip stills
  still ignore the pixel ratio (pre-existing).

## Media3 fallback progress tests wait on reports, not time (2026-12-11)

Branch `claude/quirky-brattain-a45c78`. "FFmpeg after Media3 is announced as
render 2 and counts from 0" in `test/tiktok_video_preparer_media3_test.dart`
failed in a full `flutter test` run and once in three runs alone; "without
onAttempt, progress never goes back after a fallback" had failed in an
earlier full run.

- **Why they flaked.** The fake FFmpeg wrote one progress line every 20 ms
  and expected the preparer's 2 ms poll to read each one before the next
  and before the render ended. On a busy machine two lines were read
  together, or the last ones were never read before the watch stopped, so
  a shown value went missing (0.1 then 1.0). The fake Media3 also sent a
  "late" report on a 5 ms timer, which could land while the preparer was
  still deleting the failed Media3 file.
- **Tests.** The fake FFmpeg now writes the next line only after the
  preparer has shown the last one, and the late Media3 report is sent when
  FFmpeg starts. A new test sends a Media3 report while its file is being
  checked.
- **App fix.** That new test showed a real gap: a Media3 progress report
  arriving after its render answered, while its file was checked or deleted,
  was still shown, so the bar could jump (to 95%) before the FFmpeg render
  and, without attempt announcements, hold there. `_tryMedia3` now passes on
  Media3 progress only until the render answers.
- **Not done.** Not checked on a phone (progress display only).

## Typing a missing caption keeps the keyboard (2026-12-11)

Branch `claude/caption-banner-keeps-focus`. Found on Pixel_8 (Staging 12324)
while checking the day's work: with separate captions on and a channel's
caption empty, Next shows the red "เพิ่มแคปชั่น Instagram Reels ก่อนโพสต์".
Typing the first letter in that box removed the notice, and the box lost its
keyboard, so only one letter went in. It happened on a single post and on a
split clip set.

- **Cause.** A step's list keeps its rows by position unless a row has a
  key. The red notice is a row above the caption, so when it went away every
  row under it moved up one place, and the caption card's row was rebuilt as
  a new one.
- **Fix.** The caption card row (single post) and the set's caption row now
  carry keys (`uploader-caption-card-row`, `uploader-composer-caption-row` in
  `uploader_screen.dart`), so the list keeps them the same boxes when a
  notice above comes or goes. Nothing on screen changes. (A first try that
  put every notice in one shared row moved the list by 12 px and broke
  `uploader_video_english_test.dart`, so it was dropped.)
- **Tests.** `test/uploader_notice_keeps_focus_test.dart` (single post) and
  "typing an empty part caption keeps the keyboard" in
  `test/uploader_clip_split_test.dart` (split set); both failed before the
  fix.
- **Not done.** Not checked on a phone yet.

## Scissors on split parts removed (2026-12-11)

Branch `claude/remove-split-row-scissors`. After seeing the scissors on each
part of "คลิปที่แบ่งไว้" in Staging test build 12324, the owner decided they
are not needed: a seller who wants to cut a part already does it while
splitting ("ปรับ" on each part of the split screen). The scissors, the
editor's length-limit mode and the part-video save they used are removed
(PR #634 reverted). The list of parts stays as it was before, in
`uploader_clip_group_parts.dart`. Tests for the removed code went with it;
the split, clip editor and composer suites still pass.

## EP instead of part numbers in split set captions (2026-12-11)

Branch `claude/split-ep-in-caption`. The owner asked whether "(ตอน 1)" goes
into the real post and whether a customer can remove it: it did, added at
send, and it could not be removed. Their decision: drop the automatic
number, and let AI put "EP 1", "EP 2" into each part's own caption, where
the customer can edit or delete it, with the style memory remembering a
deletion.

- **Nothing added at send.** A part posts exactly what its draft says; the
  review shows it as it posts. A part an earlier build (Staging 12321-12323)
  sent with its number is still found by the receipt lookup.
- **EP in each part's field.** When AI writes the set's caption, separate
  captions turn on and each part's text starts with "EP 2 <the AI's line for
  that part>", then the channel's caption. The main caption gets no EP.
  Undo goes back to one caption and the earlier text.
- **Remembered.** Deleting EP from every part, then going to review, saves
  "no EP" for the account on this phone; the next AI caption leaves EP out
  and keeps the line. Typing EP back into every part saves it on again. The
  existing style memory would not have done this: it keeps whole captions
  as examples for the AI, and EP is put in by the app, not the AI.
- **Tests.** `test/uploader_clip_group_submission_test.dart` ("part
  captions"), `test/caption_episode_memory_store_test.dart`,
  `test/clip_part_openings_test.dart`, `test/clip_group_review_compact_test.dart`.
- **Not done.** Not checked on a phone.

## A small switch beside a landscape clip, and previews that are not squeezed (2026-12-11)

Branch `claude/landscape-fit-switch`. On APK 12322 the owner found the card
under a landscape clip ("คลิปนี้เป็นแนวนอน" with two large tiles) too big
and in the way, and picked mock-up "C" from three: a small vertical switch
beside the clip. They also asked that the full-screen preview open in the
chosen look from the start.

- The card is gone. A landscape clip gets `PictureFitSwitch`
  (`picture_fit_switch.dart`) on the right of the clip card, which stays in
  the middle (`_withPictureFitSwitch` in `uploader_picture_fit.dart`; a
  very narrow screen shrinks the switch). The top end is the whole picture
  (the default), the bottom end fills the screen; each end draws the clip's
  own first frame that way, never a chosen cover. The knob slides to the
  chosen end, whose name is written under the switch. A tap on an end or a
  drag up or down changes it, and the clip card follows at once. The old
  heading and question are now the switch's spoken label, so no new copy.
- The full-screen preview ("ดูคลิป" and the review's "พรีวิว") gets the
  clip's square-pixel shape (`PostVideoPreviewScreen.pictureAspectRatio`).
  The player reports a clip with non-square pixels in its stored shape: a
  400:81 clip stored 1080 x 2400 played squeezed upright in both choices on
  12322. It now shows landscape with black bars, or its middle filling
  9:16, from the first frame. Ordinary clips looked right and still do.
- **Tests.** `clip ratio` in `test/posting_readiness_ux_test.dart` (the
  switch sits right of the centred card, whole by default, tap and drag,
  translations through its spoken label) and the non-square case in
  `test/post_video_preview_screen_test.dart`.
- **Not done.** A part of a split set still previews in the player's shape
  and without the fill (`clip_group_review_screen.dart`).

## Scissors on each split part (2026-12-11)

Branch `claude/split-row-scissors`. The owner asked for scissors on each
part in "คลิปที่แบ่งไว้" on a split set's clip step, like the scissors on the
full-screen preview, so a seller can still edit a part (or add clips to it)
after the split, and the new file is made as soon as they finish.

- Each part's row has scissors (phones only, where the clip editor exists).
  They open the same clip editor on that part's own file. The editor shows
  the fit line for the part's channels ("พอดีกับ YouTube Shorts (ไม่เกิน
  2:59.5)") and refuses Next while the edit is too long or too short, so an
  added clip cannot push a YouTube Shorts part past its limit.
- Any change, a plain trim included, is exported when the seller taps Next,
  and the new file replaces only that part's video. The caption, channels,
  account set, the other parts and the original clip stay. A cover chosen
  for that part, and TikTok's checks of the old file, are dropped; the toast
  says to choose the cover again when there was one.
- A part that may have been sent has no scissors. Closing the editor changes
  nothing. While the new file is saved the row shows a spinner.
- The review step still shows the part's original time range from the
  split, not the edited length.
- **Tests.** `test/clip_editor_screen_test.dart` ("a part of a split clip
  set"), `test/clip_group_draft_edit_test.dart` (the part video save) and
  `test/uploader_clip_split_test.dart` ("scissors on each split part").
- **Not checked on a phone yet.**

## Separate captions: the channel menu follows the post, and boxes wait for AI (2026-12-11)

Branch `claude/caption-channels-lock-while-ai`. Two owner requests on the
caption step with separate captions per channel on:

- The "ช่องทาง" menu above the caption box listed all five caption channels.
  It now holds the post's own caption channels, in the same order as before;
  before any channel is chosen it holds the connected ones, and only with
  nothing connected all five. "เลือกช่องทางให้ AI เขียน" (PR #628) uses the
  same list, so it also falls back to the connected channels. When the
  channel last shown is not in the post, the menu opens on the post's first
  channel. Captions already written for a channel the post no longer has
  stay in the draft and come back if that channel is chosen again.
- While AI writes separate captions, the caption boxes cannot be typed in
  (read-only), on a single post and in a split clip set. Typing into one
  used to make the app throw the AI's result away when it arrived, so the
  seller saw no captions. The menu still switches channels, and Cancel
  still stops the AI. The one shared caption box (separate captions off)
  is unchanged: typing there during the wait still keeps the seller's text
  and drops the AI result, with a notice saying so.
- Two older tests typed into a box while AI wrote; they now check the box
  is locked and that the result arrives. New tests:
  `test/uploader_caption_channel_menu_test.dart` and a split-set case in
  `test/uploader_clip_group_submission_test.dart`.

## Cancel while a clip set is sent (2026-12-11)

Branch `claude/set-send-cancel`. The owner asked for a way to cancel an
upload, to go back and fix something. A single post already had Cancel on
the send page until PostDee starts creating the post. A clip set, sent on
the same page since 2026-12-02, had none: `_sendClipGroupOnPublishScreen`
gave the page no `PublishCancellation`, so it read "this step cannot be
cancelled".

- **Cancel for sets.** The set's send page now has Cancel while a part is
  prepared or uploaded. `_submitSavedClipGroup` passes the same
  `PublishCancellation` to each part's `_createPost` (its upload stops at
  it) and to `ClipGroupSubmission` (no later part starts).
- **Again after each part.** A part's post request commits as for a single
  post, so Cancel hides while it runs; `PublishCancellation.reopen()` brings
  it back once that request has finished, for the next part. A confirmed
  Cancel stays.
- **What stays.** Parts PostDee already received still go out. The sheet
  for a set asks "ยกเลิกการส่งชุดคลิปนี้ไหม" and says so; the parts not yet
  sent stay in the set, and the review says "ยกเลิกการส่งแล้ว…" instead of
  "some did not go through". Copy in all seven languages.
- **Tests.** `test/publish_flow_screen_test.dart` (Cancel returns after a
  part, the set question, `reopen` keeps a confirmed Cancel) and
  `test/uploader_clip_group_submission_test.dart` (Cancel during the first
  upload sends nothing; Cancel after part 1 keeps part 1 and leaves part 2).
- **Not done.** Not checked on a phone; it reaches customers in the next
  Play build.

## Leave the app while a post is sent (2026-12-11)

Branch `claude/background-send-service`. The owner asked whether a member can
leave PostDee while a post uploads; until now the send page said "เปิดหน้านี้ไว้"
and Android, HyperOS especially, could pause or stop the app in the
background, so the upload stalled. The owner approved building it after an
analysis of the options and Google Play's rules.

- **What members see.** On Android the send page now says they may leave the
  app. A silent notification shows the step, the clip set part and the
  percent while PostDee prepares and uploads. When the send ends while they
  are in another app, a notice says PostDee has the post (quiet), or that it
  failed or was stopped (on the alert channel, which pops up); tapping opens
  PostDee where they left it. Coming back to the send page clears it. The web and iOS
  keep the "keep this page open" notice.
- **How.** `BackgroundSendService.kt` is a foreground service of type
  `dataSync` with a partial wake lock, started by the send page
  (`PostDeeBackgroundSend` in `lib/core/platform/postdee_background_send.dart`,
  wording in `lib/features/uploader/publish_background_send.dart`) while it is
  on screen, once per send attempt and once for a whole clip set. The Dart
  preparation and upload are unchanged and keep running in the same process;
  the draft, upload receipt and request ID still protect a send the phone
  kills. The service never restarts itself, stops with the Flutter engine
  (Activity destroyed, task swiped away), releases its wake lock after 2 h at
  most, stops after 30 min without word from Dart, and stops on Android 15's
  dataSync time limit. Updates of a moving percent are sent at most once a
  second.
- **Not covered.** Swiping PostDee away, a force stop or a reboot still stop
  the send (the draft stays and Send is safe to repeat). A member who sets
  HyperOS battery saver to restrict PostDee may still see it stopped.
- **Play Console.** The first store build with this needs the foreground
  service declaration (`docs/PLAY_STORE_LISTING.md`, section 6.1): owner work.
- **Tests.** `test/postdee_background_send_test.dart`,
  `test/publish_flow_background_send_test.dart` (start, progress, notices
  while away, Try again, refusal, web/iOS, seven languages),
  `test/android_background_send_service_test.dart` (manifest, service type,
  time limit, wake-lock ceiling, channel names), and the JVM test
  `android/app/src/test/.../BackgroundSendContentTest.kt`.
- **Not done.** No phone check yet (the device handoff rule applies); HyperOS
  with the screen off and the charger out must be proven on the POCO.

## Simpler caption page for split clip sets (2026-12-11)

Branch `claude/split-caption-cleanup`. The owner looked at a split set's
caption step on APK 12321 and asked to remove the `ใส่เลขตอนในแคปชั่น` switch
and the per-part line fields: the page had too much on it and grew long
when the switch was on. What they want is only that the AI's captions for
the parts do not read alike. They also asked why the main caption stayed on
screen with separate captions on, which used to replace it.

- The switch and the "ประโยคเปิดของแต่ละตอน" card are gone, with their copy
  (`postdee_copy_part_numbers.dart`). Parts always get their numbers; a set
  saved with numbers off gets them back, unless a part may have been sent.
- With one caption for the set, each part still goes out as "(ตอน 2/3)
  <line>" with the shared caption on the next line; the review shows it.
- With separate captions, each numbered part's text is the channel's
  caption under that part's line (`ClipPartNumbering.withOpening`), so the
  part fields differ and the seller can change a line in place. Sending
  then adds only the number, so a changed line is not added twice. Lines AI
  wrote for one caption carry over when separate captions are turned on.
- Undoing an AI caption puts the previous lines back too (this was a known
  gap).
- Separate captions hide the main caption again. Since 2026-11-11 it stayed
  whenever it had text, although each channel posts its own text. The main
  caption keeps its text for when separate captions are turned off, and a
  single post's channel without its own text shows the main caption it
  would be sent with.
- **Tests.** The "part numbers" and "part opening lines" groups in
  `test/uploader_clip_group_submission_test.dart` (no switch, a saved off set
  numbered again, the hidden main caption, lines in separate captions with an
  edit, carried lines, undo), the single-post check in
  `test/uploader_platform_captions_test.dart`, and the layout comparison in
  `test/uploader_clip_group_composer_visual_test.dart`, which again expects
  a set's caption page to lay out like a single clip's.
- **Not done.** No phone check.

## Choose channels for AI: the post's channels, select all, and memory (2026-12-11)

Branch `claude/caption-channel-picker-memory`. With separate captions per
channel on, "สร้างแคปชั่น" opens "เลือกช่องทางให้ AI เขียน", which listed all
five caption channels even when the post went to two, and opened with
nothing ticked each time. The owner asked for three things: show only the
channels chosen for the post, a way to tick them all at once, and remember
what the seller ticked so it is ticked again next time.

- The sheet offers only the post's own caption channels (chosen on the
  channels step, which now comes first and cannot be skipped). A post with
  no channel yet still sees all five.
- Above the channels, "เลือกทั้งหมด" and "ล้างทั้งหมด" as on the channels
  step (`ai-caption-target-select-all`, `ai-caption-target-clear-all`), only
  when more than one channel is offered. A post with one channel opens with
  it ticked.
- Each confirm remembers, per signed-in account on this phone, each offered
  channel's answer (`caption_ai_target_memory_store.dart`, key
  `postdee.caption_ai_targets.v1.<account>`). The next time the sheet opens,
  a channel answered before gets that answer back; a channel never answered
  keeps the post's own choice (nothing, for a new post). A channel the post
  does not have keeps its older answer. A missing or broken preference only
  means nothing is ticked in advance; deleting the account removes it.
- The price line and the credits per use do not change: AI still charges
  once however many channels are ticked.
- Copy reuses "Select all" / "Clear all", already in all seven languages.
- Tests: `test/caption_ai_target_memory_test.dart`. Tests elsewhere use a
  store that remembers nothing (`test/flutter_test_config.dart`).

## Notification permission is asked at the start, not while sending (2026-12-10)

Branch `claude/notification-ask-at-start`. The owner saw Android's "allow
notifications" prompt appear in the middle of sending a post and wants it at
the start instead. Since 2026-11-12 the shell asked through the uploader's
`onPostAccepted`, which fires when the server accepts a post, while the send
screen is still running (for a clip set, while later parts still upload).

- **Asked once at entry.** `PostDeeShell` asks the first time a signed-in
  member reaches the main app on a phone, after sign-in, the age check and
  onboarding (`_scheduleNotificationEntryAsk`; it waits until the onboarding
  flag has loaded, because Home builds while it loads).
  `NotificationEntryPromptStore` in `notification_entry_prompt.dart`
  (notifications feature) keeps a per-phone
  `postdee_notifications_asked_on_entry` flag so later launches do not ask
  again; when storage fails it does not ask. Members updating from an older
  build are asked once on their next launch; Android shows nothing if they
  already allowed or blocked notifications. The website does not ask at
  entry.
- **Never while sending.** The shell no longer passes `onPostAccepted` to
  the uploader. The support chat ask (2026-12-03) and the bell on Home stay
  as the retries.
- **Tests.** `test/postdee_shell_test.dart`: first entry asks once and a
  second launch does not; a failed ask stays quiet; the sign-in screen does
  not ask; onboarding finishes before the ask; the composer has no
  `onPostAccepted`; a scheduled post does not ask.
- **Not done.** Not yet checked on a phone; it reaches customers in the next
  Play build.

## Create post: the channels step cannot be skipped (2026-12-10)

Branch `claude/channels-step-gate`. The owner saw the header on the caption
step with "ช่องทาง" still unfinished and asked that the channels be finished
before the seller can go on ("ให้เลือกตั้งค่าให้เสร็จก่อนถึงจะถัดไปได้"; of the
two choices offered they picked "ห้ามข้าม", leaving each channel's settings
sheet at review). The header let a seller tap "คลิป" or "แคปชั่น" on the
channels step without any check, and the clip step's Next does not look at
the channels, so a post could reach the caption with no channel chosen.

- Single post (`uploader_step_navigation.dart`): tapping a later step in the
  header while on the channels step runs `_channelsLetSellerLeave`, the same
  check the channels step's Next runs (a channel chosen, connected, its
  account known and ready, then this device's remembered channel settings).
  A problem keeps the seller on the channels step with that step's message.
  Review in the header already ran the channels check first. Once past the
  channels, the later steps still move freely among themselves.
- Clip set composer (`uploader_clip_group_composer.dart`): leaving its
  channels step for any later step, by Next or the header, runs the set's
  channels check (`_composerChannelsRefused`), which review already ran. The
  composer's "ช่องทาง" check mark now follows that check: before, it also
  needed every part's channel settings (for example Facebook's Page choice,
  which only review asks), so a fresh set opened on the caption with
  "ช่องทาง" unfinished.
- Tests (`uploader_channels_first_test.dart`): the header cannot skip an
  empty, unknown-account or failed-to-read channels step; removing every
  channel later locks the later steps again; the review gate's no-channel
  case starts from the channels step; a set whose channel is unconnected
  stays on the channels step from the header; a set whose part still needs
  Facebook's Page choice shows "ช่องทาง" done.
- About 990 older tests walk to the clip or caption step through the header
  without choosing a channel. As with the first-time guides,
  `flutter_test_config.dart` sets the test-only
  `debugUploaderChannelsSkippable` (read only inside an `assert`, so release
  builds ignore it) and `uploader_channels_first_test.dart` turns the rule
  back on.
- Not checked on a phone.

## Create-post header no longer speeds up the content after a flick (2026-12-10)

Branch `claude/create-post-scroll-smooth`. A friend of the owner found that
scrolling a create-post step down did not feel smooth where the header
shrinks. Measured frame by frame, a drag was one to one with the finger, but
a flick was not: once the finger lifted, the fling scrolled the step and the
header kept shrinking on top of it, so the content moved about twice as fast
as the finger had (31 px a frame after a 16 px a frame flick) until the
header was small, then dropped to the fling's own pace. A release part way
without a flick had a second jolt: the header's finish jumped from rest
straight to full speed.

- `UploaderCollapsingHeader` now treats the fling after the seller's drag
  like the drag: the header's change in height comes out of the step's
  scroll (`correctBy` in the header's layout, as during a drag), so the
  content glides on at the pace the finger left it, in both directions.
  Scrolls the app makes by itself still leave the header alone, and a fling
  that reaches the top still shows the whole header at once.
- The finish after a release part way uses `Curves.fastOutSlowIn` instead of
  `Curves.easeOutCubic` (same 200 ms), so it eases in from rest. Which way it
  finishes is unchanged: the way the seller was scrolling, never back.
- **Tests.** Three new cases in `test/uploader_collapsing_header_test.dart`
  on a long step: a flick down and a flick back up never move the content
  faster than the finger left it and never speed it up again, and the finish
  after a slow release starts gently. All three fail on the previous header.
- Not device-checked; no APK built.

## Landscape clips can fill the screen (2026-12-10)

Branch `claude/landscape-fill-choice`, on top of the no-squeeze fix. The
owner asked that a landscape clip let the seller choose, as TikTok's editor
does, between the whole picture with black above and below (picture 1) and
filling the vertical screen (picture 2, left and right edges cut), with
picture 1 for a seller who never chooses.

- **The choice.** The clip step shows "คลิปนี้เป็นแนวนอน" with two tiles,
  "เห็นภาพครบ" (มีขอบดำบนล่าง) and "เต็มจอ" (ตัดขอบซ้ายขวาออก), each a small
  9:16 screen drawn from the clip's own still
  (`lib/features/uploader/picture_fit_choice.dart`, glued in
  `uploader_picture_fit.dart`). It replaces the old landscape note; the
  not-9:16 note for other shapes stays. A newly picked clip starts at the
  whole picture; an edit of the same clip keeps the choice. The clip card
  and the full-screen preview show the fill.
- **The files.** With fill, every channel gets one 1080x1920 file cut from
  the middle of the picture (FFmpeg and Media3 make the same cut), encoded
  with or without TikTok. The whole picture is unchanged.
- **Drafts.** `pictureFit: "fill"` is stored only when chosen, split parts
  keep it, and it changes the media fingerprint only then, so an earlier
  letterboxed upload is never reused.
- **Copy.** Six new strings in all seven catalogs; the old landscape note's
  strings were removed.
- **Tests.** `test/publish_picture_fit_test.dart` (plan, filters, Media3
  cut), `test/publish_draft_store_test.dart` (round trip and fingerprint),
  `test/posting_readiness_ux_test.dart` (the choice on the clip step, five
  languages) and `test/post_video_preview_screen_test.dart` (filled
  preview). FFmpeg run on real clips: a 1920x1080 clip comes out 1080x1920
  from its middle with circles still round, and a 400:81 anamorphic file is
  cut by the shape viewers see.
- **Not done.** No phone check yet. The trim-to-fit cut planner does not
  know the choice, so a filled trimmed part may be cut by FFmpeg where a
  stream copy would have done; the result is the same, only slower. The web
  composer has no choice (it uploads the original). Older installed builds
  ignore the stored choice and send the whole picture.

## Landscape clips are no longer squeezed (2026-12-10)

Branch `claude/no-squeeze-landscape`. The owner sent a Facebook Reel and a
YouTube Short of a landscape game recording that PostDee had posted squeezed
into a tall 9:16 frame (round shapes became tall ovals). Measured on the
Facebook file: 1080x1920 with an 864x1920 picture between 108-pixel black
bars, which is exactly the portrait file the app plans for a clip it read as
portrait 1080x2400. The clip's real picture was landscape, so the render
stretched it into that box. A file stored as 1080x2400 with 400:81 pixels
(FFprobe `sample_aspect_ratio`), which every player shows as 2400x1080,
reproduces the post exactly; the app ignored that ratio.

- **Reading the shape.** The publish probes and the picker now measure the
  picture in square pixels (ratio applied before the rotation, as Media3
  does; `lib/features/uploader/publish_picture_shape.dart`). Such a file is
  always re-encoded in square pixels and never sent untouched.
- **Never stretching.** Every publish render (FFmpeg and Media3) and every
  FFmpeg split part scales to the planned size only when the picture's shape
  is within 1% of it; any other picture is fitted on black. A wrong reading
  now costs black bars, never a squeezed post. Cover frames and the clip
  editor's FFmpeg export draw non-square pixels square first.
- **Result for that clip.** Facebook Reels and YouTube Shorts get the whole
  landscape picture across the width of a 1080x1920 frame with black above
  and below; TikTok and Instagram get the landscape file. Ordinary clips are
  unchanged: the new FFmpeg filter gave byte-identical frames for a portrait
  1080x1920 clip and for a 16:9 clip on the portrait canvas.
- **Tests.** `test/publish_picture_shape_test.dart` (the 2026-12-10 clip from
  probe to plan, the filters and the Media3 request), the updated filter
  expectations in the preparer, segmenter, editor and cover tests, and
  `MediaRenderGeometryTest.kt` for `shapeKeepingResizeMatrix`.
- **Not done.** No phone check yet, and the customer's original file was not
  available, so the 400:81 file is a reproduction, not their clip. A file
  whose rotation FFprobe cannot see but Android can would still be read as
  portrait; it is now fitted on black instead of squeezed. A "fill the
  screen" choice for landscape clips (owner request) follows in its own
  change.

## Part opening lines in clip-set captions (2026-12-10)

Branch `claude/split-part-openings`, on top of the part numbers below. The
owner chose option B: besides its number, each part starts with its own line
about what happens in that part, so parts of one set do not read alike after
the number.

- When AI writes a split set's caption, the request names each numbered
  part's time range in the original clip (`parts`) and, when every uploaded
  frame has one, the second each frame was taken at
  (`selectedFrameSeconds`). The answer's `partOpenings` fill one field per
  part under the part-number switch (`uploader_clip_part_openings.dart`).
  No extra credit: one generation costs what it did.
- Each part's captions read "(ตอน 2/3) <line>" with the shared caption on the
  next line. The line is saved per part with its time range
  (`ClipGroupDraft.partOpenings`, `clip_part_openings.dart`); a part whose
  start or end moved loses its old line. It is left out when it would pass a
  channel's limit or the caption already starts with it, and is added at
  request level like the number, so the receipt lookup repeats it. The
  YouTube title gets only the number.
- The seller can edit or clear each line (one line, up to 80 characters).
  New copy in all seven interface languages (`postdee_copy_part_numbers.dart`).
- **Tests.** `test/clip_part_openings_test.dart` (line placement, limits,
  moved parts, saved set, request and answer parsing) and a "part opening
  lines" group in `test/uploader_clip_group_submission_test.dart` (AI fills
  the fields and each part goes out with its line, seller edits and clears,
  a moved part's line, switch off sends no parts).
- **Staging check (2026-12-11).** Merged as PR #622 (main `410eba33`) and
  installed on Pixel_8 as APK 12321. A 25-minute test clip split as TikTok 3
  parts and Instagram Reels 2 parts got a fitting line for each TikTok part
  from the real AI; the Instagram parts got theirs after PR #624 let
  overlapping parts of different channels share a line. Not posted, and not
  checked on a real phone.

## The connect guide says to switch accounts in account 2 or later (2026-12-10)

Branch `claude/connect-set-account-hint`. The owner asked how a member with
several accounts (account sets) connects account 2 and 3. A social account
can sit in only one account, but the platform's connection page reuses the
account the browser is already signed in to, so connecting TikTok in account
2 can silently pick account 1's TikTok and end in "already connected in
account 1". The owner asked for a tip on the connect guide, only from
account 2 on, per platform.

- When Connect channels shows account 2 or later, the guide that opens before
  the connection page adds a warning-coloured line under its steps
  (`connect-guide-other-account-note`): use a social account not connected in
  your other accounts, and how to switch on that platform's page. TikTok:
  sign out of TikTok in the browser first, because TikTok approves the
  signed-in account at once. YouTube: choose "use another account" in
  Google's chooser. Instagram and Threads: switch accounts on the page or
  sign out in the browser. Facebook: choose a Page not connected in another
  account; switch Facebook accounts the same way when the Page belongs to
  another login. The text says "browser", not Chrome, because the phone's
  default browser opens the page and the website uses its own tab.
- Account 1, members without account sets, and the future destinations that
  cannot be connected yet see the guide as before.
- Copy in all seven languages (`postdee_copy_connect_other_account.dart`).
  Not checked on a device; not in a Play build yet (next build after 2022).

## Part numbers in clip-set captions (2026-12-10)

Branch `claude/split-part-caption-numbers`. The owner's screenshots showed a
4-minute clip split for Facebook Reels (3 parts) and YouTube Shorts (2
parts) with the same caption on every part, and asked whether the parts
should differ even on the same app. Agreed option A: each part starts with
its number, at no extra AI cost.

- `features/uploader/clip_group_part_numbers.dart`: a part's number among the
  parts its channel gets (the numbers the app's part labels already show),
  the marker in the caption language ("(ตอน 1/3)", "(Part 1/3)", "(Phần
  1/3)", "(パート1/3)", "(Parte 1/3)"; for Automatic captions the script
  decides, and a bare "(1/3)" is used when it does not), and the settings a
  part is sent with. It goes first because feeds cut captions short.
- The number is added only to the request that sends a part and to its
  receipt lookup; drafts and the shared caption are unchanged. A lookup the
  server refuses as a changed request is asked once more without numbers,
  for a part an earlier build sent. A number that would pass a channel's
  limit (Threads 500, Instagram 2,200, YouTube title 100) is left out, and so
  is one the seller already wrote in the first line.
- Caption step: a `ใส่เลขตอนในแคปชั่น` switch (on by default, saved with the
  set as `numberPartsInCaptions`), shown when some channel gets two or more
  parts; per-channel part cards show the number in front of the text, and
  the review rows show each part's text as it will be sent. New copy in all
  seven interface languages (`postdee_copy_part_numbers.dart`).
- **Tests.** `test/clip_group_part_numbers_test.dart` (numbering, words,
  script detection, limits, YouTube title, settings, saved flag) and a "part
  numbers" group in `test/uploader_clip_group_submission_test.dart` (sent
  text, switch off, card prefixes, an earlier build's receipt). The existing
  lost-response tests check that the lookup repeats the numbered request.
- **Not done.** No phone check yet, and no real post: how each platform shows
  the number is unverified.

## TikTok ad measurement needs the App Secret (2026-12-10)

Branch `claude/tiktok-app-secret`. TikTok Events Manager made the TikTok App
ID for `com.postdee.postdee_mobile` (PR #613) and showed an App Secret once.
The cached TikTok SDK 1.7.1 signs every event upload with that secret
(`X-TT-Signature`, HMAC-SHA256 keyed by the `TTConfig` access token), while
`TikTokAdMeasurement.kt` passed `null`, so its uploads would have carried an
empty signature.

- `AppConfig.tiktokAppSecret` reads the `TIKTOK_APP_SECRET` define.
  `PostDeeAdMeasurement` stays off unless both the App ID and a secret of 16
  to 128 letters, digits, `_` or `-` are present, and sends both in `start`;
  the Kotlin side checks the same shapes and passes the secret to `TTConfig`.
- `tool/postdee-production.ps1` refuses a `TIKTOK_APP_ID` without a
  well-formed `TIKTOK_APP_SECRET` (the message never repeats the value) and
  clears the secret when the ID is empty. `production.local.example.json` has
  an empty `TIKTOK_APP_SECRET`. Store builds now start at 2022, because 2021
  is published.
- **Tests.** `test/postdee_ad_measurement_test.dart` (off without the secret
  or with a malformed one; `start` carries both values) and
  `test/production_config_files_test.dart` (example key, script check,
  minimum build number).
- **Not done.** No build carries the ID and secret yet, so the SDK has never
  run on a phone; the owner puts both values in `production.local.json` of
  the build checkout.

## A clip kept only in Google Photos says it is downloading (2026-12-10)

Branch `claude/google-photos-clip-download`. The owner found that picking a
clip that is not on the phone (kept only online in Google Photos) takes a
long time, because the phone downloads the whole clip before PostDee can use
it, while the clip step only said "Preparing clip...". The owner asked for a
mark showing the clip comes from Google Photos and a "downloading from Google
Photos 45%" message.

- The Android clip picker reads where the clip lives from the link the system
  photo picker returns (`content://media/picker/<user>/<provider>/media/<id>`,
  or `picker_get_content`): the photo picker's own provider is the phone,
  a Google Photos provider is Google Photos, any other provider is "online"
  (`pickedClipSourceFromUri`, `PendingPickedClip.source`). Any other link
  counts as the phone, so the app never claims a download it cannot see.
- While such a clip copies in, the preparing card shows a white mark at its
  bottom with a cloud and the words "Google Photos" (or "Online clip"), and
  "Downloading the clip from Google Photos..." under the ring; the action
  bar says "Downloading the clip from Google Photos 45%" and follows the
  percentage. Clips on the phone look as before. The mark is text, not the
  Google Photos logo: Google's guidelines ask other apps to name Google
  Photos in text in their UI. Japanese, Spanish and Portuguese use Google's
  own name for it (Google フォト, Google Fotos); copy in
  `postdee_copy_cloud_clip.dart`, all seven languages.
- The preparing card moved out of `uploader_screen.dart` into
  `uploader_preparing_clip.dart` (ceiling lowered to 12000 lines).
- Not changed: the clip editor's "add clip" still waits without this message,
  and iPhone and the website pick clips as before.

Tests: `android_clip_picker_test.dart`, `uploader_cloud_clip_test.dart`. Not
device-checked with a real Google Photos clip; no APK built.

## Outside review, round 2: pay-later warning, read notifications, stats account choice (2026-12-10)

Branch `claude/rc2021-review-round2`. An outside review listed four real-use
problems; all four were confirmed in the code. The owner chose to fix three
in the app before build 2021 and to leave the fourth (a connect attempt lost
when Android stops PostDee during the browser authorization, a documented
limit in `API.md`) for a separate server change.

- **Pay-later purchases:** the "waiting for the store" note (B8) is now also
  kept on the phone per account for 7 days, so reopening the app no longer
  forgets it. It warns and never blocks (owner): plan buttons stay on, and a
  purchase while a note exists first asks "A plan is waiting for payment"
  with Cancel / Buy anyway, because Play sells each plan as its own
  subscription and paying both would run two plans. The note clears when the
  waiting plan becomes active, after 7 days, or on account deletion
  (`store_payment_pending.dart`, `paywall_payment_pending_warning.dart`,
  copy in `postdee_copy_payment_pending.dart`, all seven languages).
- **Notifications:** a push opened from the phone's notification shade is
  added to the bell's list already read, and the copy saved while the app was
  in the background becomes read too (`PostDeeNotificationCenter.addOpened`).
  Read state stays per phone; there is no server notification list.
- **Post stats:** when the account sets could not be read (for example
  offline), pull to refresh and "try again" read them again, so the choice of
  account comes back without leaving the screen; once read they are not read
  again.

Tests: `paywall_payment_pending_test.dart`, `push_messaging_test.dart`,
`post_stats_account_sets_test.dart`. Not device-checked; no APK built.

## Release review before build 2021: drafts, AI captions, island countries, Business credits, extra-set lowering (2026-12-10)

Branch `claude/rc2021-release-fixes`. A read-only review of main `496fa814`
before Play build 2021 found real-use problems; the owner approved fixing all
of them ("แก้เลย", then "รวมทั้งสองข้อ" for the welcome-credit count and the
extra-set lowering). Report: `output/release-check-2021/README.md` (local).

- **Composer:** a clip still being copied in can no longer land in a draft or
  clip set opened after it started (the drafts button waits; `_restoreDraft`
  drops a preparing clip). Opening another draft or clip set over unsaved
  changes asks first with the exit dialog's choices. The latest AI caption
  result is stored with a single-post draft (optional manifest key
  `aiCaptionResult`, version unchanged, older builds ignore it) and counts as
  a change, so background autosave keeps paid captions when the OS stops the
  app; the reopened draft offers them again at no cost. Background autosave
  also saves an open clip-set caption composer. Picking the last allowed
  schedule day clamps the time to the latest allowed one.
- **Phone verification:** the country picker lists the 14 sale-only island
  countries under "Plans only, no free credits"; choosing one shows the plans
  notice and sends no SMS.
- **Business out of credits:** post and AI caption messages say new credits
  arrive next month, with no upgrade prompt or plans button.
- **Extra account sets:** a member at the cap can lower the number (decrease
  only, next renewal); the Connections notice says to lower it in PostDee, or
  to cancel in the store when nothing can be lowered.
- **Account deletion** also clears that account's profile draft and AI
  caption consent on the phone. **Android notification channel** names exist
  in Spanish and Portuguese.
- **Release builds:** `tool/postdee-production.ps1` refuses billing off, a
  missing Google server client id, `POSTDEE_STAGING_BUILD=true`, and a build
  number below 2021; release resource shrinking keeps `default_web_client_id`.
- **Server side in the same branch:** 24-hour renewal grace for scheduled
  posts, returned post units counted in the month they come back, welcome
  posts outside the first paid month, an early PostProxy result read, and
  the support helper's notices in the member's language (see `API.md`).

Not device-checked: no APK was built and nothing was tried on a phone or a
real store.

## TikTok ad measurement (2026-12-10)

Branch `claude/tiktok-ad-measurement`. The owner will run TikTok App Install
ads and asked for TikTok's measurement in the next build, with the privacy
policy and Play privacy forms updated.

- **What it does.** TikTok's App Events SDK 1.7.1
  (`android/app/src/main/kotlin/com/postdee/postdee_mobile/TikTokAdMeasurement.kt`)
  lets TikTok Ads Manager see installs, launches, second-day returns, sign-ups
  (`Registration`, once, when a new account confirms its age) and Google Play
  purchases (`Purchase` with the store price, currency and product id,
  `lib/features/billing/store_purchase_ad_measurement.dart`).
- **When it runs.** Only Android store builds whose `production.local.json`
  sets `TIKTOK_APP_ID` (digits; `tool/postdee-production.ps1` refuses anything
  else, empty keeps it off). Staging, iOS and the website never run it. It
  starts once per run after a signed-in member passes the 18+ confirmation
  (`AgeConfirmationGate.onAdultMember` →
  `lib/core/monitoring/postdee_ad_measurement.dart`), so nothing reaches
  TikTok for someone who never signs in or says they are under age.
- **What it leaves out.** No `identify()`: no name, email, phone or account
  id. Automatic purchase tracking, automatic screen/tap tracking and the SDK's
  own metrics are requested off (TikTok's server has the last word on the
  first two). Events Manager's test mode can make the SDK attach a screen
  picture to events; Flutter draws on a SurfaceView that capture does not
  read, and test mode must not stay on for the store app.
- **Manifest.** `com.google.android.gms.permission.AD_ID` is kept again
  (removed 2026-11-24); the Privacy Sandbox permissions stay removed and
  Firebase Analytics still does not read the ID. Gradle may fetch only
  `com.github.tiktok` from JitPack.
- **Tests.** `test/postdee_ad_measurement_test.dart` (off without an ID, in
  Staging and off Android; one start per run; sign-up only for a new account;
  purchase values checked; failures never reach the member; the gate's
  listener), plus `release_config_hardening_test.dart` and
  `production_config_files_test.dart`.
- **Not done.** No TikTok App ID exists yet, so the SDK has never run on a
  phone. Play's Advertising ID and Data safety answers change before the first
  bundle from this change is sent for review (`docs/PLAY_STORE_LISTING.md`).

## Review fixes: post again keeps its account, website credits and AI captions, unfinished drafts (2026-12-10)

Branch `claude/fix-chatgpt-review-findings`. The owner had an outside review
list five real-use problems; four were confirmed in the code and fixed. The
fifth ("Leave without saving" after the quiet background save keeps the
quietly saved text) is the launch audit B4 design and stays as it is (owner,
2026-12-10).

- **Post again goes to the earlier post's account set (phone and website).**
  `PostAgainRequest` carries `PostSummaryResult.accountSet`, and the shell
  opens the composer with `initialAccountSet` plus
  `initialAccountSetRequired`. The set is kept like a saved draft's: while it
  cannot post (removed, beyond the plan, locked) sending waits and the
  account card asks the member to choose, instead of using the primary set.
  The website composer gained the same rule (`_requiredAccountSet`): the
  channel list is replaced by the "saved with this post, can no longer be
  used" notice with "Choose account", and the failed channels come back on
  the chosen account. Calendar's account stays a starting choice.
- **Website: credits are read again before an upload.** The page reads the
  plan after each accepted post and right before it uploads
  (`_creditsStillAllowPost`), so "create another post" after the last credit
  stops with "not enough post credits" instead of uploading the whole clip
  first. A failed read still lets the server decide.
- **Website: the paid AI caption stays reachable.** Typing while AI writes
  keeps the seller's text and no longer throws the answer away; text written
  before pressing AI is replaced only when chosen. The answer opens in the
  phone's `CaptionOptionsPreviewSheet`, and "View saved AI results · No extra
  credits" opens it again without another request, until another video or a
  new post. All copy reuses existing translated strings.
- **Drafts: a first save that never finished is deleted.** Reading drafts
  deletes a `<id>.next` folder with no readable manifest when no complete
  draft or backup exists (the app closed, or the phone ran out of space,
  while the clip was copied in). A folder whose manifest parses stays (a
  newer app may own it). A first save that fails in the app deletes its
  folder and returns a moved clip part to the caller.
- **Tests:** `uploader_post_again_account_set_test.dart`,
  `web_composer_post_again_account_set_test.dart`,
  `web_composer_post_credits_test.dart`, `web_composer_ai_result_test.dart`,
  new cases in `postdee_shell_test.dart`, `post_again_request_test.dart` and
  `publish_draft_store_test.dart`.
- **Not checked on a phone or in a browser yet:** widget and file tests only.

## Plans in fourteen island countries without SMS (2026-12-10)

Branch `claude/sale-only-countries`. Owner decision 2026-12-10: Google Play
sells the plans in Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada, but no verification SMS goes there (high
fake-SMS fraud risk), so the free welcome credits are not offered.

- **Phone screen:** `phoneSaleOnlyCountryPrefixes` in
  `phone_verification_countries.dart` lists the 14 with their `+` prefixes
  (area code included for the `+1` ones). A `+` number from one of them, or a
  device region in one of them while no country is picked, shows
  `PhoneSaleOnlyNotice` (`phone_sale_only_notice.dart`): free credits are not
  offered in the seller's country yet, but plans work, with a "See plans"
  button (`openPlans`, the paywall by default). No SMS is requested. The
  country picker and the Firebase SMS policy keep the 36 countries.
- **Copy:** the new sentence in all seven languages
  (`postdee_copy_free_welcome.dart`); "See plans" reuses the existing label.
- **Legal:** Terms and Privacy (Thai and English) and the in-app summaries in
  seven languages name the 14; the full Terms add that there are no free
  welcome credits where the app cannot verify a phone number. No version
  change, as with earlier country additions.
- **Tests:** `phone_verification_countries_test.dart` (each prefix, no overlap
  with the open countries, device region), `phone_verification_screen_test.dart`
  (a typed number and a device region show the notice and open the plans
  page; no SMS), and the legal summary tests.
- **Not checked on a phone:** widget tests only.

## Spanish and Portuguese in every build; thirteen Latin-American countries (2026-12-09)

Branch `claude/open-latin-america`. Owner decision 2026-12-09: open Mexico,
Colombia, Chile, the Dominican Republic, Panama, Guatemala, Honduras, El
Salvador, Bolivia, Paraguay, Ecuador, Nicaragua and Brazil, and offer the
Spanish and Portuguese interface (Staging builds only since 2026-12-03) to
everyone.

- **Language picker:** `postdee_ui_languages.dart` no longer limits `es` and
  `pt` to `AppConfig.isStagingBuild`; every build offers Español and
  Português (Brasil), and a Spanish or Portuguese phone starts in that
  language. The registry tests expect seven selectable languages.
- **Website:** `web/index.html` no longer checks the host name before it
  offers Spanish and Portuguese, and `web/site/site.js` no longer removes
  their picker entries, so every site offers them (the Production site once
  this build is uploaded there).
- **Phone verification (36 countries):** Mexico (+52, ten digits), Colombia
  (+57, mobiles start with 3), Chile (+56, nine digits starting with 9), the
  Dominican Republic (+1 with area code 809, 829 or 849, held in the new
  `areaCodes` field so a US or Canadian `+1` number stays closed; a leading
  long-distance `1` is dropped), Panama (+507), Guatemala (+502), Honduras
  (+504), El Salvador (+503), Bolivia (+591), Paraguay (+595, trunk `0`),
  Ecuador (+593, trunk `0`), Nicaragua (+505) and Brazil (+55, area code then
  9 and eight digits, trunk `0`). Names in all seven languages. After the
  device region, a Portuguese-language phone starts the picker on Brazil and
  a Spanish-language one on Mexico.
- **Legal:** the in-app Privacy and Terms summaries (all seven languages),
  the full drafts in Thai and English and the API's generated legal pages
  name the thirteen countries. No version change, as with earlier country
  additions.
- **Not changed:** iOS still does not declare `es`/`pt` (no
  `CFBundleLocalizations` entry or `.lproj` permission strings; iOS has no
  store release yet), and the Japan seller notice stays Japan-only.
- **Tests updated:** `ui_language_registry_test.dart`,
  `language_controller_test.dart`, `spanish_portuguese_ui_copy_test.dart`,
  `phone_verification_countries_test.dart`,
  `phone_verification_screen_test.dart`, `web_front_page_test.dart`,
  `legal_document_screen_test.dart`, `onboarding_english_test.dart`,
  `privacy_english_test.dart` and `terms_english_test.dart`.
- **Not verified:** native review of both translations, a real small phone,
  and a real OTP to any of the thirteen countries. Customers get this with
  build 2021, which waits for the owner.

## Plans page made easier to compare, schedule days 10 / 15 / 30 (2026-12-09)

Branch `claude/plan-cards-clarity-schedule-days`. The owner found the plan
cards confusing and asked for shorter scheduling windows: Starter 10 days
(was 14), Pro 15 (was 30), Business 30.

- Plans page (`paywall_plan_cards.dart`, a new part of `paywall_screen.dart`):
  each card has a "who it is for" line; Starter, Pro and Business list the same
  rows in the same order (post credits, AI caption credits, schedule days,
  store links, perks, extra accounts); the daily 15-post rule shows once under
  the cards for every plan instead of under Business only; the header note
  reads "1 เครดิตโพสต์ = 1 คลิปลง 1 ช่องทาง". All seven languages.
- Scheduling reads `maxScheduleAheadDays` from the billing status (and from a
  `SCHEDULE_LIMIT_EXCEEDED` body) and falls back to 10 / 15 / 30 on older
  servers: calendar reschedule, create post, clip sets, per-channel times and
  the web composer.
- Help, the in-app Terms summaries (Terms 1.4) and the website plan cards say
  10 and 15 days.

## Support helper named น้องดี / Dee (2026-12-09)

Branch `claude/support-helper-nong-dee`. Owner decision 2026-12-09: the AI
helper is called น้องดี in Thai and Dee in the other languages.

- `support_chat_screen.dart`: sender label `น้องดี · ผู้ช่วย AI` /
  `Dee · AI helper`, typing line `น้องดีกำลังพิมพ์…` / `Dee is typing…`, and the
  intro and "keep asking" lines name the helper; the four English keys changed
  in every catalog (vi/tl, ja, es, pt).
- The in-app policy summaries show the Privacy Policy 1.2 effective date,
  9 December 2026, in every language.

## Support chat for paid plans (2026-12-09)

Branch `claude/dot-gemini`. Owner decision 2026-12-09: writing in the support
chat is part of the paid plans; the free plan emails the team.

- `SupportChatResult` reads `access` from `GET /support/chat` (`canSend`,
  `supportEmail`); an API without it leaves the chat open.
- When `canSend` is false the chat keeps its history and replaces the message
  box with `SupportChatEmailPanel` (`support_chat_email_panel.dart`): the
  address, "ส่งอีเมล" (opens the mail app, or copies the address when none
  opens) and "คัดลอกอีเมล". The Dot intro, the empty prompt and "ขอคุยกับทีมงาน"
  are hidden. A send or handoff refused with `SUPPORT_CHAT_PAID_PLAN_REQUIRED`
  switches to the panel; a poll that reports `canSend: true` brings the
  message box back.
- New copy in th, en, vi, tl, ja, es and pt.
- Tests: `support_chat_screen_test.dart` (free plan, refused send, 3x English
  text on a small phone), `support_chat_media_api_test.dart` (access parsing).
  Not checked on a device yet.

## Business 700 posts a month and extra account sets per plan (2026-12-09)

Branch `claude/business-700-and-extra-set-caps`. Owner decision 2026-12-09:
Business has 700 post credits a month instead of unlimited posts, and extra
account sets ("ซื้อบัญชีเพิ่ม") are capped per plan: Pro 1 more set, Business up
to 5 more, Starter and Basic none.

- The plans page shows "โพสต์ 700 เครดิต/เดือน" / "700 post credits/month" for
  Business and the per-plan extra-set lines ("ซื้อบัญชีเพิ่มได้ 1 บัญชี",
  "ซื้อบัญชีเพิ่มได้ 5 บัญชี", Starter "ซื้อบัญชีเพิ่มไม่ได้"), in every
  interface language, using the server's `extraAccountSetsByPlan` when it is
  sent.
- The extra-sets screen handles the new `PLAN_LIMIT` reason and the
  plan-based `maxSets` / `maxBoughtSets`; sets bought above the cap stay
  connected but locked, and the member is told the store keeps charging until
  they lower the purchase there.
- Terms of Service 1.2 (effective 2026-12-09) on the server describe the same
  rules.
- No database migration and no new environment variable. Installed builds
  already read the server's quota numbers; a new app build is needed for the
  new plan lines. Production needs an owner-approved API deploy.

## Calendar day counts and summary in Japanese (2026-12-08)

Branch `claude/calendar-japanese-day-counts`. While making the Japanese Play
screenshots, the Calendar's week strip drew "1件の投稿2件の投稿" when
neighbouring days had posts, and the week summary read "今週 4件の投稿, 送信待ち
4" with an ASCII comma.

- The count under each date (`features/calendar/calendar_day_count.dart`)
  shows the full words only when they fit the day column at full size with 2
  dp to spare; otherwise the language's short form
  (`calendarShortDayCountByLanguage`: Japanese "2件", Vietnamese "2 bài"),
  otherwise the number alone. The words no longer shrink to fill the column.
  Thai, English, Filipino and Portuguese keep their words on phones wider
  than 360 dp; Spanish shows the number; phones of 360 dp or less and large
  text sizes still show the number in every language.
- The period summary and the day cells' screen-reader labels join their
  phrases with `postDeeJoinPhrases` (`core/localization/postdee_phrase_join.dart`):
  "、" in Japanese ("今週 4件の投稿、送信待ち 4"), ", " in every other
  language. The Japanese label of today also says "今日" instead of "Today".
- Tests: `test/calendar_day_count_test.dart` (Japanese at 360-412 dp, every
  language apart and unshrunk, summary and labels) and
  `test/calendar_day_count_app_font_test.dart` (the app font: which words
  each other language shows).

## One row for a send split per channel (2026-12-08)

Branch `claude/post-send-group`. The owner saw a trimmed send to TikTok and
YouTube Shorts as two rows in Home's latest posts and decided such a send
should read as one row.

- Every per-channel post of one send carries `sendGroupId`, the draft's
  request id (`separateSendGroupId`), on `CreatePostRequest`; the API keeps it
  and `PostSummaryResult` / `CalendarPostResult` read it.
- `features/shared/post_send_groups.dart` joins posts that share the group and
  the same scheduled time into one row (`groupPostsBySend`) and builds the
  row's post with every channel, every channel result and one combined status
  (`combinePostsForDisplay`, `combinedPostSendStatus`).
- Home (reads 15 posts for its three rows), All posts and the website's table,
  the website Home and Calendar (`calendar_send_rows.dart`, phone and website)
  draw one row per group and count rows. A tap on a joined row opens
  `pickPostFromSendGroup` ("เลือกช่องทาง", in all seven catalogs) and then the
  chosen channel's own post; a single post opens straight away. Filters apply
  to posts first.
- Tests: `test/post_send_groups_test.dart`, plus the group checks in
  `uploader_separate_schedule_test.dart` and `uploader_trim_send_test.dart`.

## Launch audit fixes, group B items B6–B24 (2026-12-08)

Branch `claude/launch-audit-group-b2`. The rest of group B of the pre-launch
check (report: `output/launch-audit-2026-12-08/README.md`, not in git); the
owner said "เริ่มเลย". B19's real-account long-schedule test stays with the
owner.

- B6: when PostDee notifications are blocked, the Notifications screen shows a
  card with "Turn on in Settings" (Android `openNotificationSettings` on the
  existing method channel, iOS `app-settings:`), rechecked when the app comes
  back; the push token registers as soon as notifications are allowed.
- B7: Account shows when a store-bought plan renews, ends (renewal off), when
  a store trial ends, or that a payment failed and until when the plan stays,
  with a button to fix payment in the store. Read from the phone's store
  record; the website and admin trials show no date yet.
- B8: a pay-later purchase shows a calm "waiting for the store" row with
  "ตรวจสอบอีกครั้ง" instead of a red warning; plan buttons stay off for that
  account until the payment arrives or the app restarts.
- B9 and B10: running out of post credits, or scheduling on the free plan,
  shows a status card with "ดูแพ็กเกจ" (plans only, no top-ups); the send
  screen no longer opens and closes, the page no longer jumps. The clip-set
  review screen offers the same button.
- B11: a full phone gives "พื้นที่ในมือถือไม่พอ ลบไฟล์ที่ไม่ใช้ แล้วลองอีกครั้ง"
  when picking or adding a clip and when the clip editor's file copy fails
  (`ClipPicker.kt` returns `no_space`).
- B12: the clip editor keeps the screen on while it makes the new file.
- B13: the calendar's scheduled-post sheet has "ดูรายละเอียดโพสต์", and Home's
  next scheduled post card opens the post's details.
- B14: All posts shows the published time, else the scheduled time, else the
  created time.
- B15: when two or more Home reads fail because PostDee cannot be reached, Home
  shows one notice with one "ลองใหม่" and hides the cards' own errors
  (`features/home/home_load_health.dart`).
- B17: the TikTok connect guide says TikTok may show a partner company's name.
- B21: the stats chart's newest bar follows the phone's own day.
- B22: service notices show their English text in every app language other
  than Thai when the owner wrote one.
- B23: phone verification has "ไม่ได้รับ SMS?" with five steps.
- B24: the website has hidden "ดาวน์โหลดแอปจาก Google Play" links that appear
  once `PLAY_STORE_URL` in `web/site/site.js` holds the Play address.
- B16, B18, B19, B20 and B22's server side are API changes; see
  `docs/history/API-history.md`.
- 25 new English messages have Vietnamese, Filipino, Japanese, Spanish and
  Portuguese text in `core/localization/postdee_copy_catalog_gaps.dart`.
- Not checked on a device; `MainActivity.kt` and `ClipPicker.kt` still need an
  APK build to prove they compile in the app.

## Launch audit fixes, group C (2026-12-08)

Branch `claude/launch-audit-group-c`. Items C1–C22 of the pre-launch check
(report: `output/launch-audit-2026-12-08/README.md`, not in git), polish so the
app looks finished; the owner said "เริ่มทำเลย" and chose the feature name
"ลิงก์ร้าน" in Thai and "Store link" in every other language (Vietnamese and
Japanese keep their app-tab names, "Link cửa hàng" and "ストアリンク").

- C1: one name for Store link across the paywall, Store link screens and their
  preview footer ("สร้างลิงก์ร้านด้วย PostDee" / "Create your Store link with
  PostDee"), the in-app legal summaries, the website and the server pages.
- C2: Thai sentences are no longer chained with " · " (create post, drafts,
  Threads, receipts, support chat, status banner, connections, phone
  verification). " · " stays only between short data values.
- C3: icons removed from buttons whose label says it all and from one-line
  hints; every "ลองใหม่" button is plain text.
- C4: clip sets no longer show "พร้อมโพสต์ · ตรวจแล้ว" on every channel.
- C5: confirm dialogs (cancel a scheduled post, discard clip edits, delete a
  draft, delete a channel set, stop sending) use the shared status card
  (`features/shared/postdee_status_sheet.dart`, new optional `destructive`
  flag with a red confirm button); its text scrolls and its buttons stack on
  narrow screens with large text.
- C6: notification rows get a meaning: sent (check), needs a look (info),
  failed (error), other (bell). Rows still cannot name the post: the saved
  notification keeps only title, body, time and ids.
- C7: the send-result titles, cover editor, phone-verified title and paywall
  price use theme text styles; the design guard's raw font-size ceiling is 7.
- C8: Account shows "PostDee <version> (<build>)" at the bottom (web: version
  only), read with `package_info_plus`, now a direct dependency (it was
  already built in through `sentry_flutter`).
- C9: no raw post ids in customer text; post details has a "คัดลอกรหัสโพสต์"
  button instead of printing the id.
- C10: "สร้างคิว" is "สร้างโพสต์"; a connection failure asks the seller to
  check the internet and try again.
- C11: a partly sent post shows an amber warning mark instead of the green
  check, and the scheduled result says when the post will go out in local
  time.
- C12: a paying member sees "อัปเกรดเป็น <plan>" or "เปลี่ยนเป็น <plan>" and a
  line saying a lower plan starts when the paid period ends; the restore
  message says "Starter", not "STARTER".
- C13: extra account sets name Threads as the fifth channel.
- C14: the Japan seller notice row shows only for the Japanese interface or a
  +81 verified phone, on the phone and the website.
- C15: a post whose channels landed differently reads "ส่งสำเร็จ" /
  "Delivered" instead of "การมองเห็นต่างกัน".
- C16: a new member without a connected channel sees connecting as the main
  Home action; "ดูแพ็กเกจ" is always an outlined button.
- C17: the Home avatar shows a person icon instead of "P" when there is no
  name.
- C18: the website keeps its loading mark until the app paints, instead of a
  blank white page for 2–3 seconds.
- C20: the app and website write "แชท" (legal text keeps "แชต"); English
  retry buttons say "Try again"; "1 second", "1 post credit".
- C21: the unreachable `AiToolsScreen`, `CaptionAssistantScreen`,
  `AuthStatusBar` and `PublishReviewScreen` were deleted with their tests;
  the hard-coded "Starter 199 / Pro 299" text is gone.
- C19 and C22 are server changes (postdee.link front page, legal page header,
  Store link footer link, support helper facts); see
  `docs/history/API-history.md`.
- 31 new English messages have Vietnamese, Filipino, Japanese, Spanish and
  Portuguese text in `core/localization/postdee_copy_catalog_gaps.dart`.
- Not checked on a device; no APK yet.

## Launch audit fixes, group B (2026-12-08)

Branch `claude/launch-audit-group-b`. Items B1–B5 of the pre-launch check
(report: `output/launch-audit-2026-12-08/README.md`, not in git); the owner
asked "เริ่มแก้ B1–B5" and to ship one combined store build afterwards.

- B1, results show without a pull to refresh: the post-result push now also
  tells Home, All posts, Calendar and Post details to read their posts again
  (`features/notifications/post_result_signal.dart`), and Home and All posts
  read again 20 seconds after a listed scheduled post's time, every 30
  seconds while one is sending, and every 30 seconds while a scheduled post
  past its time still shows as waiting (for up to an hour)
  (`features/shared/post_status_recheck.dart`). Reads run only while the
  screen is shown and the app is in front. The website Home is unchanged.
- B2 and B3 are server fixes (free-plan posts no longer stay "sending" after
  a restart, and a slow PostPeer result is checked in the background instead
  of failing); see `docs/history/API-history.md`. The app already shows a
  platform result `PUBLISHING` as "กำลังส่ง".
- B4, work in progress survives the app being killed: when the create-post
  screen goes to the background with a clip picked, it saves a draft
  (`features/uploader/uploader_autosave.dart`, a part of `uploader_screen.dart`;
  the draft-request and caption-context helpers moved there too). "ออกโดยไม่บันทึก"
  deletes a draft that only this background save created; a draft the seller
  saved, or opened from the drafts list or Home, is kept (with whatever the
  background save last wrote). A failed delete is silent.
- B5, account deletion asks for the sign-in again first: a Google or
  email/password member whose sign-in is more than 3 minutes old chooses the
  same Google account again or types the password before `DELETE /account`
  (`features/auth/account_deletion_reauthenticator.dart`,
  `features/profile/account_deletion_identity_check.dart`), on the phone and
  the website, so the server's 5-minute rule no longer ends in "sign out and
  sign in again". Deletion errors show in a card that stays instead of a
  toast, and the remaining `403 ACCOUNT_REAUTHENTICATION_REQUIRED` text says
  to tap Delete account again and follow the steps.
- 13 new English messages have Vietnamese, Filipino, Japanese, Spanish and
  Portuguese text in `core/localization/postdee_copy_catalog_gaps.dart`.
- Not checked on a device; no APK yet. Owed device checks: Google and email
  re-sign-in before deletion (same account, another account, closing the
  sheet, wrong then right password), the banner refreshing Home after a real
  scheduled post, and a draft surviving a killed app.

## Launch audit fixes, group A (2026-12-08)

Branch `claude/launch-audit-group-a`. The owner asked for a detailed
pre-launch check (report: `output/launch-audit-2026-12-08/README.md`, not in
git) and then "เริ่มแก้เลย" for group A items 1–7.

- Website front page (`web/site/copy.js`, `web/index.html`, 7 languages): the
  Basic card and FAQ now describe the one-time welcome credits (5 posts + 5 AI
  captions for 30 days after phone verification, once per number) and say the
  free plan posts only to TikTok and YouTube Shorts; Starter's line adds
  Instagram Reels, Facebook Reels and Threads. Guarded by
  `test/web_front_page_test.dart`.
- Legal summaries (`features/legal/`, 7 languages) follow the Privacy Policy
  and Terms 1.1 (effective 8 December 2026): account deletion is available in
  the Account tab and at `https://postdee.link/account-deletion`, Business is
  on sale, Threads is listed, plain wording instead of technical terms.
- AI captions: a credit shortage no longer says "เติมเครดิต" (packs are not
  sold). Smart mode with enough credits for Standard says to use Standard or
  upgrade; a paid plan says to upgrade or wait for next month; Basic says to
  subscribe. The notice offers "ดูแพ็กเกจ"
  (`features/uploader/caption_credit_shortage.dart`).
- About 30 app-owned English strings that had no catalog entry now read in
  Vietnamese, Filipino, Japanese, Spanish and Portuguese
  (`core/localization/postdee_copy_catalog_gaps.dart`), and English plurals
  ("1 seconds", "1 post credits") are fixed. New guard
  `test/ui_copy_catalog_coverage_test.dart` scans `lib/` and fails when English
  copy at a call site has no catalog entry.
- Edit profile: the photo badge and "เปลี่ยนรูปโปรไฟล์" button, which only
  said photos were not available, are gone; the store-name field shows only on
  the website editor (the saved value is kept).
- `pubspec.yaml` version name 1.0.0 (Play builds 2007–2016 were 0.1.0).
- Not checked on a device; no APK.

## A capacity alert opens the admin console (2026-12-07)

Branch `claude/alert-switch-sticker-fallback`. Administrators get a
`team_capacity_alert` push when a capacity number reaches its "watch" or
"problem" level; tapping it did nothing useful.

- A tap on that push, from the system tray or the in-app notifications list,
  opens the admin console (`<API base URL>/admin`) in the phone's browser
  (`features/notifications/admin_console_link.dart`). The address is built
  from the configured API base URL. If the browser cannot open, nothing is
  shown. Ordinary members never receive this push. No new text.
- Support chat: the server now sends an emoji as the text of a sticker or
  picture message for older builds. This build draws the sticker or picture
  and never shows that text (`test/support_chat_media_test.dart`).
- Checks: `flutter analyze` clean and the full `flutter test` suite (results
  in the pull request). Not checked on a device: the push itself needs an
  administrator account and a real capacity alert.
- Ships in the next store build after 2015.

## Create post: the channels step no longer warns about clip length or offers trimming (2026-12-07)

Branch `claude/channels-step-no-trim-41947f`. Looking at the channels step,
where the TikTok row showed the red line "TikTok ต้องใช้คลิปยาวไม่เกิน 10 นาที
จึงโพสต์ช่องทางนี้ไม่ได้", the link "แตะเพื่อตัดให้พอดี" and scissors in place of
the tick circle, the owner decided: "ถ้าลูกค้าอยากตัดอัตโนมัติหรือเลือกช่วงเอง
เดี๋ยวเขาไปเลือกตรงช่องคลิป ไม่ต้องมาเลือกตรงช่องทาง". The length line and the
tap-to-trim go from every app's row (TikTok, YouTube Shorts, Instagram Reels,
Facebook Page Reels, Threads). The channels step is now only about choosing
channels and their settings; trimming and splitting live on the clip step
(the long-clip box and the length card).

- **Rows.** A channel the clip is too long or too short for looks like any
  other connected channel: no red length line, no "แตะเพื่อตัดให้พอดี", no
  scissors or block icon, and no "โพสต์ช่องทางนี้ไม่ได้" in place of its settings
  summary. A tap never opens the trim sheet.
- **Ticking.** Its tick circle works both ways (`_setPlatformSelected` no
  longer refuses a channel with a length problem).
- **"เลือกทั้งหมด"** selects every connected channel
  (`_selectAllConnectedPlatforms`).
- **Saved channel sets** no longer leave out a channel the clip is too long
  for; the "คลิปยาวเกิน: {platforms}" part of the applied message is gone.
- **A trimmed channel** no longer shows "ตัดเหลือ {length} ({start}–{end})" or
  "แก้ช่วง" on its row. Its part shows on the clip step's length card
  ("ส่งช่วง …" with "แก้ช่วง") and on review ("ส่งช่วง {start}–{end}
  ({length})"); it is kept when the channel is unticked and ticked again, and
  it is still what is sent.
- **Review's length notice** (`uploader-selected-duration-error`) keeps its
  message but its action is now "แก้คลิป", which opens the clip step with the
  clip step's own message naming the box's tiles; Next there returns to the
  review check. It used to be "แก้ช่องทาง" to the channels step. The
  unreachable guard in `_reviewThenPostWhileLocked` also points at the clip
  step now.
- **Strings removed** from all seven languages: 'Tap to trim to fit',
  'Video too long: {platforms}' and 'Edit channels'.
- **Code removed:** `_offerChannelTrim`, `_channelTrimRowLabels`, the row's
  trim label, trim hint and scissors branch, and
  `ChannelPresetSkipReason.videoTooLong`. `_PlatformSelectorSection.durationWarnings`
  is renamed `blockedReasons`, since what it carries is any reason a channel
  cannot be chosen there.

What did not change, and why:

- The clip set composer's row reason "ช่องทางนี้ยังไม่มีคลิปที่เตรียมไว้…" for a
  connected channel with no prepared clip (red, untappable, and the
  "เลือกทั้งหมดที่รับคลิปนี้ได้" label): it is not a length warning.
- The saved clip set editor's rows keep their length reasons: that editor has
  no clip step, its channels are locked and it never offered trimming.
- The website composer, a separate one-page screen with no clip step.
- What is checked before sending: the clip step's Next stays on the step
  while a chosen channel does not fit and has no part, the review check sends
  the seller to the clip step, and the send-time check of the final file is
  unchanged. No path reaches review or send with such a channel.

Tests: the new `test/uploader_channels_no_length_test.dart` covers ticking,
"เลือกทั้งหมด", a saved set and the review dot for an over-length channel on
TikTok (inbox draft and Direct Post with a shorter account limit), YouTube
Shorts, Instagram Reels (too long and too short), Facebook Reels and Threads,
and that nothing is uploaded or posted. The existing trim-flow,
duration-alert, channels-English, review-English, trim-send and
channel-preset tests were rewritten to the new rule.

Verification: every step of `ci.yml` was run locally on the head commit
(GitHub Actions could not start runs while the account's billing was
blocked); the commands and results are in the pull request's evidence
comment.

Device check (2026-12-07, after the merge): passed on the Pixel_8 emulator
with the Staging profile APK 12319 (`--build-number=8319`, SHA-256
`37a9deeec23769883d045788720555ce297c582daeb021fd4c30ef70c5451d7c`, built
from `main` b8e107e5 and installed over 12318 with the guarded updater; UID
10197 unchanged, the 19 drafts kept, and the installed file still had that
hash after the round). The account there has TikTok and Instagram Reels
connected.

- With an 11:00 clip chosen and only Instagram Reels ticked, the TikTok row
  (10-minute limit) was a plain row with an empty tick circle: no red line,
  no "แตะเพื่อตัดให้พอดี", no scissors. One tap ticked it and no sheet opened
  ("เลือกแล้ว 2 ช่องทาง"); one more tap unticked it.
- Next led to the clip step, whose box read "คลิปนี้ยาวเกิน 1 ช่องทาง" with
  "ตัดคลิปให้พอดี" and "แบ่งเป็นหลายตอน". The clip step's Next stayed on the
  step with the message naming those tiles.
- After "ตัดคลิปให้พอดี" and "ตัดอัตโนมัติ" the clip step showed "TikTok ·
  ตัดเหลือ 9:59.5 (0:00.0–9:59.5)". Back on the channels step the TikTok row
  showed no "ตัดเหลือ …" line and no "แก้ช่วง".

Nothing was sent, and the test post was left without saving. Not seen on the
device: the rows of YouTube Shorts, Facebook Page Reels and Threads (not
connected there), "เลือกทั้งหมด" and a saved set with an over-length channel
(the tests cover them), the review notice's "แก้คลิป", and a real phone.

## Clip split: Stop leaves at once, and the trim sheet loses its split link (2026-12-07)

Branch `claude/long-clip-step-polish`.

- **Stop while preparing a split.** On a friend's phone, splitting an 11 to
  15 minute clip showed "กำลังเตรียมชุดคลิป" with "กำลังเก็บต้นฉบับเป็นฉบับร่าง".
  "หยุดเตรียมคลิป" turned into "กำลังหยุด..." and the dialog stayed for close
  to a minute, so they force-closed the app. Cause: before cutting, the
  original is saved as a draft, and that save copied the whole clip
  (`File.copy`) and hashed it (the platform SHA-256); neither could be
  interrupted, so Stop waited for both. Each part's save also hashed its
  file, with checks only between parts.
- **What changed.** `PublishDraftSaveRequest.isCancelled` lets a caller stop
  a save. The file draft store (`publish_draft_store.dart`) then copies in
  4 MB chunks and asks between them, checks around the covers and the
  fingerprint and right before promotion, stops waiting for the platform
  digest (polled every 100 ms) or stops Dart's digest between chunks
  (`publish_media_identity.dart`), deletes the `.next` folder, puts a moved
  part back and throws `PublishDraftSaveCancelledException`. The stored draft
  is unchanged and nothing new is kept. Saves without the check behave as
  before. The split's Stop passes it for the original
  (`_openClipSplitPlan`) and for every part (`ClipSplitDraftService`). A
  stopped save of the original shows "หยุดเตรียมคลิปแล้ว คลิปยังอยู่ในโพสต์นี้"
  (seven languages), since the original may not be in Drafts; a Stop noticed
  after it was saved keeps "หยุดเตรียมคลิปแล้ว ต้นฉบับยังอยู่ในฉบับร่าง".
- **No split link in "ตัดคลิปให้พอดี".** Owner request: the sheet's
  "แบ่งเป็นหลายตอนแทน" link is gone (`VideoTrimChoice.split`,
  `showSplitOption` and its strings removed), because the long-clip box has
  its own "แบ่งเป็นหลายตอน" tile right beside the trim tile. The sheet opens
  from that box and from a too-long channel row on the channels step, which
  never showed the link.

Tests: `publish_draft_save_cancel_test.dart` (Stop during the copy, during a
hung platform digest and with a moved part; nothing left behind; an earlier
draft unchanged; a stoppable save that is not stopped matches a plain one),
`publish_media_identity_test.dart`, `clip_split_draft_service_test.dart`
(Stop during a part's save leaves no part drafts),
`uploader_clip_split_test.dart` (Stop while the original is saved closes the
dialog at once and keeps the clip), `video_trim_choice_sheet_test.dart` and
`uploader_trim_flow_test.dart` (no split link; the box's split tile still
opens the plan). Not checked on a device when written.

## Create post: clip step's check mark and the long-clip box's gap (2026-12-07)

Branch `claude/long-clip-step-polish`. The Pixel_8 re-check of APK 12317
(main 4fe84a8a) showed two small things, and the owner approved fixing them
("ต่อเลย").

- **No check mark on a clip that is too long.** After ticking TikTok and
  picking an 11-minute clip, tapping the caption step in the header showed
  the clip step with a check mark, although the clip step's own Next would
  still refuse. In the single-post wizard `_isStepComplete` now marks the
  clip step complete only when a clip is chosen and no chosen channel finds
  it too long (the same check as the clip step's Next). A channel with a
  chosen part is checked against that part, so the mark returns after trim
  to fit or a split. A split set keeps its earlier rule. The header line and
  the "done" label follow the same check.
- **A gap between the long-clip box and the Back/Next bar.** Revealing the
  box put its bottom edge exactly on the bar. `longClipRevealOffset` now
  leaves 12 dp (`AppTheme.spaceMd`, the gap above the length card) below
  the box, both for the reveal after a pick and for the first-time guide.
  A box taller than the list still shows its top.

Tests: `uploader_channels_first_test.dart` (no check mark while a chosen
channel finds the clip too long; it returns once that channel is
unticked), `long_clip_guide_layer_test.dart` (the gap, no scroll with more
room than the gap, a tall box keeps its top) and `uploader_long_clip_test.dart`
(the reveal and the guide keep the gap). Not checked on a device when
written.

## Create post: channel settings asked at review, and five smaller fixes from the device check (2026-12-06)

Branch `claude/channels-first-followups`. The combined Pixel_8 check of the
channels-first wizard (APK 12316, main 6876d140) passed, with six findings;
the owner approved fixing them ("แก้เลย").

- **No detour for a channel that still needs an answer.** TikTok Direct
  Post's choices are confirmed for the exact post (they are cleared whenever
  the clip, the caption, the schedule or the channel choice changes) and
  YouTube's title comes from the caption, so neither can be complete while
  the seller is on the channels step. Before, the review check sent the
  seller from the caption back to channels, and after saving the settings
  they pressed Next three times. Now:
  - Leaving the channels step by Next applies this device's remembered
    channel settings (`_ensurePlatformDefaultsForReview`), so the clip
    step's length card and checks use TikTok's remembered mode. A failed
    read stays on channels with its message.
  - The review check opens the incomplete channel's own settings sheet over
    the step the seller is on. Saving runs the whole check again and goes on
    to review; another incomplete channel gets its sheet the same way, each
    at most once per attempt. Closing a sheet without saving goes to the
    channels step with that channel's line, as before. The saved-set editor
    keeps the old behaviour.
  - When the review check sends the seller back to an earlier step, Next on
    that step reads "ถัดไป: ตรวจทาน" and, after the step's own check, returns
    straight to the review check. Leaving the step any other way forgets it.
- **Header check mark of "ช่องทาง"** follows the channels step's own check
  (`_channelsRefusal() == null`), so it no longer disappears while the clip
  is too long or a per-post setting is still open. The send button still
  uses `_destinationsReady`.
- **A channels message clears when it is fixed.** The top box showing the
  channels step's refusal (for example "เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน")
  goes as soon as a change to the channel choice (a tick, "all", "none", a
  saved set) removes that problem. An error from anywhere else stays.
- **The clip step's "too long" message names the box.** It ends with
  "เลือก “ตัดคลิปให้พอดี” หรือ “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่" (or
  the one tile that is offered); the old "กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่"
  stays where no box shows and on the review page. Three new suffixes have
  Thai, English, Vietnamese, Filipino, Japanese, Spanish and Portuguese text,
  each quoting that language's own tile titles.
- **The long-clip box is no longer cut off by the Back/Next bar.** Cause:
  picking a clip reloads the post credits, and their strip is taller than
  the one-line "กำลังโหลดเครดิตโพสต์..." it replaces, so the box slid under the
  bar after the first-time guide had made its single scroll; later picks had
  no scroll at all. The guide now keeps the box fully inside the list on
  every check while it shows (`longClipRevealOffset`, in
  `long_clip_guide_layer.dart`), and without the guide the box is brought
  fully into view once per clip, after the credits have loaded, with the
  step's motion rule (`_queueLongClipReveal` in `uploader_long_clip.dart`).
  It never pulls the list back once the seller has scrolled, and coming back
  to the clip step with the same clip does not scroll again. A notice the
  app reveals at the top of the clip step wins over that scroll
  (`_yieldLongClipRevealToNotice`, called from `_revealFormError`): when the
  review check sends the seller to the clip step, or Next is refused while
  the credits load, the "too long" notice stays in view and names the box
  below it. The full local test run caught the scroll hiding that notice.
- The sixth finding, the TikTok draft note showing in Direct Post mode, was
  fixed separately in PR #526.
- The step logic lives in `uploader_step_navigation.dart`; `uploader_screen.dart`
  grew by six lines (one field, its resets and one call) and stays under its
  ceiling.
- Tests: `test/uploader_channels_first_test.dart` (nine new cases, among them
  "TikTok Direct Post: no detour, its settings open at review and saving goes
  on"), `test/uploader_localizations_test.dart` (the new suffixes quote the
  real tile titles in all seven languages); tests that expected the old
  bounce now open the sheet, close it and expect the bounce
  (`publish_draft_flow_test`, `remembered_platform_settings_test`,
  `uploader_caption_style_test`, `uploader_channels_english_test`,
  `uploader_platform_caption_submission_test`,
  `uploader_platform_preflight_test`, `uploader_tiktok_direct_post_test`,
  `uploader_trim_flow_test`). For the box: `test/long_clip_guide_layer_test.dart`
  ("the box stays in view when the layout above it grows") and six cases in
  `test/uploader_long_clip_test.dart` on a short phone, with the credits
  answer held back, two of them for the notice at the top.
- Not checked on a device when written.

## Cover picker picture follows the finger while sliding (2026-12-06)

Branch `claude/cover-picker-live-scrub`. On the POCO the owner saw that on
"เลือกหน้าปก" the picture changes only once the finger stops on the slider.
The screen sent a new seek every 100 ms while the slider moved, and Android's
player starts a seek over whenever the next one arrives, so a picture that
took longer than 100 ms to fetch was never drawn. The cover picker now uses
the clip editor's `ClipEditSeekQueue` (`clip_edit_seek.dart`, 2026-12-04): one
seek at a time, the newest frame next once the player has drawn the last one,
and the frame under the lifted finger is exact. The saved cover frame and the
cover file are unchanged. `test/cover_editor_live_scrub_test.dart` covers it.
As in the clip editor, a clip with key frames far apart (such as a synthetic
test clip) updates more slowly than a phone recording. Not checked on a
device yet.

## Create post: channels first; clip step: one box for a clip that is too long, first-time guide (2026-12-06)

Branch `claude/long-clip-guide`. Owner request 2026-12-06: move the channels
to the front of Create post ("ช่องทางมาอันที่ 1 คลิปอันที่ 2 แคปชั่นอันที่ 3"),
so the clip step can speak about the channels the seller chose; and on the
clip step the two ways out of a clip that is too long were easy to miss
("ตัดคลิปให้พอดี" sat under the length card's rows and "แบ่งเป็นหลายตอน" under
the card), the card listed channels the member had never connected, and a
first-time member got no explanation of either action.

- **Channels first.** The wizard walks channels, clip, caption, review. A
  step keeps its identity number in keys and code (0 clip, 1 caption,
  2 channels, 3 review); the order lives in `UploaderStepOrder`
  (`uploader_step_order.dart`) and the header numbers, Next labels, Back and
  the system back button follow it. A new post, and "start over" after a send
  or a cleared form, open on channels; a clip that failed to load still lands
  on the clip step. `uploader_step_navigation.dart` (a part file) holds the
  step changes; `uploader_screen.dart` is 150 lines shorter and its ceiling
  in `test/file_size_budget_test.dart` is lowered to 12,200.
- **Each Next checks its own step.** Channels: the channel list is loaded,
  a channel is chosen, ready and has a known account, and no draft channel
  has lost its connection. Clip: a clip is chosen (one still copying passes),
  and no chosen channel is too long without a part; the message is the one
  the channels step used to show, and the box above the length card is the
  way out. Caption: the caption checks, then the review check.
- **Entering review checks everything**, from the caption step's Next or a
  tap on review in the header: channels, remembered channel settings, clip,
  caption, whole-post text, each chosen channel's settings. The first problem
  takes the seller to the step that owns it, shown the way that step shows
  it. A clip set does the same: a channel problem takes the seller to the
  set's channels step, and a caption or post-text problem stays on the
  caption step with the page moved up to the message.
- **Small moves that follow from the order.** The "ก่อนเริ่มโพสต์" box
  (phone verification) sits on the first step; its "connect a channel" row is
  gone because the channels step's status card already says nothing is
  connected. An edited AI caption is remembered when the seller reaches
  review. Home's draft card says "ถัดไป: ช่องทาง" before "แคปชั่น". Help's
  "Getting started" lists channels before the clip. The saved-set editor's
  system back always asks to leave. A resumed draft opens on channels, except
  one whose video is no longer on the phone, which opens on the clip step
  with that message. One new label, "ถัดไป: เลือกคลิป", has all seven
  languages.

- **Length card lists the chosen channels.** "ความยาวคลิปที่แต่ละช่องทางรับได้"
  (`VideoDurationGuide`, new `visiblePlatforms`) shows a row for each channel
  chosen on the channels step, in the card's own order; with none chosen, the
  connected ones. While nothing is connected, the list is still loading or
  the load failed, it shows all five as before. Its two notes
  are separate now: the TikTok draft note shows only with the TikTok row and
  the black-bars note only with the YouTube Shorts row.
- **One box above the card** (`LongClipActions`, `long_clip_actions.dart`): a
  red heading "คลิปนี้ยาวเกิน N ช่องทาง", then a mint tile each for
  "ตัดคลิปให้พอดี" ("โพสต์ช่วงเดียว") and "แบ่งเป็นหลายตอน" ("โพสต์ครบทั้งคลิป").
  The tiles sit side by side when both titles fit at the phone's text size and
  stack otherwise. It replaces the button under the card's rows and the split
  row under the card; `clip_split_prompt.dart` is deleted. The box shows only
  while a listed channel is too long and has no part yet.
- **Trim and split follow the listed channels.** "ตัดคลิปให้พอดี" trims only the
  listed channels that are too long, its sheet names only listed channels as
  fitting, and splitting is offered (in the box and in the trim sheet) when a
  listed channel is too long. A channel the member has not chosen is no
  longer trimmed or counted.
- **First-time guide** (`LongClipGuideLayer`, `long_clip_guide_layer.dart`),
  in the style of the caption step's guide but dismissible: the screen dims,
  the box is redrawn over the real one and a bubble explains both actions and
  says the original clip is kept. "เข้าใจแล้ว" closes it; a tap on either tile
  closes it and runs that action. It shows once per account on the device
  (`LongClipGuideStore`, key `postdee.long_clip_guide.v1.<account>`, removed
  with the account's other local data on account deletion), only when both
  tiles can be used and a listed channel is too long, never in a clip set's
  editor and never while the step is busy. No rings, no loop.
- Ten new messages have Thai, English, Vietnamese, Filipino, Japanese, Spanish
  and Portuguese text; the old combined note and the old split sentence are
  removed from every catalog.
- The long-clip wiring lives in `uploader_long_clip.dart` (a part file).
- Tests: `test/long_clip_actions_test.dart`, `test/long_clip_guide_layer_test.dart`,
  `test/long_clip_guide_store_test.dart` and `test/uploader_long_clip_test.dart`
  are new; `test/video_duration_guide_test.dart`, `test/uploader_trim_flow_test.dart`,
  `test/uploader_clip_split_test.dart`, `test/clip_split_visual_test.dart` and
  `test/uploader_runtime_copy_gaps_test.dart` follow the move.
  `test/flutter_test_config.dart` marks the guide as seen for every other test.
  For the order: `test/uploader_step_order_test.dart` and
  `test/uploader_channels_first_test.dart` are new, and the composer tests
  that walked the old order (about 300 cases in 41 files) now walk the new
  one; none was removed.
- Checked with `flutter analyze` and the full `flutter test`; not yet on a
  device.

## YouTube without a channel (2026-12-06)

- Owner report 2026-12-06 from the Production app: connecting YouTube Shorts
  with a Google account that has no YouTube channel yet does nothing, and
  Connect channels said nothing about why. The Production trace of the
  owner's test (2026-12-05 04:33-04:35 UTC, free plan) shows three YouTube
  attempts ending `no_new_integration` before a fourth one connected.
  Neither connection service reports a missing channel: the free plan's
  service simply creates no account, and the paid plan's service has no
  documented error code for it (only `user_abandoned`,
  `account_is_already_connected` and `update_failed`).
- The connect guide for YouTube now says a channel is needed before the
  seller continues (a quiet amber line under the three steps,
  `connect_guide_sheet.dart`).
- When a YouTube attempt comes back without an account that can post,
  Connect channels shows a notice under the summary card: YouTube is not
  connected yet; if the chosen Google account has no channel, create one and
  connect again. Its "สร้างช่อง YouTube" button opens
  `https://www.youtube.com/create_channel` in an in-app browser view (a new
  tab on the website); a signed-out visitor goes through Google's sign-in
  and comes back to it. The screen cannot tell a missing channel from a page
  the seller closed, so the wording is conditional. Other platforms keep the
  quiet return.
- A YouTube attempt answered with `SOCIAL_CONNECTION_FAILED` (502) now shows
  the same notice and keeps the channels on screen and the attempt, so a
  later refresh can still finish it. Before, it hid every channel behind
  "ตรวจสอบช่องทางไม่ได้"; other platforms keep that answer.
- On the website a check made only because the seller looked back at the tab
  does not show the notice (they may not be finished); "เชื่อมต่อเสร็จแล้ว"
  does, and a later look back keeps it while YouTube still has no account.
- The next connect, or a refresh that connects YouTube, clears it.
- Code: `connections_youtube_channel_hint.dart` (part of
  `connections_screen.dart`), `youtube_channel_help.dart`, copy in
  `lib/core/localization/postdee_copy_youtube_channel.dart` (Thai inline,
  English, Vietnamese, Filipino, Japanese, Spanish, Portuguese).
- Tests: `test/connections_youtube_channel_hint_test.dart` (guide note, the
  notice and its button, the failed link, other platforms unchanged,
  English, the website's two checks and Channels page).
- Not checked on a device or with a real Google account without a channel;
  customers get it with the next store build and website upload.

## Post results pop up at the top (2026-12-06)

- Owner request 2026-12-06, from a Production post that reached TikTok but
  not YouTube: the result only showed as a quiet status on the post page, so
  a member who sends a post and leaves the app to check their channels does
  not know it failed. The server already sent a push for every result
  (`publishNotifier.ts`: sent, sent to some channels, failed), but two things
  kept it quiet, and both are fixed in the app (the server is unchanged):
  1. **Closed or in another app: the push now pops up at the top.** The
     channel made on 2026-12-03 (`postdee_updates`) has default importance,
     which on Android means a sound and a status-bar icon, no pop-up.
     Android never lets an app raise a channel it already made, so
     `PushNotificationChannel.kt` now makes `postdee_alerts` at high
     importance, the manifest names it as Firebase Messaging's default, and
     the old channel is deleted once the new one exists (its pushes still in
     the notification shade go with it; the bell list keeps them). A member
     who had silenced or blocked the old channel gets the new one the same
     way. Same name and description in every language.
  2. **App open: a banner drops down from the top.** Android shows nothing
     for a push while the app is open; until now the app only played the
     result sound and added the bell entry. `FirebasePushMessagingGateway`
     now also hands a `publish_result` push received in the foreground to
     `onForegroundPostResult`, and the shell shows it with
     `PostResultBannerPresenter` (`features/notifications/post_result_banner.dart`)
     on the root overlay, so it stays above any page. It is the bottom
     toasts' tinted card (green sent, new amber `toastWarningBackground` for
     some channels, red failed) with the push's own title and text, which
     the server already writes in the member's language. A tap opens the
     post detail as the phone's notification does; a swipe up or 6 seconds
     puts it away; a newer result replaces it; signing out removes it. It
     is read out to screen readers, and with animations off it appears
     without sliding. No new app text.
- Nothing changes on iOS, which already shows a push at the top while the
  app is closed.
- Staging sends no real pushes (`PUSH_SENDER=mock` in `render.staging.yaml`),
  so neither part can be seen in the Staging app until that is switched on.

Tests: `post_result_banner_test.dart` (new), `push_messaging_test.dart`
(in-app post result banner group), `android_push_channel_test.dart`. Not
checked on a phone yet.

## Exact cuts of B-frame clips stay on the video hardware (2026-12-06)

- Found by the device benchmark (`docs/DEVICE_BENCHMARK.md`, PR #510): a
  split at cut points the seller chose, of a clip with B-frames, always fell
  back to FFmpeg. Media3 stops reading a source at the first frame past a
  part's end in decode order, and with B-frames that frame is the reference
  the three pictures just before the cut need. The part 0-20.4 s came out
  20.300 s, failed the length check (about 0.058 s), and every part was made
  again on FFmpeg: about 12-15 s lost per split on four Test Lab phones.
  Phone camera recordings usually have no B-frames; clips exported by
  editing apps or saved from social platforms often do.
- Fix (`fast_clip_segmenter.dart`, PR #511): the source probe records
  FFprobe `has_b_frames` (`ClipSegmentProbeResult.videoReorderFrames`). For
  such a source, a Media3 part or piece that ends anywhere but the source's
  end is encoded 0.5 s past its cut (`_reorderedEndPadSeconds`), then cut
  back to its range by a stream copy (`_cutBack`; nothing is encoded twice,
  and it is copied once more, shorter, if the phone's own encoder wrote
  B-frames). Its last two seconds are then decoded like a copied part's. A
  failed cut back sends the part to FFmpeg as before. Sources without
  B-frames, stream-copied parts, FFmpeg, HDR and iOS are unchanged. The clip
  editor's one-piece trim uses this path; the multi-piece editor export
  (`MediaRenderer.kt`) is unchanged, since its 1 s length allowance never
  rejected it. It may still drop the same three pictures at a join inside a
  B-frame clip (a 0.1 s hold), which has not been checked.
- Tests: `test/fast_clip_segmenter_test.dart`, group "B-frame sources cut at
  chosen points" (5 tests; the first reproduced the fallback before the
  fix). Full `flutter test --concurrency=4`: 9444 passed, 15 skipped.
  `flutter analyze`: clean.
- Test Lab virtual phone (`MediumPhone.arm:34`, run
  `postdee-bench-20261206-014335`): all 9 benchmark steps passed. The
  exact-cut split made its three parts on the video hardware (20.400,
  20.300 and 19.300 s, each "made 0.500 s past its cut and cut back"), with
  no FFmpeg fallback. Before the fix the same phone fell back on both runs.
  Its times mean nothing (software encoder).
- Real Test Lab phones (run `postdee-bench-20261207-211056`, branch merged
  with main 97950f75): Galaxy A06, A15, A23 5G and realme C53 passed all 9
  steps, and every exact-cut split made its three parts on the video
  hardware with no FFmpeg fallback. Exact-cut split, before and after:
  A06 53.2 to 36.8 s, A15 53.2 to 47.2 s, A23 5G 59.4 to 46.2 s, realme C53
  57.5 to 60.0 s. The Unisoc C53's hardware encoder is about as slow as
  FFmpeg there (its automatic split also takes 54-57 s), so it gains
  nothing. A TECNO POP 7 was again inconclusive (Test Lab infrastructure
  failure).
- Not verified: the POCO M6 Pro (the owner chose to merge without it).

## AI captions on long clips and split sets (2026-12-04)

- Owner report 2026-12-04 from the Production app (2013): after a clip split,
  the Smart (2-credit) AI caption stayed on "กำลังเตรียมคลิปให้ AI ดู" for about
  a minute and then answered "AI ยังไม่ว่างตอนนี้", while Standard (1 credit)
  worked. A split set writes its caption from the whole original clip, not
  from the parts, so the clip is long. Reproduced on the POCO M6 Pro with a
  4:00 clip (1080x1920, 30 fps, a keyframe every 2.0 s): the phone prepared
  for 64-68 s and uploaded for 5 s, which left the AI about 21 s of the single
  90 s limit while it needed about 25 s. The server closed the request
  uncharged; the owner's own runs had left it 3 s and 12 s.
- Three causes, three changes, all in the app (the server is unchanged, and
  no text on screen changed):
  1. **Long clips decode only keyframes.** The Smart preview decoded every
     frame whenever keyframes were more than 1.2 s apart (7,193 frames for
     this clip). That rule stays for short clips, and a second one covers
     long clips: keyframes up to 10 s apart are enough when the clip still
     gives at least 20 pictures (`captionPreviewDecodesKeyframesOnly` in
     `caption_media/caption_visual_proxy_extractor.dart`; the packet probe
     now also reads the clip's duration). The same command on a desktop went
     from 30.4 s to 3.3 s for the test clip.
  2. **Preparation starts when the caption step appears, also after a split.**
     A split, or a reopened clip set, lands on the caption step without
     `_goToStep`, so nothing was prepared until the tap
     (`_adoptClipGroupComposer` now asks for it). After a run that timed out,
     found the AI busy or lost the network, the phone also prepares again at
     once, so a retry no longer starts from nothing.
  3. **The phone's time no longer comes out of the AI's time.** The limit
     (60 s Standard, 90 s Smart) still covers preparing and uploading from the
     tap, and now starts again when the request is sent, so `clientTimeout`
     is always the whole limit. In the worst case a seller waits for the
     phone's limit and then the AI's.
- Standard gains from 2 and 3 as well; 1 applies only to Smart, the mode
  that builds a preview video.
- Tests: `test/caption_visual_proxy_extractor_test.dart` (the 240 s / 2.0 s
  case, the rule's edges, the duration read), `test/uploader_clip_split_test.dart`
  (a split and a reopened set prepare without a tap and upload nothing),
  `test/uploader_caption_prep_speed_test.dart` (prepare again after a busy AI,
  not after a caption that arrived) and `test/uploader_caption_tiers_test.dart`
  (after a 70 s preparation the request still carries the whole 90 s).
- Checked on the POCO M6 Pro with a Staging profile build of this change
  (version code 10308, `docs/STAGING.md`), the same 4:00 clip split into five
  parts, on Wi-Fi:
  - Smart, mode picked and generate tapped at once (nothing prepared ahead):
    preparing ended 14 s after the tap, uploading took 3 s, the AI 14 s; the
    caption choices showed after 31 s. Before, preparing alone took 64-68 s.
  - Smart, the saved set reopened and generate tapped after 25 s on the
    caption step: the clip was already prepared (uploading within 5 s of the
    tap), choices after 21.5 s.
  - Standard, mode picked and generate tapped at once: preparing 8 s,
    uploading 6 s, the AI 13 s; choices after 26 s.
  - The Staging `AI caption trace` showed `clientTimeoutMs` 89,999 with
    `deadlineMs` 85,000 for both Smart runs and 59,999 with 55,000 for
    Standard, all `ok` with ten frames.
- Not checked on a device: a run that really fails and then prepares again
  (tests cover it), mobile data, other phones, and the Production app, which
  gets the change with its next store build.

## Clip editor picture follows the finger while scrubbing (2026-12-04)

Branch `claude/clip-editor-live-scrub`. On the POCO the owner saw that while
the strip of the clip editor slides, the picture above it stays on the old
frame and changes only once the finger stops. The editor asked the player for
a new frame on every move, and Android's player starts a seek over whenever
the next one arrives, so no frame was ever finished until the strip stopped.
`ClipEditSeekQueue` (`clip_edit_seek.dart`) now sends one seek at a time and
waits until the player has drawn that picture (its buffering ends, at most
2 s) before it sends the newest wanted time; older wanted times are skipped.
Frames now keep coming while the strip or a trim handle moves, and the last
frame is still exact. Moving into another clip does not wait for the old
clip's picture. Other players finish a seek before it returns, so they do not
wait. How many frames show per second depends on the clip: a phone recording
(a key frame about every second) updates several times a second, while a clip
with key frames far apart updates more slowly. The same editor opens from
"ปรับ" on a split part, so it scrubs the same way there.

## "ปรับ" on a split part opens the clip editor (2026-12-04)

Branch `claude/clip-split-part-editor`. The owner found the "ปรับตอน" screen
of "แบ่งคลิปเป็นตอน" hard to use (a still, a short strip and frame buttons)
and asked to use the clip editor exactly as it is ("ตัดคลิปให้พอดี"). "ปรับ"
on a part now opens that same editor on the part: the video plays, the strip
scrolls under the play line, the edges are dragged, and the tool row
(ยกเลิกการเลือก, แยก, ครอบตัด, ลบ), undo and the fit line are unchanged. The
edges stop at the parts beside it, so parts never overlap. Crop is greyed out
and no clip can be added, because a split set cuts each part from the
original clip; split and delete work, and Next needs one piece ("ตอนหนึ่ง
เก็บได้ช่วงเดียว ลบส่วนที่เกินก่อน"). A part that is too long or that the set
refuses keeps the editor open with the reason. Shared parts say
"ใช้ช่วงเวลานี้กับทุกช่องทางที่เลือก". Nothing is cut or uploaded until the seller
confirms the split. The one new message has Vietnamese, Filipino, Japanese,
Spanish and Portuguese text. The frame-button screen stays only for a split screen
opened without its clip file (tests). `uploader_screen.dart` got smaller: the
split screen is built in `uploader_clip_editor.dart`. Checked with widget
tests and offline renders, not yet on a device.

## Seven more phone countries, Brunei and Timor-Leste closed, SMS fraud check SDK (2026-12-04)

- Owner decisions 2026-12-03/04. Phone verification now lists 23 countries,
  the same list the Production Firebase SMS policy allows:
  - Added after Japan, in this order: Hong Kong (+852, 8-digit mobiles
    starting 4 to 9), the Bahamas (+1 242, 7-digit numbers; a typed
    `242-359-1234` drops the area code), the Solomon Islands (+677, 7 digits
    starting 7 or 8), Vanuatu (+678, 7 digits starting 5 or 7), Micronesia
    (+691, 7 digits starting 9), Papua New Guinea (+675, 8 digits starting 7)
    and Belize (+501, 7 digits starting 6). Names in Thai, English,
    Vietnamese, Filipino, Japanese, Spanish and Portuguese.
  - Removed: Brunei and Timor-Leste, because Google Play cannot sell plans
    there (owner rule: no verification SMS where plans cannot be bought). A
    `+673` or `+670` number is now named as not open.
  - The Bahamas share `+1` with North America, so the country keeps `1242` as
    its code and shows it as "+1 242" (`dialCodeText`); a US or Canadian `+1`
    number stays closed.
- The in-app Privacy and Terms summaries (all seven languages), the full
  drafts and the generated API pages name the seven new countries. The full
  Privacy Policy adds that the sign-in system may check device and phone
  number signals before it sends an OTP, to stop fraudulent SMS requests.
- Android now ships the reCAPTCHA SDK 18.7.1
  (`com.google.android.recaptcha:recaptcha`) for reCAPTCHA SMS defense, which
  scores each SMS request for toll fraud. It does nothing until the Firebase
  project turns SMS defense on; the plan is audit mode first, Staging first
  (`FIREBASE_SETUP.md`, "SMS fraud check"). 18.8.0 was skipped because it
  requires core library desugaring, and 18.9.x because it bundles a large
  network library and needs a newer Kotlin than this project uses.
- Not checked on a device yet. Play prices for the seven countries and Laos
  are a separate console step.

## Sign-in page: help line, Threads, tab title and loading line (2026-12-04)

The third group from the owner's review of `postdee.app/app/` (items
12–16). Everything here is website-only; the phone app's sign-in is
unchanged.

- **Help line (`lib/features/shell/sign_in_web_extras.dart`).** Under the
  Terms/Privacy line the website's sign-in (wide and narrow) says
  "เข้าสู่ระบบไม่ได้? เขียนถึงเราที่ postdee.support@gmail.com" / "Trouble
  signing in? Write to us at …" in the same 14 px note style. The address is
  shown as text, so it still helps someone with no mail app, and is a link
  (`login-help-email`) that opens a new mail; when no mail app opens, an
  error toast repeats the address. The address is `postDeeSupportEmail`.
- **"Get the app" for Android phones.** A visitor on an Android phone sees
  a note that trimming clips and buying plans happen in the mobile app and
  one outlined "ดาวน์โหลดแอปจาก Google Play" / "Get the app on Google Play"
  button (`sign-in-get-the-app`, the look of the email button) that opens
  the Google Play page. Desktop and iPhone browsers do not see it (iPhone
  waits for an App Store page, like "Rate PostDee"). The Google Play page is
  still in closed testing, so outside Staging builds the offer stays hidden
  until `postDeePlayListingIsPublic` in
  `lib/features/profile/postdee_store_listing.dart` is set to true
  (`postDeeShowsGetTheApp`; listed in `LAUNCH_CHECKLIST.md`). Staging builds
  show it so the owner can look at it on a phone before launch.
- **Threads among the logos.** `signInWebChannels` has Threads as the fifth
  logo on the wide panel and the narrow page's row, and the website's
  sentence names five channels ("โพสต์วิดีโอเดียวไป TikTok, Shorts, Reels,
  Facebook และ Threads พร้อมกัน", `signInWebChannelsSentence`), used by the
  wide panel's paragraph and the narrow website's subtitle. The phone app
  keeps its two-line, four-channel subtitle.
- **Tab title (`lib/core/layout/postdee_web_tab_title.dart`).**
  `PostDeeWebTabTitle` names the page in the browser tab while it is shown
  ("เข้าสู่ระบบ | PostDee", "Sign in | PostDee Staging"), follows a language
  change from the page's menu and puts the app title back when the page goes
  away. In the phone app it does nothing, so the Android recent-apps label
  stays "PostDee". Only the sign-in page uses it.
- **Share description and tags (`web/index.html`).** The head's description
  is one Thai-first bilingual sentence, with `og:` tags (title, description,
  the public site's 512 px icon) and a `twitter:card`. The front page swaps
  the description for its language from `site.description` in
  `web/site/copy.js` (every table, Spanish and Portuguese included; those two
  were on the Staging site only until 2026-12-09), as it already does for the
  title.
- **Loading line at `/app/`.** While the app code downloads, the PostDee
  mark has "กำลังโหลด…" / "Loading…" under it and a thin moving bar (it stands
  still under reduced motion). After 10 seconds the line says the connection is
  slow. The text follows the front page's language rule (saved choice, then
  the browser language, then English), which the head script now works out
  for both modes without changing anything the front page does; its table is
  inline in `index.html` because the app mode does not load `copy.js`. The
  block is a `role="status"` region.
- **Checks.** `test/web_sign_in_extras_test.dart` (help line on the wide and
  narrow website and not in the app, the mail launch and its failure toast,
  when "Get the app" shows and what it opens, five logos and the five-channel
  sentence, the tab title through the platform channel, and no overflow at
  1440x900, 1024x768, 900x420, 600x800, 375x812 and 360x640 at 1.0x and 1.3x
  text in th/en/vi/tl/ja with the app offer shown),
  `test/web_front_page_test.dart` (head tags, `site.description`, the loading
  table and the unchanged front-page language rule), plus the updated
  `test/web_sign_in_comfort_test.dart` and `test/web_shell_frame_test.dart`
  (five logos), `test/japanese_ui_copy_test.dart` and the other sign-in
  tests.

## Plans that are full or paused for new members (2026-12-04)

The app side of the plan sales limits (owner request 2026-12-04, plan
`docs/superpowers/plans/2026-12-04-plan-sales-limits-and-capacity-alerts.md`;
server side in PR #490). An owner can close a paid plan, cap it at a number of
paying members, or pause extra account sets from the admin console.

- **Reading it.** `subscription.planSales` and `businessPlanOffered`
  (`lib/core/network/api_client/api_plan_sales.dart`, `api_billing.dart`). A
  missing field, product or malformed entry reads as open, so an older server
  closes nothing.
- **Every purchase names its plan.** Purchase readiness sends `plan`
  (`STARTER`, `PRO`, `BUSINESS` or `EXTRA_ACCOUNT_SETS`) with
  `salesProtocol: 1`. `409 PLAN_SALES_CLOSED` / `PLAN_SALES_FULL` stops before
  the store opens and says "แพ็กเกจนี้เต็มชั่วคราว ยังไม่ได้ตัดเงิน
  ลองแพ็กเกจอื่นหรือกลับมาใหม่ภายหลัง", then the paywall reads the plans again
  (`lib/features/billing/plan_sales_errors.dart`). A Business period switch
  while Business sales are switched off still sends no plan, as before.
- **Paywall (app and website).** A plan that is not open keeps its card and
  benefits; its button becomes a disabled "เต็มชั่วคราว" with the line
  "ยังไม่รับสมาชิกใหม่ในแพ็กเกจนี้" (`lib/features/billing/paywall_plan_sales.dart`),
  and it is never the recommended plan. The plan a member pays for always
  counts as open, so renewals and period switches are unchanged. Business
  shows as full when the server offers it but it is paused or full.
- **Extra account sets.** `SALES_CLOSED` shows a disabled
  "ปิดรับซื้อบัญชีเพิ่มชั่วคราว" where the buy button was.
- Copy in Thai, English, Vietnamese, Filipino and Japanese, plus Spanish and
  Portuguese for Staging builds (`lib/core/localization/postdee_copy_plan_sales.dart`).
- Tests: `plan_sales_purchase_test.dart`, `paywall_plan_sales_test.dart`,
  `plan_sales_copy_test.dart` and new cases in the subscription, Business,
  yearly and extra-set tests. Not checked on a device yet.

## Spanish and Portuguese in Staging builds (2026-12-03)

The owner asked for Latin-American Spanish and Brazilian Portuguese, to be
looked at on Staging first.

- **Language picker:** `postdee_ui_languages.dart` registers `es`
  ("Español") and `pt` ("Português (Brasil)") with
  `selectable: AppConfig.isStagingBuild`. Production builds hide them.
- **Copy:** every app-owned message is translated (machine translation with
  a glossary, `tú` and `você`, not yet reviewed by native speakers). Each
  catalog is a main file plus `_create` and `_account` parts
  (`postdee_copy_es*.dart`, `postdee_copy_pt*.dart`). Legacy app-wide
  labels, month and weekday names, the in-app Privacy and Terms summaries,
  phone country names, the moved-account push wording and post stats
  number formats (Portuguese uses `9.800` and `12,4K`) cover both.
- **Website front page:** `web/site/copy.js` has both tables; the picker and
  footer offer them only on the Staging site and local hosts
  (`web/index.html`, `web/site/site.js`).
- **Not changed:** no country opens (phone list, Firebase SMS policy and
  Play prices stay as they are), the Japan seller notice stays Japan-only,
  and iOS does not declare `es`/`pt` yet (the App Store would list them for
  Production builds).
- **Tests:** `spanish_portuguese_ui_copy_test.dart`,
  `spanish_portuguese_widgets_test.dart` (onboarding at 320 dp and 2x text,
  Material dialogs, API notices), `ui_language_registry_test.dart`,
  `language_controller_test.dart`, `postdee_localizations_test.dart` and
  `web_front_page_test.dart`.
- **Not verified:** native review of both translations, a real small phone,
  and a device check of a Staging build.

## Sign-in page: easier to read (2026-12-03)

The second group from the owner's review of `postdee.app/app/` (items 7–11),
approved with "เริ่มเลย". No text of any document changed.

- **Bigger notes on the website's sign-in.** The line above the buttons, the
  helper under them and the Terms/Privacy line are 14 px
  (`PostDeeWebMetrics.signInNoteSize`) in secondary ink on the website. The
  phone app keeps its 12 px caption.
- **Email sign-in dialog (app and website,
  `lib/features/auth/email_sign_in_dialog.dart`).** It was about 280 px wide
  on a big screen; its form is now as wide as the sign-in card (400 px) and
  still shrinks on a phone. The title uses the app's heading weight and the
  dialog the same surface as the app's other dialogs. Creating an account
  shows "อย่างน้อย 6 ตัวอักษร" / "At least 6 characters" under the password;
  validation and recovery messages are 13 px.
- **Channel logos on the narrow website.** A narrow browser window showed
  only the brand, headline and card. It now has one centred row of the four
  channel logos between the subtitle and the card (`sign-in-web-channels`).
  The phone app does not get it.
- **Legal documents (app and website,
  `lib/features/legal/legal_document_body.dart`).** The Terms, the Privacy
  Policy and every other `LegalDocumentScreen` were one block of text. The
  same text is now drawn as bold section headings, paragraphs and bullets
  with a hanging indent. `parseLegalBody` splits the body on blank lines; a
  block whose first line is not a bullet and whose other lines all start
  with `- ` is a section. The parser is lossless (`joinLegalBlocks` gives the
  input back), so write documents in the same shape and nothing else is
  needed. Body text is 13 px in the phone app and 15 px on the website.
- **Short browser windows (`lib/features/shell/sign_in_web_panel.dart`).**
  The wide page's left panel moved out of the shell into `SignInWebPanel`.
  In a window too short for everything it drops the channel logos first,
  then the paragraph, from the measured height of the text in the current
  language, width and text size; the headline and the three benefits stay.
  Whatever still does not fit scrolls together with the wordmark, so nothing
  overlaps. Tall windows look as before.
- **Checks.** `test/web_sign_in_comfort_test.dart` (note sizes on the website
  and in the app, the logo row, the short-window panel, the dialog's width
  and hint, and no overflow at seven window sizes with 1.0x and 1.3x text in
  five languages), `test/legal_document_body_test.dart` (lossless parsing of
  both documents in five languages and of odd shapes, and the drawn
  headings and bullets). `test/terms_english_test.dart` and
  `test/privacy_english_test.dart` read the document back from the drawn
  lines through `test/support/legal_body_finders.dart`. Looked at in a
  browser on a build with Staging settings: wide, 900x420 in Thai and
  Filipino, 1024x500, 375 px, the dialog in both modes and the Terms page.

## Japanese in every build; Japan joins the launch countries (2026-12-03)

The owner asked to offer Japanese in Production ("เปิดในรุ่นจริง") and to open
Japan as a market. Japanese had been selectable only in Staging builds since
2026-12-01.

- **Language picker:** `postdee_ui_languages.dart` no longer limits `ja` to
  `AppConfig.isStagingBuild`; every build offers 日本語. The registry tests now
  expect five selectable languages.
- **iOS:** `Info.plist` declares `ja`, and `ios/Runner/ja.lproj/InfoPlist.strings`
  holds the Japanese permission strings (registered in `project.pbxproj`).
- **Phone verification:** Japan (+81) is a launch country. `070`, `080` and
  `090` mobiles with eight more digits are accepted, the trunk `0` is
  dropped, and a Japanese-language phone starts on Japan. The Production
  Firebase SMS region policy allows the same 18 countries.
- **Seller notice:** `features/legal/japan_seller_notice.dart` adds a
  "Seller information (Japan)" link (特定商取引法に基づく表記 in Japanese) to the
  paywall's legal links, the phone Account menu and the web Account page. It
  opens `https://postdee.app/tokushoho`, a static page in `web/tokushoho.html`.
  New copy is in `postdee_copy_japan_seller.dart` (Vietnamese, Filipino and
  Japanese).
- **Website front page:** `web/site/copy.js` has a Japanese table, the
  language picker and footer offer 日本語, the footer links the seller notice,
  and `site.css` uses the system Japanese fonts when the page is Japanese.
- **Legal summaries:** the in-app Privacy and Terms summaries list Japan
  among the countries.
- **Tests:** `japanese_ui_copy_test.dart`, `ui_language_registry_test.dart`,
  `ios_locale_config_test.dart`, `ios_store_submission_config_test.dart`,
  `phone_verification_countries_test.dart`, `japan_seller_notice_test.dart`,
  `web_front_page_test.dart` and the legal tests.
- **Not verified:** a real +81 OTP, native review of the Japanese text, a
  layout check on a small phone with the system Japanese font, and the iOS
  build.

## Sign-in page: clearer for new visitors (2026-12-03)

The owner asked for a review of `postdee.app/app/` and approved the six
fixes that confused a new visitor most. The sign-in gate is one widget for
the phone app, the narrow website and the wide website
(`lib/features/shell/postdee_shell.dart`, `_LoginGate`).

- **Helper under the buttons (app and website).** The Thai line said "connect
  your Google email" although email sign-in sits beside it, and every
  language only repeated the buttons. It is now one line for newcomers on
  every platform: "ยังไม่มีบัญชี? ใช้ปุ่มด้านบนได้เลย เริ่มใช้ฟรี" / "New to
  PostDee? Use the buttons above. It is free to start." The setup and
  mock-auth messages are unchanged.
- **Line at the top of the card (app and narrow website).** "Connect your
  account once ... does not store your password" read like connecting a
  social channel and clashed with the email form that asks for a password.
  It now says "บัญชีเดียวใช้ได้ทั้งบนเว็บและแอปมือถือ" / "One account works on
  the web and in the mobile app." The wide website leaves it out because its
  left panel already says so.
- **Wide website title.** "เข้าสู่ระบบหรือสมัครใช้ฟรี" / "Sign in or sign up
  for free", because the front page's "start free" button lands here.
- **Website bar (`lib/features/shell/sign_in_web_bar.dart`, website only).**
  A "กลับหน้าแรก" / "Back to home page" link that opens the front page (`/`)
  in the same tab, and the language menu used by age confirmation and
  onboarding. It sits at the top right of the page: level with the wordmark
  on the wide page's form half, and pinned above the centred column in a
  narrow browser window. The wide page's wordmark is a link to the front
  page too. The phone app shows none of this.
- **One Thai name for the Terms.** The app said "ข้อกำหนดการใช้งาน" and the
  sign-in link "เงื่อนไขการใช้บริการ"; every label, the screen title and the
  mention in the privacy summary now use the published document's title,
  "ข้อกำหนดการใช้บริการ". English keys and translations are unchanged.
- **Checks.** `test/web_shell_frame_test.dart` (group `sign-in`, phone group
  and copy group): the wide page's title, bar and wordmark link, a language
  switch from the menu, the narrow website's bar, no bar in the phone app,
  no overflow at 1024x768, 900x420 and 360x640 with 1.3x text in five
  languages, and the new lines in every catalog.
  `test/login_english_test.dart` and `test/app_test.dart` cover the card
  line. The helper line shows only when Firebase sign-in is configured, so
  it was checked in a browser on a Staging build, not in a widget test.

## Website front page (2026-12-03)

The owner found that `postdee.app` looked like a phone app in a browser and
approved a website-style front page (sample canvas 2026-12-03, "เริ่มทำหน้าแรก
เลย"). The website now has a plain front page at `/` and the Flutter app at
`/app/`.

- **One page, two modes.** `web/index.html` stays the Flutter template
  (`<base href="$FLUTTER_BASE_HREF">`, no `{{` placeholders). A small head
  script decides the mode before anything paints: a path of `/app` or
  `/app/...` starts Flutter (`flutter_bootstrap.js`, loading mark, hash URLs
  such as `/app/#/calendar`); any other path shows the front page and loads
  no app code. A legacy link with a route in the hash (`/#/...`) is sent to
  `/app/#/...`. Cloudflare Pages answers unknown paths with `index.html`, so
  `/app/` needs no folder of its own. `web/manifest.json` starts an installed
  web app at `/app/`.
- **Front page files.** `web/site/site.css` (styles scoped to `#site`, the
  app's colours and Anuphan from `assets/fonts/anuphan`), `web/site/site.js`
  (language, app prefetch) and `web/site/copy.js` (all text
  in Thai, English, Vietnamese and Filipino). The Thai text is also written in
  `index.html`, so the page reads correctly before the scripts run. Images are
  the logo and platform icons the Flutter build already ships
  (`assets/assets/...`).
- **Sections.** Header (section menu from 1180 px, language picker, sign in,
  start free), headline "ลงครั้งเดียว ขายได้ทุกที่" with a browser-and-phone
  picture, the five channels, three steps, four features (AI captions,
  calendar, store link, post stats), computer and phone, the four plans with
  Thailand reference prices in baht ("subscribe in the mobile app" on paid
  plans, as on the app's web plans page), six questions, a final call to
  action, and a footer with the legal pages and support email. Store badges
  are left out until the store listings are public.
- **Language.** The front page reads the app's saved choice
  (`localStorage['flutter.postdee_language']`, `fil` read as `tl`), then the
  browser's languages, then English, and saves the visitor's pick to the same
  key, so the app opens in the language chosen on the front page.
- **Same buttons for everyone.** Every visitor sees "sign in" and "start
  free"; a browser that is still signed in lands on Home at `/app/` without
  signing in again. The first upload swapped them for "open the app" when the
  browser held a sign-in; the owner had that removed the same day, because
  "app" reads like the phone app and websites say "sign in".
- **Faster entry.** Pointing at or focusing any app button prefetches
  `flutter_bootstrap.js` and `main.dart.js` once (not with Save-Data).
- **Unchanged.** No DNS, Firebase authorized domain, R2 CORS or Cloudflare
  setting changed: sign-in stays a popup on the same host, now from `/app/`.
  `noindex` stays on both sites through `_headers`.
- **Checks.** `test/web_front_page_test.dart`: four languages with the same
  keys, every key on the page has copy, Thai copy equals the page text, no
  provider names in customer text, `/app/` start and template safety, and
  only shipped assets. In a browser (Staging build served like Pages):
  1440, 1200 and 1024 px wide and 375 px phones in all four languages with no
  sideways scroll, saved language after reload, `/app/` shows the Staging
  sign-in with no console errors, and `/#/x` lands on `/app/#/x`.

## Support chat asks for notification permission; pushes get a named channel (2026-12-03)

The Production push test on the POCO showed two gaps: a member who only used
the support chat was never asked for notification permission (the chat says
the team will notify them of its reply), and Android filed PostDee's pushes
under Firebase's generic "Miscellaneous" channel.

- **Permission after a support message.** `SupportChatScreen` takes
  `requestReplyNotifications` and calls it once per visit, after the first
  message is delivered or the member asks the AI helper to bring in the team.
  A failed send does not ask; its successful retry does. The shell passes its
  optional ask (`_requestOptionalNotifications`, the same one a queued post
  uses: one push gateway, failures ignored, sign-in never interrupted, the
  system decides whether its prompt shows again). The Account tab, Help,
  Security and the website's Account page now open the chat through the
  shell's `_openSupportChat`, like a reply notification, so every chat gets
  the ask and closes when the signed-in account changes.
- **Named push channel on Android.** `AndroidManifest.xml` names
  `postdee_updates` as Firebase Messaging's default channel, and
  `MainActivity` creates it (`PushNotificationChannel.kt`, default importance
  like the fallback) with a name and description in English, Thai,
  Vietnamese, Filipino (`values-tl`) and Japanese. A push that arrives
  before the first launch after the update still uses the fallback channel.
  Members who had switched off "Miscellaneous" get pushes on the new channel
  until they switch it off there; the app-level permission still decides.

Tests: `support_chat_reply_notifications_test.dart`,
`android_push_channel_test.dart`, and two shell tests in
`postdee_shell_test.dart`. Not checked on a phone yet.

## A deleted upload is uploaded again instead of blocking the send (2026-12-03)

The API now deletes finished uploads that no post uses about 8 days after
they complete, besides the files of finished and deleted posts. A draft,
per-channel post or clip set sent again after that gets
`409 UPLOAD_MEDIA_EXPIRED`. The composer used to keep the saved upload
receipt, so every later send named the same deleted file. Now
`uploader_publish_refusals.dart` drops the receipt and saves the draft
without it, and the next send uploads the clip from the phone under the same
request ID. Nothing was created or charged by the refused send. The
message is one generic sentence in Thai, English, Vietnamese,
Filipino/Tagalog and Japanese. The two idempotency refusals moved into the
same part file, so `uploader_screen.dart` got shorter. The in-app privacy
summary (Thai and English) states the 8-day rule. Tests:
`publish_draft_flow_test.dart` (a deleted upload drops the saved receipt and
the next send uploads again), `api_error_message_test.dart` and
`privacy_english_test.dart`.

## Audit run-4 leftovers: the deleted-clip message in every language (2026-12-03)

The message shown when a new post names a clip whose uploaded file was already
deleted (`UPLOAD_MEDIA_EXPIRED`, `core/network/api_error_message.dart`) now has
Vietnamese and Filipino/Tagalog text in `postdee_copy_common.dart` and Japanese
text in `postdee_copy_ja.dart`; before, those languages showed English.
`test/api_error_message_test.dart` checks all three.

## Audit run-4 rounds 2 to 4: Store link images on the web, background notifications, schedule dates, kept posts (2026-12-03)

Merged in PR #465 (`79d414e1`); in the Staging app 12303, on both
websites, and in the Production bundle 2011 (Google Play upload pending). App-side
findings from the same audit (the server-side ones are in the root docs):

- **Store link images on the website (ก3).** Adding a logo, cover or
  background on the website failed every time, because the web engine cannot
  read an image's size from its descriptor. `readLinkInBioImageSize`
  (`link_in_bio/link_in_bio_image_size.dart`) uses the descriptor where it
  can (phones) and otherwise decodes the picture once; the size comes from the
  decoder, so EXIF-rotated photos stay upright.
- **Notifications that arrive while the app is closed (ก4).** The
  notifications list showed only pushes the app saw or the member tapped. The
  Firebase background handler in `main.dart` now keeps each push
  (`notifications/background_push_recorder.dart`) in
  `BackgroundNotificationInbox` (`background_notification_inbox.dart`,
  `SharedPreferencesAsync`, one key per push), only when the push's `userId`
  is the account the app recorded as signed in. The next load of the list
  (start-up, sign-in, or coming back to the app) moves them in, at most 50 per
  account; the push service's message id keeps one entry when the same push
  is also tapped. Deleting the account in the app clears them too. Not on the
  website.
- **Schedule dates across a daylight-saving change (ก5).** Adding 24-hour
  days could save "Tomorrow" or a picked date one day off around a clock
  change (Australia, New Zealand). Every schedule picker (single post,
  separate times per channel, clip-set parts, the website composer) and the
  plan's last schedulable day now use `features/shared/calendar_days.dart`
  (`addCalendarDays`, `calendarDaysBetween`).
- **Clip-split folders (ต3).** A new split removed work folders older than 6
  hours, which could delete the clip Create post was still using after a long
  pause. Folders made in the current app run are never removed as leftovers
  (`clip_segmenter.dart`).
- **Toasts with a button (ต6).** They stayed on screen until used; they now
  leave by themselves after 10 seconds (`postDeeActionToastDuration`). Plain
  toasts still leave after 4 seconds, a toast given its own time (the Store
  link undo toast, 4.5 s) keeps it, and `persist: true` still keeps one.
- **Notification times (ต7).** The history saved phone time without an
  offset, so a trip to another time zone shifted every saved notification. It
  now saves UTC and shows the phone's current zone; entries saved by earlier
  builds still load.
- **Threads topic (ต2).** `cleanThreadsTopic` removes every leading `#`, the
  same as the server, so "##topic" becomes "topic".
- **A kept post after Cancel (`409 POST_ALREADY_PUBLISHED`).** The server keeps
  a post one channel already received. Post detail and Calendar now say so
  ("This post is already live on at least one channel, so it was kept.", in
  every interface language) and keep the post listed with its latest results;
  before, they read the post again but showed a misleading "not canceled,
  try again" or "the status changed" line. The copy never claims that waiting
  channels were cancelled, because only paid posts cancel them.
- **Legacy watermark flag (ต4).** A draft an earlier build saved with the
  retired watermark flag on keeps it when saved and sent, so its upload
  receipt's fingerprint still matches and the clip is not uploaded again. New
  drafts and new split parts still write `false`; nothing applies it.
- **Phone clock set back (ต10).** Clip-set and split-original saves never
  stamp an `updatedAt` before the last save (`ClipGroupDraft.savedAt`,
  `ClipSplitDraftService._sourceSavedAt`), so they no longer fail validation
  or jump around the newest-first lists.
- **Files made ahead for the next part (ต11, ต12).** They stop as soon as the
  set stops (finished, failed or cancelled), even when the stop happens while
  the next draft is being read, and they no longer write Create post's status
  line (`showStatus: false`).

New copy: the kept-post message above (th, en, vi, tl and ja). The server
change that keeps a post one channel already received answers a delete with
`409 POST_ALREADY_PUBLISHED`; older installed builds read the post again after
a refused delete and show it with its results. Tests added:
`test/background_notification_inbox_test.dart`,
`test/calendar_days_test.dart` and `test/post_already_published_cancel_test.dart`,
plus new cases in `test/uploader_watermark_flow_test.dart`,
`test/publish_draft_flow_test.dart`, `test/clip_group_submission_test.dart`,
`test/clip_split_draft_service_test.dart`,
`test/uploader_clip_group_submission_test.dart`,
`test/clip_split_work_directory_test.dart`,
`test/link_in_bio_image_picker_test.dart`,
`test/notification_history_store_test.dart`, `test/postdee_toast_test.dart`,
`test/connections_plan_lock_test.dart`, `test/link_in_bio_manager_test.dart`
and `test/threads_platform_test.dart`. No APK was built yet and nothing was
checked on a phone or in a browser.

## Audit run-4 fixes: account set in drafts, Store link buttons, slow uploads (2026-12-03)

Merged in PR #463 (`f2163995`); shipped with PR #465 above. Four
mobile findings from the security and bug audit of 2026-12-03:

- **Drafts and clip sets remember their account (ส1).** A saved draft keeps
  the account set ("บัญชี N" / "Account N") it was made for in its
  `manifest.json`, and a clip set keeps it in its journal; splitting a draft
  passes it to the clip set and its parts. Reopening a draft, and reopening
  or resuming a clip set, sends every part to that set. If the set was
  removed or is beyond the plan, the channels step shows "Account N, saved
  with this post, can no longer be used to post. Choose the account to post
  to." and sending is blocked; it never falls back to the first account. A
  single draft can pick another account on purpose; a clip set that already
  started sending stops before uploading anything. While account sets are off
  the remembered set is ignored and posts go out as before. Older drafts
  without the field post through the current choice. The set is not part of
  the upload fingerprint, so earlier upload receipts still match. The privacy
  policy (Thai and English) now lists it among the draft data on the device.
- **Store link with email or phone buttons (ส3).** The editor could not load
  a page again once it had a `mailto:` or `tel:` button, because the API
  client accepted only web links. The client now uses the editor's own rule
  (`core/models/link_in_bio_destination.dart`), the same as the server's.
- **Slow uploads (ก1).** Each upload part had one fixed 180-second deadline,
  so three parts sharing a slow uplink could fail. A part now fails only
  after 60 seconds without progress, or when no answer comes after the last
  byte (`core/network/api_client/api_upload_deadline.dart`). Cancel still
  closes a part at once.
- **Account deletion needs a check (ส2).** For the API's new
  `409 ACCOUNT_DELETION_NEEDS_REVIEW` the app says "บัญชีนี้ต้องให้ทีมงาน
  ตรวจสอบก่อนจึงจะลบได้ ยังไม่มีข้อมูลใดถูกลบ กรุณาติดต่อทีมงาน แล้วเราจะลบให้
  เรียบร้อย" (`postdee_shell.dart`).

Copy in Thai, English, Vietnamese, Filipino and Japanese. Tests added:
`test/draft_account_set_store_test.dart`,
`test/uploader_draft_account_set_test.dart`,
`test/uploader_clip_group_account_set_test.dart`,
`test/upload_idle_timeout_test.dart`, plus new cases in
`test/link_in_bio_api_client_test.dart` and `test/postdee_shell_test.dart`.
No APK was built yet and nothing was checked on a phone.

## Five fixes from the POCO walkthrough (2026-12-03)

Branch `claude/poco-walk-fixes`. A read-only walk through the Staging app on
the owner's POCO (build 10307) found five things the app itself could do
better, and the owner said "แก้เลย":

- **Notifications survive a restart.** The notifications screen was empty
  every time the app was opened again, because the list lived in memory only.
  `PostDeeNotificationCenter` now also keeps each signed-in account's list on
  the phone (`notification_history_store.dart`, SharedPreferences): at most 50
  notifications, for 30 days, with their read state. It reloads when the
  signed-in account changes and is removed when the account is deleted in the
  app. Nothing is sent to the server. The header reads "แสดงแจ้งเตือนที่เครื่องนี้
  ได้รับในช่วง 30 วันล่าสุด". The privacy policy (Thai and English) and the legal
  pages generated from it list this on-device data.
- **TikTok draft without the caption.** When the TikTok connection says a
  draft does not carry the caption (`inboxDraftCaptionIncluded: false`), the
  review step now says so on the TikTok row, not only inside the TikTok
  settings sheet. The "TikTok draft" card on the send result page and on the
  post's details has a "คัดลอกแคปชั่น" button, so the seller can paste the
  caption in TikTok. A clip set's result page leaves the button out, because
  each part has its own caption on its own post page.
- **What a paid plan adds.** The Starter card now lists the channels a paid
  plan adds beyond the free plan (built from the server's `freePlanPlatforms`
  in `paid_plan_platforms.dart`, left out when the server does not limit the
  free plan), post stats (only when the server says stats are on), and the 3D,
  Cartoon and Premium Store link themes.
- **Clip card.** A file name that is only a number, which is what the system
  photo picker hands out ("1000001709.mp4"), is no longer drawn over the clip
  or listed in review (`clip_display_name.dart`); a real name gets a shadow so
  it stays readable on a bright frame. The "ดูคลิป" chip lost its check mark.
- **Review notice.** It said the send could not be cancelled, although the
  send page can cancel until the post is created. It now says "เปิดหน้านี้ไว้
  ระหว่างเตรียมและส่ง ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์".

Copy in Thai, English, Vietnamese, Filipino and Japanese. Sending a clip while
the app is in the background (a foreground service) is a larger job and is not
part of this change. Not checked on a phone yet.

## 90 days on the stats screen (2026-12-02)

Branch `claude/post-stats-90-days`. The owner asked for a longer range
than 7 and 30 days; I recommended 90 days now (not "today", because numbers
refresh every few hours and days are counted in UTC, and not a year until
there is a year of data). The stats screen shows a third button "90 วัน"
when the server lists `90d` in the summary's new `ranges`; an older server
sends no list and the screen keeps 7 and 30 days. Under the 90-day totals a
note says "ยอดของแต่ละโพสต์นับถึง 30 วันหลังโพสต์", because the posting
provider stops refreshing a post's numbers 30 days after it is posted, so an
older post's later views are not counted. Copy in Thai, English, Vietnamese,
Filipino and Japanese. Home's card stays on 7 days. The top-post covers,
tap-to-open and the PostDee-only note below were checked on the POCO with
APK 10306 the same evening.

## Top posts with covers, and what the stats count (2026-12-02)

Branch `claude/post-stats-top-post-covers`. The owner asked me to pick the
worthwhile stats improvements and build them. Each post under
"โพสต์ยอดวิวสูงสุด" now shows its small cover beside the caption (the
post's server still from the new `thumbnailUrl` of `GET /post-stats/posts`;
a quiet placeholder when there is none or the server is older), and a tap
opens the post's details, read by its id like a notification's post. The
four numbers moved under the cover and caption so they keep one line on a
360 dp phone. Under the totals card a short note says "นับเฉพาะโพสต์ที่ส่งผ่าน
PostDee ยอดอาจช้ากว่าในแอปเล็กน้อย"; Home's stats card shows the same note
in place of "อัปเดตล่าสุด HH:MM" (no time on Home, as on the calendar). The
note is in Thai, English, Vietnamese, Filipino and Japanese. Rendered offline
at 360 dp, then checked on the POCO with APK 10306 (real Staging covers, a tap
opens the post, both notes shown).

## Every account in sight on the stats screen (2026-12-02)

Branch `claude/post-stats-account-chips`. The owner worried that a new
member would not know the views can be split by account, because the stats
screen only showed "ทุกบัญชี" with a "เปลี่ยน" sheet. From the two drafts
shown (a hint on Home's card, or buttons on the stats screen) the owner chose
only the buttons ("แค่แบบ B"). With two or more account sets the stats screen
now shows "ดูยอดของบัญชี" over one button per choice, side by side like the
7/30-day switch: "ทุกบัญชี", then each account by its name ("บัญชี N" when
unnamed). One tap shows that account; many accounts scroll sideways, and a
long name ends in "…". The "เปลี่ยน" card and the sheet's "ทุกบัญชี" row are
gone, so the shared account sheet is back to sets only; Home is unchanged.
New wording "ดูยอดของบัญชี" in Thai, English, Vietnamese, Filipino and
Japanese ("รวมยอดของทั้ง N บัญชี" removed). Rendered offline at 412 dp
light/dark and 360 dp with 1.45x text.

## Post stats per account (2026-12-02)

Branch `claude/post-stats-account-set`. The owner asked whether a member
with several accounts can see the views of "บัญชี 2". The stats screen
("ดูทั้งหมด" on Home's stats card) now has the calendar's account selector
when the member has two or more account sets. It opens on "ทุกบัญชี ·
รวมยอดของทั้ง N บัญชี", the same total Home shows, and while every account
is shown each ranked post names its account under the caption. "เปลี่ยน"
opens the account sheet, whose first row is "ทุกบัญชี"; picking a set
reloads the totals, the per-app rows and the ranked posts for that set
only, and the 7/30-day switch keeps the set. Home's card still counts every
account. One account: nothing changes. A failed account read keeps every
account with no error. A server that predates the filter answers without
`accountSet`; the screen then goes back to every account and hides the
selector, so it never shows every account's numbers under one account's
name. New wording ("ทุกบัญชี", "รวมยอดของทั้ง N บัญชี") in Thai, English,
Vietnamese, Filipino and Japanese. Rendered offline at 412 dp; not yet
checked on a device (Staging has one account set).

## Clip set review looks like one post's review (2026-12-02)

Branch `claude/clip-set-review-look`. After the set's send page became the
single post's, the owner compared the two review steps on the POCO and asked
for the set's to match ("ปรับเลย"). The set's review step now keeps its one
timing card, then draws each part like the clip of a single post's review:
the part's picture (its cover, else the clip's still kept on the phone) with
"พรีวิว" under it, and beside it the part's name and time (tap for the
part's own time and full summary, as before), its caption, its YouTube
title when it goes to YouTube, and where it sits in the clip. Logos appear
on a part only when the parts go to different channels. Under the parts sits
the single post's "โพสต์ไปยัง N ช่องทาง" list with its แก้ไข button, one row
per channel with the account and how it is posted, the YouTube notice, and
the same warning box (`PublishReviewChannelList`, now shared by both
reviews). The confirm button reads like a single post's: "ยืนยันส่ง N ตอน",
"ยืนยันตั้งเวลา N ตอน", or "ส่งส่วนที่เหลือ" when a part may already have
been sent; the credit line under it is unchanged. Sending, the send page and
the full-screen review of a finished set do not change. No new wording.

## Clip set send page: part label and failure text (2026-12-02)

Branch `claude/clip-set-send-polish`, after the POCO check of the set send
page below (APK 10301: a 2-part set to YouTube Private reached the done page
in about 42 s, both parts live). Two things the check showed are fixed. The
part label named the last part the pre-send checks looked at, so the page
read "ตอน 2/2" before part 1 was sent; it now always names the next part
PostDee has not received, from the moment the page opens. And a set refused
before anything was received (a daily limit) still began with "บางคลิปส่ง
ไม่สำเร็จ ดูในรายการโพสต์ก่อนส่งส่วนที่เหลือ"; that sentence now appears only
once at least one part was received, otherwise the send page and the review
notice give the reason alone. No new wording.

## A clip set is sent on the same page as one post (2026-12-02)

Branch `claude/clip-set-send-screen`. During a timed test send on the POCO
the owner noticed that a split clip set was sent inside the review step,
with clip tiles and lines filling in, while a single post opens the
full-screen send page, and asked for the two to look the same, with the
review page itself never changing. Confirming a set now opens that same
send page: the usual stage title with the part being sent under it ("ตอน
1/2"), one bar for the whole set, the same steps and notice. When every
part is received, the done page shows the set's title and one row per part
(its channels and time), each opening its post, plus the usual TikTok draft
next step and Done, which closes the composer as after a single post. A
part PostDee did not receive shows the page's usual failure view with how
many parts it already has; Try again sends only the rest and Back returns
to the review, which keeps its layout and only adds a notice. The review
never shows the clip tiles or a results list any more. No new wording: the
page reuses the set's existing texts in every language.

The same test also showed the line reading "กำลังตรวจความพร้อม" for about
40 s while the next part's file, made ahead during the previous upload, was
still being finished; that wait now reads "กำลังเตรียมข้อมูล". Not yet
checked on a device.

## Watermark renderer deleted (2026-12-02)

Branch `claude/remove-watermark-renderer`. The automatic watermark was retired
earlier the same day and its renderer was left unreachable until the
render-speed work on the send pipeline (PR #442) landed; it has now landed, so
the dead code is gone.

- Deleted `watermark_video_processor.dart` and its test. The PostDee logo
  asset stays because the app's header and web sidebar show it.
- `UploaderScreen` lost `watermarkVideo`, `growthToolSettingsStore` (it only
  read the old `auto_watermark` setting), `_applyAutoWatermark` and the
  watermark preference helpers. A send no longer has a watermark branch or the
  "ใส่ลายน้ำแล้ว · " result prefix, and `shouldApplyPostDeeWatermark` is gone.
- Trim to fit always cuts the seller's clip: no watermarked base, no
  `endsMayExceedSource` (removed from `ClipSegmentRequest` with its end-slack
  rule), and kept retry files no longer hold a watermarked copy or a separate
  base size.
- `PublishFlowStage.applyingWatermark`, the review note "ลายน้ำจริงจะถูกใส่
  ตอนส่งโพสต์", the stage, progress and failure copy are removed from the Thai,
  English, Vietnamese, Filipino and Japanese catalogs.
  `PublishReviewSummary`, `PublishReviewScreen` and `PublishPostPreviewData`
  lost their `watermarkEnabled` field. The `post_publish_started` analytics
  event no longer sends `watermark_enabled`, and `watermark` is no longer a
  publish-failure reason.
- Kept for compatibility: `PublishDraft.watermarkEnabled` and its manifest
  field (new saves write `false`), the clip-group and clip-split copies of it,
  its place in `publishMediaContentFingerprint` (so receipts saved by earlier
  builds still match), and `growth_tool_settings_store.dart`. The native Media3
  logo overlay is unused but untouched.

Tests: an old draft with the watermark on still loads and sends the original
clip (`publish_draft_flow_test.dart`, `uploader_trim_send_test.dart`,
`uploader_publish_retry_reuse_test.dart`), and a send uploads the original
clip with no watermark note (`uploader_watermark_flow_test.dart`).

## Create post: red clip-length boxes removed (2026-12-02)

Owner decision 2026-12-02: the red boxes on the clip step ("TikTok ต้องใช้คลิป
ยาวไม่เกิน 10 นาที จึงโพสต์ช่องทางนี้ไม่ได้", one per too-long or too-short
connected channel) repeated what the length card below them already says
("ความยาวคลิปที่แต่ละช่องทางรับได้", with "ยาวเกินไป N วินาที" on each channel
that does not fit), so they are gone.

- `_buildDurationWarnings` in `uploader_screen.dart` is now
  `_buildDurationNotes`: it keeps the "reading the clip length" line and the
  green note for a channel with a chosen part, and draws no red box. The boxes
  are gone from both the clip step and the caption step (they appeared on both).
- Nothing else changes: the channels step still marks a too-long row and only
  offers trimming when it is tapped, Next and the final confirm stay blocked
  for a selected channel that does not fit, and the outgoing file is still
  checked before upload.
- Tests: `uploader_duration_alerts_test.dart` now checks the length card rows
  and that no red box shows on the clip or caption step; the trim flow and trim
  send tests check the length card instead of the box.
- Not checked on a phone yet.

## Android: picked-clip copies no longer fill the phone (2026-12-02)

Found while testing trim to fit on the owner's POCO M6 Pro (Staging build
10284): `cache/picked_clips` held 67 copies, about 10.9 GB, the oldest from
2026-11-27. `ClipPicker.kt` copies every picked clip into
`cache/picked_clips/<uuid>/` (and its still into `cache/picked_clip_thumbnails`)
and removed a copy only when the copy failed or was cancelled. Production build
2010 has the same picker.

- Only Flutter's memory points at a picked copy: a saved draft copies the video
  into `files/publish-drafts/…/media/` and stores relative paths, and no other
  store keeps an absolute path. So a copy made before the app's process started
  cannot be in use.
- New `PickedClipCache.kt`: every copy and still is recorded for the current
  process before it is created. When the clip picker starts (each Flutter
  engine), a low-priority background thread deletes every entry in both
  folders that the current process did not make. Copies made since start stay,
  because the composer, the clip editor, a clip split or trimming at send may
  still read them; the next start removes them. A failed or cancelled copy is
  still deleted at once.
- No age rule for copies from the current run: a composer left open in the
  background could lose its clip. Android may also clear the cache folder by
  itself when the phone runs low on space.
- Tests: `PickedClipCacheTest.kt` (earlier runs removed, current run kept, a
  reserved copy never removed, stills and stray files removed, other cache
  folders untouched) and a draft-store test that a draft outlives removal of
  the picked copy it was saved from.
- Not checked on a phone yet. The first start of a build with this change
  frees the space the old copies took.

## Three upload parts at once (2026-12-02)

Branch `claude/parallel-upload-parts`. The owner asked for faster posting
without uploading in the background ahead of time, starting with the cheapest
step. A clip is uploaded in 16 MB parts, and each part asked the server for
its address and then waited for the previous part; now up to three parts
travel at once. A cancel or a part that fails after its retries stops the
others at once and the upload is aborted as before; the progress bar counts
every part's bytes together. No server change. How much faster depends on
the connection (most on mobile data, little when the line is already full);
not yet measured on a device.

## Faster cuts and renders: fast engine at send, Media3 renders (2026-12-02)

Branch `claude/fast-cuts-and-renders` (`claude/fast-trim-send` +
`claude/media3-renders`). The owner asked that every cut and render use the
speed work clip splitting got in PR #333/#341/#357.

- Trims at send time (automatic or a chosen part) go through
  `FastClipSegmenter`: a part is stream-copied or made on the video hardware
  only when it then needs no render FFmpeg's part would not
  (`ChannelTrimCutPlan`); otherwise FFmpeg cuts it as before.
- Per-channel publish files and clip editor exports try Media3 on the video
  hardware first (`MediaRenderer.kt`, `ConstantFrameRateEffect.kt`,
  `runCheckedMedia3Render`), with today's FFmpeg path as the unchanged
  fallback. HDR and iOS stay on FFmpeg.
- POCO M6 Pro, APK 10291, every send cut offline before upload (nothing
  posted): a constant-rate 10:20 clip trimmed for TikTok (9:59.5) and YouTube
  (2:59.5) was cut in about 11 s by stream copy (about 5 minutes before); a
  2:00 variable-rate clip's TikTok file was made by Media3 in about 53 s at
  exactly 30 FPS; a 1:00 landscape clip's 9:16 YouTube copy in about 31 s,
  picture at y=656 as FFmpeg places it; a clip editor export with the middle
  deleted (1:37) in about 42 s with a frame-exact seam.
- Known: a stream-copied part of a B-frame source can swap its very last
  frame (one 1/30 s skip at the end), within every length limit. A variable-
  rate TikTok trim still uses FFmpeg. Not yet verified: a real post of a
  copied or Media3-made file on each platform.

## Clip editor picture on a black upright stage (2026-12-02)

Branch `claude/clip-editor-stage`. On the POCO the owner saw a landscape clip
float in the middle of the light editor page and asked whether it should sit
in a frame. Of the two options shown, the owner picked "แบบ 1": the picture
now sits on a black 9:16 stage as tall as the preview area allows, like the
clip card on the clip step and the full-screen preview. The finished frame is
centred on it at its own shape: an upright clip fills the stage, a landscape
clip leaves black bands above and below with a soft light edge marking where
the frame ends. The page, buttons and strip keep the app's light or dark
theme; a hairline keeps the stage apart from the dark page. New widget
`clip_edit_stage.dart`; `ClipEditStyle.frameEdge` is now a fixed soft white.

## Next clip of a set prepared during the upload (2026-12-02)

Branch `claude/clip-set-prefetch`. The owner's third step for faster posting:
when a set of several clips is sent, each clip used to wait for the clip
before it to finish uploading before its own file was even prepared. Now,
as soon as one clip starts uploading, the next clip's file is prepared at
the same time, so its upload can start straight away. The prepared file is
used only when the clip, channels and settings still match exactly;
otherwise the clip is prepared again as before. Files made for a clip that
is not sent (the set stopped, the account changed, the composer closed) are
deleted. Clips with their own trims or per-channel times are prepared as
before. Not yet checked on a device.

## Every posted file at most 1080p (2026-12-02)

Branch `claude/publish-1080p`. The owner asked why a 4K clip is uploaded at
4K when short-video platforms show about 1080p, and decided that every
channel, YouTube included, gets one 1080p-class file. A 1440p or 4K clip is
now encoded once at 1080p class (with or without TikTok, and for a 4K cut
too) instead of uploading the 4K main plus a 1080p copy for Instagram and
Facebook. Clips of 1080p or smaller are unchanged. The upload is several
times smaller and TikTok's preparation of a phone clip runs at 1080p instead
of 4K. The website composer is unchanged (it uploads the original). Not yet
checked on a device.

## Clip editor scissors on the preview (2026-12-02)

Branch `claude/preview-edit-shortcut`. The owner asked for a shortcut to the
clip editor in the top-right corner of the full-screen "พรีวิว", as a
scissors icon, so a seller can cut parts out of a clip even when no channel
finds it too long (before this, the editor opened only from "ตัดคลิปให้พอดี"
for an over-length channel). The scissors show on the composer's "watch
clip" and the review step's preview on phones; the website, clip set parts
and sent posts have none. Tapping them closes the preview and opens the
editor with no channel limit. Any edit, a plain trim included, makes a new
clip that replaces the old one on every channel, as picking a new clip does,
so that clip's cover, per-channel parts and per-clip settings start over;
closing the editor or keeping the clip changes nothing. The tooltip reads
"ตัดต่อคลิป" / "Edit clip" with Vietnamese, Filipino and Japanese text.
`uploader_screen.dart` got smaller: both preview openers moved to
`uploader_video_preview.dart`. Not yet checked on a device.

## Automatic watermark retired (2026-12-02)

Branch `claude/retire-watermark`. The owner decided the watermark is not
needed ("ลายน้ำไม่จำเป็นต้องมี") and that nothing in the plans may mention it.

- `shouldApplyPostDeeWatermark` always returns `false`. The old growth-tool
  `auto_watermark` setting and a draft saved with `watermarkEnabled: true` are
  still read so older devices and drafts load, but a send uploads the original
  clip and the review shows no watermark note.
- The paywall no longer lists "ลายน้ำอัตโนมัติ" under Starter; its English,
  Vietnamese, Filipino and Japanese entries are gone too.
- `watermark_video_processor.dart` and `_applyAutoWatermark` stay for now,
  unreachable, because other branches are editing the send pipeline; delete
  them after the render-speed work lands (see "Retired Features" in
  `AGENTS.md`).
- The service feature list in both terms-of-service drafts no longer mentions a
  watermark; the API's generated legal pages change on the next API deploy.

Tests: `uploader_watermark_flow_test.dart` now proves the old setting adds no
watermark; `publish_draft_flow_test.dart` proves an old draft with the
watermark on sends the same post as one without it.

## Automatic trim says the cut happens when posting (2026-12-02)

Branch `claude/trim-cut-at-send-hint`. The owner tapped "ตัดอัตโนมัติ" on
their POCO M6 Pro, saw no render, and asked whether it really cuts. It does:
choosing only saves the part ("ส่งช่วง 0:00.0–1:29.5"), and the clip is cut
when the post is sent ("กำลังตัดคลิป..." during preparation). The automatic
tile in the "ตัดคลิปให้พอดี" sheet now says so: "เก็บช่วงต้นคลิป
ตัดส่วนท้ายที่เกินออกตอนกดโพสต์", with English, Vietnamese, Filipino and
Japanese text. "เลือกช่วงเอง" keeps its wording, because a split, deleted
middle or crop in the clip editor renders at once.

Device check before the change (Staging 10284 on the POCO, 2026-12-02): a
10:20 test clip with a timer overlay, trimmed automatically for TikTok
(9:59.5) and YouTube Shorts (2:59.5), was cut at send in about 5 minutes for
both parts. The phone was put offline before upload, so nothing was posted;
the copied parts were 599.500 s and 179.500 s, frame-exact (last frames
00:09:59.467 and 00:02:59.467), 1080x1920 30 fps with audio. Still not run on
a device: uploading and posting a cut file.

## Less AI-template decoration across the app (2026-12-01)

Branch `claude/remove-ai-look-clutter-2`, after PR #426. The owner approved
removing the six kinds of "looks AI-made" decoration a whole-app review found.
Only the look changed; flows, billing, publishing and account logic did not.

- Icon chips (an icon in a tinted square or circle beside a heading) are gone
  from Home (store link, empty posts, stats card), the schedule panel, the trim
  and split choices, Connections, the plan card, phone and age verification,
  every status dialog, the delete-account sheet and Notifications' empty state.
- Text buttons and menu rows no longer carry icons whose label is clear:
  create post (change clip, cover, drafts, save, undo AI, edit part, channel
  settings, the AI button), schedule mode and day/time chips, review
  (confirm, preview), results, Calendar, Plans, Store link, Post details,
  Account menu rows, Connections, support. The create-post header buttons show
  their icon only when the header has shrunk.
- "All good" lines removed: "อัปเดตข้อมูลล่าสุดแล้ว", "· พร้อม" after the
  YouTube privacy, "พร้อมโพสต์ · ตรวจแล้ว", "แคปชั่นพร้อมแล้ว…"; the send
  result says it once.
- Gray lines that repeated the screen are gone (Home, empty video slot,
  channel box, clip editor hints, the Connections "secure sign-in" badge,
  the store-link review note).
- "·"-joined sentences now read as sentences or comma lists (Calendar
  summary, next post, drafts header, review details, schedule hints, plan
  footers, credit lines, link count).
- Drop shadows removed from platform logos, review cards, post result rows,
  notification rows, dialogs and the Edit profile card.
- Kept: `PostDeeSuccessMark` (phone verified, post sent), picker checks,
  status pills, platform logos, storefront theme art, the paywall
  "แนะนำ" badge (owner to decide).
- New and changed copy has Thai, English, Vietnamese, Filipino and Japanese
  entries; old entries stay for the website pages that still use them.

## Bottom toasts: one tinted card instead of the dark bar (2026-12-01)

Branch `claude/notice-toast-redesign`. The owner sent a screenshot of the
plans screen's "ยังโหลดราคาแพ็กเกจนี้ไม่ได้ กรุณาลองใหม่" bar and said it
did not look good: Material's default snackbar was a dark, square,
full-width bar stuck to the bottom edge, drawn over the phone's own
navigation buttons, with no sign of whether the message was a failure or a
confirmation. Shown three rendered options, the owner picked "แบบ 3": a
card tinted by what the message is about.

- `features/shared/postdee_toast.dart`: `postDeeToast(content, tone: ...)`
  returns the SnackBar every screen shows. It floats 16 dp from the sides
  and 12 dp above the tab bar, a screen's bottom bar or the system buttons,
  has rounded corners and a hairline border, and a leading icon:
  `error` (light red, red alert icon), `success` (light green, green check)
  and `info` (neutral, grey info icon). Actions keep the tone's ink, except a
  neutral toast's action, which is green so it never looks disabled. Dark
  mode uses deep opaque tints of the same colours. Create post's toasts sit
  90 dp up (`postDeeToastAboveButtonsMargin`), above its Back/Next buttons,
  as its undo toast already did.
- All 43 hand-made snackbars (Calendar, post detail, the shell, create post
  and its send screens, Account, Connections, Store link, Home, plans, the
  website's home, Back to exit) now go through it, each with a tone chosen
  from its message. `showPostDeeUndoToast` is a success toast built on it.
- `AppTheme.snackBarTheme` gives a bare `SnackBar` the neutral floating card,
  so a toast added later without the helper still does not look like the
  old bar. New tokens: `AppTheme.toast*Background/Border`, `toastMargin`,
  `toastText`.
- Tests: `test/postdee_toast_test.dart` (tones in both themes, action
  colours, a toast with an action still waits for it, the card stays above a
  48 dp navigation bar, the theme fallback, the undo toast, and a source
  check that fails on any `SnackBar(` built outside the helper).
- Renders: `artifacts/notice-toast-redesign-2026-12-01` in the root
  checkout (`final-before-after.png`, `final-tones-before-after.png`). Not
  yet seen on a phone.

## Status lines without decorative icons (2026-12-01)

Branch `claude/remove-ai-look-clutter`. The owner pointed at the green check
in front of "พอดีกับ Facebook Reels (ไม่เกิน 1:29.5)" in the clip editor: it
looked cluttered and gave away an AI-made design. Every one-line status or
hint is now text only.

- `PostDeeNotice(subtle: true)` draws a line of text with no icon (about 30
  lines across the app: create post, clip split, TikTok settings, caption
  style examples, connections, paywall, age confirmation, the Instagram
  hashtag warning). A given `color` now tints the text instead of the icon.
  Boxed error and warning notices keep their icon.
- Text-only status lines: the clip editor fit line (both readings), the
  channel length rows ("ผ่านเกณฑ์เวลา", "ตัดเหลือ …", "ยาวเกินไป …"), the
  create-post bar summary, the clip-set part note, the store-link save line,
  the email pill on Edit profile, the cover-editor note heading, and the
  website composer's channel status and Facebook line.
- Kept: picker selection checks, post status pills, platform logos, the
  boxed notices' icons, and the clip editor's moving time ruler.
- Tests: `clip_editor_screen_test.dart`, `design_level2_test.dart`,
  `instagram_hashtag_limit_test.dart` and `video_duration_guide_test.dart`
  check that these lines carry no icon.

## Japanese in the Staging app's language picker (2026-12-01)

- Owner request: show the Japanese translation so it can be tried ("Yes, show
  it"). `core/localization/postdee_ui_languages.dart` now registers Japanese
  with `selectable: AppConfig.isStagingBuild`.
- Staging builds (`POSTDEE_STAGING_BUILD=true`: the Staging APK and the Staging
  website) offer 日本語 in the picker and start in Japanese on a Japanese
  phone. Production builds and tests keep it hidden, as before.
- Still open before Production offers it:
  - a native review;
  - a 320 dp layout check;
  - the iOS language settings;
  - the Japan market decisions (+81, JPY prices, legal lines).
- Tests: `japanese_ui_copy_test.dart` checks that Japanese follows the
  Staging flag and stays hidden in tests.

## Create post: the header never grows back by itself (2026-12-01)

Branch `claude/create-post-header-direction-snap`. On a phone the owner
found that a short scroll down made the create-post page scroll back up by
itself: the header had shrunk part way and, on release, grew back to full
size (slowly, in 450 ms) and pushed the step down. They asked for the first
version of the header, where scrolling down shrinks it and only scrolling up
brings it back.

- `UploaderCollapsingHeader` grows back as fast as the finger moves again,
  as in the first version (the half-pace growth and the 450 ms grow from
  2026-11-30 are gone; every settle is 200 ms, ease out).
- Letting go part way no longer settles on the nearer size: the header
  finishes the way the seller was scrolling, small after a scroll down and
  full size after a scroll up. The first move of a gesture sets the way and
  turning back takes 8 px, so a lifting finger's wobble never turns it back.
  A fling or jump to the top still shows the whole header at once, and only
  the seller's own drag stops a settling header.
- The step's list always takes a drag (`AlwaysScrollableScrollPhysics`): a
  short step that fits on screen once the header is small can still be
  pulled down to grow the header back.
- Unchanged: the Back/Next bar below (direction-snapping since 2026-11-30),
  full header on a new step, off in the clip-set editor, app scrolls leave
  the header alone.
- Tests: `test/uploader_collapsing_header_test.dart` (the release checks fail
  on the previous header).

## Create post: the small bar stays small until the seller scrolls up (2026-11-30)

Branch `claude/create-post-action-bar-direction`. Trying the shrinking bar
below on the emulator, the owner found that it bounced on short scrolls: it
grew again at the end of a step and settled back to full size after a short
drag. They asked for the status line to go as soon as they scroll down and
to come back only when they scroll up.

- `UploaderShrinkingFooter` no longer follows the finger. A scroll of 16 px
  toward the step's end (a drag, its fling, or pushing on at the end) sends
  the bar to its small size in 200 ms; 16 px back toward the start sends it
  to full size. It never stops half way and the end of a step keeps the
  small bar, so the review step's credits line also stays folded until the
  seller scrolls up a little.
- A step near its end moves down with the shrinking bar instead of landing
  past its new end and springing back; a step already springing back from
  past its end (an iPhone bounce) is left alone, and that spring back does
  not count as scrolling up. A step whose content would not exceed the room
  above the small bar by 48 px (counting the header as if it were gone)
  keeps the full bar, so shrinking never leaves it unable to scroll (which
  brings the bar back).
- Unchanged: full size at the top of a step, on a new step, when a step
  cannot scroll, in the clip-set editor, in the large-text caption keyboard
  layout and with a screen reader; app scrolls leave it alone.
- Tests: `test/uploader_shrinking_footer_test.dart`,
  `test/uploader_action_bar_shrink_test.dart`.
- The header above grows back more gently (owner: it came back too fast):
  `UploaderCollapsingHeader` grows at half the finger's pace while the seller
  scrolls up (the content still follows the finger one to one), a release
  while it grows lets it finish growing in 450 ms (ease in and out) instead
  of settling back to small, and a fling or jump that reaches the top grows
  it the same way instead of snapping. Shrinking is unchanged. Test:
  `test/uploader_collapsing_header_test.dart`.

## Closed-test feedback: password eye, Back to exit, Rate PostDee (2026-11-30)

Branch `claude/tester-suggestions`. The paid closed-test report (Google Play
closed testing) found no crashes or bugs and suggested small changes; the
owner chose these three.

- **Show the password.** The email sign-in password has an eye button that
  shows and hides it (tooltip "แสดงรหัสผ่าน" / "ซ่อนรหัสผ่าน"). The password
  starts hidden, and the field never offers keyboard suggestions, so a shown
  password is not learned by the keyboard. The dialog moved out of the shell
  into `lib/features/auth/email_sign_in_dialog.dart` (`EmailSignInDialog`);
  `postdee_shell.dart` is now under the default line ceiling and left
  `test/file_size_budget_test.dart`'s exception list.
- **Back does not close the app by accident (Android only).**
  `PostDeeBackToExitGuard` (`lib/features/shell/postdee_back_to_exit.dart`)
  wraps the phone shell. Back on Calendar or Account goes to Home. The Store
  link tab keeps its own Back handling (an open section returns to the page,
  unsaved edits are saved first, then it goes Home); before, an idle Store
  link tab let Back close the app. On Home the first Back shows "กดย้อนกลับอีกครั้งเพื่อออกจากแอป" and
  only a second Back within 2 seconds leaves the app the normal way. Pushed
  screens (Create post, post details, sheets) still close first. The website
  and iPhone are unchanged.
- **Rate PostDee.** Account → Settings and help has a "ให้คะแนน PostDee" row
  under Help, Android app only. It opens PostDee's Google Play page
  (`com.postdee.postdee_mobile`, also from Staging builds) in the Google Play
  app and says "เปิด Google Play ไม่ได้ กรุณาลองอีกครั้ง" if it cannot. iPhone
  gets the row once PostDee has an App Store page.
- New copy has Thai, English, Vietnamese, Filipino and the hidden Japanese
  catalog.
- Not done from the report: a "Share app" entry and the store description
  rewrite (no code).
- Tests: `test/email_sign_in_password_toggle_test.dart`,
  `test/shell_back_to_exit_test.dart`, `test/profile_rate_app_test.dart`.

## Create post: the Back/Next bar shrinks on scroll instead (2026-11-30)

Branch `claude/create-post-action-bar-shrink`. After seeing the sliding bar
below on the emulator, the owner found it odd and asked for the bar to
shrink like the header above instead of disappearing.

- `UploaderShrinkingFooter` (`lib/features/uploader/uploader_shrinking_footer.dart`,
  renamed from `uploader_scroll_away_footer.dart`) builds the bar for a
  shrink amount from 0 to 1. While the seller scrolls a step down, the
  status line ("เลือกแล้ว 3 ช่องทาง") folds away and has faded by half way
  (`UploaderShrinkingFooterFold`), Next gets 4 px shorter (52 to 48, never
  below the theme's 48 px touch size), and the padding tightens by 8 px, so
  the bar is about 40 px shorter while Back and Next stay on screen and can
  be tapped. Like `UploaderCollapsingHeader`, it measures how much shorter
  the bar gets, so it shrinks exactly as fast as the finger moves.
- Kept from the sliding bar: scrolling up grows it back at once, a release
  half way settles on the nearer size, it never shrinks by more than the
  content left below (no jump back), the end of a step opens it fully, only
  the seller's own drags and flings change it, and the top of a step, a new
  step, a step that cannot scroll, the clip-set editor, the large-text
  caption keyboard layout and a screen reader keep it at full size.
- The bar's code moved out of `uploader_screen.dart` into the part file
  `lib/features/uploader/uploader_action_bar.dart`; the screen's line ceiling
  in `test/file_size_budget_test.dart` dropped to 12600. The test helper
  `showUploaderActionBar` was removed, because Next can always be tapped.
- Tests: `test/uploader_shrinking_footer_test.dart`,
  `test/uploader_action_bar_shrink_test.dart`.

## Create post: the Back/Next bar slides away on scroll (2026-11-30)

Replaced the same day by the shrinking bar above (PR #401 was the sliding
version).

Branch `claude/create-post-action-bar-hide`. The owner asked for more room
while scrolling a create-post step and chose, from a two-option mock, the bar
that slides away completely (option A) over one that only gets shorter.

- `UploaderScrollAwayFooter` (`lib/features/uploader/uploader_scroll_away_footer.dart`)
  holds the step and the bar. Scrolling a step toward its end slides the bar
  down off the screen with the finger and the step takes the room; scrolling
  back up brings it back at once. Letting go part way settles on the nearer
  of shown and hidden.
- The end of a step always has the bar: the bar never hides more than the
  content left below the screen, pushing past the end lifts it into view
  together with the content, and a scroll that stops at the end shows it, so
  the last row sits right above Next.
- Only the seller's own drags and flings move it. Scrolls the app makes
  (bringing a field into view, jumping to the top) leave it alone; the top
  of a step, a new step, a step that cannot scroll, the clip-set editor, the
  large-text caption keyboard layout and a screen reader
  (`accessibleNavigation`) keep it shown. Mouse-wheel scrolling on the
  website does not move it, like the shrinking header.
- A bar that slid away cannot be tapped and is not announced.
- Tests: `test/uploader_scroll_away_footer_test.dart`,
  `test/uploader_action_bar_scroll_away_test.dart`.

## Website, web-native pages (2026-11-29)

Branch `claude/web-native-ui`. Owner feedback after phase 2: "the website
looks too much like the phone; the website should be a website, only the
system should be the same". Wide browser windows (900 px and wider) now show
real web pages; narrow windows, phones and tablets are unchanged.

- **Frame.** `PostDeeWebSidebar` (248 px, one filled "สร้างโพสต์", nav rows,
  the account row at the bottom) beside a content-area navigator
  (`PostDeeWebContentNavigator`): pages pushed with `PostDeeWebPageRoute` open
  beside the sidebar and the browser's back button closes them first.
  `showPostDeeSheet` and the floating cards become centred dialogs.
- **Pages** (`lib/features/web/`). Each destination reads the shell's loaders
  and actions through `WebShellScope.of(context)` and reuses the phone
  screen's state, rules and messages through a flag that defaults to the
  phone behaviour:
  - Home (`WebHomePage`): count tiles from the seller's own posts, recent
    posts table, next scheduled posts, store link card.
  - Calendar (`WebCalendarPage`, `CalendarScreen.layoutBuilder`): month or
    week grid, channel filters, account-set selector, a selected-day panel
    beside the grid (under it at 1024 px).
  - Posts (`WebPostsPage`, `PostsScreen.wideLayoutBuilder`): search, status,
    channel and date filters, a table, and the post detail in a side panel
    (`PostDetailScreen.embedded`; it overlays the table below about 1100 px).
  - Channels (`WebChannelsPage`, `ConnectionsScreen.webLayout`): four channel
    cards in a 2x2 grid, account-set tabs.
  - Store link (`WebStoreLinkPage`, `LinkInBioScreen.webLayout`): editor with
    a live preview beside it (under it below 1100 px).
  - Account (`WebAccountPage`, `ProfileScreen.webLayout`): a section list and
    cards for profile, plan and credits, language and display, help, privacy
    and account deletion.
  - Plans (`PaywallScreen.webParentTitle`): four plans in a row (two by two at
    1024 px) with a breadcrumb to the page that opened it.
- **Web rules.** One filled button per area; header create buttons are
  outlined because the sidebar's create is the primary. Buying plans or extra
  account sets says to buy in the mobile app (`canBuyPlans`). Signing out on
  the website says "in this browser".
  The website lists Business whenever the server has it on sale, although it
  has no store gateway.
- **Tests.** `test/web_*_page_test.dart` host each page under the shell scope
  at 1440x900 and 1024x768 with `PostDeeLayout.debugIsWebOverride`. Finders
  do not see paint order: the first browser check found the calendar grid
  hidden under its card's foreground fill, now covered by a test.
- **Checked in a browser (2026-11-29, local mock API):** Home, Calendar
  (month and week), Posts with the side panel, Channels, Store link, Account,
  Plans with its breadcrumb and browser back, and the sign-out dialog, at
  967 px and 1440 px windows. Not checked: a real account on Staging.

## Japanese interface translated, not yet selectable (2026-11-29)

- Owner request: "start Japanese". The whole app is translated into Japanese,
  but customers cannot pick it yet (`selectable: false`). Thai, English,
  Vietnamese and Filipino are unchanged.
- App copy:
  - `core/localization/postdee_copy_ja.dart` translates all 2,596 app-owned
    English messages (style: です・ます).
  - It is registered as `'ja'` in `postDeeUiTranslationsByLanguage`.
  - The translation is model-assisted. It has not been reviewed by a native
    speaker.
- Dates read year-month-day with unit marks: "2026年11月12日", "11月12日",
  and the Calendar title "2026年11月". Weekday labels are 月 to 日.
- Other Japanese text:
  - the in-app Privacy and Terms summaries;
  - the names of all 17 phone countries;
  - the "account moved" notice;
  - the older app-wide labels, aligned with the catalog (for example the
    Store link tab is ストアリンク).
- API:
  - `APP_LANGUAGES` includes `ja`.
  - Push notices, the store page footer and its 404 page have Japanese text.
  - The AI caption fallback is ภาษาญี่ปุ่น.
  - The pushes that the app re-words match the app catalog word for word; a
    test reads the Dart file to check this.
  - The public store page answers in Japanese only when a visitor's browser
    names Japanese. A `*` wildcard still falls back to the earlier four
    languages.
- Tests:
  - `test/japanese_ui_copy_test.dart` checks that the catalog is complete,
    with placeholders, line breaks and no Thai.
  - It also covers dates, legal layout, country names and the moved notice.
  - The tests that used `ja` as an "untranslated language" example now use
    `ko`, `id` or `ms`.
- Not done yet, before Japanese can be offered:
  - iOS bundle localizations and the Japanese permission strings;
  - a 320 dp / 2x layout check with the system Japanese font;
  - native-speaker review;
  - opening Japan: +81 phone verification and SMS, JPY prices in Play, the
    legal line, and a check under the Specified Commercial Transactions Act.
  - These need the owner's decisions.

## Website, phase 2: create and schedule posts (2026-11-29)

Branch `claude/web-phase2`. The website now creates posts. It is a separate
page built for the browser, `lib/features/web_composer/`, not the phone
composer: `uploader_screen.dart` needs FFmpeg, `dart:io` files, the draft
store and Android channels at about ten points on its send path, and almost
all of its UI is private.

- **Page.** `WebComposerScreen` (route `PostDeeLayout.webComposerRouteName`,
  framed at 1080 px instead of 760). Wide windows: video, channels, caption
  and time on the left; a 9:16 preview, summary, the one primary button and
  the credit line on the right. Narrow: one column. Header: close and
  "สร้างโพสต์"; no draft button (the website keeps no drafts). Leaving with a
  picked file or text asks first.
- **Video.** The browser file chooser takes MP4 or MOV up to 500 MB
  (`web_video_file.dart`). Length and size come from the browser's video
  element (`VideoPlayerController.networkUrl` on the `blob:` URL); a file the
  browser cannot read is refused, because channel limits and TikTok need the
  length. A channel the clip is too long for cannot be chosen and says why.
  There is no trimming, splitting, cover frame or per-channel copy on the
  website; the original file is sent.
- **Channels and settings.** Connected channels are switch rows; others offer
  "เชื่อมต่อ" (opens Connections). TikTok uses the phone's
  `TikTokPublishingSettingsSheet` and must be set before posting; YouTube,
  Instagram and Facebook use `web_platform_settings_sheet.dart` with the same
  `PlatformPublishSettings` model (Facebook posts to the Page; no draft).
  Account sets use `AccountSetSelectorTile`.
- **Caption.** One shared caption with the platform limits. "ให้ AI ช่วยเขียน"
  works for MP4 clips up to `aiCaptionWholeClipMaxBytes` (13.5 MB): the clip is
  uploaded with purpose `ai-caption-video` and deleted after use. Bigger clips
  or MOV files get a one-line note, because the server reads at most 15 MB and
  the browser cannot extract audio or frames.
- **Send.** Upload through `XFileUploadSource` and `uploadVideoSource`
  (multipart, one 16 MiB part at a time, progress per part, cancel), then
  `createPost` with explicit settings for every selected channel. The request
  id lives for the page, and a finished upload is reused on retry. Success
  shows `PostDeeSuccessMark` with "ดูในปฏิทิน" and "สร้างโพสต์ใหม่".
- **Upload source.** `lib/core/network/upload_source.dart` (`UploadSource`,
  `FileUploadSource`, `XFileUploadSource`); `uploadVideoFile` and
  `createAndUploadFileWithRetry` now delegate to the source versions, so the
  phone and the website share one upload implementation.
- **Connect from the website.** Connections opens the provider's page in a new
  tab from the seller's own click ("เปิดหน้าเชื่อมต่อ"), then checks the attempt
  when the tab is visible again or on "เชื่อมต่อเสร็จแล้ว"; the guide says
  "this tab". No API change.
- **Storage.** R2 bucket `postdee-staging` has a CORS rule
  (`postdee-website-uploads`): PUT from `https://staging.postdee.link`,
  `https://postdee-web-staging.pages.dev` and `http://localhost:5273`, header
  `content-type`, exposes `ETag`. Since 2026-12-01 the Production bucket
  `postdee` has the same rule for `https://app.postdee.link` and
  `https://postdee-web.pages.dev`.
- **Not on the website yet:** trimming and splitting, cover frames, saved
  channel sets, per-channel captions and schedules, the watermark, drafts,
  phone verification, buying plans and notification prompts.

## One interface-language registry, ready for more languages (2026-11-29)

- Owner request: prepare the app for Japanese and then Indonesian. This is
  "step 0". Customers see no change; Thai, English, Vietnamese and Filipino
  read exactly as before.
- `core/localization/postdee_ui_languages.dart` is the single registry of
  interface languages (code, native name, aliases, `selectable`). The picker,
  startup normalization and language names come from it. A language can be
  registered but not selectable while it is translated.
- App copy:
  - `translatePostDeeEnglish` reads `postDeeUiTranslationsByLanguage`, one
    English-keyed catalog per language.
  - Vietnamese and Filipino are built from the existing `(vi, tl)` pairs, so
    the pair files did not change.
  - `postDeeMissingUiTranslations(code)` lists what a language still lacks.
- Month names (short and full), Calendar weekday labels, legal summaries and
  phone country names are per-language tables with an English fallback. The
  Calendar, notifications and onboarding use the registry instead of
  hard-coded `th`/`vi`/`tl`/`fil` checks.
- The API mirrors the registry in `APP_LANGUAGES`; a test reads the Dart file
  to keep them in step.
- How to add a language: `docs/ADDING_A_UI_LANGUAGE.md`.
- Tests: `test/ui_language_registry_test.dart` checks two things. Vietnamese
  and Filipino must return exactly the stored pair for every message. A
  selectable language must have complete copy, dates, legal summaries and
  country names.

## UAE, Qatar, Kuwait and Sri Lanka join the launch countries (2026-11-29)

- Owner decision 2026-11-29, after a second country check. In all four:
  English works, Google Play sells subscriptions, all four platforms work, and
  a small foreign provider needs no local registration or representative.
- Phone verification now lists 17 countries:
  - United Arab Emirates (+971): `05x` mobiles (050/052/054/055/056/058). The
    leading `0` is dropped.
  - Qatar (+974): 8-digit mobiles starting with 3, 5, 6 or 7.
  - Kuwait (+965): 8-digit mobiles starting with 41, 5, 6 or 9.
  - Sri Lanka (+94): `070`–`078` mobiles. The leading `0` is dropped.
  They follow Australia and New Zealand in the picker, and a phone set to
  those regions starts on that country. The long Vietnamese name of the UAE
  wraps inside its picker row. The screen test now brings Malaysia fully into
  view before tapping it, because the longer list can leave the row at the
  sheet's top edge.
- The in-app Privacy and Terms summaries name the four countries in Thai,
  English, Vietnamese and Filipino, and so do the full drafts and the
  generated API pages.
- Outside the code, the same day:
  - the three monthly Play subscriptions are offered in the four countries;
  - the Firebase Production SMS policy allows them;
  - the Production track country list waits for production access.

## Monthly billing only at launch (2026-11-29)

- Owner decision: sell only monthly billing at launch. The yearly Google Play
  base plans stay inactive.
- No billing code changed. The paywall already hides the Monthly / Yearly
  switch when the store returns no yearly price.
- Staging still shows yearly, because the RevenueCat Test Store keeps its
  yearly test products.
- The in-app Terms summary (Thai, English, Vietnamese, Filipino) now says paid
  plans are billed monthly and there is no yearly billing at the moment. The
  full drafts and the generated API pages say the same.

## Website, phase 1: view-only (2026-11-29)

Branch `claude/web-phase1`. The owner asked for a website that is the same
system as the app: sign in with the same account and see the same connected
channels, posts, calendar and plan. The website is this Flutter app built
with `flutter build web`; there is no second codebase. The look was approved
from a mockup on 2026-11-28 (left sidebar on wide screens, same tokens).

- **Server calls.** `PostDeeApiClient` is written on `dart:io` `HttpClient`,
  which cannot open connections in a browser. On the web only,
  `lib/core/network/browser_http_client.dart` implements that interface over
  `package:http` (browser fetch), chosen by a conditional import
  (`browser_http_client_factory*.dart`). Android and iOS keep `dart:io`.
  Network failures become `SocketException`, so the existing messages apply.
- **Layout.** `lib/core/layout/postdee_layout.dart` holds every web decision.
  At 900 px and wider the shell shows `PostDeeWebSidebar` (wordmark, create
  button, Home, Calendar, Store link, Account) instead of the bottom nav, and
  the tabs sit in a 760 px column; `AppTheme.navClearance` drops the bottom
  nav gap there. Narrow browser windows keep the phone layout. Pushed pages
  are framed at 760 px through a web-only `PageTransitionsTheme`; sign-in,
  age and onboarding at 480 px. Phones and tablets never take a web branch.
- **What the website does not do yet.**
  - Creating a post: phase 2 (above) turned `webCanCreatePosts` on; the
    old notice remains only as the path for that switch set to false.
  - Plans are sold only through the phone stores
    (`PostDeeLayout.canBuyPlans`). The plans page keeps each plan's benefits,
    has no subscribe, restore or price-retry button, says "see prices in the
    mobile app", and says a plan bought in the app works on the website.
  - The website keeps no local drafts (`BrowserPublishDraftStore`).
- **Browser-safe start-up.** `dart:io` `Platform.is*` throws in a browser.
  The FFmpeg job-history setup skips the web, and Apple sign-in and the
  account-access revoker ask `runsOnAppleDevice()`
  (`lib/core/platform/host_platform.dart`), which answers false on the web.
- **Page shell.** `web/index.html` and `web/manifest.json` carry the PostDee
  name, colours and a loading mark instead of the Flutter defaults.
- **Checked** in a browser at 1280x800 and 390x844 against a local API with
  mock sign-in: Home, Calendar, Store link, Account, Connections, All posts,
  Post details and Plans load and show the account's data; the create notice
  appears. A Staging build (`--dart-define-from-file=staging.local.json`)
  shows the real sign-in screen; Google sign-in opens a Firebase popup.
- **Firebase project per build.** `firebase_web_options.dart` picks the web
  app by `POSTDEE_STAGING_BUILD`: "PostDee Web Staging" in the Staging project
  (`project-798caf7e-85b8-45e3-af7`, created 2026-11-29) or "PostDee Web" in
  Production (`postdee-3c163`). The first Staging upload still used the
  Production project; the Staging API only accepts Staging tokens.
- **Staging website (2026-11-29, owner OK "เตรียมเลย").** Cloudflare Pages
  project `postdee-web-staging` in the account that holds `postdee.link`,
  served at `https://staging.postdee.link` (proxied CNAME to
  `postdee-web-staging.pages.dev`; it was `app.postdee.link` until 2026-12-01)
  and `https://postdee-web-staging.pages.dev`. Since 2026-12-01 the
  Production website (project `postdee-web`) holds `https://app.postdee.link`.
  Both hosts are authorized domains in the Staging Firebase project.
  - Build: `flutter build web --release --no-pub
    --dart-define-from-file=<root>/apps/mobile/staging.local.json
    --dart-define=SENTRY_DSN= --dart-define=POSTDEE_STAGING_BUILD=true`
    (Sentry stays off on the web for now; the STAGING strip shows).
  - Upload folder: `build/web` plus a `_headers` file with
    `X-Robots-Tag: noindex, nofollow`, `X-Content-Type-Options: nosniff`,
    `Referrer-Policy: strict-origin-when-cross-origin`, `X-Frame-Options: DENY`
    and `Cache-Control: no-cache` (Flutter web file names carry no version, so
    browsers must re-check them or keep an old app for hours). The zone's
    Browser Cache TTL is "Respect Existing Headers" for the same reason;
    `app` is the zone's only proxied host.
  - Deploy: `wrangler pages deploy <folder> --project-name postdee-web-staging
    --branch main --commit-hash <sha> --commit-dirty false` (run the npx cache
    copy with `node .../wrangler/bin/wrangler.js` on Windows; `npx.cmd`
    breaks on the arguments). Wrangler signs in once per machine with
    `wrangler login --device --scopes account:read user:read pages:write`;
    the owner approves in the Cloudflare dashboard.
- **Not checked yet:** a real-account sign-in on the website (the owner signs
  in) and connecting a channel from the website. Production hosting and a
  Production domain need the owner's approval.
- **Local recipe.** `.claude/launch.json` (ignored) entries in the root
  checkout: `postdee-web-api-mock` (API on port 4310, `AUTH_PROVIDER=mock`) and
  `postdee-web-dev` (`flutter run -d web-server --web-port 5273` with
  `API_BASE_URL=http://localhost:4310`, `ALLOW_LOCAL_MOCK_AUTH=true` and
  `POSTDEE_MOCK_USER_ID=local-mock-user`; without the user id every call fails
  with "ระบบบัญชีทดสอบยังไม่พร้อม"). Flutter draws the web page on a canvas.
- No API change and no migration. The API already allows browser origins
  (`cors()`), including the `Authorization`, `Content-Type`,
  `X-Firebase-AppCheck` and `X-PostDee-Profile-Catalog` headers.

## Australia and New Zealand join the launch countries (2026-11-28)

- Owner decision 2026-11-28: open Australia and New Zealand beside Thailand
  and the other ASEAN member states.
- Phone verification now lists 13 countries. Australia (+61) takes mobile
  numbers `04xx xxx xxx`, and New Zealand (+64) takes `02x` mobiles. Both
  drop the leading `0` and come after the ASEAN group in the picker. A phone
  set to an Australian or New Zealand region starts on that country.
- The in-app Privacy and Terms summaries name both countries in Thai, English,
  Vietnamese and Filipino. So do the full drafts in `docs/` and the generated
  API pages (`npm run legal:generate`). Document version stays 1.0, because
  only the country list changed.
- Still needed outside the code:
  - add +61 and +64 to the Firebase SMS region policy, once that policy is set;
  - tick both countries in the Play Console Production track;
  - make the six subscriptions available there with AUD/NZD prices.
  No API behaviour change and no migration.

## Motion round 3: six more places (2026-11-28)

Branch `claude/motion-round3`. The owner asked where the app still lacked
motion, looked at a now-versus-proposed sample of six places
(`D:\PostDeeMobile\artifacts\motion-samples-2026-11-28` on the owner's
machine, not in git) and asked for all six. The connect guide picture is a
fourth "Moving art" place; the rest are state feedback. Rules are in the
`postdee-ui-design` skill. New tokens: `PostDeeMotion.attentionPulse`
(1500 ms), `inputShake` (380 ms) and `linkDraw` (700 ms). No new wording, no
API or data change.

- **Clip-set send (1).** While a clip set is sent, the review footer shows one
  tile per clip (`lib/features/uploader/clip_group_send_art.dart`): accepted
  clips turn solid with a check, the active clip fills with the real reported
  progress, and the thin bar only runs for stages that report no fraction.
  When a send made the whole set accepted, each accepted row's icon lands as a
  small success mark.
- **SMS code (2).** The OTP field is drawn as six boxes over the same hidden
  text field (`lib/features/auth/phone_code_boxes.dart`); a refused code
  shakes once and marks the boxes red until edited, and the error line keeps
  its room so the confirm button no longer jumps.
- **Caption-settings guide (3).** The dim and bubble fade in, and two rings
  pulse around the settings button until it is tapped
  (`lib/features/uploader/caption_settings_guide_layer.dart`).
- **Connect guide (4).** A small picture joins PostDee's mark to the channel's
  logo once when the sheet opens, while the three step numbers light in turn
  (`lib/features/platforms/connect_guide_art.dart`).
- **Extra account sets (5).** A purchase that took effect now shows a dialog
  with the success mark and the existing "ตอนนี้มี N บัญชีแล้ว" sentence instead
  of a plain message; a change for the next renewal keeps the plain message.
  The account count does not roll: the screen hides that line while it reloads.
- **Small state changes (6).** Removing a clip-split part, deleting drafts,
  reading a notification, choosing a channel on Create post, switching post
  now / schedule, and switching Monthly / Yearly prices now change smoothly
  instead of in one frame.
- Reduced motion shows every settled state at once, and nothing schedules
  frames at rest. Not seen on a device; offline renders only, on the owner's
  machine under `E:\PostDeeWork\motion-round3-renders` (not in git).

## Result sounds (2026-11-28, local candidate)

- Owner request: a short sound when a clip finishes sending, when a post goes
  out, and when either fails. The owner picked the sounds from rendered
  samples: one marimba-like "ting" (C6) for success and the same note an
  octave lower (C5) when something needs attention. Both are original,
  synthesized by `tool/make_result_sounds.mjs`, which reproduces
  `android/app/src/main/res/raw/post_result_success.wav` and
  `post_result_failure.wav` byte for byte.
- When: the publish flow plays success for an accepted `QUEUED`,
  `PUBLISHING` or `PUBLISHED` post and the failure tone for
  `PARTIAL_PUBLISHED`, `FAILED` or a send error (not after Cancel). A
  `publish_result` push that arrives while the app is open plays by its new
  `outcome` data value; a missing or unknown value, a tapped push and every
  other push type play nothing. `PARTIAL_PUBLISHED` now gives the new failure
  haptic (`PostDeeHaptics.failure`) instead of the success haptic.
- `PostDeeSounds` (`lib/features/shared/postdee_sounds.dart`) calls the
  channel `com.postdee.postdee_mobile/result_sounds` fire-and-forget, never
  plays the same sound twice within 1.5 s, and follows Account → "เสียงในแอป"
  (key `postdee_result_sounds_enabled`, on by default; turning it on plays a
  preview). Android (`ResultSounds.kt`) uses a `SoundPool` with
  notification-event audio attributes and no audio focus, so the phone's
  silent, vibrate and Do Not Disturb modes silence it and other apps' music
  keeps playing. Pushes now ask for the default sound on both platforms.
- iOS player (added the same day): the Runner's `ResultSounds` plugin
  (`ios/Runner/AppDelegate.swift`) answers the same channel and plays the
  sounds through System Sound Services. The Ring/Silent switch always
  silences a system sound, other apps' music keeps playing, and the volume is
  the ringer and alerts volume. It never reads or changes the app's audio
  session, which video_player sets to `.playback` for the video preview. Each
  sound is created on its first play. It answers `false` for an unknown sound
  or a file that cannot be opened, and never throws. The Runner project
  bundles the two Android `res/raw` WAV files by reference
  (`project.pbxproj`, `sourceTree = SOURCE_ROOT`), so the sound bytes exist
  only once in the repository. `test/postdee_sounds_test.dart` checks that
  registration and the bundled files. Checked by the macOS iOS build only;
  playback on a real iPhone, including silent mode, is not verified.
- New string "เสียงในแอป" / "In-app sounds" / "Âm thanh trong ứng dụng" /
  "Mga tunog sa app". Deploy the API for `outcome`; an older API simply gives
  no foreground push sound.

## Calendar per account set (2026-11-27, local candidate)

- Owner request: with several account sets ("บัญชี 1 / 2 / 3"), the Calendar
  must never mix the posts of different accounts.
- Post answers may carry `accountSet` (1..10); `PostSummaryResult` and
  `CalendarPostResult` read it, and anything else reads as none. A post
  without it belongs to the primary set.
- The Calendar reads the connections answer in parallel with the posts (best
  effort: a failure keeps the calendar without an account filter, or the sets
  from the last good answer, and shows no error). Its entries are the member's
  sets plus any set number that only posts still name, shown with its default
  label. With account sets on and two or more entries, the Connect channels
  account selector (keys `calendar-account-set-*`) sits under the screen
  header, above the week/month row, and opens "เลือกบัญชี" with no buying row
  and no rename. It starts on the primary set, keeps the choice while the
  screen lives, falls back to the primary set when the chosen one is gone and
  resets on an owner change. The grid counts, period summary, day list,
  next-post link and channel filters then use only that set's posts; without
  the selector everything is as before.
- "สร้างโพสต์" (header and empty day) passes the set on screen through
  `CalendarScreen.onAddPostForDateInAccountSet` and the shell to
  `UploaderScreen.initialAccountSet`; the composer starts on it while it may
  post, else on the primary set, and its own picker can still change it.
- No new strings. Deploy the API first; until then no post has the field and
  every post counts for the primary set.

## AI writes a separate YouTube Shorts title (2026-11-27, local candidate)

- Owner request: a Thai caption has no sentence marks, so the automatic
  YouTube title cut from the caption's first line often stopped mid-word. The
  AI caption answer may now carry an optional `youtubeTitle`, which
  `RealClipCaptionResult` checks again (whitespace collapsed, 1–100 Unicode
  code points, no `<` or `>`; anything else is dropped, never an error).
- `PlatformPublishSettings.youtubeAiTitle` keeps it with the post and its
  draft (`youtubeAiTitle` in the draft JSON, written only when present; older
  drafts read as none). The YouTube title sent is, in order: the title the
  seller typed, the AI title while the YouTube caption is not empty, then the
  caption's first line as before.
- Applying an AI caption (shared, or per channel when YouTube is among the
  channels AI wrote for) sets the AI title; a newer answer without one clears
  it; Undo puts the earlier one back. A new post or another clip starts
  without it. In a clip set, every part that uses the shared caption gets it.
  The inline shared-caption editor on the clip-set review screen does not
  pass it on yet (those parts keep the first-line title).
- The YouTube settings sheet shows "AI ตั้งชื่อนี้จากคลิป" under the title
  when the AI title is in use, and the title field's help and reset button
  name the AI title ("เว้นว่างเพื่อใช้ชื่อที่ AI ตั้ง", "ใช้ชื่อที่ AI ตั้ง"),
  with English, Vietnamese and Filipino copy.
- Deploy the API first; until then no answer has the field and the app keeps
  the first-line title.

## Caption writing style: clearer choices (2026-11-27)

- Owner request: the "สไตล์การเขียน" sheet looked confusing ("อัตโนมัติ" on
  every row, a subtitle that read "ใช้กับ อัตโนมัติ (ตามคลิป)").
- Length has two choices, "สั้น · 1–2 ประโยค" (default) and
  "ยาวขึ้น · 3–4 ประโยค". The old "อัตโนมัติ" wrote exactly like short (the
  API gives every length except `medium` one or two sentences, at most 150
  characters), so it is gone: a saved `auto` loads as short and requests send
  `short`. The API still accepts `auto` for older installed builds.
- The automatic tone reads "ให้ AI เลือกตามคลิป", and a box under the tone
  chips shows a sample sentence for the chosen tone (app copy, not AI output).
- The sheet subtitle says "ใช้กับแคปชั่นภาษา: …" (with the account set first
  when sets are on). On the AI settings sheet the summary line and the
  "สไตล์การเขียน" button are one row: title, "น้ำเสียง: … · …", chevron.
- New copy has English, Vietnamese and Filipino. Mobile only; no deploy.

## Caption writing style: Emoji choice removed (2026-11-27)

- Owner request: the "สไตล์การเขียน" sheet no longer has the Emoji row
  ("อัตโนมัติ / ไม่ใช้อีโมจิ / ใช้เล็กน้อย"). It keeps tone, length,
  remembered examples and the remember switch.
- AI captions always ask for no emoji: every caption request and account copy
  still sends `emoji: "none"` because the API treats a missing value as
  `auto`. An Auto or Light choice saved by an older build loads as no emoji,
  and the style summary never names emoji. The emoji labels and their
  English, Vietnamese and Filipino copy are gone.
- Mobile only. The API still accepts `auto`, `none` and `light`, so older
  installed builds that show the row keep working; no deploy needed.

## App Check token on API requests (2026-11-25)

- `lib/core/auth/postdee_app_check.dart` switches Firebase App Check on right
  after `Firebase.initializeApp` (Android and iOS only, and only when Firebase
  auth is enabled). Android Release uses Play Integrity, iOS Release uses
  DeviceCheck (App Attest is a later step), and Debug/Profile builds use the
  debug provider. A failed activation never blocks start.
- `PostDeeApiAuthHeaders.load()` adds `X-Firebase-AppCheck` when a token arrives
  within 3 s; signed storage upload URLs never get it. Requests made together
  share one lookup. After a failed lookup the app stops asking for 1 minute,
  doubling per failure in a row up to 30 minutes, because each Android lookup
  costs a Play Integrity request from a daily quota.
- `403 APP_NOT_VERIFIED` shows "This copy of PostDee can't be verified…" (Thai,
  English, Vietnamese, Filipino) and does not sign the member out.
- Staging debug token: optional key `APP_CHECK_DEBUG_TOKEN` in the ignored
  `staging.local.json` (the Staging helper passes it as a define); without it
  the SDK prints a new token in logcat. Register it only in the Staging
  Firebase project. `tool/postdee-production.ps1` refuses the key.
- The API ignores the header until `APP_CHECK_MODE` is set (see `API.md`,
  "Firebase App Check", and `FIREBASE_SETUP.md`, "App Check").

## Simpler "แบ่งคลิปเป็นตอน" screen (2026-11-23)

Branch `claude/clip-split-redesign`, from main `e0f05df8`. The owner found the
split screen cluttered and asked for something easy to use and simple to look
at; from three mockups (`artifacts/clip-split-redesign-2026-11-23` on the
owner's machine) they chose "สรุปทีละช่องทาง". `clip_split_screen.dart` now
shows the clip's length (with a still from the clip, no file name), one card
with a row per channel ("3 ตอน" with a slim part bar, or "คลิปเต็ม"), a
"ใช้ตอนเดียวกันทุกช่องทาง" switch in place of the two mode choices, and one
"แบ่งคลิป" button under a one-line credit total. There is no second review
page. Channels come from the earlier steps; "เลือกช่องทาง" on the card opens a
sheet with the old checkboxes. Tapping a split channel opens a sheet of its
parts (still, time, "ปรับ"); tapping a still plays that part as before.
"ปรับ" opens `clip_split_part_screen.dart`, which reuses the trimmer's frame
strip and one-frame buttons (`VideoTrimStrip`, `VideoTrimNudgeGroup`) instead
of typed M:SS fields and a slider; a part stays between its neighbours and
inside its channel's limits, and an untouched end keeps its exact time. The
plan itself (`clip_split_plan.dart`), the cutting and the drafts are
unchanged. Mobile only; no API change.

## Trim to fit a channel's time limit (2026-11-22)

Branch `claude/trim-to-fit`. When the clip is longer than a channel allows,
the clip step's length card ("ความยาวคลิปที่แต่ละช่องทางรับได้",
`video_duration_guide.dart`) shows a "ตัดคลิปให้พอดี" button under its red
rows. It opens a sheet (`video_trim_choice_sheet.dart`) with two ways to trim:
"ตัดอัตโนมัติ" (keep the start up to each limit) or "เลือกช่วงเอง", a
TikTok-style part picker with a frame strip, drag handles and one-frame nudges
(`video_trim_screen.dart`, `video_trim_strip.dart`), plus a quiet "แบ่งเป็น
หลายตอนแทน" link; closing the sheet changes nothing. Each trimmed row on the
card shows the part sent and "แก้ช่วง". Since 2026-11-23 (owner: the old
warning was confusing) Next never stops to ask; a channel that is still too
long stays marked on the clip and channels steps. The split plan's entry on the
clip step is one quiet row under the length card, "แบ่งเป็นหลายตอน", which says
that splitting posts every part to every channel at once with captions and
times set as usual (`clip_split_prompt.dart`; it was a large card with a filled
button above the length card). Only the copy sent to that channel is cut; the others keep the whole
clip. The channels step shows each trimmed channel's part with "แก้ช่วง", and an
over-length row offers trimming on tap; the review step shows the part each
channel is sent. At send time the parts are cut with the clip-split segmenter,
uploaded once each, recorded in the draft receipt, and two or more channels
with any trimmed part go as one post per channel at the shared time (on every
plan). No API change. Details, tests and open device checks:
[work record](../../docs/superpowers/plans/2026-11-22-trim-to-fit.md).

## Store link: shorter "ตกแต่งเพิ่มเติม" sheet below the themes (2026-11-22)

Branch `claude/store-link-decorate-trim`, from main `d0a22919`. The owner found
the "ปรับสี รูป และตัวอักษร" button on the decorate step confusing and chose to
shorten the sheet and move the button down rather than remove it, because the
cover image, background image, promotion heading and effects have no other
place to be set.

- The button now follows the template gallery as the step's secondary action
  and is named like the sheet it opens, `ตกแต่งเพิ่มเติม` ("More
  customization"; Vietnamese and Filipino already existed). Choosing a theme
  comes first.
- The sheet keeps four groups: effects, images and background (cover,
  background image, background style, colours, dimming), button colours and
  shape, and the featured promotion heading. About 25 controls became about 10.
- Removed from the sheet: the per-section colour and font group (store name,
  description, category heading, button text, footer; 10 controls), because the
  theme sets them; and the logo and store description, which store info
  already edits. The decorate step no longer copies the description back into
  store info when the sheet closes.
- Saved values stay as they are. A store that already set section colours or
  fonts keeps them on its page until it picks another theme, which resets them
  as before. The appearance model, API contract and public page rendering are
  unchanged; no migration.
- Each link's own font and colours in the link sheet are unchanged.

## Motion for real state changes: five more places (2026-11-16)

Branch `claude/motion-round2`. These are items 4 to 8 of the same motion audit
as the three moving-art places, and the owner approved them the same day. They
are feedback for a real state change or a real wait, not part of the
moving-art exception. The rules are in the `postdee-ui-design` skill ("State
feedback"). New tokens: `PostDeeMotion.countRoll` (360 ms) and
`PostDeeMotion.typingPulse` (1200 ms).

- **Success moments (item 4).** The publish screen's landing mark is now a
  shared widget (`lib/features/shared/postdee_success_mark.dart`,
  `PostDeeSuccessMark`): a mint circle lands and the check draws itself, once,
  when a result has just arrived. It appears on the publish done screen, the
  phone verification done step, the paywall's subscribe, restore and top-up
  dialogs, and the Store link publish notice, where it leads the existing
  4-second message line. Store link publish deliberately has no dialog, so the
  copy-link button stays directly reachable. The scheduled plan change dialog
  has no mark because nothing has changed yet. On Connections the check beside
  a channel pops once when the seller's own connect attempt or account move
  turned it connected, never on first load, a refresh or a set switch
  (`lib/features/platforms/connections_screen.dart`). No billing, publish or
  wording change.
- **Clip-split wait (item 5).** Above the preparation bar, the long clip sits
  over one tile per part on a mint ground, and the tiles and the clip's
  scrubber fill with the real reported progress, never ahead of it
  (`lib/features/uploader/clip_split_progress_art.dart`). The owner chose this
  look from three rendered side by side. While saving, and for a plan with
  nothing to cut, the picture is still and the indeterminate bar is the one
  moving indicator.
- **Support chat (item 6).** While the AI helper is expected to answer, three
  dots pulse in a bubble shaped like the helper's; the sentence that used to
  show is now their screen-reader label. A message that arrives or is sent
  while the chat is open fades in and rises about 8 px once; history, a
  retry and a rebuild do not replay it
  (`lib/features/support/support_chat_motion.dart`).
- **Balances (item 7).** When a balance changes on screen, only the digits that
  differ slide and fade from the old value to the new one, with nothing in
  between, and a bar for the same balance springs to its new share
  (`lib/features/shared/postdee_rolling_count.dart`, `PostDeeRollingCount`).
  Used on Home's plan line, Account's plan card headline and monthly bar, and
  the Create post quota strips for posts and AI captions. Screen readers and
  tests only see the final sentence. For this, Account now keeps the plan card
  on screen while it refreshes, as Home already did; its loading card shows
  only on the first load and after an account switch. The AI caption strip
  rolls after a caption. The post credit strip is wired the same way but does
  not roll today: the composer clears that balance while it reloads, and other
  parts of the form read the same value, so it was left alone.
- **Notification bell (item 8).** When a new unread notification turns the dot
  on while Home is the active tab and the app is in the foreground, the bell
  swings once and the dot pops in (`lib/features/home/home_screen.dart`). Not
  on first build, and not for a notification that arrived while another tab
  showed.
- Two existing tests wait differently because the typing dots loop while the
  helper answers: `test/support_chat_screen_test.dart` "shows Dot typing until
  its reply arrives by polling" and `test/support_chat_english_test.dart`
  "English Dot typing ends when its raw reply arrives by polling" now pump
  fixed time instead of `pumpAndSettle`, and the English test checks the
  typing sentence as a semantics label instead of visible text. What they
  assert is otherwise unchanged.
- Not done: no APK, not seen on a device. Only offline renders exist, on the
  owner's machine under `D:\PostDeeMobile\artifacts\motion-round2-2026-11-16`
  (not in git).
- Checks: on the branch with main `b4fc986e` merged in (commit `6f6c1d6d`),
  `flutter analyze` reported no issues and the full `flutter test` suite
  passed 7,293 tests with 17 skipped and none failed.

## Cancelling an AI caption costs its credits (2026-11-16)

Branch `claude/caption-cancel-charge`. Owner request: a seller who cancels an
AI caption pays the credits of the mode they chose (Standard 1, Smart 2), and
the app says so before the cancel goes through. This reverses the 2026-11-15
Cancel, which closed the request so the server refunded.

- **Price warning.** Cancel on the waiting row opens a sheet
  (`uploader-ai-cancel-sheet`): "ยกเลิกตอนนี้จะเสีย N เครดิต", the prominent
  "รอ AI ต่อ" and "ยกเลิก เสีย N เครดิต". N is the price of that generation's
  mode. Back and the barrier keep waiting. The sheet closes by itself when the
  caption ends on its own, and that answer is kept.
- **Every phase.** A confirmed Cancel is charged while the clip is still being
  prepared or uploaded as well as while the AI writes. Before the paid request
  has left the phone the app stops the flow first, so the request is never
  sent, and then asks the server to charge
  (`POST /captions/generate-from-clip/cancel` with `requestSent: false`). Once
  it has been sent the request stays open until the server has answered,
  because a connection that closes first is refunded.
- **Leaving counts as cancelling.** Closing the create-post screen, system back
  at the clip step, picking another clip, opening a draft and deleting the
  open draft all ask the same question first
  (`_confirmDiscardRunningCaption`) and continue only after a confirmed cancel.
  Changing wizard steps does not end a caption and asks nothing.
- **Notes say only what the server said.** Charged: "ยกเลิกแล้ว ข้อความเดิมยังอยู่
  ใช้ไป N เครดิต". Server said nothing was charged: the "ไม่เสียเครดิต" note.
  Server could not be reached (older API, no network, 5 s limit): "ยกเลิกแล้ว
  ข้อความเดิมยังอยู่" and the balance is read again two seconds later. While
  the cancel is in flight the AI button and the bar above Next both say
  "กำลังยกเลิก...". All four interface languages are covered.
- **Unchanged, still uncharged:** the app's 30 s / 60 s limit, an AI that is
  busy or cannot read the clip, a lost network, another account signing in,
  and the whole app being closed (the server cannot tell that from a lost
  network).
- Tests: `test/uploader_caption_cancel_test.dart`,
  `test/uploader_caption_leave_test.dart`,
  `test/caption_cancel_api_client_test.dart`. API contract: `API.md`, "Seller
  cancel keeps the charge (2026-11-16)". Deploy the API before shipping the
  app. Not yet seen on a device.

## App Store review fixes, round 2 (2026-11-16)

- Owner request after a second check of main `b71c24b4` against the same
  `mjmirza/app-store-compliance` checklist.
- `Info.plist` and the four `InfoPlist.strings` add camera and microphone
  purpose strings. PostDee only picks videos from the library, but FFmpeg's
  device library and image_picker link those APIs, and App Store Connect
  refuses a build that links them without the strings (ITMS-90683). The text
  says the app does not use them. iPhone screens are portrait only.
- AI caption consent (guideline 5.1.2(i)): the Account page has an "AI caption
  consent" row (`profile-ai-consent-row`) that shows the answer, withdraws it
  after a confirmation, or asks with the same dialog and an "Agree" button
  without starting a caption. `AiCaptionConsentStore.withdrawConsent` removes
  the stored answer for that account only. The consent dialog now says where
  to withdraw.
- The Terms (all four languages) state the store link page content rule and
  the report link (43 bullets).
- API: every public store page has a "Report inappropriate content" link, and
  owners can take a reported page offline from the admin console overview
  (`POST /admin/api/store-pages/unpublish`). No schema or environment change.
- Still open: account deletion is switched off on Staging and Production
  (`FIREBASE_AUTH_DELETE_ENABLED=false`), which App Review rejects under
  5.1.1(v); the iOS build has no RevenueCat key; no iOS build or iPhone run.

## Moving art in three places (2026-11-16)

Branch `claude/motion-graphics`. The owner asked where the app should gain
motion graphics, looked at a clickable sample of the top three places, and
chose the lively caption-wait variant and a Home card that plays once. This
is the owner's one exception to "no decorative motion": art that explains the
product may move. The rule and the three places are in the
`postdee-ui-design` skill ("Moving art").

- **AI caption wait (Create post).** While the AI works and the shared caption
  field is on screen and empty, the field shows the seller's clip being
  scrubbed (preparing the clip), then four text lines being written with a
  caret (writing), looping until the answer arrives
  (`lib/features/uploader/ai_caption_wait_art.dart`). The label floats and the
  hint steps aside; the field keeps its size and still takes a tap. Once the
  field has text, or in per-platform caption mode, the status row's spinner is
  the indicator as before. The busy AI button is mint with dark green text
  (`PostDeeGradientButton(busy: true)`) instead of grey with white text.
  Wording, credits, cancellation, the caption request and the choice sheet are
  unchanged.
- **AI caption wait wording (owner request, same day).** During the wait the AI
  button alone names the stage (preparing, sending, writing); the status row
  under it says "รอสักครู่" with Cancel, and the bar above Next repeats the
  button's message. Before, the row kept saying "preparing" while the button
  said "writing", and the bar used a third wording ("AI กำลังคิดแคปชั่น...").
  All four interface languages are covered by
  `test/uploader_ai_caption_status_copy_test.dart`.
- **Onboarding.** The three pictures are one (`OnboardingStoryArt`), mounted
  once above the pages and driven by the page position, so the four channel
  logos travel from the gathered group to the clip's side and onto the week's
  day cells on a tap or a drag. Each settled picture matches the previous one
  rect for rect, and the text positions are unchanged. Short beats play when a step
  settles (logos pop in at the start, the clip plays through on step 2, the
  status marks land on step 3).
- **Home's no-draft card.** The clip beside the four channels
  (`PostDeeClipChannelsArt`) replaces the upload icon on both titles of the
  card. The clip plays through and each channel gets a "sent" mark, once per
  Home visit; a refresh or rebuild does not replay it.
- Shared pieces: `lib/features/shared/postdee_clip_art.dart` (`PostDeeArtClip`,
  `PostDeeArtLogo`, `PostDeeClipChannelsArt`, `opticalLogoScale`). The
  onboarding art's private copies are gone.
- Reduced motion, a muted ticker or a background app show the settled pictures
  and schedule nothing. All three are hidden from screen readers.
- Tests: `test/postdee_clip_art_test.dart`, `test/home_first_post_art_test.dart`,
  `test/onboarding_story_art_test.dart` (settled pictures compared with a
  verbatim copy of the previous per-step art at eight slot sizes; title and
  description rects pinned to values measured before the change),
  `test/ai_caption_wait_art_test.dart`, `test/uploader_ai_caption_wait_test.dart`.
- Not yet seen on a device. Worth checking there: how the step 2 to 3 logo
  flight feels on a Next tap, the art staying with its title through an iOS
  overscroll bounce, the caption wait art lining up with the first text row at
  large text sizes, and the cost of the loop over a 10 to 40 second wait.

## App Store review fixes (2026-11-15)

- Owner request after an App Store compliance check against the public
  `mjmirza/app-store-compliance` checklist.
- Sign in with Apple (guideline 4.8): on iPhone the sign-in screen shows a
  black (white in dark mode) "Sign in with Apple" button first, the same size
  as Google, wired to the existing `FirebaseAppleAuthGateway`. Android keeps
  Google and email only. `ios/Runner/Runner.entitlements` adds the Sign in with
  Apple capability and `aps-environment` for push.
- `ios/Runner/PrivacyInfo.xcprivacy` declares no tracking, the data the app
  collects and the required-reason APIs (UserDefaults `CA92.1`, file
  timestamps `C617.1`, system boot time `35F9.1`), which also covers the FFmpeg
  frameworks that ship no manifest. `Info.plist` sets
  `ITSAppUsesNonExemptEncryption = false` (HTTPS only). The Xcode target is
  iPhone only (`TARGETED_DEVICE_FAMILY = 1`) until iPad layouts are tested.
- AI captions (guideline 5.1.2(i)): the first AI caption per account asks
  before clip audio, still frames, the Smart-mode preview and the seller's
  guidance go to the external AI providers (Google named, as in the privacy
  policy). "Not now" sends nothing. The answer is kept in device preferences
  per account (`lib/features/captions/ai_caption_consent.dart`); tests start
  from "agreed" through `test/flutter_test_config.dart`.
- Paywall (guideline 3.1.2): a monthly auto-renewal note joins the yearly one,
  and Terms of service and Privacy policy links open the in-app documents.
- iPhone copy names only the App Store (guideline 2.3.10): the paywall footer
  and credit-pack help, the subscription-management error and the deletion
  warnings. Android copy is unchanged; the store chooser in Profile still lists
  both stores because people can manage a purchase from the other platform.
- No API, schema or environment change. Not built for iOS or checked on an
  iPhone; Apple sign-in still needs the Apple provider in Firebase and the
  capability on the App ID before it works on a device.

## Post and draft tiles keep their picture on the phone (2026-11-15)

- Owner request: tiles should stop loading their picture again every time.
  Before, a post without a chosen cover opened its clip from the server in a
  hidden player on every Home/Post details visit, the Calendar fetched each
  post and read a frame again whenever it reloaded, and drafts opened a local
  player at frame 0 (often a plain colour).
- `PostThumbnailStore` (`lib/features/shared/post_thumbnail_store.dart`) keeps
  one 288x512 JPEG per post or draft in Application Support, per account, at
  most about 400 per account (least recently shown removed first). It is
  switched on in `main.dart`; widget tests that do not opt in keep the old
  behaviour.
- Sending a post makes its still from the clip on the phone (the chosen cover
  frame, or 1 s in), so the new post's tile never downloads the clip. Older
  posts get theirs once from the signed cover or clip link, then read it from
  the phone. Home, Post details (including the shared-clip flight), the
  Calendar and the drafts list all use it; the cover image or paused frame
  stays as the fallback when no still can be made.
- In-app account deletion removes the account's stills. The privacy and terms
  drafts and the in-app privacy summary (four languages) mention the preview
  images.
- No API, schema or environment change.

## Every clip plays in the review-preview look (2026-11-15)

- Owner request: watching a clip anywhere should look like the review step's
  full-screen preview ("พรีวิว"), and that preview should lose its channel chips
  (TikTok / YouTube Shorts / Instagram ...), its sound button and its
  information button.
- The five places that play a clip now share one frame
  (`post_video_immersive_frame.dart`): black, edge to edge, tap anywhere to play
  or pause, a back button and a title on top, and the post mock-up (account,
  caption, side icons) over the clip:
  - the composer's video step "ดูคลิป" and the review step "พรีวิว";
  - a clip set part's preview;
  - a sent post's "view submitted video" on the post detail screen;
  - the clip split screen's "ดูตัวอย่างตอนนี้" (its time range sits under the
    title).
- The mock-up shows the first selected channel. Where no caption or channel is
  set yet it shows the clip with the empty mock-up.
- Removed with the old plain player: the seek bar, restart button, time label
  and volume slider. The preview plays at normal volume. The cover switch
  stays when a cover is chosen.
- Mobile only; no API, data or draft change.

## Phone verification: launch-country picker (2026-11-15)

- Owner request: phone verification should match the countries PostDee opens
  in. Launch scope (owner decision 2026-11-13) is Thailand and the other ASEAN
  member states, so the screen now accepts numbers from these 11 countries
  only: Thailand, Brunei, Cambodia, Indonesia, Laos, Malaysia, Myanmar,
  Philippines, Singapore, Timor-Leste and Vietnam
  (`lib/features/auth/phone_verification_countries.dart`).
- The phone field starts with a country-code button ("+66 ▾") that opens a
  sheet of those countries. The seller types a local mobile number (a leading
  `0` is dropped) or a full `+` number; a `+` code from one of the countries
  moves the button to that country, and a code from anywhere else shows
  "ยังไม่รองรับเบอร์จากประเทศนี้ เลือกประเทศจากรายการ". The hint shows the
  chosen country's example and the helper line names the country.
- The starting country follows the device region, then the interface language
  (Vietnamese -> Vietnam, Filipino -> Philippines), then Thailand.
- The Thai-only hint, helper and errors are gone; the format error and the
  provider's invalid-number error now share one message. All new copy is in
  Thai, English, Vietnamese and Filipino; country names too.
- Still needed outside the code: the Firebase SMS region policy must allow the
  same 11 countries (`FIREBASE_SETUP.md`), and phone verification has not been
  tested end to end on a device. No API change.

## AI captions default to no emoji (2026-11-15)

- Owner decision: most sellers post without emoji, so the caption writing
  style now starts on "ไม่ใช้อีโมจิ" instead of "อัตโนมัติ". The API already
  honours the choice: `none` asks the model for no emoji and then removes any
  that slip through; `light` and `auto` stay available.
- Profiles saved by earlier builds stored their Auto default together with
  learned captions, so an Auto without the new `emojiDefault` marker loads as
  no emoji. An Auto the seller picks in this build is kept. The profile
  version stays 1, so older builds still read it.
- The style summary now names emoji only when it differs from the default:
  "อีโมจิอัตโนมัติ" (new copy in Thai, English, Vietnamese and Filipino) or
  "อีโมจิเล็กน้อย".
- Mobile only; no API change or deploy needed.

## Saved channel sets: 3 per account, Meta AI labels, TikTok reminder (2026-11-15)

- Owner decisions: at most 3 saved channel sets per account on every plan
  (was 5). Accounts that already hold more keep and can use all of them; the
  save chip stays hidden and the manager shows "{count} ชุด" until they delete
  down below 3.
- The Instagram and Facebook AI labels are remembered with their other
  settings (device defaults and saved sets), like YouTube's AI answer. Older
  one-key values still load and leave the label unchanged.
- TikTok is the only channel with choices that cannot be saved. Its sheet now
  says "จำได้เฉพาะวิธีส่ง ส่วนใครดูได้ การโต้ตอบ และการยืนยันต่าง ๆ บันทึกไม่ได้
  ต้องเลือกเองทุกคลิปตามกฎของ TikTok", and saving or applying a set with TikTok
  Direct Post adds "TikTok: เลือกใครดูได้และการโต้ตอบเองทุกคลิปตามกฎของ TikTok"
  (inbox-draft sets add nothing). Copy in Thai, English, Vietnamese and Filipino.
- Deploy the API first: the app sends two-key Instagram/Facebook preset
  settings, which the previous API rejects.

## YouTube AI answer is remembered; the community tick is gone (2026-11-15)

- Owner decisions: the YouTube settings sheet no longer has PostDee's own
  "ฉันยืนยันว่าวิดีโอเป็นไปตามกฎชุมชน YouTube" tick (YouTube does not require
  it; it was never sent to YouTube). The review keeps its passive line about
  following YouTube's terms and community guidelines.
- The AI question now reads "คลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม?"
  (with matching English, Vietnamese and Filipino copy, help text, missing-answer
  message and review row label; the in-app legal summary follows).
- Its answer is remembered with YouTube visibility and audience, on the device
  and in saved channel sets. Values saved before this change (two keys) still
  load and leave the AI answer as it was. The answer stays editable in the
  sheet and is shown in the review before every post.
- Requests for YouTube omit `communityGuidelinesCertified`; deploy the API
  change first (it accepts both shapes). Drafts that still hold the old key load
  normally.
## Account set polish (2026-11-15)

Branch `claude/account-set-polish`. After the owner looked at account sets
("บัญชี 1/2/3", PR #159) on Pixel_8 with APK 12169 against Staging `fbf7179e`,
four small things were tidied. Copy and layout only; no API or data change.

- Create post → channels: "โพสต์ลงบัญชีไหน" is now a row of chips, one per
  usable set, the same chips as the set tabs on the connections screen,
  instead of a dropdown that opened the default square grey menu
  (`UploaderAccountSetSelector` in
  `lib/features/uploader/uploader_account_sets.dart`). Tapping the chosen set
  again does nothing.
- A chosen set with no channel connected is named once, in the status card's
  second line ("บัญชี 2 ยังไม่ได้เชื่อมช่องทางไหน แตะเพื่อเชื่อมต่อ"); the
  per-channel "ยังไม่ได้เชื่อม …" lines and the general "รองรับ TikTok, …"
  paragraph are left out for that case. A set with some channels keeps its
  per-channel lines. New sentence in Thai, English, Vietnamese and Filipino.
- Connections → an empty set beyond the plan: "ใช้ได้ในแพ็กเกจ Business"
  (was "แพ็ก"), body "อัปเกรดเพื่อเชื่อมอีกชุด ทั้ง TikTok, YouTube,
  Instagram และ Facebook" so "ชุด" is not left alone on the last line, and
  "ดูแพ็กเกจ" is an outlined button so the card no longer ends in empty space.
  Next to "ใช้ชุดนี้แทน" it stays a text button.
- The rename pencil is hidden for an empty set beyond the plan; a locked set
  that still holds accounts keeps it.
- Tests: `test/multi_account_ui_test.dart` (chips, empty set named once,
  locked-set card and pencil, copy in four languages); the set helpers in it
  and in `test/uploader_channel_presets_test.dart` now tap chips. Not checked
  on a device.

## Channel check retries once and names a failure once (2026-11-15)

Branch `claude/channel-load-retry`. On Pixel_8 (APK 12168) the channels step
said "ตรวจสอบช่องทางที่เชื่อมต่อไม่สำเร็จ ลองใหม่อีกครั้ง" right after the
owner came back from the Facebook connect page. Staging logged no error at
that time and other requests around it succeeded, so it was most likely one
dropped request. The same failure was also shown three times: the top error
box (after Next), the status card, and a separate notice for the draft's
channels.

- `_loadConnections` in `lib/features/uploader/uploader_screen.dart` reads
  `GET /social-connections` once more, straight away, when the first read
  fails with a network error, a timeout, 429 or 5xx. A refusal (401, 403 and
  other 4xx) and a sign-in change are not retried.
- Next on the channels step after a failed check no longer fills the top
  error box; the status card turns red and is announced instead, the way the
  unconnected-draft-channel notice already does. A "please wait" box from
  pressing Next during the check is cleared when the check ends.
- While the check runs or has failed, the status card's second line names the
  draft's channels ("ยังตรวจสอบช่องทางที่ฉบับร่างเลือกไว้ไม่ได้: …") instead
  of a separate notice. Existing copy only, so no new translations.
- Tests: `test/uploader_channel_load_retry_test.dart` (retry on a dropped read
  and on 503, no retry on 403, one notice after Next, Next during the check,
  draft channels in the card). Existing failure tests now fail twice before
  the error shows. Not checked on a device.

## Frame-only cover picker (2026-11-14)

Branch `claude/cover-frame-only`. The owner removed cover text and styling:
most channels cannot take a custom cover image, so a cover is now one frame
of the video.

- `lib/features/uploader/cover_editor_screen.dart` keeps the preview, the
  frame slider, the per-channel notice and "ใช้หน้าปกนี้". The text field,
  font, weight, size, colour, background and position controls and the
  draggable text are removed. The uploader button reads "เลือกหน้าปก" /
  "เปลี่ยนหน้าปก".
- `cover_image_processor.dart` no longer loads fonts or draws text. It
  always returns a frame-only `CoverDesign`, so a regenerated legacy cover
  comes out plain.
- `CoverDesign` keeps its legacy text and style fields because the draft
  store requires them; new covers always use the defaults. A draft saved by
  an earlier build reopens on its frame, and its existing cover image is
  used until the seller saves a new frame.
- Copy in Thai, English, Vietnamese and Filipino: the TikTok notice now says
  that Direct post uses the frame and that an Inbox draft's cover is chosen
  in TikTok.
- Tests: the cover editor, processor, English flow and localization tests were
  rewritten for frame-only behaviour, including a legacy decorated draft.
  Not checked on a device.

## Post preview keeps the frame that flew in (2026-11-14)

Branch `claude/shared-clip-landing`. On a device the Home clip flew into Post
details' preview and then went blank for 3+ seconds while the preview's own
player loaded. Rule: a video tile with no frame of its own shows a ready frame
of the same post and frame time from another mounted tile (only drawn, never
controlled), and a shared-clip flight reports that frame too. It lives in
`_ReadyPostFrames` in `lib/features/shared/post_video_thumbnail.dart`.

## Compact clip-set review (2026-11-14)

Branch `claude/clip-set-review-compact`. The review step of the create-post
wizard for a clip set (a clip split into parts) used to stack a full schedule
card and a full review summary for every part, so five parts made ten large
blocks, and every part needed its own date and its own time (at least ten
taps). It now reads as a short list.

- **What the seller sees:** one timing card with the set's choice between
  "โพสต์เลย" (send all now) and "ตั้งเวลา" (schedule each part), then one card
  with one row per part: its cover (or a flat placeholder; no video is decoded
  for the list), its label ("ตอน 2/5"), its post time ("โพสต์เลย", the local
  date and time, or "ยังไม่ได้เลือกเวลา"), its channels as small logos, and a
  chevron. A time that has passed or lies outside the plan's window is drawn in
  the error colour with a reason for screen readers. Tapping a row opens a
  bottom sheet titled with the part label and its source range ("1:00–2:00")
  that holds that part's schedule controls (the same day and time chips and
  pickers as before), its review summary with preview, channel edit and cover
  button, and a "เสร็จ" button. Edits apply right away, through the same
  plan-window checks as before, and the open sheet follows them. A problem
  from the sheet also shows inside it, because the page notice is behind it.
  "แก้ไข" for channels closes the sheet and goes to the channels step.
- **Whole-set helper:** while scheduling, and when at least two parts can still
  change, the timing card has a "ตั้งเวลาทั้งชุด" row. Its sheet takes the first
  part's date and time (the usual chips and pickers; it starts from the first
  part's time if that is in the future, otherwise tomorrow 09:00) and a spacing
  ("ทุก 1 ชม.", "ทุก 3 ชม.", "ทุกวัน", "ทุก 2 วัน"), lists each part with the time
  it will get, and applies with "ใช้กับ N ตอน". It fills only parts that are not
  accepted, not already started and still on the device, in row order. Day
  spacing keeps the same local clock time. It refuses a first time in the past
  ("เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต") and any time past the plan's window
  ("ตอนสุดท้ายเกินช่วงตั้งเวลาล่วงหน้า N วัน ลองเริ่มเร็วขึ้นหรือลดระยะห่าง"), and the
  review checks the times again before writing them. Any part can still be
  changed afterwards.
- **Unchanged:** accepted parts keep "รับรายการแล้ว · จะไม่ส่งซ้ำ" and are
  read-only (their sheet shows the summary without schedule controls). The
  send-all-now / schedule choice, credit check, quota notices, confirm button,
  saving and `ClipGroupSubmission` behave as before; the helper only writes the
  same per-part times the pickers write. The standalone (non-wizard) clip-set
  review pages are unchanged. No API change.

New copy is in Thai, English, Vietnamese and Filipino. Code:
`lib/features/uploader/clip_group_review_parts.dart` (rows, helper row and
sheet, spacing), `clip_group_review_screen.dart` (embedded review, part sheet),
and `publish_schedule_panel.dart` (an optional `scheduledBody` slot and the
now-public `PublishSchedulePickerChip`). Tests:
`test/clip_group_review_compact_test.dart` (rows, part sheet, helper order,
accepted parts, plan window, past times, submission times, four languages, a
320-wide phone at 1.6× text). Existing tests changed only where they tapped a
part's controls on the page: `clip_group_embedded_review_test.dart`,
`uploader_clip_group_submission_test.dart` (date-only edit),
`uploader_clip_split_test.dart` (split roundtrip, review cover editing) and
`uploader_clip_group_composer_visual_test.dart` now open the part's row first
and close its sheet where the test continues on the page. Run locally; not
built into an APK and not checked on a device.

## System bar colours on the pages before the main app (2026-11-14)

Branch `claude/age-screen-system-bars`. On Pixel_8 (APK 12160) the age
confirmation page showed Android's default bars after a cold start: a grey
band behind the status bar icons and a black navigation bar. Only the bottom
navigation set an `AnnotatedRegion<SystemUiOverlayStyle>`, so every page shown
before the main shell had none, and the shell's own region never asked for a
transparent status bar.

- `PostDeeSystemBars` (`lib/features/shared/postdee_system_bars.dart`) gives a
  full-screen page without an AppBar or bottom navigation its own style:
  transparent status bar, icon brightness for the display mode, and a
  navigation bar in the bottom colour of the page gradient with contrast
  enforcement off.
- It wraps the four pre-shell pages: the splash (white with dark icons in both
  modes, like the splash itself), sign-in, age confirmation and the first-run
  intro.
- The bottom navigation's region now states `statusBarColor: transparent`, so
  Home and the other tabs without an AppBar no longer keep a leftover scrim.
- `test/pre_shell_system_bars_test.dart` reads `SystemChrome.latestStyle` (what
  the framework sends to Android) for each page in light and dark, with the
  under-age sheet open, and after confirming, when the bottom navigation's
  style must apply again.

No layout, copy, data or API change. Proven by tests only: not built into an
APK or seen on a device, and whether Android then draws the status bar with no
scrim on every OS version is not checked.

## Schedule each channel separately (2026-11-14)

PR #136, merged as main 0c0df424. In the create-post wizard, for a
single clip (not a split clip set), the review step's schedule card gets a
switch "ตั้งเวลาแยกตามช่องทาง" / "Schedule each channel separately". It shows
when at least two channels are selected. Off, the default, is the existing
behavior: one shared time and one post.

- **What the seller sees:** with the switch on, the shared time controls are
  replaced by one short row per channel (logo, name, "โพสต์เลย" or the local
  date and time). Tapping a row opens a bottom sheet titled with the channel
  ("เวลาโพสต์ · TikTok") with the same post-now / schedule controls as the
  shared panel and a "ใช้เวลานี้" button. Turning the switch on needs a plan
  that can schedule (Starter, Pro or Business); a plan without scheduling sees
  the existing paid-plan message and the switch stays off. The plan's schedule
  window applies to each channel. An accepted channel's row shows "ส่งแล้ว"
  and cannot be edited. A channel whose time has passed is shown in
  the error colour and blocks sending with "เวลาของ {channel} ผ่านไปแล้ว
  เลือกเวลาใหม่หรือเลือกโพสต์เลย". The review summary, confirm button and the
  bottom-bar line ("ตั้งเวลาแยก N ช่องทาง" or "ส่ง N ช่องทาง") use each channel's
  own time. TikTok consent follows TikTok's own time. The done screen lists one
  row per channel with its time, and each row opens that channel's post. Each
  post appears as its own entry in Home, All posts and Calendar.
- **How sending works:** everything up to the upload receipt runs once for all
  selected channels (readiness, credits, watermark and TikTok 30 FPS
  preparation, video and cover upload). The app then calls the existing
  `POST /posts` once per channel not yet accepted, post-now channels first and
  then the earliest time, each with only that channel, its time, the caption
  and settings for that channel, and the same video key, cover key and fingerprint. Each
  request uses `clientRequestId` `<base>:<CHANNEL>` (for example
  `submit_<sha256>:TIKTOK`), where the base is the draft's stable submission
  id, so a retry is answered by the server's idempotent replay and cannot
  create a second post. Channels set to the same time are still separate
  posts, so request ids stay stable when the seller edits times. Post credits
  are unchanged, because a credit was already counted per channel; the credit
  check counts only channels still to be sent. No API or schema change.
- **What the draft stores:** an optional `platformSchedulePlan` in the
  manifest, written only while the switch is on: each channel's time in UTC
  (null for post now), the channels the server already accepted with their post
  ids, and a `started` flag. No manifest version bump; older drafts and a
  malformed value open with the switch off.
- **Safety rules:** the draft is saved with `started` before the first channel
  request; nothing is sent if that save fails. After each accepted channel the
  draft records it and is saved before the next channel is sent. These
  checkpoints rewrite only the manifest (`updatePlatformSchedulePlan`, the same
  in-place pattern as the clip-set membership update), so the video is not
  copied or hashed again between channel posts; a store without that update
  falls back to a full save. If a later channel fails, the draft stays: the
  publishing screen's error view says "รับรายการแล้ว {done} จาก {total} ช่องทาง ·
  ลองอีกครั้งจะส่งเฉพาะช่องทางที่เหลือ" above the cause, and the status sheet and
  inline notice start with "รับรายการแล้ว {done} จาก {total} ช่องทาง ·
  ช่องทางที่เหลือยังไม่ได้ส่ง". A retry sends only the remaining channels and
  reuses the upload. The existing
  "check the earlier submission" action looks up each pending channel's own
  request and never sends anything. "เริ่มรายการโพสต์ใหม่" keeps only channels
  the server has not accepted, so an accepted channel is never sent again
  under a new id. Once sending has started, a channel is accepted, or an upload
  receipt exists, the switch is locked for that draft with the hint
  "ร่างนี้เริ่มส่งแล้ว จึงเปลี่ยนรูปแบบการตั้งเวลาไม่ได้", because the combined
  post and the per-channel posts use different request ids and switching could
  let a retry create a duplicate the server cannot detect.
- **Out of scope:** clip sets keep their own per-clip scheduling, unchanged.

New copy is in Thai, English, Vietnamese and Filipino. Code:
`lib/features/uploader/platform_schedule_plan.dart` (plan and request ids),
`publish_separate_schedule.dart` (switch, rows, sheet),
`uploader_separate_schedule.dart` (uploader behavior), plus the draft store,
schedule panel, review summary and publish flow screen. Tests:
`test/platform_schedule_plan_test.dart`,
`test/publish_separate_schedule_test.dart`,
`test/uploader_separate_schedule_test.dart`, and additions to the draft store,
publish flow and review screen tests, run locally. The API is unchanged; a new
API regression test, `apps/api/src/modules/posts/postSharedUploadPosts.test.ts`,
covers two posts sharing one upload (an immediate and a scheduled post, replay
of an identical per-channel request, a reused request id with a different time,
post units, the upload readiness check, and deleting one of the pair). Not
built into an APK, not checked on a device, and not proven with real social
accounts. Known limit: on-screen readiness and settings checks still cover
every selected channel, so a reopened draft whose TikTok Direct Post was
already accepted asks for fresh TikTok consent (or for TikTok to be unticked,
which keeps its sent record) before the remaining channels go out. Nothing is
sent twice.

## Loading skeletons on All posts, Post details and support chat (2026-11-14)

Branch `claude/loading-skeletons`. All posts, Post details opened by id and
support chat show `PostDeeSkeleton` blocks shaped like the coming content
instead of a full-page spinner while their first data loads. Rule: first-data
loading uses skeletons inside `PostDeeSkeletonRegion`; spinners stay for
in-button progress and media decoding. Shared pieces (`PostDeeSkeletonRegion`,
text-scale-aware `PostDeeSkeletonLine`) live in `lib/features/shared/postdee_skeleton.dart`.

## One-time age confirmation after sign-in (2026-11-13)

The Terms say PostDee is only for adults (age of majority where the member
lives, at least 18; 20 in Thailand), so a signed-in account that has not
confirmed now sees "ยืนยันอายุก่อนใช้งาน" / "Confirm your age" before onboarding
and the app. It is a self-declaration with no date of birth. The confirmation
is kept per account on the device (`features/age_confirmation`, keyed by the
stable user id, kept after sign-out) with its time and whether the server has
recorded it. With no local record the shell shows the splash look and asks
`GET /account/age-confirmation` for up to 6 seconds; a server confirmation is
saved locally, and anything else (not confirmed, error, timeout, or 404 from an
older server) shows the screen. Confirming saves locally, lets the member
through at once and sends `POST /account/age-confirmation` in the background;
a failed send stays silent and is retried at the next signed-in start, and a
404 stops retries for that app run. "ฉันอายุยังไม่ถึง" / "I'm not old enough yet"
explains that the member will be signed out and can ask for deletion at
postdee.support@gmail.com, then signs out and records nothing. Decisions are
bound to the account and sign-in they were started for, so a late answer
cannot let another account through. A successful account deletion also
clears that account's device record and in-run memory (a failed cleanup only
changes the success toast); ordinary sign-out keeps it. `PostDeeShell` takes an optional
`ageConfirmationGate` (absent means no age screen, as in existing widget
tests); `PostDeeApp` always passes `AgeConfirmationGate.standard()`. The
screen and its under-age message are in Thai, English, Vietnamese and
Filipino through the shared copy catalog, and its language switch lists every
interface language from the shared registry. The
screen has the Terms/Privacy links and the language switch; the shared status
sheet now scrolls when large text makes it taller than the screen. The in-app
Terms summary says the app asks for this confirmation, and the Privacy summary
lists the confirmation time (no date of birth). Tests: store, decision flow per
server outcome, background send and retry, under-age sign-out, account switch
and late answers, back button, Thai/English copy, small phone at 2x text, the
real-app wiring, legal wording, and a page background that fills a tall
phone instead of stopping under the last button. Rendered offline in the
four languages, light and dark (`artifacts/age-confirmation-2026-11-14/`).
Not built into an APK or checked on a device.

## Press feedback made uniform (2026-11-13)

Branch `claude/motion-batch1`. Pressing now feels the same everywhere: a
control sinks like a real button, from one implementation,
`PostDeePressFeedback` in `lib/core/motion/postdee_press_feedback.dart`
(re-exported from `lib/features/shared/postdee_press_feedback.dart`), with
its tokens in `lib/core/motion/postdee_motion_tokens.dart` (`PostDeeMotion`,
re-exported from `features/shared/postdee_motion.dart`). Core no longer
imports from features.

- **Depth follows size:** a pressed control moves in by about 6 logical
  pixels along its longest side, so the scale is `1 - 6 / longest side`,
  clamped between 0.90 and 0.97 (`PostDeeMotion.pressDepthFor`). A
  full-width button, card or row sinks to 0.97, a chip to about 0.93-0.95,
  a 48 px icon button to 0.90 and a bottom-nav item (84 px tall) to about
  0.93. The depth is read from the laid-out size when the finger lands;
  nothing is measured during build or at rest. Down in 110 ms, up in
  160 ms, ease-out.
- **What sinks:** every Material button (filled, outlined, text, icon and
  their variants), tappable cards and tiles, chips and filter pills,
  tappable rows (Home's latest posts and plan summary, All posts, Account
  menu rows and setting sheets, the uploader's platform list and drafts
  sheet, Calendar's post actions sheet, the caption-language and shared
  caption option lists, the Store link card title and platform picker),
  and the bottom navigation with the centre create button.
- **What only tints:** switch, checkbox and radio tiles, disclosure toggles,
  text fields and field-like pickers, the time wheel, crop, drag, video and
  barrier surfaces, inline links, and items inside popup menus and
  dropdowns.
- **How:** `TextButton` and plain `IconButton` sink through the app theme
  (`PostDeePressTheme.sinkContent` as the button `backgroundBuilder`, sized
  by the button itself), which also reaches dialog actions, the app bar
  back button and picker buttons. Buttons that paint a fill or border,
  chips, cards and rows sit inside `PostDeePressFeedback` at the call site,
  wrapped by script, because a theme builder cannot shrink the fill. One
  sink per press: normally the outermost feedback wins, but a button on a
  tappable card or row sinks for itself while the card stays put. A
  disabled control never sinks without any flag, and a disabled button on a
  tappable card lets the card sink, as the card takes that tap. The press
  starts on raw pointer down, a quick tap still shows the full dip, and a
  scroll that starts on a control lets it go. Reduced motion, a muted
  ticker or a background app show no scale.
- **Bottom navigation:** its own press (icon to 0.9, highlight-driven) is
  replaced by the shared sink on the whole item, the create button too.
- **Guard:** `test/press_feedback_guard_test.dart` fails when a fill/border
  button, filled icon button, chip, `PopupMenuButton(child:)` or `ListTile`
  with `onTap` under `lib/features` sits outside a press wrapper, when a
  call site sets `backgroundBuilder`, or when unwrapped ink wells and
  gesture detectors (the deliberate tint-only sites, 12 today) grow.

Mobile only; no API, copy, data, navigation or environment change.
Filmstrips rendered in tests are in
`artifacts/press-feedback-2026-11-13/`. Not yet built into an APK or checked
on a device.

## Motion pass 1: continuity (2026-11-13)

Branch `claude/motion-batch1`. Three places that used to cut or snap now
move, all from one set of tokens, `PostDeeMotion` in
`lib/features/shared/postdee_motion.dart` (next to `PostDeeSprings`):

- **Bottom tabs** fade the incoming tab in from 20% over 170 ms (ease-out,
  so no frame is blank) through `PostDeeFadeThrough` around the shell's
  `IndexedStack`. The nav bar does not
  fade, re-tapping the open tab does nothing, every tab keeps its state, taps
  work during the fade, and `PostDeeFade` adds no layer once the tab is at
  rest.
- **Home to Post details:** a latest-post thumbnail grows into the preview
  frame (`PostDeeSharedClip`, a `Hero` with its own flight). It lands in
  330 ms and shrinks back in 280 ms on the page route's clock, starting from
  the picture Home already showed (same cover from the image cache, or the
  same paused player's frame, or the quiet placeholder) and fading in the
  detail picture only when that is ready, so it is never blank. Neither side
  creates or disposes a player for the move. The play button is not part of
  the flight; it fades in (150 ms) once the page has arrived instead of
  popping in when the flight ends. `PostDetailScreen` takes an optional `sharedClipTag`; All posts,
  Calendar and notifications open it without one, as before. The summary row
  now has a key, so the preview (and its paused frame) is no longer rebuilt
  when the "last checked" line or a refresh notice appears above it.
- **State changes:** `PostStatusPill` (through `PostDeePublishingBadge`)
  cross-fades its word and icon (in 200 ms, out 100 ms), eases its colour and
  width, and
  never animates on first build. `PostDeeAnimatedRows` / `PostDeeRowPresence`
  collapse a removed row in 200 ms instead of letting it vanish (the drafts
  list used them until 2026-11-18, when it became the drafts grid below). A
  new filter on All posts fades its rows in within 150 ms.
- **Clip length and splitting (2026-11-18):** the composer reads a clip's
  length from its video track (`preferredVideoDurationSeconds`), the same
  reading clip splitting and publish checks use, falling back to the file
  length. Phone recordings often keep audio a few frames past the last video
  frame; a split planned on the longer file length asked for a last part past
  the video and always failed. While a split runs, Android and iOS keep the
  screen on (`PostDeeScreenAwake`, channel
  `com.postdee.postdee_mobile/screen_awake`; iOS sets
  `UIApplication.isIdleTimerDisabled` since 2026-11-29) so the app is not
  paused in the background. A failed split mentions storage
  only when the phone actually ran out of space. Parts are scaled to the
  upright size the composer shows (`ClipSegmentRequest.displayWidth/Height`):
  the in-app FFprobe can miss a phone recording's rotate flag while FFmpeg
  still turns the frames upright, which squashed vertical parts into
  1920x1080 landscape.
- **Long waits show movement (2026-11-28):** work that takes minutes no
  longer looks hung.
  - `PostDeeScreenAwake.hold()` is ref-counted; clip split, publishing
    (`_createPost`, clip-set submission) and AI caption generation each hold
    the screen on until they finish.
  - The publishing bar follows `PublishProgressBudget`
    (`publish_progress_meter.dart`): checks to 10%, on-phone renders 10-45%
    split by how many this post needs, the upload 45-88% by bytes actually
    sent (`uploadVideoFile(onProgress:, onRetry:)`), then cover, post and save.
    The upload line reads "อัปโหลดแล้ว 120 MB จาก 300 MB" and says when a part
    is sent again.
  - A render or clip-split part made again on the quality ladder restarts its
    own percent from 0 and says "ลองอีกแบบ N/M" / "กำลังลองตัดตอนนี้อีกแบบ";
    the main bar never moves back.
  - The Smart caption preview decodes only keyframes when they are at most
    1.2 s apart (a packet probe of the first 20 s decides), can be cancelled,
    never runs twice at once, and a time limit reached while the phone is
    still preparing says so instead of blaming the AI.
  - The paywall's purchase and restore dialogs follow the store stage
    ("กำลังเปิดหน้าชำระเงิน..." → "ชำระเงินแล้ว กำลังยืนยันแพ็กเกจ...", plus a
    do-not-buy-again note after 10 s). Confirmation still only polls; it does
    not resync after a purchase.
  - Store-link decoration art decodes at the size it is shown
    (`BioDecorationImage`), so the theme picker no longer decodes ~20
    full-size PNGs at once.
- **Fewer frozen-looking waits, round 2 (2026-11-28):**
  - Cancel during an upload closes the part on its way within about 0.2 s
    (`_UploadCancelWatch`) instead of waiting for it, then aborts the
    multipart upload as before.
  - A plain read (`GET`, not uploads, AI, billing or store calls) that timed
    out or could not connect tries once more after 2 s
    (`coldStartReadRetryDelay`), so a server that is waking up answers the
    second try; an answer with any status is never retried.
    `DELETE /account` waits up to `accountDeletionRequestTimeout` (120 s).
  - `503 AI_MEDIA_BUSY` from captions shows the AI-busy text, not "PostDee is
    down".
  - "ลองใหม่" after a failed send reuses the files the phone already
    prepared when the draft fingerprint, channels, watermark, trims and owner
    are unchanged (`_KeptPublishPreparation`, one set at most); they are
    deleted after the upload, on close or clear, a new clip or another account.
  - The bell opens the notifications list at once and ignores extra taps; the
    permission check runs alongside it.
  - Account deletion shows a progress dialog, keeps the screen on, and a
    timeout after the request was sent says the deletion may still be running.
  - Startup shows "กำลังเข้าสู่ระบบ อินเทอร์เน็ตอาจช้า" after 5 s; at 30 s it
    offers "ไปหน้าเข้าสู่ระบบ" instead of dropping a still signed-in seller on
    the sign-in screen, and a restore that finishes later opens Home.
  - Calendar periods show loading (or an error with retry) until their posts
    arrive, and the 30 s refresh reads only the visible month while it has
    queued or publishing posts. All posts reads 100 at a time
    (`listCalendarPostsPage`) and refreshes on resume only after 60 s.
  - Extra account set purchases and the cover picker show what they are
    waiting for.
- **Drafts grid (2026-11-18):** the composer's "ฉบับร่าง (N)" opens
  `PublishDraftsScreen` (`features/uploader/publish_drafts_screen.dart`), a
  full-screen 3-column grid of 9:16 covers (the on-phone still when there is no
  cover) with the save time on each tile and a badge on clip sets. "เลือก" or
  a long press starts selection; one confirmation deletes every selected
  draft (a clip set as a whole). Drafts are never deleted automatically; the
  header shows roughly how much space their videos and covers use.

Reduced motion or a muted ticker makes all of it instant. Mobile only; no
API, copy, data, navigation or environment change. Not yet built into an APK
or checked on a device.

## Interface languages

The interface supports Thai, English, Vietnamese and Filipino/Tagalog. Shared
registry `lib/core/localization/postdee_ui_languages.dart` uses `th/en/vi/tl`
and normalizes the phone's `fil` preference to `tl`. Startup loads the saved
choice, then a supported phone language, then English. iOS declares `fil` for
its native Filipino resources. App-owned copy lives in the explicit
`postdee_copy_*.dart` catalogs behind the existing feature helpers. Customer
captions, shop text, templates and support messages remain unchanged.

The AI caption output choice stays separate from interface language. Device
registration, known notifications and public store-page chrome support the
same four languages; deploy the compatible API before distributing Mobile.
See the [work record](../../docs/superpowers/plans/2026-11-13-vietnamese-filipino-ui.md)
for verification and the remaining native-speaker/iOS/device acceptance limits.
Older dated records below describe the language coverage when they were delivered.

## TikTok Direct Post follows the server switch (2026-11-13, Staging APK 12153)

TikTok Direct Post may be offered only after the audit is approved, so the API
gets a switch that is off by default. `SocialConnectionResult` reads the TikTok
entry's `directPostEnabled` and fails closed: only an exact `true` opens Direct
Post, so an older server that omits the field shows draft delivery only. While
it is off, the TikTok settings sheet has no "โพสต์ตรง" chip and no one-option
chooser, starts in draft mode even when a remembered default, restored draft,
"post again" or clip group asked for Direct Post, and never loads Direct
options. The uploader switches any Direct Post choice (main settings and
editable clip-group parts) to the TikTok draft at one point after connections
load, clears the Direct consent state, and says so once on the TikTok channel
row; it does not rewrite the remembered default unless the member saves the
sheet. The Direct-only account-limit lookup and its retry are skipped. A
`403 TIKTOK_DIRECT_POST_DISABLED` answer from the options request, the
pre-submit check or `POST /posts` shows a Thai/English message (no retry that
cannot succeed) and refreshes connections. Post details translate the worker's
"TikTok Direct Post is not available right now…" failure, and the Terms summary
now says Direct Post is offered when PostDee has opened it. Tests: model
parsing, the sheet in Thai and English, uploader post-again, remembered
defaults, clip group, options-load and submit refusals, post details, duration
guide and legal wording; existing Direct Post fixtures now set
`directPostEnabled: true`. Merged as main `c04635f8` (PR #114) and installed on
Pixel_8 as Staging APK 12153; the device account has no TikTok connection, so
the TikTok sheet itself was not exercised there. See `docs/STAGING.md`.

## Staging profile-mode APK (2026-11-13)

Branch `claude/staging-profile-build`. The Staging helper has a new
`-Command build-profile-apk` that runs `flutter build apk --profile` with the
same validated Staging defines, RevenueCat Test Store overlay and Firebase
checks as `build-apk`, so the owner can judge smoothness on a build that runs
like a customer build. `build-apk` and `run` are unchanged and stay Debug.
Gradle now applies the Staging identity (`.staging` application ID suffix,
`-staging` version name suffix, `postdee-staging` social-connect scheme) to
both `debug` and `profile`, profile keeps debug signing, and
`src/profile` has the "PostDee Staging" label and a byte-identical copy of the
debug Firebase Staging config. The social-connect return target now follows
`kReleaseMode` instead of `kDebugMode`, so a profile build returns to
`postdee-staging`. Tests pin the Gradle block, the config copy, the helper
command and the return target. See "Android Debug Staging" below.

## Onboarding: swipeable flow and product artwork (2026-11-13)

Branch `claude/onboarding-product-art`, two stages. Stage 1 makes the
first-run intro swipeable (a `PageView`; system Back steps back from steps 2
and 3), keeps the art and title at one height on every step, shows a hairline
when the content can still scroll, and moves the art into
`OnboardingStepArt`. Stage 2 replaces the three stock-icon mint tiles with
artwork built from the app's own material: step 1 gathers the four live
channel logos in one mint shape, step 2 widens that same mint shape (same
height, padding, corners and logo grid) to hold the seller's clip on the left:
a solid action-green 9:16 surface with a white play mark and a flat scrubber,
with no connector lines; and step 3 places the logos on a Monday-first week
drawn like the Calendar card, with weekday initials from the locale and one
delivered and one waiting mark in the post status icons and tones. The art is flat (new backward-compatible
`SocialPlatformLogo(flat: true)`; the default keeps its shadow everywhere
else), invents no content and is hidden from screen readers. Inside the art each
logo is scaled by a small table measured from the PNGs' opaque bounds, so the
full-bleed TikTok square no longer looks larger than the padded Reels icons and
the Shorts glyph. Every picture sits on the bottom edge of its slot, so the gap
from the art to the title is the same on all three steps.

The flow now measures the tallest real title and description for the current
locale, text scale and width. The art takes about 30% of the content area
(96 to 176), shrinks to 64 when space is short and is hidden below that, so
Thai text at 1.3x on a 320 x 568 phone is fully visible without scrolling; text
scrolls only when the text alone does not fit. The scroll cue is muted text at
40% (about 1.7:1 on the page) instead of the near-invisible card border. The
current progress dot uses the ink green (`accentCyanInk`) and inactive dots use
muted text at 80%, which keeps 3:1 on both background stops in both themes
while the current dot stays the strongest. The design guard's raw-radius
ceiling drops from 8 to 7.

Mobile only; no API, copy, entitlement or environment change. Not yet built
into an APK or checked on a device.

## In-app legal summaries match the drafts (2026-11-13, local candidate)

The built-in Privacy policy and Terms of service summaries
(`lib/features/legal/legal_document_screen.dart`, Thai and English) were
rewritten to agree with `docs/PRIVACY_POLICY.md` and
`docs/TERMS_OF_SERVICE.md` as they stood on 2026-11-13. Privacy no longer says
data is used "only" for posting or that connection tokens are stored; it lists
the AI caption helper, transcription backup, the optional chat helper, usage
measurement and error reports, purchases, support chat, email requests and the
temporarily disabled account deletion. Terms adds the adult-only rule, launch
countries, the AI check, store refunds, no store free trial and that deleting
the account does not cancel the store subscription, keeps both TikTok modes
(draft or Direct Post, with the direct-post choices and music confirmation),
and drops the "monthly" claim the drafts do not make. `docs/TERMS_OF_SERVICE.md`
section 7 was corrected in the same change: it had said TikTok Direct Post was
not enabled. Draft `TODO` topics are left out. `test/legal_document_screen_test.dart` checks the corrected facts;
`test/privacy_english_test.dart` and `test/terms_english_test.dart` were
updated to the new wording. Text change
only: no API, schema, entitlement, provider or environment change, and no APK
was built.

## Existing Caption step for prepared clips (2026-11-06, Staging APK 12118)

The current local follow-up returns prepared and reopened clip sets to the real
Caption step of the parent `UploaderScreen`; it does not open another caption
page inside group review. All / Full clip / numbered-part choices preserve
separate shared, clip and platform overrides. Full is an actual member whose
range matches the measured original; the retained source backup is excluded.
Only each member's planned destinations are shown and those channel sets stay
immutable. The selector uses compact choices or a dropdown for larger sets.

The entire AI section starts collapsed. Opening it is explicit, as is generation;
the existing source, style/language, credit, preview, undo and owner/context
guards remain. Switching caption targets must retain manual input and explicit
blank overrides. Group review is used later for per-member settings/times,
consent, final confirmation and the existing submission/recovery pipeline.

No API, schema, entitlement, provider or environment change is introduced.
Final runtime `37b182ef` also fixes the footer destination count. It passes full
analysis (18.2s) and a fresh complete Mobile run: 5,607 passed / 13 opt-in skips,
zero failures, 12m23s. The guarded helper builds x86_64 debug APK 12118 in 34.9s;
installed hash/signing certificate, UID 10197 and internal storage match, and
all 171 current private files are byte-identical before/after installation.
Both backup coverage and install comparison confirm the original 57 JSON
manifests and 48 media files unchanged. Staging API/Firebase auth-on/mock-off
and RevenueCat Test Store configuration remain validated. Earlier APK 12117
native split/save/reopen/override checks remain exact historical evidence;
fresh 12118 native acceptance is recorded separately with the artifact and
storage-retry proof in the
[work record](../../docs/superpowers/plans/2026-11-04-clip-splitting.md).
No new main merge, push or hosted deploy occurred, and no live AI, real-store
purchase or social publishing is claimed. The 12116 checks below remain evidence
only for the earlier route.

## Prior main-style group caption route (2026-11-05, Staging APK 12116)

Prepared and reopened clip sets use familiar create-post caption chrome around
the actual shared `UploaderScreen` editor, with a compact source/set summary and
a read-only range sheet. The editor remains alive through the sheet and
Next/Back. Caption/AI, cover, channel settings and shared-caption restoration
remain available per member through an explicit manager and the later review
steps. The group still selects each clip's posting time before final explicit
confirmation; it retains the same journal, recovery and publishing pipeline.
The normal Clip → Caption → Channels → Review wizard is unchanged. Existing
AI/style/language, owner/busy/receipt guards and quota rules remain; no API,
schema, entitlement, environment or migration change is required. The complete
Mobile suite (5,578 pass / 13 optional skips), analysis, validated Staging build
12116 and native split→caption→review→Back acceptance pass. The source remains
local; see exact artifact and storage/archive evidence in the
[work record](../../docs/superpowers/plans/2026-11-04-clip-splitting.md).

## App-language pushes and automatic captions (2026-11-05, local candidate)

Device registration sends the current Thai/English app language. A language
switch refreshes only the current signed-in session's registered token; existing
sign-out/unregister and late-session cleanup remain in use. Known publish and
support-reply templates display in either interface language, whether originally
stored in Thai or English. Unknown messages remain as stored.

Every real-clip caption request sends `appLanguage`, including Automatic. This
is separate from saved caption output choice; it supplies only the final
fallback after clip evidence and seller guidance. Explicit output choice and
credits are unchanged. The keyword-caption method has no caller in `lib/` and
remains unchanged.

Deploy migration `20261105010000_device_token_language` and API before Mobile;
old builds preserve Thai behavior. No environment, flags, dependencies or app
installation change in this local candidate. See the
[work record](../../docs/superpowers/plans/2026-11-05-multi-country-push-caption-language.md).

## Shared caption first after splitting (2026-11-05, Staging APK 12109 checked)

The owner approved the first design: a card in the existing clip-selection
screen, shown when the measured source is too long for a destination. Opening
the plan performs no write or upload. Thai/English controls select destinations,
choose affected-channel or matching-part mode, inspect source intervals and
adjust a valid first boundary. The duration rules remain those of the guide
below; unknown TikTok Direct capabilities keep that destination unavailable in
the split plan until verified.

Confirmation saves the entire original draft before native preparation. Equal
intervals across channels share one file and draft; full-length destinations
retain a copied original. Every new draft has its own submission identity, with
the chosen Facebook/TikTok modes and AI disclosures retained but clip-specific
confirmations reset. After splitting or reopening, the shared caption is expanded
with the existing AI panel inline. Generation requires a manual click and uses
the full retained original video; the source backup is never rewritten. Compact
member rows provide manual caption overrides, member AI, cover and channel
editing. Shared edits retain overrides and accepted/unknown intents, and restoring
shared inheritance requires explicit confirmation. Guidance and the canonical
output language are saved in optional journal context; existing journals stay
readable. AI credits, style, undo, fallback and session/race checks remain in use.
Each clip has an independently chosen date
and time; no interval is calculated. A final explicit confirmation sends pending
members through the existing single-post flow. Drafts shows one reopenable group
row; the original stays stored. Splitting and local saves use no post quota or AI
credits.

Plans are limited to 64 distinct outputs. Native preparation uses H.264, AAC
when the source has audio and CFR30, validates every output and provides scoped
cancellation and temporary-file cleanup. An owner-bound version-1 group journal
uses revision checks; optional group metadata keeps existing version-3 drafts
compatible. Each accepted post is checkpointed before its child draft is deleted.
Partial completion keeps accepted results and resumes remaining clips. Unknown
outcomes recover the same original request first; only explicit Not Found permits
a fresh review and exact-ID/receipt retry, while expired unknown schedules stay
read-only. Quota, account readiness and per-media consent are checked per clip.

Live preparation failures remove only untouched, unaccepted new drafts/groups;
edited or accepted groups survive cleanup failure with residual IDs reported.
Process termination may leave partial local drafts; inspect Drafts before retrying.
The original and older drafts remain. This uploader utility does not restore the
retired AI editor. No API, database, entitlement or environment change is required.

Variant 2 source `54b222638` builds on `cffe7191` and verified `main` `8a340638`,
preserving the 109-language picker and connection-screen changes. Final analysis
passed in 18.0s. Guarded Staging APK 12109 built in 42.8s; installed SHA-256 matches
`bdfc5338181cad46dd3e97f2acc198d83cfbe05e0952d169653c656a72f2179b`.
The update retained UID 10197/internal storage on `emulator-5554`; the complete
Mobile suite passed 5,489 tests with 10 optional skips in 8m01s. A fresh 180-second
source split into one three-clip set and opened directly on the shared-caption/
AI page. Native override preservation, language-only Back saving, restart/reopen
and cancelling inheritance restoration passed. All 22 older JSON files and the
new original backup retained their hashes. Detailed proof is in the work record.
No actual AI, credit spend or social posting. Earlier
APK 12108 hashes/data-retention/grouped-review checks and APK 12104/12105 split
evidence remain historical in the work record. They do not verify inline shared
AI. Live AI, paid-account native date/time pickers, real publishing, physical
phones, iOS and live quality in all 109 languages remain unverified. No API,
provider, credit-rule, database, environment, deployment, merge or push change.
See the
[work record](../../docs/superpowers/plans/2026-11-04-clip-splitting.md).

## Clip duration guide (2026-11-04, local candidate)

The clip-selection step lists all four supported destinations below the clip's
existing post quota, then shows measured duration-only compatibility after
selection:

| Destination | Current PostDee rule |
| --- | --- |
| Facebook Page Reels | 3–90 seconds |
| Instagram Reels | 3–900 seconds |
| YouTube Shorts | Up to 180 seconds; square or vertical |
| TikTok inbox draft | Transfer up to 600 seconds; finish posting in TikTok under the account's rules |
| TikTok Direct Post | Minimum of the connected creator's maximum and PostDee's 600-second ceiling |

These are the rules for sending through PostDee, not universal consumer-app
maximums. The guide reads the connected TikTok account automatically, shows
unknown/loading/failure with retry, and never substitutes 600 for a verified
Direct account maximum. The read-only cache is separate from posting consent,
bound to the auth lifecycle and connection revision, cleared on connection
refresh and refreshed on resume. Direct settings and final sending still require
their own fresh options and explicit confirmations. Missing connection identity
or a failed lookup does not prevent the existing inbox-draft flow.

`platform_publish_preflight.dart` defines the shared duration rules used by the
guide and Mobile validation. Existing final outgoing-media checks and TikTok
preparation remain in place; passing the guide only confirms duration, not other
file properties or publishing success. No API/schema/environment changes or
hosted/device rollout are included.

Provider references checked 2026-11-04: [TikTok](https://www.postpeer.dev/docs/platforms/tiktok),
[Facebook](https://developers.facebook.com/documentation/video-api/guides/reels-publishing),
[Instagram](https://www.postpeer.dev/docs/platforms/instagram),
[YouTube](https://support.google.com/youtube/answer/15424877?hl=en).

## Scheduled caption editor (2026-11-03, local candidate)

Queued future-post details open a dedicated manual editor for shared or existing
per-channel captions and YouTube titles. Reused composer validators and platform
fields keep caption limits consistent. Editing locks at 60 seconds before the
scheduled time; saving refreshes details and later calendar reads. A saved
YouTube title matching the composer's suggestion is automatic and follows the
edited effective YouTube caption; a distinct custom title stays unchanged.
Thai/English copy, loading/retry, unsaved-change confirmation and owner/session
guards cover the flow. No AI generation or additional quota/plan gate is added. An older API
without the route reports that editing is unavailable. API must ship first;
no migration, installation or hosted rollout is included. See the
[work record](../../docs/superpowers/plans/2026-11-03-edit-scheduled-caption.md).

## Theme membership (2026-11-03, local candidate)

The Simple category is free. Other theme categories require the authoritative
`canUsePremiumProfileThemes` subscription capability: active Starter, Pro or
Business, purchased or (since 2026-11-12) granted as an admin trial, excluding
credit top-ups. Missing or
failed capability reads lock premium application and offer recovery guidance.

Expiry changes the effective preview to Simple while retaining authored draft
and saved appearance/content. Content editing remains possible; a new premium
style requires restored membership. Refresh membership before application and
publication and after navigation/resume so restored purchases are reflected.
Both languages and accessible layouts retain the current editor design.
API rollout must come first. No device installation is included. See the
[work record](../../docs/superpowers/plans/2026-11-03-profile-theme-membership.md).

## Provisional Business main plan (2026-11-02, local candidate)

Prepare Business as a main monthly subscription: 400 post units, 220 AI caption
credits per UTC month, and 50 links on the account's Link-in-Bio page. The
requested THB 399/month is a reference; the purchase button uses the exact
native store quote for `postdee_business_monthly`. Business inherits Pro's
30-day scheduling and visual-caption capabilities. Existing main plans, package
categories, add-on banks and pending purchase recovery remain available.

The API's optional `businessPlanAvailable` is false by default. A compatible
plan-specific readiness response and matching nonblank store quote are required
before checkout; already owned Business rights and restore remain visible when
sales are off. Real Business checkout requires the RevenueCat SDK, including
Play/App Store purchases routed through it. A build with RevenueCat disabled
cannot fall back to the legacy direct Store bypass for Business. Link DTOs and
editor capacity support 50; disabled draft rows
still count when adding, and stored profiles survive downgrades.

Before any Business checkout the gateway checks current SDK membership. Paid
Starter/Pro upgrades require one purchased subscription in the current Store;
Android replaces its old product using Store-computed price proration. iOS
requires the same subscription group in App Store Connect. Ambiguous/cross-store
membership or stale Basic state requires restore, with no fresh-purchase
fallback. Existing Starter/Pro purchases keep their previous adapter.

Use the compatible API/migration first and keep the offer off until compatible
Mobile and separately approved store/sandbox setup are ready. Older builds may
show Business as Basic or reject its >20-link profile. No device install, native
purchase or live store product change is included. Business branding is
provisional. See the [work record](../../docs/superpowers/plans/2026-11-02-business-monthly-plan.md).

## Package categories and top-up products (2026-11-02, consolidated draft)

Separate Main plans and Add-ons with Thai/English labels, retaining the
per-channel unit explanation, shared purchase locks and pending recovery.
Disabled sales do not hide loading/errors, owned balances or unfinished receipts.

The v3 add-on catalog offers Small 40 post units / 25 caption credits, Medium
90 / 50 and Large 190 / 100. Each card loads the quote and dispatches checkout
for its exact consumable product ID; the payable string comes from the native
store. An older API without `products` keeps the legacy 100/50 card.
Historical balances and pending receipts remain available independently of the
currently offered products, with one payment lock shared across all tiers.

The new API must be delivered first and new-tier sales remain disabled until
the owner sets up the three store products and authorizes activation. No live
products or device install are included. See the
[consolidated work record](../../docs/superpowers/plans/2026-11-02-packages-consolidated.md).

Flutter mobile app scaffold for PostDee.

## Premium storefront category (2026-11-04, API on Staging / APK installed)

The template picker shows a fourth category chip, พรีเมียม (Premium), with
twenty new `premium-*` designs. Category chips use compact horizontal padding
to share one row at normal phone widths and wrap for larger text. They render through
`BioPremiumHeader`, `bioPremiumLinkDecoration`, `bioPremiumLink`,
`bioPremiumPanelDecoration` and `bioPremiumFrame` in
`lib/features/link_in_bio/link_in_bio_premium_scenes.dart`, matching the public
page's `linkInBioPremiumStyles.ts`. Thai and English names are localized; the
classic `luxury-*` designs are no longer listed. Mobile now sends
`X-PostDee-Profile-Catalog: 5` (generated catalog version).
PR #59 is merged as `6d10c718`; its compatible API is Live on Staging before
Mobile delivery. Exact-source Staging APK 12099 is installed with its signature,
twenty premium assets and installed hash verified. The guarded update preserved
UID 10197, internal storage and all 68 previous private files; native signed-in
startup, STAGING, the existing post draft and shop content passed verification
on `emulator-5554`. The category shows twenty designs; one `premium-guilloche`
preview was checked with the real shop content and Basic membership lock.
Closing it retained the existing 3D selection and temporary Simple fallback.
No apply/save/publish/purchase was performed. Main CI passes 5,119 Mobile tests
(10 optional fixtures skipped) and analysis. Owner design review, paid-member
application/publication, expiry/restoration and physical-device checks remain.
Production remains suspended.
See the [premium plan](../../docs/superpowers/plans/2026-11-03-premium-storefront-templates.md).

## Cartoon storefront category (2026-11-02, second set 2026-11-03, local candidate)

The template picker shows a third category chip, การ์ตูน / Cartoon, with twenty
designs. They render through `BioCartoonHeader`, `bioCartoonLinkDecoration`,
`bioCartoonLink` and `bioCartoonPanelDecoration` in
`lib/features/link_in_bio/link_in_bio_cartoon_scenes.dart`, matching the public
page's `linkInBioCartoonStyles.ts`. Thai and English names are localized.
Mobile now sends `X-PostDee-Profile-Catalog: 4` (generated catalog version).
See the [cartoon plan](../../docs/superpowers/plans/2026-11-02-cartoon-storefront-templates.md).

## Second 3D storefront set (2026-11-02, local candidate)

The 3D choice lists 20 templates. The ten new scenes render through
`Bio3dSceneHeader`, `bio3dSceneLinkDecoration` and `bio3dScenePanelDecoration`
in `lib/features/link_in_bio/link_in_bio_3d_scenes.dart`, matching the public
page's `linkInBio3dSceneStyles.ts`. Thai and English names are localized.
Mobile now sends `X-PostDee-Profile-Catalog: 3` (generated catalog version).
See the [second-set plan](../../docs/superpowers/plans/2026-11-02-3d-storefront-second-set.md).

## Preserved-work integration (2026-11-01, source on main / APK not installed)

Preserve all 3D templates while improving Thai store-name/telephone layout and
publishing error contrast in light/dark themes. Push initialization work keeps
its ten-second budget; a native permission prompt has a separate two-minute
budget, retaining owner/session protection and retry behavior.

Social connection conditionally opens the unchanged trusted HTTPS URL in a
supported installed app, then retains the secure browser fallback. Android
requires API 30+ for the non-browser attempt; older versions keep Custom Tabs.
iOS uses universal links only for its first attempt. Owner/screen changes cancel
later fallbacks. Launch/return does not imply connection success. No manifest,
dependency, entitlement or API contract change. Device/build verification is in
the [integration record](../../docs/superpowers/plans/2026-11-01-pending-work-integration.md).
API Staging is Live at `449b4657`. APK 12092 is built but not installed;
native ANR diagnosis and routing acceptance remain pending.

## 3D storefront category (2026-11-01, local candidate)

The decorator has separate Minimal (20 templates) and 3D (10 templates) choices.
The new clay, paper-layer and frosted-glass designs use bundled header artwork
with native, editable shop text, links and logos. Uploaded covers replace the
artwork; custom colors, fonts, button shapes and saved drafts remain supported.
Browsing and previewing do not publish or apply a design until confirmation.
All 100 previous catalog entries remain available to existing saved profiles.

Mobile sends `X-PostDee-Profile-Catalog: 2` on profile GET/POST/DELETE requests.
Deliver the compatible API first; it preserves old installed clients with a
response-only legacy appearance fallback. Package limits remain Basic 2 /
Starter 7 / Pro 20 active links. Visitors can open a published shop link without
login or the app; managing the shop still requires its owner.

This is a local candidate, not an installed-build or hosted-delivery receipt.
No Prisma migration is required. Full tests and visual/device checks must be
recorded in the [3D implementation plan](../../docs/superpowers/plans/2026-11-01-3d-storefront-templates.md)
before delivery.

## System failure recovery (2026-11-01, local candidate)

An explicit bell tap now reports push-registration failure through the existing
Thai/English message and can retry later; background initialization stays
optional and account switches remain isolated. The gateway bounds the bell at
10 seconds of app work; time spent on the first-time system permission prompt
does not count (that prompt has its own 2-minute bound). Channel load/connect/refresh
uses typed errors to distinguish offline, timeout, server failure, sign-in and
rate limits. Returning from a failed publish keeps safe messages in both the
status sheet and inline draft state without submitting the post again.
The combined current-source candidate passed 4,475 tests (seven optional
previews skipped), analysis and the validated Staging build. Build 12090 is
installed on Pixel_8 with its package UID, account and draft retained; received
real foreground/background push and verified the offline bell error. No API
contract or database migration is required. See the
[verification record](../../docs/superpowers/plans/2026-10-22-sentry-monitoring.md#system-failure-recovery-follow-up--2026-11-01).

## Social post analytics retirement (2026-11-01, local candidate)

The dashboard and all post-detail/publish-result statistics actions are
removed, along with onboarding and Pro package promises. Publishing results,
saved drafts, schedules and the existing Firebase app telemetry remain.
`canUseAnalytics` stays in subscription JSON as `false` for every plan.
The API retains authenticated `GET /analytics/summary` only to return
`410 ANALYTICS_RETIRED` to older clients; it no longer reads metrics.
Retained historical stores and publishing records need no migration or data
deletion. Roll out this Mobile change before or together with API retirement.
Analytics descriptions in dated entries below are historical; see `AGENTS.md`.
This note is not a hosted deployment or app-store release receipt.

## Shop information layout (2026-10-26, locally verified)

The selected mockup variant 1 moves logo/photo actions above separate shop-text
and URL cards, keeps field labels above inputs, and shows character counters
only on focus with their space reserved. URL settings use `แก้ไข` / `ย่อ` and
still open automatically for invalid values. The information section moves its
draft-save status to the footer with a reminder that live updates require
explicit publication. Autosave, finish/save/return, logo crop, actual URLs,
account/session guards and Basic 2 / Starter 7 / Pro 20 limits stay intact.
No API, schema, dependency or feature-flag change is needed. Full Flutter tests
(3,160 passed / 6 skipped), analysis, Staging build 12061 and native Emulator
smoke passed. The user authorized the main push for this layout; Store/Production
release remains separate. See the
[scope and verification](../../docs/superpowers/plans/2026-10-26-shop-info-airy.md).

## Shop-link limits by plan (2026-10-26, API on Staging)

One shop page remains available to every account: Basic/free permits 2 links,
Starter 199 THB/month 7, and Pro 299 THB/month 20. New draft additions count
all stored links, including disabled links. Load a fresh owner-bound
subscription before opening Add, recheck when confirming an addition and before
publishing. Use additive `subscription.maxProfileLinks`; when a successful
older API omits it, use the client 2/7/20 mapping from the effective plan.
Active valid trials retain their existing rights, while expired paid access
falls back to Basic without another valid entitlement. A failed verification
blocks new additions and publishing with retry; it does not erase or block
local editing of existing draft links.

Keep legacy drafts above the new limit for view/edit/reorder/delete/disable.
New additions stay blocked until the total is below the current plan limit;
the compatibility storage ceiling remains 20. Publishing sends only enabled
links within the current plan's limit. An existing published over-limit page
stays unchanged until the next explicit publish/update; there is no automatic
deletion, trimming or unpublishing on downgrade.

Deploy the API's authoritative publish gate before Mobile. Old Mobile receives
`403 LINK_IN_BIO_LINK_LIMIT_EXCEEDED` without changing the published page.
No new schema migration, dependency, provider or production plan-header
override is introduced. API commit `f4f39922` is live on Staging; Mobile build
12060 is installed on the test Emulator. Store/Production release and live paid
acceptance remain separate. See the
[shop-link plan](../../docs/superpowers/plans/2026-10-26-shop-link-plan-limits.md).

## Full-screen shop-link preview (2026-10-26, local candidate)

From verified main `06d59dd2`, the `ดูตัวอย่างเต็มหน้า` action replaces
the fixed-width alert with an owner-bound preview that fills the app viewport,
has no outer dialog inset and scrolls through the current draft page. A close
control stays within the safe area above the preview. This changes the main
shop-page preview, not the 90%-height template-choice confirmation sheet.

Keep system status/navigation behavior unchanged; no global `SystemChrome`
immersion is introduced. Opening, scrolling or closing the preview does not
apply a template, save a draft or publish a page. Existing owner-change cleanup,
appearance models, all 100 catalog IDs, seven legacy theme IDs and publication
contracts remain intact, with no API, schema, migration or configuration change.
Local verification passed 3,110 Flutter tests (six skipped), analysis and the
Staging APK build. Build 12059 is installed in place on Pixel_8 with the same
package UID/storage. Native open/close checks passed; the Staging marker and
OS bars remain. Widget fixtures cover short/long pages, 320px/150% text,
393px/100% text and dark mode. Physical devices remain unverified. See the
[profile-template record](../../docs/superpowers/plans/2026-10-07-profile-template-categories.md).

## Shop-link decoration usability (2026-10-26, local candidate)

The follow-up starts from verified main `296bee17`. It provides a shorter gallery
of the same twenty minimal templates, clearer sample/selected-state cues, and
moves the existing advanced controls above the gallery under
`ปรับสี รูป และตัวอักษร`. No additional category or customization feature is
introduced.

The preview action becomes `ใช้กับแบบร่าง`; the decoration footer becomes
`บันทึกแล้วกลับ`. Both retain local draft behavior, with publication remaining
a separate review/action. Improve narrow-screen headings and keep two-digit
link numbers on one line at larger text sizes without disabling the user's
system text scaling.

Preserve all 100 catalog IDs, seven legacy theme IDs, saved appearances,
owned media and native/public rendering contracts. Opening or cancelling the
picker does not replace an existing appearance. There is no API, schema,
migration, configuration, dependency or entitlement change. Local verification
passed 3,100 Flutter tests (six skipped), analysis and the Staging APK build.
Build 12058 is installed on the existing Pixel_8 Emulator with the package UID
and storage preserved. Visual fixtures cover 320px/150% text and 393px/100% text;
native checks cover the updated entry, labels, preview and cancellation.
System nonlinear font scaling and all-template visual parity are not certified.
These checks are separate from the earlier minimal-only APK12057 release. See the
[profile-template record](../../docs/superpowers/plans/2026-10-07-profile-template-categories.md).

## Usability fixes (2026-10-26, local candidate)

Analytics clears previous totals before loading a date range and shows load
errors with a retry action above the dashboard, distinct from confirmed empty
data. Phone verification accepts Thai mobile numbers such as `0812345678` and
international `+` numbers, separates changing a number from resending an OTP,
and enforces a 30-second resend wait. Resend tokens remain bound to the same
number and authentication session.

Saved templates load on entry. Leaving with unsaved text offers continue,
discard, or save-and-exit; a failed save keeps the text, and account changes
invalidate pending work. Confirmed TikTok inbox draft receipts show next-step
instructions on completion and post details. The TikTok button opens its fixed
HTTPS homepage externally and may open a browser; it never sends the clip again
or marks a draft publicly published.

These changes preserve quota, publishing privacy and accepted-request recovery.
No API, dependency, schema, migration or provider configuration change is
required. An updated Mobile build is required; real SMS delivery and TikTok
app handoff still require physical-device verification.

Local verification passed: Flutter analyze, the complete Mobile suite (3,065
passed, 6 skipped), and production-widget visual checks for analytics, the
unsaved-template dialog and TikTok instructions on narrow screens with larger
text. Staging debug APK 12056 built with the x86_64 Flutter engine and its
package/version and APK signature were verified. It has not been installed over
the existing app; this is not real-provider or physical-device E2E evidence.

## Per-channel clip-duration alerts (2026-10-25, local candidate)

Show early duration warnings after video pick, prefill or draft restore, with an
error on each incompatible connected channel. Unselected incompatible rows are
disabled; selected incompatible rows can still be unchecked and block Next/final
confirmation until resolved. Select all adds compatible channels without removing
existing selections. There is no automatic trimming or destination removal.

The limits are Facebook Page Reels 3–90 seconds, YouTube Shorts at most 180,
Instagram Reels 3–900, TikTok Inbox at most 600 and TikTok Direct at most
min(600 seconds, fresh connected creator limit). Unknown source hints are not a
pass. Keep final outgoing-file metadata checks and TikTok preparation/Direct
validation, including existing consent and account freshness requirements.
Retain cached receipts, local drafts and accepted-request recovery without
reuploading or resending uncertain work. No API/schema/flag change is needed.

Mobile tests, analysis and Staging APK12052 build/package/signature checks pass;
installation and native runtime remain unverified. See the
[2026-10-25 source review and contract](../../docs/superpowers/plans/2026-10-15-platform-publish-preflight.md#per-channel-duration-alerts--2026-10-25-local-candidate);
no real-account PostPeer publication is claimed.

## Release hardening (2026-10-24, security Batch 6)

Android disables backup and device transfer of app data
(`android:allowBackup="false"` and `res/xml/data_extraction_rules.xml`); after
a restore or phone transfer, users sign in again. The unused `postdee://billing`
intent filter is removed. Release builds with `ENABLE_FIREBASE_AUTH=true` throw
`INSECURE_API_BASE_URL` instead of calling a non-HTTPS `API_BASE_URL`, and the
iOS CI IPA defines `API_BASE_URL=https://postdee-api.onrender.com`. Caption frame
extraction uses `FFmpegKit.executeWithArguments`.

## Profile-link publication dot (2026-10-20)

Home and the link manager share a publication dot beside the status text:
green for a confirmed published page with a public URL, red for a confirmed
unpublished/missing page, and neutral gray for an unconfirmed result. Draft edits
do not change the live website indicator. Verification/delivery state is in the
[work record](../../docs/superpowers/plans/2026-10-20-profile-publication-status-dot.md).

## Smooth publishing progress (2026-10-20, locally verified and Staging APK installed)

A local Home card follow-up aligns sending feedback with Calendar: badge under
the caption, inset moving light before real channel results, and a soft accent
border. The shared clock and ordinary cards stay unchanged. See the
[Home work record](../../docs/superpowers/plans/2026-10-20-home-publishing-feedback.md).

The selected first full-screen design adds one orbiting dot, a clipped light,
destination chips and stage indicators. Time does not advance progress or report
success. Motion stops for background/reduced motion/TickerMode and is disposed
when publishing ends. Existing outcomes and remembered settings remain intact.
The 51 focused cases and full Mobile suite (2,488 passed / three optional skips)
pass, followed by an explicit final preview run with five controlled pending
screen captures. Analysis is clean. Staging x86_64 APK12028 is built and its
package/environment verified; its guarded update from 12027 passes with the
signed-in Home, existing draft, quota, channels and history retained. Motion is
verified using controlled production-widget fixtures.
No real provider publish, API/configuration/schema/dependency change or migration.
Source is integrated into `main` on 2026-10-20 for the authorized main/push
delivery. APK12028 remains the installed, verified runtime; no API deploy is needed.
[Verification record](../../docs/superpowers/plans/2026-10-20-publish-progress-smooth-motion.md).

## Remembered channel settings (2026-10-20, YouTube native restart verified)

Remember only reusable choices for this device and connected channel: TikTok
Inbox/Direct mode, YouTube visibility/audience, Instagram feed sharing and
Facebook Publish/Page draft. New clips review their own AI/synthetic content and
confirmations; TikTok privacy/interactions have no remembered selection. Explicit
Save updates defaults; Cancel does not. Existing drafts retain their own values.
In the open TikTok sheet, changing viewers/interactions/AI does not uncheck music
or branded-policy acknowledgment. Commercial/brand changes, reopening the sheet,
fresh capabilities and account/clip/content changes still require confirmation.
This follow-up changes no remembered allowlist or publish-intent/retry guard.
See the [consent work record](../../docs/superpowers/plans/2026-10-20-platform-settings-consent.md).
No API migration or server deployment is needed. Full tests pass 2,480 with two
optional skips; analysis is clean. Staging APK12027 is built and installed on the
x86_64 emulator. After login, YouTube Save and force-stop/restart verify that
visibility/audience return in a fresh composer while synthetic-media and
community confirmation stay unanswered. Cancel/reopen retains the saved audience;
final Home retains the existing draft entry, quota and channel count. Meta
coverage remains automated fixtures. Integrated into `main` with smooth progress
on 2026-10-20; its runtime is retained in APK12028.
See the
[work record](../../docs/superpowers/plans/2026-10-18-remember-platform-defaults.md).

## Publishing activity (2026-10-18, Android Staging delivered)

Selected variant 3 combines the shared sending badge, indeterminate rail and
per-channel delivery results in Home, Calendar and detail. One guarded clock per
post keeps badge/channel activity together, stops for reduced motion, inactive
tickers and background state, and never invents a progress percentage. Draft,
private, unlisted, live, failed and unconfirmed outcomes remain distinct.

Home refreshes its existing recent-post read every 30 seconds only while a
loaded post is `PUBLISHING`, the app is resumed, Home is active, its route is
current and the same stable owner is signed in. Calendar retains its existing
visible `QUEUED`/`PUBLISHING` polling. Detail is a snapshot: refresh the parent
list and reopen it for newer results; there is no single-post GET. No API,
schema, dependency, flag, entitlement or migration changes. Targeted tests pass
145/145; full Flutter passes 2,437 with two optional previews skipped, and
analysis reports no issues. CI builds Staging 12026 with the existing Test Store
configuration after repeating the suite and 17 build-guard tests. APK inspection,
local signing and the guarded adopted-volume update pass; Home, Calendar,
existing detail and Account retain Pro 244/250, drafts and connected channels.
The compatible API is Live. There was no new provider post or native active-sending
FPS measurement. See the
[plan and verification record](../../docs/superpowers/plans/2026-10-18-publishing-motion.md).

## Automatic YouTube title (2026-10-18, local implementation)

The shared caption supplies the YouTube title preview automatically. An empty
raw `youtubeTitle` means automatic; `resolvedForCaption` takes the first sentence
of the first nonempty line, removes `<`/`>`, and limits it to 100 Unicode code
points. The full caption remains the description under its existing validation.
`ปรับชื่อเฉพาะ YouTube` reveals the custom input. Caption edits preserve an
explicit title; `ใช้ชื่อจากแคปชัน` clears it and resumes the live preview.
Drafts retain that raw automatic/custom choice and existing explicit titles.

Review/submission use the resolved existing nested
`platformSettings.YOUTUBE_SHORTS.title`. There is no top-level API `youtubeTitle`
or manifest/schema migration. Blank captions are allowed only for YouTube-only
posts with a valid custom title and all required visibility, audience,
synthetic-media and certification answers. Other destinations retain caption
requirements. Required consent, account/readiness checks and recovery protections
are unchanged. Local automated verification passes; [results and delivery limits](../../docs/superpowers/plans/2026-10-18-unified-platform-settings.md#youtube-title-follow-up-2026-10-18-local-implementation)
include APK12025 build/install on the existing volume and basic Home launch with
retained drafts/posts. Entitlement loading, exact updated API deployment and
provider publication remain unverified; blank descriptions need the updated API.

## Trial access and purchase confirmation (2026-10-18, local implementation)

Effective subscription `plan` controls features and may include an administrator
trial; optional `purchasedPlan` is used only to confirm a paid store purchase.
RevenueCat purchase/restore polling cannot treat a Pro trial as a paid Pro receipt
and can confirm paid Starter while retaining effective Pro access. The purchase
resync client reads paid metadata separately from AI recovery, preserving the
original session binding. Older API responses without the new field retain the
existing behavior.

Purchase preparation advertises `purchaseConfirmationProtocol:2`; acknowledgement
remains `preparationProtocol:1`. New APIs gate incompatible clients before buying
when a trial raises access above the purchased plan. Deploy the API and applicable
workers before this Mobile update, and use compatible Mobile before giving
customer trials. No real purchase, administrator grant, deployment or installation
is part of this local implementation. See the [admin guide](../../docs/ADMIN_CONSOLE.md).

The separate admin usage/report/refresh follow-up changes only API reads and web
assets. It keeps these Mobile quota and purchased/trial contracts intact and
requires no Mobile installation. Source `fc457b2` is merged/pushed to main and
Live on Staging deploy `dep-dba64iqjnfac73egt8i0`; API/Flutter CI passes and fresh
owner sign-in/report reads pass. The installed Mobile package is not replaced
for this API/web-only update; see the
[usage accuracy record](../../docs/superpowers/plans/2026-10-18-admin-usage-accuracy.md).

## Unified publishing settings (2026-10-18, Android Staging delivered)

All four settings sheets share a logo/account header, grouped controls, adaptive
height and fixed Cancel/Save actions above the keyboard. Inbox opens without
Direct creator reads; switching to Direct fetches current options, and returning
to Inbox invalidates in-flight results. TikTok privacy/interaction restrictions
and consent remain enforced. YouTube retains editable blank-title suggestions,
manual audience/synthetic-media answers and certification.

Instagram/Facebook show cover context and optional AI-generated video disclosure.
Null is unanswered and serializes without a key; true/false are explicit choices,
can be cleared, survive draft round trips and appear in review. AI captions alone
do not imply AI-generated media. Under the 2026-10-24 contract, Facebook targets
Page Reels via PostPeer `contentType: 'reel'`, preserving publish/Page-draft and
AI disclosure with no Page feed fallback. Sending a Page draft remains distinct
from saving a local PostDee draft. Real-account Reel/draft/thumbnail E2E remains
pending; optional thumbnails are best effort and the provider may choose the cover.

Source `866f0e3`, based on main `c813eef`, is merged/pushed to main and Live on
Staging deploy `dep-dba2oieq1p3s73a3g6qg`. Exact-source Backend/Flutter CI
`39089186176` and unsigned iOS build `39089186129` pass; health/readiness return
HTTP 200. Android **12024** is installed after a verified full AVD backup, adding
a separate **16 GiB private volume** and recovering the existing app data. A
guarded same-volume reinstall and cold boot retain version 12024, the original
UID and the mounted volume. Native Home retains the same signed-in account and
two local drafts; actual saved-video playback completes. The compact TikTok
Inbox sheet was checked read-only with Cancel. Other new platform dialogs were
not checked natively in this storage follow-up; their widget previews/full
regression results above remain separate from connected-account publication.
One existing draft displays a connection warning despite both selected channels
being connected. The recorded source analysis suggests stale early validation;
this storage-only follow-up does not change that Dart flow or prove publishing.
The separate installer/tool follow-up has local validation and requires no new
API deployment; the CI IDs above cover the original feature source `866f0e3`.
Other environments must deploy API and publishing workers before Mobile. Draft
manifest version stays 3; no dependency/configuration/migration change is needed.
Checks and preview evidence:
`../../docs/superpowers/plans/2026-10-18-unified-platform-settings.md`.
Full Mobile verification passes **2,371 tests** with two optional preview skips,
whole-project analysis and the exact Staging APK12024 build. The new five-sheet
preview runs separately with bundled Thai fonts and fixture accounts. Real
connected-account publication and iOS/physical-device checks remain unverified.

## Channel publishing preflight (2026-10-15, Android Staging delivered)

The new uploader validates the exact trimmed caption for selected channels:
YouTube 5,000 UTF-8 bytes/no angle brackets, Instagram 2,200 conservative UTF-16
units and Facebook 63,206 conservative UTF-16 units. An owned FFprobe session with
bounded execution checks the final outgoing file after rendering, rather than
guessing from the original clip. YouTube Shorts is limited to 180 seconds;
Instagram checks MOV/MP4 container/duration/size/dimensions/FPS/codecs/audio.
Facebook Page Reels does not inherit Page Video duration/width caps. The
2026-10-25 local duration-alert candidate adds a separate 3–90-second API Reel
guard. Verified metadata and general upload safeguards remain, and the provider
validates the actual Reel. Unknown metadata blocks the affected media check.

Channel-readiness loads at channel selection and is refreshed before upload and
post creation. Explicit reconnect/permission problems block submission; unknown
capabilities are labeled unverified and an old API's 404 is the only fallback.
The response is a snapshot, not a promise about a delayed post's future access.
Optional metadata stays bound to an upload receipt's media fingerprint. Legacy
receipts/drafts and unknown post request IDs are retained; an unproven cached
render is not silently discarded and re-uploaded. Existing accepted submissions
can first be recovered through a read-only original-intent lookup, including
legacy receipts without media metadata; missing/unverified items stay protected
and a recovered FAILED result stays failed. Ordinary connection lists expose
revisions for every platform for list/readiness binding. A YouTube title suggestion fills
only a blank title; audience/AI/certification answers remain manual. Review shows
those answers, Instagram feed choice and the YouTube Terms/copyright notice.

Source `2e86634` is merged/pushed to main and Live on Staging before Android
**12023** was installed on emulator 5556 with the same signer and permissions.
Login and both local drafts remain; Home loads the package and 2/4 connected
channels after refresh. The real Mobile API client reads current connections
and readiness successfully, with matching TikTok/YouTube revisions and unknown
capabilities correctly labeled unverified. Instagram/Facebook are disconnected.
No upload/publication or account reconnection was performed.
The full Mobile suite passes **2,351 tests** with one optional preview skipped;
analysis, exact Android build, Backend/Flutter CI `38766556966` and unsigned iOS
CI `38766556987` pass. No iOS device check or schema/env/dependency change is
included. Earlier TikTok sections are historical delivery records. Validation:
`../../docs/superpowers/plans/2026-10-15-platform-publish-preflight.md`.

## TikTok Direct Post (2026-10-15, Android Staging delivered)

TikTok settings now offer Inbox or Direct Post using current account-bound
creator options. Direct requires a manual privacy choice, permitted interaction
settings, commercial/AI disclosure and explicit music/policy confirmation. Fresh
options are checked around native preparation/upload and before submission;
account/content changes and restored drafts clear consent. Prepared-video
duration is retained in optional receipt metadata for safe reuse, while older
draft manifests remain readable and unproven receipts cannot silently be resent.

No TikTok watermark is added. Inbox delivery, native CFR/H.264/AAC preparation,
local draft ownership, upload reuse and idempotent submission are preserved.
Staging API `5681602` is Live and Android **12022** is installed with `install -r`,
preserving login, first-install identity and the locally saved open form. The
actual account-bound sheet fetched current creator options: public/friends/self
privacy choices, no privacy default, restricted Duet disabled, interactions and
consent unchecked, and Save disabled. Only the privacy menu was opened; no
settings were saved, media uploaded or post submitted. Backend/Flutter CI
`38757735457` passes; iOS CI `38757735448` passes its unsigned build and IPA
artifact checks. iOS device delivery, provider audit/public approval and actual
Direct publication are still unverified. Other environments
must deploy API first; older APIs leave Direct unavailable. Validation:
`../../docs/superpowers/plans/2026-10-15-tiktok-direct-post.md`.

## TikTok native completion with background engines (2026-10-15)

The real-app timeout occurs when a Firebase background engine owns FFmpeg's
global completion callback without an event subscriber. The native TikTok
adapters now await each pre-created session's MethodChannel execution result
and retain its cancellation ID before work finishes. Existing deadlines, media
checks, draft/receipt/request safety, Firebase messaging, and Calendar stay intact.
The upload copy normalizes into TikTok's 360–4096-pixel dimension range (the
actual 180x320 QA clip needs 360x640), with original media retained and a local
v2 preparation policy guarding reuse of older receipts.
All 2,252 Mobile tests and analysis pass. Six native two-engine cases, a cold
start and scoped cancellation pass with the exact final helper. Staging APK
12021 passes startup/configuration checks and is installed on the user emulator;
the account and original draft remain, with TikTok selected at review. Fresh
Home/Profile show Free 0/3 and an unverified phone; phone verification is needed
for the free allowance. Actual publication is unverified. No push/merge,
API/schema/configuration/dependency change, or real post is included. Receipt:
`../../docs/superpowers/plans/2026-10-15-tiktok-native-session-completion.md`.

## Calendar activity and TikTok preparation (2026-10-15, Staging delivered)

Calendar loads all owner-scoped post activity through `GET /posts`, including
immediate and partial results. Its new nullable-schedule model preserves strict
scheduled callers and exposes queue actions only for queued real schedules.
TikTok-selected uploads run on-device H.264/AAC constant-30-FPS preparation and
validate the stream and a bounded decoded-video prefix before upload. Cancel,
timeout, account changes, or invalid output retain source/draft data and stop
remote submission. A persisted
preparation-policy receipt guards upload reuse; incompatible old receipts use
the existing explicit-new-attempt confirmation instead of silent reposting.
Known provider frame-rate rejections show specific Thai guidance. No new
dependency, subscription rule, or backend schema is introduced. Source
`0f2941b` is merged/pushed to main and CI `38725833299` passes Backend/Mobile,
including 2,226 Flutter tests and analysis. The API is Live first on Staging
deploy `dep-db8bdj2vcj2c738t2ke0` with health/readiness HTTP200. After the user
approves discarding one old uncommitted installer to free space, the exact
APK12020 replaces12019 on emulator5556 without clearing data. The existing
account remains signed in; the Oct14 immediate partial post appears in Calendar
under both All and Shorts. No real social retry is performed. Full tests,
native codec results, exact Staging APK, and delivery status are recorded in
`../../docs/superpowers/plans/2026-10-14-tiktok-media-and-calendar-activity.md`.

## Shop-logo Positioning (2026-10-13)

Shop information and decoration now open the same circular crop preview after
gallery selection. Drag, pinch/slider zoom and reset determine the square PNG
uploaded only on confirmation. Cancel keeps the previous logo and draft; an
account change closes the dialog. A route guard prevents a late export from
closing the appearance editor underneath a dismissed crop dialog. Main and
Staging APK verification passes 2,185 Flutter tests, analysis and the exact x64
build/install12019 with retained shop data and native crop-cancel checks. Receipt:
`../../docs/superpowers/plans/2026-10-13-shop-logo-position-main.md`.

## Main Integration (2026-10-13, completed)

The user-authorized latest branch is fast-forwarded and pushed to main at
`be7732f6a14f9f91e6eda4a39179b30c385427ab`, after exact-head CI `38386971185`
passed 2,058 Mobile tests and analysis (No issues, 8.9 s), plus Backend checks.
Runtime matches Staging Live `7b0c51d` and the existing exact8016 APK; no rebuild,
reinstall or new native full-flow claim. Preserve the original data and Oct12
receipts, including unverified physical-device FPS. Staging auto-deploy stays
disabled; Production API/database remain user-suspended with no new deploy.
The earlier “no main merge” statements are historical. Plan:
`../../docs/superpowers/plans/2026-10-13-main-motion-audit-integration.md`.

## Mobile Motion Smoothness Audit (2026-10-12, Staging delivered)

Audit all main tabs, composer, video preview, publish results and account sheets.
Settle interrupted press/selection/entrance feedback, remove outgoing Home hero
controls, release background thumbnail decoding and prevent shop-preview entrance
replay. Preserve native actions/semantics, data, all 100 templates and requested
ambient effects. Final source passes 2,058 Flutter tests and analysis (No issues,
8.6 s). Exact Staging x64 4016/8016 is built/installed; safe native tab/day/filter,
preview background/resume and composer-return checks preserve data. Debug emulator
samples are diagnostic and do not prove a speedup or certify physical-device
60/120 FPS. Populated-content physical profile-mode measurement remains unverified.
No API/schema/config/dependency change or new migration. Combined source
`7b0c51d71090e5c080182daa8630d5b90e6d3d49` is pushed to
`origin/codex/audit-system-fixes`; CI `38249605630` passed both jobs/2,058 Mobile
tests/analysis14.2 s. CI APK build/upload was skipped; installed8016 is retained.
Render `dep-db6d96vavr4c73b21o2g` is Live at 19:39:44 GMT+7 with 16 existing
migrations/no pending and health/readiness HTTP200. Post-Live safe Home→Shop→
Account→Home preserves data; disabled publishing/memory queue stay unchanged.
No main merge or second source deployment for the docs-only receipt. Keep the
initial 8015 receipt below separate. Plan:
`../../docs/superpowers/plans/2026-10-12-mobile-motion-smoothness-audit.md`.

## Bottom Navigation Motion (2026-10-12, Staging delivered)

The approved shell-only follow-up adds selected-icon halo/lift/scale/color and
native press feedback to the four ordinary tabs. Retain the running dot, center
Create post pulse, 84 dp controls, labels/semantics, route callbacks and retained
owner-scoped screen state. Reduced motion, lifecycle and parent `TickerMode`
settle effects without replay. No API/persistence/business/schema/config/
dependency or migration change. Initial dock-only source passed 1,979 Flutter
tests and analysis, including 13 new cases. Exact Staging x64 APK4015/8015 was
installed then with retained account/shop data. Native four-tab feedback and one
composer open/close/previous-tab return pass; guard/accessibility paths use
fixtures. Combined source `7b0c51d` passes CI `38249605630` and is Live through
`dep-db6d96vavr4c73b21o2g`; current8016 has the separate 2,058-test audit receipt.
Keep initial8015 verification distinct; no main merge. Plan:
`../../docs/superpowers/plans/2026-10-12-bottom-nav-ui-motion.md`.

## Account UI Motion (2026-10-12, Staging delivered)

The approved Account-only follow-up adds passive press feedback and finite
content/setting-sheet entrances. Keep native actions and stable content state;
provider updates do not replay entrances. Reduced motion, lifecycle,
`TickerMode` and inactive tabs stop feedback. Preserve owner/generation guards,
email/phone, billing/settings/delete/sign-out and existing subscription refresh.
No API/schema/config/dependency/migration change. Final source
passes 1,966 Flutter tests and analysis, including 29 new Account cases; exact
Staging x64 APK 4014/8014 is built/installed with the retained account. Native
edit/connections/paywall browse, settings close/help/tab-return checks pass with
unchanged account/settings and retained scroll. Motion/accessibility and positive
business actions use fixtures. Prior Shop 1,937/8013 is separate history. Combined
source `904a3f89c3601a1fac28eedfaf8781434b19bd49` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38205149761` passed both jobs
with 1,966 Mobile tests. CI APK build was skipped; local installed 8014 is retained.
Render `dep-db66eh8473hc73dabfcg` is Live at 11:53:11 GMT+7; 16 existing migrations/
no pending and health/readiness HTTP 200. Post-Live Home → Shop → Account keeps
account/shop data; no main merge or change to disabled publishing/memory queue.
Plan: `../../docs/superpowers/plans/2026-10-12-account-ui-motion.md`.

## Shop-link UI Motion (2026-10-12, Staging delivered)

The approved mobile follow-up adds brief manager/button feedback, current-only
section/category entrances and guarded drag-proxy feedback. Respect reduced
motion, lifecycle, `TickerMode` and hidden tabs. Preserve existing owner-scoped
local autosave, explicit publication, confirmed-URL sharing, 100 templates and
all retained link/media/font settings. No public-page motion or API/schema/
configuration/dependency change or migration is required. The earlier Shop-only source passed
1,937 Flutter tests and analysis, including 22 new motion cases. Exact Staging
x64 APK 4013/8013 was installed at that Shop release with retained account/shop data. Native manager/
info/Add cancel/theme browse/preview cancel/review/navigation checks pass;
mutation/Save/Apply/publication paths use controlled fixtures. Combined source
`904a3f8` passed CI `38205149761` and is Live via `dep-db66eh8473hc73dabfcg`;
installed 8014 is retained. Post-Live Shop keeps its two original links/confirmed URL. See
`../../docs/superpowers/plans/2026-10-12-shop-link-ui-motion.md`.

## Guided Create Post (2026-10-12, Staging delivered)

The approved “ทีละขั้น” presentation keeps clip, caption, destinations and
review/time/send as four steps. The AI action is visible with optional controls
collapsed; destination account names, known clip metadata and a concise
step/channel-count footer make the next action clearer. Date/time remains in
the shared review and schedule panel. Preserve
explicit drafts, cover editing, caption-style learning, SEO/fallback handling,
owner guards and all publishing/package/scheduling rules. Connection owner/request
generation guards reject old results and hide names during loading/error or
owner mismatch without adding requests. Home press feedback
and current-only step entrance must respect reduced motion, `TickerMode` and
background state. No API, migration, dependency or environment change is required.
The connector follow-up adds three thin lines between the four circles and
outlines pending steps. Latest feedback work adds focused inline caption
validation, an AI wait/full-response reveal tied to the existing operation and
a temporary check after verified explicit local Save. The final rapid-save
guard rejects busy callbacks before clearing success-feedback generation.
Final feedback includes 10 new tests; guard/save tests pass 86/86, the full suite
passes 1,915/1,915 and analysis passes. At that composer release, APK 4012/8012
was installed with the retained account; native empty-caption Next showed inline
error/focus/keyboard, then clean empty step two was left open. Prior
187/187, 1,914/1,914 and native 8011 validation are pre-guard history; AI/save
success uses fixtures. The preceding connector
source passed 1,905 Flutter tests and analysis; Staging APK 4010/8010 was installed
with the same signer/session, and native checks showed lines/outlines, active selection
and no invented completion. The base 8009 four-step/AI/blocked-confirmation
checks are a separate receipt.
Positive identity/metadata/schedule/AI and narrow/large-text/motion cases use
widget fixtures. The agent left the earlier user-selected form untouched;
installation followed the user's return to Calendar.
Authorized source `430f82ad1c493b5a8bcf1f51b007e2a7604dae1e` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38200231563` passed both
jobs. No remote APK build was requested; installed 8012 was unchanged in that delivery. Render
specific-commit deploy `dep-db65d08473hc73d6fp50` is Live at 10:41:35 GMT+7;
16 existing migrations have none pending and health/readiness return HTTP 200.
Social publishing stays disabled, the queue remains memory and main is not merged.
Receipts are separate from Calendar/Home in
`../../docs/superpowers/plans/2026-10-12-create-post-guided-ux.md`.

## Calendar Compact Revision (2026-10-12, Staging delivered)

The compact-list Calendar has week/month, Today,
real day counts, all/four-platform filters and concise time/status rows. It starts
in week view and retains the existing upcoming-day selection if today has no post.
Creating
from Calendar passes the selected local date into the existing composer;
it must preserve saved-draft schedules and existing future/paid-plan checks.
Refresh retains confirmed content and exposes retryable failures. API,
publishing, provider and environment contracts remain unchanged. Composer date
labels share its injected local clock; `DateTime.now` remains the default.
Authorized SHA `3368f4d` is pushed; exact-source CI `38187776818` passes 1,883
Flutter tests and analysis. Local APK 4007/8007 installs with retained data/session
and a post-deploy Home cold-launch smoke. Full native Calendar/date-handoff/Free-guard/refresh
checks belong to the preceding 8006 revision. Positive queue/partial/mutations
are fixtures for the empty real account. Exact-source Render deploy
`dep-db62jdvlot8c738l37q0` is Live at 07:30:34 GMT+7 on 2026-10-12; 16 existing
migrations have none pending and health/ready return HTTP 200. Staging social
publishing remains disabled. The Home release is a separate receipt.
See `../../docs/superpowers/plans/2026-10-11-calendar-ux.md`.

### Calendar Motion Follow-up (2026-10-12, Staging delivered)

The Calendar reuses Home's press feedback and initial-loading skeletons.
Day/view/platform selection takes 160 ms, week/month grid height 220 ms, and
the current owner/day/filter section enters with a 180 ms fade/eight-pixel
translation. Outgoing post controls are unmounted immediately. Silent refresh
keeps confirmed data and selection. Reduced motion, inactive tabs and background
state stop effects. Owner guards, date handoff, scheduling/package rules and API
behavior stay unchanged; no migration, environment setting or dependency is
added. Authorized source `df8df1d` is pushed; exact-source CI `38189859822`
passes 1,891 Flutter tests and analysis. Render deploy
`dep-db6327ajnfac73c7vr90` is Live at 08:02:20 GMT+7; 16 existing migrations
have none pending and health/readiness return HTTP 200. At that Calendar release,
locally verified Staging APK 4008/8008 was installed with its account;
post-Live native refresh preserved the selected date/filter and account state.
The later guided revision updates the local APK. Check the separate
follow-up receipt in `../../docs/superpowers/plans/2026-10-11-calendar-ux.md`;
the preceding Staging release does not verify these effects.
## Security integration delivery (2026-10-13)

Current-main UI, Store link publication/appearance, scheduling/composer,
Firebase UID credential refresh and billing pending-confirmation cache remain.
The selective security port adds session-generation guards, bound HTTP clients,
native auth serialization for OTP/Apple revocation, protocol-1 purchase readiness
and scoped in-app push history/recipient matching. New readiness failure stops
a new buy; a previously dispatched payment keeps the confirmation/retry flow.

The API rollout is additive and retains legacy GET user preparation, now owner
fenced. Deploy that API before installing this preparation-aware Staging app;
read-only GET is deferred until incompatible buying builds are retired.
Full Flutter tests pass (2,171) and analyze has no issues. Exact Staging debug
APK8017 from `9244f16` builds and retained-data Emulator smoke passes after the
compatible API reaches Staging Live. Shop remains published with both original
links; Account, paywall prices and phone-form open/cancel work. No actual
purchase, OTP send, post publish or account deletion was performed. Delivery evidence:
`../../docs/superpowers/plans/2026-10-13-security-main-delivery.md`.

The native auth queue retains actual SDK settlement after a caller/UI timeout,
including the Google picker and Firebase exchange. Mock sign-in uses the
configured mock UID; existing server profiles reload under that owner, while
older drafts stored under `local-mock-user` remain in their original local scope.
This patch does not migrate or delete those drafts.

## Local Commands

Run commands from this folder with the workspace-local Flutter SDK:

```powershell
..\..\.tools\flutter\bin\flutter.bat pub get
..\..\.tools\flutter\bin\flutter.bat analyze
..\..\.tools\flutter\bin\flutter.bat test
```

## Platform Folders

The Android Release application id is `com.postdee.postdee_mobile`; Android
Debug uses `com.postdee.postdee_mobile.staging` so Firebase Staging can be
installed alongside Production. The iOS bundle id is
`com.postdee.postdeeMobile`. Keep Firebase, RevenueCat, Google Play, and App
Store configuration aligned with the build being tested.
Android builds still require Android Studio and the Android SDK.
Production iOS builds require Xcode on macOS.

## Auth Handoff

`PostDeeApiClient` accepts an optional `authTokenProvider`. When it returns a Firebase ID token, every backend JSON request sends `Authorization: Bearer <token>`. When no token is available, the client falls back to local mock headers from `POSTDEE_MOCK_USER_ID` and `POSTDEE_MOCK_SUBSCRIPTION_PLAN`.

The app now has a shared `PostDeeAuthSessionStore`, an `AuthStatusBar`, and a Firebase/Google auth gateway. A successful auth gateway stores the Firebase ID token in the shared session, and the API client can use that token automatically.

Firebase auth is off by default for local scaffold runs. To enable the real gateway, configure Firebase for Android/iOS, then run with:

```powershell
..\..\.tools\flutter\bin\flutter.bat run --dart-define=ENABLE_FIREBASE_AUTH=true --dart-define=GOOGLE_SERVER_CLIENT_ID=121898224944-1hkh1mrfb5lc1ltraapu10lj1ib465vj.apps.googleusercontent.com
```

The Firebase project files are installed locally. Android Emulator Google
Sign-In, Firebase ID token verification, and the authenticated Staging API/Home
response pass. Physical Android/iOS and Phone Auth tests remain.

If `ENABLE_FIREBASE_AUTH=true` is used before Firebase project files are available, the app keeps running and the Google Sign-In button reports the setup issue instead of crashing during startup.

See `../../FIREBASE_SETUP.md` for the full Firebase Auth and Google Sign-In checklist.

### Android Debug Staging

`android/app/src/debug/google-services.json` is the dedicated Firebase Staging
config. Use the staging helper for every Debug or profile build installed on a
device:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command run
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command build-apk
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command build-profile-apk
```

`build-profile-apk` builds a Flutter profile-mode APK of the same Staging app:
Dart is compiled ahead of time, so scrolling and animations feel close to what
customers get, which a Debug build cannot show. It is the same package
(`com.postdee.postdee_mobile.staging`), the same debug signing key, the same
"PostDee Staging" label, `postdee-staging` social-connect scheme, Firebase
Staging config and validated Staging defines as `build-apk`, so it installs as
an update over an installed Debug Staging app through the guarded updater
(with a build number above the installed one) and keeps its data. Gradle gives
the `profile` build type the Staging identity next to `debug`, because
Flutter's plugin creates `profile` from `debug` before the app's own settings
apply; `android/app/src/profile/google-services.json` is a byte-identical copy
of the debug Staging config (a test and the helper fail when they differ), and
the social-connect return target follows `kReleaseMode`, so profile asks for
`android-staging` like Debug. Hot reload and `flutter attach` are not available
in a profile build, and `-Command run` stays Debug-only. Do not use
`flutter run --profile` against a shared device: like any raw `flutter run` it
can reinstall the app on another storage volume. The output is
`build/app/outputs/flutter-apk/app-profile.apk` (or
`app-<abi>-profile.apk` with `--split-per-abi`).

The helper validates the Staging API, Firebase flag, mock-auth flag, Google
server client id, and RevenueCat Test Store overlay before invoking Flutter. It
uses an ignored `staging.local.json` when present and otherwise falls back to
the checked-in, non-secret `staging.local.example.json`. Device `run` and
`build-apk` commands additionally require an ignored `revenuecat.local.json`
with `ENABLE_REVENUECAT_BILLING=true` and a public Test Store SDK key beginning
with `test_`. In a Git worktree the helper first checks that worktree, then
searches ancestor workspaces for `apps/mobile/revenuecat.local.json`; it never
copies or prints the key. Missing or invalid billing configuration stops the
device build instead of silently selecting the unusable direct Google Play
path for the `.staging` package. The `test` command does not require the local
overlay.

Do not use a raw `flutter build apk` for an installed Staging build: omitting
the Dart define files safely disables Firebase Auth and RevenueCat. The helper
rejects `--profile`, `--release`, `--debug` and Dart-define overrides passed as
extra arguments (each command sets its own mode; use `build-profile-apk` for a
profile build), plus non-Test-Store SDK keys and server secrets, because those
could mix Staging and Production configuration. A different machine/CI debug keystore also needs its SHA-1 and
SHA-256 registered in Firebase Staging.

Mobile CI (`ci.yml`) and the iOS workflow (`build_ios.yml`) pin Flutter **3.44.1**
with Dart **3.12.1**, matching the workspace SDK used for local checks and verified
APKs. This keeps the moving `stable` channel from changing analyzer/build behavior
between runs. Update both pins together when intentionally updating that SDK.

When local tooling cannot build, `ci.yml` supports a manual `build_staging_apk`
with an exact `apk_source_ref`. `staging_test_store_billing` defaults to false;
opt in only with the existing public `test_` Android SDK key stored as the
repository secret `POSTDEE_REVENUECAT_TEST_STORE_ANDROID_API_KEY`. The guarded
helper creates merged defines only in `RUNNER_TEMP`, without printing values
or uploading configuration/signing keys. Optional `staging_build_number` accepts
1–2100000000 to preserve normal upgrades; empty retains pubspec behavior.
Only the APK and a source/config/hash/billing-mode/build-number receipt are
uploaded. Re-sign the downloaded copy with the existing local debug key before
updating an installed app, preserve its Test Store mode, and verify native
startup. See [CI delivery details](../../docs/STAGING.md#สร้าง-apk-staging-ผ่าน-github-actions-แบบเลือกเปิด).

For an Android app already on adopted private storage, use the guarded launcher
instead of `-Command run`:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tool\launch-postdee-android.ps1 -AvdName PostDee_Pixel
flutter attach -d emulator-5556
```

The launcher builds from the canonical `main` worktree and preserves the
installed build number. Its shared updater verifies package UID, version and
code path, requires the current adopted UUID to be mounted, and pins that same
volume with `install -r --force-uuid`. Unknown or conflicting storage state
stops installation; it never migrates, clears data, uninstalls or retries on a
different volume. `-ResolveOnly` checks launcher paths without build/install.
The Staging `run` helper refuses an adopted Android target before Flutter can
install; `build-apk` and `test` do not inspect or change the device. Raw
`flutter run` and plain `adb install -r` can select internal storage and expose
a fresh data location even while the adopted-volume data still exists. Use
`flutter attach` after the guarded launcher when debugging this emulator. If
Flutter is not on `PATH`, run the SDK executable printed as `Flutter=` by the
launcher's `-ResolveOnly` output with the same `attach` arguments.
This storage guard is a separate installer/tool follow-up; its checks are recorded
in the 2026-10-18 implementation plan, separate from the original feature CI.

## Production / Sandbox Run

Use this when testing the real Render API, Firebase Auth, and RevenueCat flow.
The checked-in example keeps backend secrets out of the mobile app and blocks
local mock auth:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-production.ps1 -Command run
```

The script reads only the ignored `production.local.json` file. Start from
`production.local.example.json`, keep the production flags such as
`API_BASE_URL=https://postdee-api.onrender.com`, `ENABLE_FIREBASE_AUTH=true`,
and `ALLOW_LOCAL_MOCK_AUTH=false`, then add the platform RevenueCat SDK key to
that same local file. Android Play builds require
`REVENUECAT_ANDROID_API_KEY`. Never add backend webhook tokens or server REST
API keys to this mobile config.

The production helper rejects empty RevenueCat keys, Test Store keys beginning
with `test_`, and example placeholders beginning with `replace_with_`. The
`build-apk` and `build-appbundle` commands specifically require a valid
`REVENUECAT_ANDROID_API_KEY`; a generic `REVENUECAT_API_KEY` does not count for
an Android release build. Use the Staging helper in the local testing section
below when testing with the RevenueCat Test Store.

Build a release Android APK with the same production flags:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-production.ps1 -Command build-apk
```

Build the signed Android App Bundle used for Google Play Internal testing:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-production.ps1 -Command build-appbundle
```

The generated bundle is written to
`build/app/outputs/bundle/release/app-release.aab`.

Both `build-apk` and `build-appbundle` pass `--obfuscate` and
`--split-debug-info=build\symbols\android`, so Dart class and function names are
not readable in the shipped app; `--no-obfuscate` is rejected. The symbol files
in `build/symbols/android` are needed to read crash traces from that exact build
(`flutter symbolize`), so store them with the release and never commit them.
`run` and `test` are unchanged, and Staging builds are not obfuscated.

Android release builds also require a local signing key. Copy
`android/key.properties.example` to `android/key.properties`, create or place the
matching keystore file under `android/`, and keep both files out of Git. Missing
`storeFile` means the production flags are valid, but the APK/AAB cannot be
packaged for release until Android signing is configured. See
`../../docs/ANDROID_SIGNING_KEYS.md` for the safety checklist.

## Store Subscription

The paywall also supports the separate post/caption consumable add-on: target
49 THB once for 100 post units and 50 real-clip caption generations, usable
with an effective Starter/Pro tier. Purchased credits never expire. Included
monthly quota is used first; purchased balances carry over and remain stored
while membership is Basic. Native Android and iPhone use the same consumable
flow; existing monthly subscriptions are unchanged. Home/Profile show monthly
quota and remaining purchased balances separately.
`STORE_POST_CAPTION_ADDON_PRODUCT_ID` defaults to `postdee_post100_caption50`
and must match the API/RevenueCat consumable product. The actual checkout
price comes from the store's non-subscription product query; existing monthly
subscription prices are unchanged.

The API must explicitly acknowledge `policyVersion: 2`, `creditsExpire: false`
and `expiresAt: null` before querying the SKU or opening checkout. An older
monthly-expiry API is incompatible; an unsupported confirmation keeps the
receipt pending instead of inviting another payment. New sales must be enabled
before checkout, but disabling them does not hide or revoke an existing balance.
Purchases are
confirmed by exact transaction on the backend, with an owner/API-scoped local
pending intent, baseline and receipt for restart recovery. An unknown result
offers confirmation retry without another purchase. This is separate from
subscription Restore and never uses an existing Pro/Starter entitlement as
proof of credit fulfillment. See
`../../docs/superpowers/plans/2026-10-21-nonexpiring-post-caption-credits.md` for checks and
the migration/API/store rollout gates; live store acceptance is not implied.

The Home Starter/Pro CTAs can run in two modes:

- Default local mode uses the legacy Flutter `in_app_purchase` scaffold and
  `POST /billing/store/verify`.
- RevenueCat mode uses `purchases_flutter`, checks
  `POST /billing/purchase-readiness` before checkout, and reads the backend's
  purchased subscription after the webhook updates it. Restore calls
  `POST /billing/revenuecat/resync` before confirming the purchased plan; trial
  access alone does not confirm a store purchase.

For local RevenueCat Test Store testing, use the ignored
`revenuecat.local.json` file that contains only
`ENABLE_REVENUECAT_BILLING=true` and either `REVENUECAT_API_KEY` or
`REVENUECAT_ANDROID_API_KEY` with the dashboard's public `test_` SDK key. Never
put the webhook token, subscriber REST key, Google service account, or another
backend secret in this file. The production helper never reads it:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command run
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command build-apk
```

Use `STORE_STARTER_MONTHLY_PRODUCT_ID=postdee_starter_monthly` and
`STORE_PRO_MONTHLY_PRODUCT_ID=postdee_pro_monthly` as the default product ids.
The helper passes the base Staging defines first and the validated Test Store
overlay second, so billing is enabled without moving the key into Git. Do not
submit an App Store or Google Play release with that file. Code and local
configuration do not confirm the live RevenueCat or store-console setup. Release
verification must cover the matching products, entitlements, offering, public
SDK keys and server credentials, Internal Testing purchase/restore on a physical
Android device, the matching App Store setup, and renewal/cancel/refund behavior.

## Publishing Status

The uploader loads the authenticated user's social connections and only allows
connected, supported destinations to be selected. After the user confirms, the
current client calls authenticated `GET /publishing/readiness` before
watermarking or uploading. A `503 SOCIAL_PUBLISHING_UNAVAILABLE` stops the flow
with title `ระบบรับงานโพสต์ยังไม่เปิดใช้งานในขณะนี้` and body
`วิดีโอยังไม่ได้อัปโหลด กรุณาลองใหม่ภายหลัง`; no new upload is started by that
client path.

The readiness response is only a server-configuration gate. Even
`acceptingPosts: true` does not verify PostPeer, R2/S3, the queue/worker, or the
selected user's connection. `POST /posts` is still the authoritative check and
can return the same `503` if configuration changes after preflight. Older app
versions do not run the preflight, and a race can leave media that was uploaded
before the `503`; the current client then says that no post was created and the
video may be stored temporarily. Normal temporary-media cleanup must cover that
object. Reschedule/publish-now surfaces a separate Thai unavailable message,
while cancel remains usable.

A successful `POST /posts` response means the post was accepted as `QUEUED` (or
scheduled); the mobile UI must describe that state as queued, not as proof that
every platform has already published it. Final platform success or failure
comes from publish processing. The repository's `render.yaml` uses one API
instance with `PUBLISH_QUEUE=memory`, so its scheduler runs inside the API;
there is no separate worker service in that Blueprint.
The app requests `multipart-v1` from `POST /uploads`. When the server runs in
`dual` or `multipart` mode, it uploads exact file ranges to just-in-time part
URLs, makes up to three attempts per part, retains each ETag, and
calls the completion endpoint before creating a post. It checks upload status
after an ambiguous completion response with bounded 1s/2s/4s backoff instead of
creating a second session. If the server still reports `COMPLETING`, the app
preserves that session and never sends a competing abort request.

The repository's `render.yaml` sets `UPLOAD_PROTOCOL_MODE=multipart`; live
environment settings still need deployment verification. Strict multipart mode
rejects clients that do not request `multipart-v1` with `426`. The runtime
configuration default remains `legacy` for other setups. If a server in
`legacy` or `dual` mode returns the legacy signed-`PUT` response, the app keeps
the existing 30-second expiry safety margin and requests one fresh URL only
after an explicit expiry response.

## AI Editing and Subtitle Studio (retired; history only)

AI video editing and Subtitle Studio are retired. The current app has no editing
navigation entry, and the API returns `410 AI_EDITING_RETIRED` for `/ai-edits/*`.
The `features/ai_editing` folder, the subtitle fonts and `assets/sfx` were
deleted on 2026-11-29. AI captions now use `CaptionAudioExtractor` and
`CaptionVisualProxyExtractor` (`features/uploader/caption_media/`), and the
cover editor uses `ReviewVideoTimeline` from
`features/uploader/cover_video_timeline.dart`. The descriptions below record
the deleted implementation; they are not current features or package benefits.

AI Editing renders a lightweight preview and opens result review before any
subtitle editor. The user opens Subtitle Studio explicitly from review. Local
text/time/style edits and re-renders reuse the prepared recipe and do not consume
another AI-editing minute.

Every optional AI capability starts off when setup opens. The user explicitly
enables subtitles, silence cleanup, repeated-speech cleanup, or colour
adjustment. Leaving all of them off runs only target-length shortening. Isolated
acceptance tests keep the original duration and enable exactly one capability;
combined tests are separate.

Validated cue-level word timing can drive active-word colour in preview and ASS
export. Edited, incomplete, malformed, or rejected word timing falls back to a
static one-line subtitle. Bundled Thai-safe Bai Jamjuree, Anuphan, and Prompt
fonts share the same safe-area sizing in preview and export. Prepared Thai cues
with multiple tokens are capped server-side at five semantic words and 20
graphemes. An indivisible longer brand/URL token remains whole in an isolated
cue, and mobile shrinks its font from measured preview/export width. Source clips are
limited to 10 minutes; the shortening slider runs from 5 seconds to at most 3
minutes (or from 1 second for a source under 5 seconds), and its right edge keeps
the original. Opening pre-roll
uses only a real subtitle-free gap, and a target that would end on a dangling
Thai connector keeps its opening/internal cuts and moves only the tail to the
first complete phrase. Semantic overrun is 10% of target, bounded to 1–3
seconds, and the renderer uses the same cap; if no phrase fits, the dangling cue
is omitted. This is independent of the disabled three-second hook feature. The
uploader tool area remains intentionally EP-only.
Entitlement preflight releases after 30 seconds. A render with no processed
time, terminal session, or exact `progress=end` signal stops after 30 seconds
for preview and 90 seconds for full export. Static SRT/ASS events are authored
on the original source timeline before kept ranges are compacted, so diagnostic
subtitle time can extend past a shortened result without appearing in it.

## Profile Draft

Display name and store name edits are currently saved only on the user's
device; they are not yet synchronized to Firebase or the PostDee backend. Email
verification badges come from Firebase's real `emailVerified` value and must
not be inferred merely because an email address is present.
