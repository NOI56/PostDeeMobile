# Social account transfer (2026-11-12)

## Why

- **The incident:** on 2026-11-12 a TikTok connect on the Staging Pixel_8 was
  refused four times with `409`.
- **What the trace log showed:** the new `Social connection trace` log (PR #89)
  proved `outcome: "already_linked"`. The TikTok account "Welcome" was saved
  under another PostDee member (the owner's other test account).
- **The rule behind it:** one social account may belong to only one member, so
  the person who had just authorized TikTok had no way forward inside the app.

## Owner decisions

1. **Move after confirmation:** a member who completes OAuth for an account
   another member holds may move it to their own account, but only after
   confirming in the app.
2. **Previous holder's posts:** the previous holder's scheduled, not-yet-sent
   posts for that platform are cancelled, and the holder is notified.
3. **All four platforms:** applies to TikTok, YouTube Shorts, Instagram Reels
   and Facebook Page Reels.
4. **Backup:** an admin "release channel" action is the backup path
   (`artifacts/codex-prompts/05-admin-release-channel.md`, not built yet).

## What was built (branch `claude/social-account-transfer`, base main `d9fbff90`)

### API

- **Refresh offer:** `POST /social-connections/refresh` adds
  `transferAvailable: true` and `platform` to the unchanged
  `409 SOCIAL_ACCOUNT_ALREADY_LINKED` only when the conflict is another active
  member holding the same `(platform, externalAccountId)`.
- **Transfer route:** new `POST /social-connections/transfer` with `{ nonce }`.
  It re-checks the attempt and the PostPeer integrations, then calls the store.
- **Store methods:**
  - `findExternalAccountHolder` (internal only)
  - `transferConnection`: one Serializable transaction that locks both owners in
    sorted order, consumes the nonce, replaces the holder's connection and
    pending attempt, and records `SocialConnectionTransfer`
  - `listMovedAway`
  - memory and Prisma versions of each
- **Post stores:** `removePlatform` in the memory and Prisma post stores, a
  compare-and-set on `updatedAt`. It refunds an add-on unit first.
- **Post canceller:** `createPendingPlatformPostCanceller`. It removes a
  single-platform queued post and its queue job, or trims one platform from a
  multi-platform queued post.
- **Notifier:** `createSocialConnectionMovedNotifier`, a localized push with
  `type: social_connection_moved` that never names the new owner.
- **Notice:** `movedAway` on not-connected platform statuses for 30 days.
- **Trace:** `Social connection trace` gets `action: "transfer"` and the
  outcomes `transfer_available`, `transferred`, `transfer_changed` and
  `transfer_unavailable`, plus counts.
- **Migration:** `20261112100000_social_connection_transfer`. It has `fromUser`
  with Cascade, `toUser` with SetNull, and explicit cleanup in
  `deleteAllForUser`.

### Mobile

- **Client:** `ApiException.transferAvailable`,
  `PostDeeApiClient.transferSocialConnection` and the
  `SocialConnectionResult.movedAwayAt` / `movedAwayDisplayName` fields.
- **Connections screen (Thai and English):**
  - the "Move {platform} to this account?" dialog keeps the nonce
  - "Move here" calls transfer; "Cancel" drops the attempt
  - new messages for `TRANSFER_CHANGED` / `TRANSFER_UNAVAILABLE`
  - a muted "moved to another PostDee account on {date}" line
- **Notifications list:** translates the moved push between Thai and English.

## Order after commit

The steps after the transaction never fail the caller's response:

1. Delete the previous holder's PostPeer integration.
2. Cancel the holder's queued posts for that platform.
3. Push to the holder.

If a step fails, publish-time target revalidation still stops the holder's old
posts, and the holder's next connect cleans up a leftover integration.

## Compatibility and deploy order

- **Old Mobile builds:** unchanged. They get the same 409 code and message and
  ignore the new fields.
- **Deploy order:** deploy the API first. Staging runs `prisma migrate deploy`
  in `startCommand`. Then build Mobile.
- **Production:** untouched. Main commits keep `[skip render]`.

## Verification (local)

- **API:**
  - full `vitest run`: see the delivery summary for the counts
  - `typecheck`, `build` and `prisma validate`
  - the opt-in database suites on disposable loopback fixtures:
    `socialConnectionLinking.database.test.ts` (55482, including five transfer
    cases) and `postClaim.database.test.ts` (55441, `removePlatform`)
- **Mobile:** `flutter analyze` and `flutter test`, including the new
  `test/connections_transfer_test.dart`.

## Not verified yet

- **Real-account Staging check:** after the move, the new owner can publish
  (provider token still valid after the old integration is deleted), and the
  previous holder receives the push. Suggested run:
  - the second test account on Pixel_8 connects the TikTok account that the
    main test account holds, and confirms "Move here"
  - check the main test account's notice and push
  - publish one controlled test post with `postdee-publish-e2e`
- **Phishing risk:** a member who approves an attacker's forwarded connect link
  can now lose an already-linked account. The holder's push and notice are the
  mitigation.
