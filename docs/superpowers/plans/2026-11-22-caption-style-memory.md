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

## Step 2: learn from the right captions (Mobile, maybe API)

4. Let the seller add an example by pasting an old caption. The API already accepts
   three examples.
5. Skip edits that change too little (a price or a typo), so the AI does not learn
   its own writing. Needs a threshold.
6. Remove hashtags, links, phone numbers, emails and LINE ids before saving an
   example.
7. Learn in every caption mode: per-channel captions, the split-clip composer and
   leaving the caption step from the progress bar. Today only the shared caption
   plus the Next button learns (tests "progress jump never becomes a learned edit"
   and the `usePlatformCaptions` early return encode the old rule).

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

## Not changed by step 1

API, Prisma, the request shape, the stored profile format (version 1), learning
rules, account deletion cleanup and caption credits.
