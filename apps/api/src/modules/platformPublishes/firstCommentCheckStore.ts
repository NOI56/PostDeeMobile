import type { Platform } from '../posts/postStore.js';
import type { RecordedPlatformPublish } from './platformPublishStore.js';

/**
 * Automatic first comment checks (2026-12-18). PostProxy posts a PostProxy
 * row's first comment itself (`first_comment` on create) and reports nothing
 * about it, so once the row is PUBLISHED PostDee looks for the comment
 * through PostProxy's comments list (modules/postProxy/
 * postProxyFirstCommentChecks.ts). Internal states, stored on the row
 * (`PlatformPublish.firstCommentState`):
 *
 * - CHECKING: looking for the comment; `checks` counts the list reads made.
 * - POSTED: found live. Final, except on TikTok while a pin is still owed
 *   (`checkAt` set; a pin request failed on the way and is tried again).
 * - PIN_REQUESTED: TikTok, a pin request was accepted; the next look reads
 *   whether the comment is pinned. Once the comment is found `checks` counts
 *   the pin requests made.
 * - PINNED, PIN_FAILED, NOT_POSTED, UNCONFIRMED, UNCHECKED: final.
 *   UNCHECKED: the comments list is not available for that profile or post
 *   (or the check had to stop), so nothing is shown.
 *
 * No comment text or author is ever stored: only the state, the matched
 * comment's PostProxy id and the check times.
 */
export const firstCommentStates = [
  'CHECKING', 'POSTED', 'PIN_REQUESTED', 'PINNED', 'PIN_FAILED', 'NOT_POSTED', 'UNCONFIRMED', 'UNCHECKED'
] as const;

export type FirstCommentState = (typeof firstCommentStates)[number];

export const isFirstCommentState = (value: unknown): value is FirstCommentState =>
  typeof value === 'string' && (firstCommentStates as readonly string[]).includes(value);

// What `platformResults[].firstComment.status` answers (GET /posts/:id and
// GET /posts). UNCHECKED and no check at all answer nothing.
export type PublicFirstCommentStatus = 'WAITING' | 'POSTED' | 'PINNED' | 'PIN_FAILED' | 'NOT_POSTED' | 'UNCONFIRMED';

export const readPublicFirstCommentStatus = (
  state: FirstCommentState | undefined
): PublicFirstCommentStatus | undefined => {
  switch (state) {
    case 'CHECKING': return 'WAITING';
    case 'POSTED':
    case 'PIN_REQUESTED': return 'POSTED';
    case 'PINNED':
    case 'PIN_FAILED':
    case 'NOT_POSTED':
    case 'UNCONFIRMED': return state;
    default: return undefined;
  }
};

// The public `firstComment` of one platform result: only a PUBLISHED row
// with a state that says something.
export const readPublicFirstComment = (
  result: Pick<RecordedPlatformPublish, 'status' | 'firstCommentState'>
): { firstComment: { status: PublicFirstCommentStatus } } | Record<string, never> => {
  if (result.status !== 'PUBLISHED') return {};
  const status = readPublicFirstCommentStatus(result.firstCommentState);
  return status ? { firstComment: { status } } : {};
};

// One row whose next first comment check is due.
export type FirstCommentCheckRow = {
  postId: string;
  userId: string;
  platform: Platform;
  status: RecordedPlatformPublish['status'];
  providerPostId?: string;
  providerAcceptedAt?: string;
  publishedAt?: string;
  // Rows delivered by someone other than PostProxy ('TIKTOK', 'REMINDER')
  // never start a check; a stored value stops one.
  deliveryProvider?: string;
  state: FirstCommentState;
  checkAt: string;
  checks: number;
  commentId?: string;
};

export type FirstCommentCheckStore = {
  // Rows whose next check is at or before `now`, earliest first, whatever
  // their state (a row that should no longer be checked is stopped by the
  // checker).
  listDue: (input: { now: string; limit: number }) => Promise<FirstCommentCheckRow[]>;
  // Takes one due row for one check: moves its check time from
  // `expectedCheckAt` to `leaseUntil`. False when another run took it (or it
  // changed). A crashed check is simply taken again after `leaseUntil`.
  claim: (input: {
    postId: string; platform: Platform; expectedCheckAt: string; leaseUntil: string;
  }) => Promise<boolean>;
  // The check's result, from a row still at `expectedCheckAt` (the lease):
  // the new state, the next check (none: stopped), the count, and the matched
  // comment's PostProxy id (kept when not given). False when the row changed.
  finish: (input: {
    postId: string; platform: Platform; expectedCheckAt: string;
    state: FirstCommentState; checkAt?: string; checks: number; commentId?: string; now: string;
  }) => Promise<boolean>;
};
