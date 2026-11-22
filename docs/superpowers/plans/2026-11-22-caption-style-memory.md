# Caption style memory improvements (2026-11-22)

Baseline: `origin/main` `bc936e9d`. Step 1 branch `claude/style-memory-visibility`.

## Where it stands

The "remember my writing edits" memory works end to end: Mobile keeps up to three
edited AI captions per account on the device, sends them as `writingStyle.examples`
with each AI caption request, and the API puts them in the prompt as untrusted
style data (see `ARCHITECTURE.md`, "Caption writing style follow-up"). A review on
2026-11-22 found that sellers cannot tell it is working (the owner read "0/3" as
broken) and that it learns from too few, and sometimes the wrong, captions.

## Owner decision (2026-11-22)

Do all eleven improvements below, one step at a time, and report after each step
before starting the next.

## Step 1: visible and trustworthy (Mobile only) — this branch

1. A notice with Undo when an edit is remembered ("จำสไตล์จากข้อความที่คุณแก้แล้ว (2/3)").
   Undo restores the earlier memory only while the memory is still the one the
   notice reported.
2. The style sheet lists the remembered examples, deletes one at a time, explains
   how examples are added when there are none, and says when remembering is off
   that kept examples are not sent. Deleting saves examples only; staged tone,
   length, emoji and remember choices still wait for Save or Cancel. Clear all now
   follows the same rule (it used to commit staged choices too).
3. The switch text says the examples are sent to an external AI provider with each
   caption request, next to "saved on this device".

## Step 2: learn from the right captions (Mobile only) — branch `claude/style-memory-learning`

Step 1 shipped in PR #257 (main `6419474e`).

4. "เพิ่มตัวอย่างของฉัน" in the style sheet takes a pasted caption, cleans it like a
   learned one and saves it first in the list, even while remembering is off (it
   is the seller's explicit choice; switched off, examples are kept but not sent).
   Hidden at 3 examples with a note to delete one first. Saving it keeps staged
   choices waiting for Save or Cancel, like deleting.
5. An edit is learned only when at least `minCaptionStyleEditLetters` (4) letters
   change, ignoring numbers, prices, hashtags, links, contacts, spacing and
   punctuation (`captionStyleEditSize`, a letter-level edit distance).
6. `cleanCaptionStyleExample` removes links, emails, LINE ids and @handles, bare
   web domains, phone numbers (nine or more digits) and hashtags. It runs on
   learned, pasted, loaded and sent examples, so examples already stored on a
   phone are cleaned on the next load and request.
7. Learning runs whenever the seller leaves the caption step forward (Next or the
   progress bar, in the single-clip form and the clip-set composer) and in
   per-channel mode, where only the most edited channel is learned so one post
   teaches one example. Editing the same clip again replaces that clip's example
   instead of adding another. Per-channel learning keeps its own AI baseline, so
   editing one channel no longer discards it.

## Step 3: with the account (API + Prisma + Mobile) — branch `claude/style-memory-sync`

Step 2 shipped in PR #262. The owner answered item 10 on 2026-11-22: separate
styles per account set and per caption language ("แยกทั้งสองอย่าง").

8. `CaptionStyleMemory` (one row per account, cascades from `User`, migration
   `20261122160000_caption_style_memory`) keeps the account copy; routes are in
   `API.md` ("Caption Style Memory"). Mobile's default store is now
   `AccountCaptionWritingStyleStore`: it reads the account copy, uploads this
   phone's version 1 copy once (`POST /caption-style-memory/import`, ignored when
   the account already has one), keeps the last account copy on the phone for
   offline loads, and fails a save while offline so nothing stays phone-only. An
   API without the routes (404) keeps the phone copy as before, so a new app on
   an older API still works. The switch text says where the copy is kept, and
   the in-app privacy policy (four languages) names the account copy.
9. Each example row has a pin. A new edit pushes out the oldest unpinned
   example; with three pinned nothing new is learned and the sheet says so.
   Pins are stored with the slot and never sent with a caption request.
10. A slot is (account set, caption language): set 1 while account sets are
    off, `auto` while the clip's language is used. The tone, length, emoji and
    examples belong to the slot; the remember switch belongs to the account.
    Because AI writes before the channels step, the AI caption settings show the
    same "post to which account" choice when the member has more than one set.
    The style sheet names its slot ("ใช้กับ บัญชี 2 · ไทย").
11. `caption_ai_edit` (Firebase app analytics, existing consent and switch):
    edit-size bucket, example count, remember switch, caption mode and whether
    it was learned. Never caption or example text.

Review findings on steps 1–2 fixed here: Undo after a second edit of the same
caption removes that caption's example; Undo waits for a save in progress
instead of doing nothing; a cleared form starts a new post even from the same
file; an edit after the first 1,000 letters still counts; an empty memory with
remembering off says how to add an example.

Review of PR #264 by the QA session (2026-11-22), fixed before merge:
- The API rejects an example over 2,000 characters before any cleaning
  pattern runs (a 1 MB body could block the server); Mobile cleans at most
  4,000 characters at once and the paste box takes 2,000.
- A phone saves nothing until a real load worked: a failed or offline load
  gives a provisional copy that writes captions only, the style sheet does
  not open on it (it retries the load), and learning skips it.
- What only this phone holds (its version 1 copy, or slots saved while the API
  had no account copy) is merged into the account copy on the first load that
  works, adding examples where there is room and keeping the account's
  choices and pins; a remembering switch this phone turned off stays off.
- Learning and Undo failures show a message on the step the seller is on;
  the 30-slot limit has its own message.

Known limit, accepted for now: `PUT .../slots/...` replaces the whole slot
with no version check, so two phones saving the same slot at the same time
keep the later one.

Deploy order: API to Staging first (the migration runs on start), then Mobile.
