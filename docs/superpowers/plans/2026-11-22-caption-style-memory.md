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

## Step 3: longer term (API + Prisma + Mobile)

8. Keep the memory with the account on the server so a new phone or a reinstall
   keeps it. Needs a migration, the `postdee-api-schema-change` workflow, account
   deletion cleanup, a one-time upload of the device copy, and new switch text.
9. Pin a favourite example so a new edit cannot push it out.
10. Separate styles. Open owner question: per caption language, per account set
    ("บัญชี 1/2/3"), or both.
11. Measure whether the memory helps: an anonymous app event for how much a seller
    edits an AI caption with and without examples, never the caption text.
    `firebase_analytics` is already a dependency; social post analytics stay retired.

## Not changed by steps 1 and 2

API, Prisma, the request shape, the stored profile format (version 1), account
deletion cleanup and caption credits.
