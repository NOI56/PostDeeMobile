import { createHash, randomUUID } from 'node:crypto';
import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { MonthlyAddonStore } from '../billing/monthlyAddonStore.js';

import {
  countAllowancePostUnits,
  countCarriedUnitReturns,
  readWindowedPostUnitLimit,
  type MonthlyPostUnitReturn,
  type PostQuotaWindow
} from './postUsage.js';
import type { PlatformDailyLimitPost } from './platformDailyPostLimits.js';
import type { PostPageCursor } from './postPageCursor.js';
import {
  arePlatformSettingsEqual,
  type PlatformSettings
} from './platformSettings.js';
import {
  arePlatformTargetsEqual,
  normalizePersistedPlatformTargets,
  type PlatformTargets
} from './platformTargets.js';
import type { AutomaticPlatform, ReminderPlatform } from '../reminders/reminderChannels.js';

// THREADS is offered only through PostProxy (SOCIAL_PUBLISHER=postproxy); see
// threadsPlatform.ts. INSTAGRAM_PERSONAL, FACEBOOK_PROFILE and FACEBOOK_GROUP
// (2026-12-18) are reminder platforms: nothing posts to them, the member
// posts by hand after a push (reminders/reminderChannels.ts).
export type Platform = AutomaticPlatform | ReminderPlatform;

const validPlatforms: Platform[] = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS',
  'THREADS',
  'INSTAGRAM_PERSONAL',
  'FACEBOOK_PROFILE',
  'FACEBOOK_GROUP'
];

// Extra upload keys for single platforms (see POST /posts
// platformVideoS3Keys). A platform without an entry gets the post's videoS3Key.
export type PlatformVideoS3Keys = Partial<Record<Platform, string>>;

export type PostStatus =
  | 'QUEUED'
  | 'PUBLISHING'
  | 'PUBLISHED'
  | 'PARTIAL_PUBLISHED'
  | 'FAILED';

export type QueuedPost = {
  id: string;
  userId: string;
  caption: string;
  videoS3Key: string;
  // Platform-specific copies of the video, for example a 9:16 padded copy
  // for Facebook. Part of the publishing intent; deleted by post media
  // retention together with videoS3Key. Absent when every platform gets
  // videoS3Key.
  platformVideoS3Keys?: PlatformVideoS3Keys;
  mediaContentFingerprint?: string;
  coverImageS3Key?: string;
  coverFrameTimeMs?: number;
  // Small display-only still for the app. Never sent to a platform, not part
  // of the publishing intent, and never deleted by post media retention.
  thumbnailS3Key?: string;
  platforms: Platform[];
  platformSettings?: PlatformSettings;
  // Internal immutable provider target snapshot. Public response mappers must redact it.
  platformTargets?: PlatformTargets;
  // The account set (1..10) the post goes to, fixed when it is accepted.
  // Absent for posts without connected accounts and for posts stored before
  // the set was kept (the routes then work it out from current connections).
  accountSet?: number;
  // Shared by the posts of one send that went as one post per channel, so
  // lists can show them as one row. Display only, fixed when accepted.
  sendGroupId?: string;
  scheduledAt?: string;
  status: PostStatus;
  publishedAt?: string;
  createdAt: string;
  // Optional for older clients/test adapters; persisted stores return a revision.
  updatedAt?: string;
  // Internal allocation, fixed when accepted; never reallocated after a plan change.
  addonPostUnits?: number;
  // When the video and cover files were deleted from storage after the post
  // finished (post media retention). Absent while the files are kept.
  mediaDeletedAt?: string;
  // POSTPROXY: handed to PostProxy (SOCIAL_PUBLISHER=postproxy), which holds
  // the schedule. REMINDER: a reminder post (modules/reminders): at its time
  // PostDee pushes a reminder and the member posts it by hand. Absent: legacy
  // post sent by the in-process scheduler.
  publishProvider?: PostPublishProvider;
  // Internal: platforms whose post unit was returned because the post never
  // reached them (refundProviderPlatform). Public responses show it as
  // `refunded: true` on the platform result. Absent when none.
  refundedPlatforms?: Platform[];
};

export type PostPublishProvider = 'POSTPROXY' | 'REMINDER';

// A finished post whose files may be deleted, with the files it uses.
export type ExpiredPostMedia = { postId: string; userId: string; storageKeys: string[] };

// A marked post whose file deletion is still owed, and when it was marked.
export type UnpurgedPostMedia = ExpiredPostMedia & { deletedAt: string };

// Resumes listUnpurgedMedia after the last post tried.
export type UnpurgedPostMediaCursor = { deletedAt: string; postId: string };

// One file of a deleted post whose storage deletion is owed. The post row is
// gone, so retention can no longer find the file through it.
export type ReleasedPostMedia = { id: string; userId: string; storageKey: string };

// A released file whose deletion has started (claimedAt) but is not yet
// confirmed.
export type UnpurgedReleasedPostMedia = ReleasedPostMedia & { claimedAt: string };

export type ReleasedPostMediaClaim = 'CLAIMED' | 'KEPT' | 'SKIPPED';

// Resumes listUnpurgedReleasedMedia after the last file tried.
export type UnpurgedReleasedPostMediaCursor = { claimedAt: string; id: string };

const finishedPostStatuses: ReadonlySet<PostStatus> = new Set(['PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED']);

// Reads a stored or requested platform video map: entries for known
// platforms with non-empty string keys, in a fixed platform order. Undefined
// when nothing is left, so an empty object behaves like no map.
export const normalizePlatformVideoS3Keys = (value: unknown): PlatformVideoS3Keys | undefined => {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) return undefined;
  const entries = validPlatforms.flatMap((platform) => {
    const key: unknown = (value as Record<string, unknown>)[platform];
    return typeof key === 'string' && key.trim() ? [[platform, key.trim()] as const] : [];
  });
  return entries.length > 0 ? Object.fromEntries(entries) as PlatformVideoS3Keys : undefined;
};

// The video file one platform is sent.
export const readPlatformVideoS3Key = (
  post: { videoS3Key?: string; platformVideoS3Keys?: PlatformVideoS3Keys | null },
  platform: Platform
) => post.platformVideoS3Keys?.[platform] ?? post.videoS3Key;

// Distinct platform-specific video keys of a post, in platform order.
export const platformVideoStorageKeys = (keys: PlatformVideoS3Keys | null | undefined) =>
  [...new Set(validPlatforms.flatMap((platform) => keys?.[platform] ? [keys[platform]!] : []))];

// The files post media retention deletes. The thumbnail is left out on
// purpose: it is kept until the account is deleted.
export const postStorageKeys = (post: {
  videoS3Key: string;
  platformVideoS3Keys?: PlatformVideoS3Keys | null;
  coverImageS3Key?: string | null;
}) => [...new Set([
  post.videoS3Key,
  ...platformVideoStorageKeys(post.platformVideoS3Keys),
  ...(post.coverImageS3Key ? [post.coverImageS3Key] : [])
])];

// Every file a post names, its thumbnail included. Deleting a waiting post
// releases all of them (see releasedPostMediaGraceHours).
export const postFileStorageKeys = (post: {
  videoS3Key: string;
  platformVideoS3Keys?: PlatformVideoS3Keys | null;
  coverImageS3Key?: string | null;
  thumbnailS3Key?: string | null;
}) => [...new Set([
  ...postStorageKeys(post),
  ...(post.thumbnailS3Key ? [post.thumbnailS3Key] : [])
])];

// A file a deleted post named was released this long before the retention
// sweep may delete it. A member who deletes a scheduled post and posts the
// same saved upload again within this time keeps the file.
export const releasedPostMediaGraceHours = 24;

// Same platforms with their own file. With compareKeys the files must be the
// same uploads too; without it (matching content fingerprints, where a retry
// may re-upload the same clip under new keys) only the platforms count.
const arePlatformVideoS3KeysEqual = (
  left: PlatformVideoS3Keys | undefined,
  right: PlatformVideoS3Keys | undefined,
  compareKeys: boolean
) => validPlatforms.every((platform) =>
  Boolean(left?.[platform]) === Boolean(right?.[platform]) &&
  (!compareKeys || left?.[platform] === right?.[platform]));

// Fields the publish scheduler needs from a due post. It never reads the
// media fingerprint or the add-on allocation. The platform video map is read
// from the claimed post, never from the due-post poll.
export type DuePost = Omit<QueuedPost,
  'mediaContentFingerprint' | 'addonPostUnits' | 'platformVideoS3Keys' | 'refundedPlatforms'>;

// One scheduler poll reads at most this many due posts. The rest wait for the
// next poll, so a large backlog never loads every owner's rows at once.
export const maxDuePostsPerPoll = 50;

// The last due post a caller tried. Each store resumes its own stable order
// after it; the database store needs the schedule time as well as the id.
export type DuePostCursor = { id: string; scheduledAt?: string };

export type CreatePostInput = {
  userId: string;
  caption: string;
  videoS3Key: string;
  platformVideoS3Keys?: PlatformVideoS3Keys;
  mediaContentFingerprint?: string;
  coverImageS3Key?: string;
  coverFrameTimeMs?: number;
  thumbnailS3Key?: string;
  platforms: Platform[];
  platformSettings?: PlatformSettings;
  platformTargets?: PlatformTargets;
  // Not part of the publishing intent (a replay keeps the accepted post's set).
  accountSet?: number;
  // Not part of the publishing intent (a replay keeps the accepted post's
  // group): only groups the posts of one send for display.
  sendGroupId?: string;
  scheduledAt?: string;
  // Not part of the publishing intent: set by the server's publishing mode.
  publishProvider?: PostPublishProvider;
  // Not part of the publishing intent (TIKTOK_PUBLISHER=direct, POSTPROXY
  // posts only): the TikTok platform row is delivered by PostDee's own TikTok
  // app and waits for the post's time. The memory store keeps no rows; the
  // route's ensurePending adds them.
  tikTokDirectDelivery?: boolean;
  // Not part of the publishing intent (reminder posts on Pro or Business,
  // owner decision 2026-12-16): the post counts no monthly post unit and
  // takes no add-on unit (Post.unitFree). Every other post counts as before.
  unitFree?: boolean;
};

export type CreatePostWithinMonthlyLimitInput = CreatePostInput & {
  clientRequestId?: string;
  // Null: unlimited (no plan since 2026-12-09; Business was until then). The
  // post is still counted, and never takes an add-on unit.
  monthlyPostUnitLimit: number | null;
  includeMonthlyAddons?: boolean;
  // Basic's welcome grant: the limit counts only posts created inside this
  // window (not the calendar month), and is 0 once `now` is outside it.
  quotaWindow?: PostQuotaWindow;
  now: string;
};

export type CreatePostWithinMonthlyLimitResult =
  | { ok: true; post: QueuedPost; created: boolean }
  // No reason: the monthly allowance and credits are used up.
  // UPLOAD_MEDIA_EXPIRED: a file of the new post was given up by media
  // retention (checked under the owner lock, like the retention mark).
  | { ok: false; reason?: 'UPLOAD_MEDIA_EXPIRED' };

export type FindIdempotentPostInput = {
  userId: string;
  clientRequestId: string;
};

export const buildIdempotentPostId = ({
  userId,
  clientRequestId
}: FindIdempotentPostInput) =>
  `post_idem_${createHash('sha256')
    .update(userId)
    .update('\0')
    .update(clientRequestId)
    .digest('hex')}`;

export class PostIdempotencyKeyReusedError extends Error {
  constructor() {
    super('clientRequestId was already used for a different publishing intent');
    this.name = 'PostIdempotencyKeyReusedError';
  }
}

// The thumbnail is display-only, so a retry with another (or no) thumbnail
// is still the same publishing intent and replays the accepted post.
export const isMatchingIdempotentIntent = (
  post: QueuedPost,
  input: CreatePostInput
) =>
  post.userId === input.userId &&
  post.caption === input.caption &&
  post.scheduledAt === input.scheduledAt &&
  post.coverFrameTimeMs === input.coverFrameTimeMs &&
  Boolean(post.coverImageS3Key) === Boolean(input.coverImageS3Key) &&
  (post.mediaContentFingerprint && input.mediaContentFingerprint
    ? post.mediaContentFingerprint === input.mediaContentFingerprint &&
      arePlatformVideoS3KeysEqual(post.platformVideoS3Keys, input.platformVideoS3Keys, false)
    : post.videoS3Key === input.videoS3Key && post.coverImageS3Key === input.coverImageS3Key &&
      arePlatformVideoS3KeysEqual(post.platformVideoS3Keys, input.platformVideoS3Keys, true)) &&
  post.platforms.length === input.platforms.length &&
  post.platforms.every((platform) => input.platforms.includes(platform)) &&
  arePlatformSettingsEqual(post.platformSettings, input.platformSettings, input.platforms) &&
  (input.platformTargets === undefined ||
    arePlatformTargetsEqual(post.platformTargets, input.platformTargets, input.platforms));

export type UpdatePostStatusInput = {
  postId: string;
  status: PostStatus;
  publishedAt?: string;
};

export type FinalizeInterruptedPublishInput = UpdatePostStatusInput & {
  status: 'PUBLISHED' | 'PARTIAL_PUBLISHED' | 'FAILED';
};

export type ReschedulePostInput = {
  postId: string;
  userId: string;
  expectedScheduledAt?: string | null;
  scheduledAt: string;
};

export type UpdatePostCaptionInput = {
  postId: string;
  userId: string;
  expectedScheduledAt: string;
  expectedUpdatedAt: string;
  caption: string;
  platformSettings?: PlatformSettings;
  // Re-read after the owner lock so waiting cannot extend the editing window.
  now: () => string;
};

// Caption edits close this long before the post's time (posts sent by the
// in-process scheduler; PostProxy posts close earlier, see postProxyPostSync).
export const postCaptionEditWindowMs = 60_000;

export const isPostCaptionEditWindowOpen = (scheduledAt: string | undefined, now: string) =>
  scheduledAt !== undefined && Date.parse(scheduledAt) - Date.parse(now) > postCaptionEditWindowMs;

export const nextPostUpdatedAt = (previous?: string) =>
  new Date(Math.max(Date.now(), previous ? Date.parse(previous) + 1 : 0)).toISOString();

export type PublishPostNowInput = {
  postId: string;
  userId: string;
  expectedScheduledAt?: string;
};

export type RemovePostInput = {
  postId: string;
  userId: string;
};

export type RemovePostPlatformInput = RemovePostInput & {
  platform: Platform;
};

// Returns the platform settings or targets without one platform's entry.
export const omitPlatformEntry = <T extends Partial<Record<Platform, unknown>>>(
  value: T | undefined,
  platform: Platform
): T | undefined => {
  if (!value) return undefined;
  const { [platform]: _removed, ...rest } = value;
  return rest as T;
};

// Removing a platform refunds one unit. Add-on units are allocated after the
// monthly allowance, so they are returned first. A platform whose unit was
// already returned (refundedPlatforms) returns nothing again: it only leaves
// the refunded list.
export const addonUnitsAfterPlatformRemoval = (addonPostUnits: number | undefined, alreadyRefunded = false) =>
  alreadyRefunded ? addonPostUnits ?? 0 : Math.max((addonPostUnits ?? 0) - 1, 0);

// The refunded list after a platform leaves the post.
export const refundedPlatformsAfterRemoval = (refundedPlatforms: Platform[] | undefined, platform: Platform) =>
  (refundedPlatforms ?? []).filter((candidate) => candidate !== platform);

export type ClaimPostForPublishInput = {
  postId: string;
  expectedRunAt: string;
};

// A post the in-process publisher claimed before `claimedBefore` that is
// still PUBLISHING, and when it was claimed (its updatedAt: nothing changes a
// PUBLISHING post's row until its final status is written).
export type InterruptedPublish = Pick<QueuedPost, 'id' | 'userId' | 'platforms'> & { claimedAt: string };

// Resumes listInterruptedPublishes after the last post read.
export type InterruptedPublishCursor = { claimedAt: string; id: string };

export type PostStore = {
  // Internal startup recovery reads ids and platforms, never private content.
  // Reminder posts are left out: they wait for the member for days, and the
  // reminder runner settles them.
  listPublishing: () => Promise<Array<Pick<QueuedPost, 'id' | 'platforms'>>>;
  // The in-process result recovery (workers/inProcessPublishResults.ts):
  // PUBLISHING posts without a publishProvider claimed before
  // `claimedBefore`, oldest claim first (id breaks ties), at most `limit`,
  // after `after` when given. Never private content.
  listInterruptedPublishes?: (input: {
    claimedBefore: string; limit: number; after?: InterruptedPublishCursor;
  }) => Promise<InterruptedPublish[]>;
  finalizeInterruptedPublish: (input: FinalizeInterruptedPublishInput) => Promise<boolean>;
  // With limit, returns at most that many of the newest posts (createdAt desc).
  list: (filter?: { userId?: string; scheduledOnly?: boolean; limit?: number }) => Promise<QueuedPost[]>;
  // Keyset page of one owner's posts, newest created first (createdAt desc,
  // id desc). `next` is present only when another page exists.
  listPage: (input: {
    userId: string;
    scheduledOnly?: boolean;
    limit: number;
    after?: PostPageCursor;
    // Calendar window: keep posts created, scheduled or published at/after it.
    activeSince?: string;
  }) => Promise<{ posts: QueuedPost[]; next?: PostPageCursor }>;
  // Home's next-post card: one owner's QUEUED posts scheduled at/after
  // `scheduledFrom`, earliest first, at most `limit`. Without it the route
  // filters the owner's full scheduled list the same way.
  listUpcoming?: (input: { userId: string; scheduledFrom: string; limit: number }) => Promise<QueuedPost[]>;
  // Home's "waiting for you to post" card: one owner's reminder posts that
  // were pushed and not settled yet, newest created first, at most `limit`.
  listWaitingReminders?: (input: { userId: string; limit: number }) => Promise<QueuedPost[]>;
  // Direct owner-scoped reads must not scan or return another owner's history.
  findOwned: (input: { postId: string; userId: string }) => Promise<QueuedPost | undefined>;
  // Global aggregate only: used by the opt-in real-publisher activation guard.
  // It deliberately returns no post, owner, caption, or media details.
  countPublishBacklog: () => Promise<number>;
  // Allowance units used in the current UTC month, or inside `quotaWindow`
  // when given (Basic's welcome grant).
  countMonthlyPostUnits: (input: { userId: string; now: string; quotaWindow?: PostQuotaWindow }) => Promise<number>;
  countAddonPostUnits: (input: { userId: string }) => Promise<number>;
  create: (input: CreatePostInput) => Promise<QueuedPost>;
  findIdempotent: (input: FindIdempotentPostInput) => Promise<QueuedPost | undefined>;
  // Checks current-month platform units and inserts as one store operation so
  // concurrent requests cannot overspend the user's quota.
  createWithinMonthlyLimit: (
    input: CreatePostWithinMonthlyLimitInput
  ) => Promise<CreatePostWithinMonthlyLimitResult>;
  // Posts whose time has come: QUEUED with no schedule (post now) or scheduledAt
  // at/before `now`. Used by the publish scheduler; returns at most `limit`
  // (default maxDuePostsPerPoll) posts per call.
  // Results come in a stable order; `after` (the last post tried) resumes
  // after that post, so a caller can visit every due post in turn across calls.
  listDue: (input: { now: string; limit?: number; after?: DuePostCursor }) => Promise<DuePost[]>;
  // Post media retention. A post is expired when it finished (published,
  // partly published or failed) before `finishedBefore` and its files are
  // still kept, and no other post of the same owner that is still waiting,
  // sending, or finished at/after `finishedBefore` uses one of its files.
  // Owners being deleted are skipped: account deletion removes their files.
  listExpiredMedia?: (input: { finishedBefore: string; limit: number }) => Promise<ExpiredPostMedia[]>;
  // Marks the post's media deleted at `deletedAt` only if it is still expired
  // (checked again under the owner lock); false otherwise. Mark before
  // deleting the files, so a new post can no longer pick them up. The mark is
  // never undone: once deletion may have started, the files count as gone.
  claimExpiredMedia?: (input: { postId: string; userId: string; finishedBefore: string; deletedAt: string }) => Promise<boolean>;
  // Marked posts whose files are not yet confirmed deleted, marked before
  // `claimedBefore`, oldest mark first; `after` resumes after the last one.
  listUnpurgedMedia?: (input: {
    claimedBefore: string; limit: number; after?: UnpurgedPostMediaCursor;
  }) => Promise<UnpurgedPostMedia[]>;
  // Records that every file of a marked post was deleted. Leaves the post's
  // finish time (updatedAt) unchanged.
  markMediaPurged?: (input: { postId: string }) => Promise<void>;
  // Files of deleted posts (see remove). A file is listed when it was
  // released before `releasedBefore` and its deletion has not started; owners
  // being deleted are skipped (account deletion removes their files). Oldest
  // release first.
  listReleasedMedia?: (input: { releasedBefore: string; limit: number }) => Promise<ReleasedPostMedia[]>;
  // Under the owner lock, settles a released file still listed as above.
  // CLAIMED: no post of the owner names the file any more, so its deletion
  // starts (the file then counts as gone, like a retention mark, and is never
  // released again). KEPT: a post names it again, so that post's lifecycle
  // owns the file and the release is dropped. SKIPPED: nothing changed.
  claimReleasedMedia?: (input: {
    id: string; userId: string; releasedBefore: string; claimedAt: string;
  }) => Promise<ReleasedPostMediaClaim>;
  // Released files whose deletion started before `claimedBefore` and is not
  // yet confirmed, oldest claim first; `after` resumes after the last one.
  listUnpurgedReleasedMedia?: (input: {
    claimedBefore: string; limit: number; after?: UnpurgedReleasedPostMediaCursor;
  }) => Promise<UnpurgedReleasedPostMedia[]>;
  // Records that a claimed released file was deleted from storage.
  markReleasedMediaPurged?: (input: { id: string }) => Promise<void>;
  // True when one of the owner's posts using any of these files had its
  // media deleted, or the deletion of one of these released files started.
  hasDeletedMedia?: (input: { userId: string; storageKeys: string[] }) => Promise<boolean>;
  // Atomically moves a still-queued post into PUBLISHING before calling an
  // external publisher. Returns false for missing, already-running, or
  // finished posts, and always for reminder posts (nobody posts them).
  claimForPublish: (input: ClaimPostForPublishInput) => Promise<boolean>;
  // Same claim as claimForPublish in one atomic step, reporting whether the
  // claimed row was still scheduled at expectedRunAt or had been switched to
  // Publish now. Undefined when nothing was claimed.
  claimForPublishWithSchedule: (
    input: ClaimPostForPublishInput
  ) => Promise<'scheduled' | 'immediate' | undefined>;
  updateStatus: (input: UpdatePostStatusInput) => Promise<void>;
  // Move a still-queued post (owned by userId) to a new time. Returns the
  // updated post, or undefined if it is missing, not owned, or already publishing.
  reschedule: (input: ReschedulePostInput) => Promise<QueuedPost | undefined>;
  updateCaption: (input: UpdatePostCaptionInput) => Promise<QueuedPost | undefined>;
  publishNow: (input: PublishPostNowInput) => Promise<QueuedPost | undefined>;
  // Cancel a still-queued post (owned by userId). Returns true if removed.
  // Every file the post named is released in the same step, so the post
  // media retention sweep deletes it later once no other post names it.
  // Never calls storage.
  remove: (input: RemovePostInput) => Promise<boolean>;
  // Drops one platform from a still-queued post that has at least one other
  // platform, keeping its schedule. Returns the updated post, or undefined
  // when the post is missing, not owned, no longer queued, or single-platform.
  removePlatform?: (input: RemovePostPlatformInput) => Promise<QueuedPost | undefined>;
  // Hard-deletes every post owned by userId. Used by account deletion. Optional
  // because the Prisma store relies on the User cascade instead.
  deleteAllForUser?: (userId: string) => Promise<void>;
  // PostProxy and reminder posts: one compare-and-set from QUEUED or
  // PUBLISHING to the final status once every platform has its result. False
  // when the post is missing, not a PostProxy or reminder post, or already
  // final (another result won).
  finalizeProviderPublish?: (input: FinalizeInterruptedPublishInput) => Promise<boolean>;
  // Reminder posts (memory store only; the Prisma reminder store claims the
  // post and its rows in one statement): QUEUED -> PUBLISHING while still at
  // `expectedScheduledAt` and due at `now`; the post's platforms when it did.
  claimReminderPost?: (input: {
    postId: string; userId: string; expectedScheduledAt?: string; now: string;
  }) => Promise<Platform[] | undefined>;
  // PostProxy publishing, and the in-process publisher (unsentPostUnits.ts):
  // returns the post unit one platform used because the post never reached
  // that platform. At most once per platform (it joins
  // refundedPlatforms in the same step); an add-on unit is returned first,
  // like a platform removal. A monthly unit (no add-on unit left on the post,
  // not a welcome-grant post) is also recorded with the time it was returned
  // (a unit-free post, Post.unitFree, has nothing to return: false).
  // (MonthlyPostUnitReturn), so it counts in that month even when the post
  // was created in an earlier one. Under the owner lock, like post creation.
  // True only for the call that returned it; false when the post is missing,
  // the platform is not on it, it was already returned, or the owner is being
  // deleted. Leaves updatedAt (the post's revision and finish time) alone.
  refundProviderPlatform?: (input: { postId: string; userId: string; platform: Platform }) => Promise<boolean>;
  // One owner's posts with these ids (the PostProxy schedule guard), in any order.
  findManyOwned?: (input: { userId: string; postIds: string[] }) => Promise<QueuedPost[]>;
  // The daily per-platform limit (platformDailyPostLimits.ts): one owner's
  // posts whose schedule, publish, creation or last-change time is within
  // [from, to], plus every waiting or sending post without a schedule (it
  // goes out now). A superset; the check reads each post's own time. Without
  // it the routes read the owner's whole list.
  listForPlatformDailyLimit?: (input: { userId: string; from: string; to: string }) => Promise<PlatformDailyLimitPost[]>;
};

// PostStore.listUpcoming's rule, shared by every store and by the route for a
// store without it: the owner's QUEUED posts scheduled at/after
// `scheduledFrom`, earliest first (id breaks ties), at most `limit`.
export const selectUpcomingPosts = (
  candidates: QueuedPost[],
  { userId, scheduledFrom, limit }: { userId: string; scheduledFrom: string; limit: number }
): QueuedPost[] => {
  const from = Date.parse(scheduledFrom);
  return candidates
    .filter((post) => post.userId === userId && post.status === 'QUEUED' &&
      post.scheduledAt !== undefined && Date.parse(post.scheduledAt) >= from)
    .sort((left, right) =>
      Date.parse(left.scheduledAt ?? '') - Date.parse(right.scheduledAt ?? '') ||
      (left.id < right.id ? -1 : left.id > right.id ? 1 : 0))
    .slice(0, limit);
};

// PostStore.listWaitingReminders' rule, shared by every store. Pushing a
// reminder moves its post to PUBLISHING until every channel has an answer.
export const selectWaitingReminders = (
  candidates: QueuedPost[], { userId, limit }: { userId: string; limit: number }
): QueuedPost[] => candidates
  .filter((post) => post.userId === userId && post.status === 'PUBLISHING' && post.publishProvider === 'REMINDER')
  .sort((left, right) => Date.parse(right.createdAt) - Date.parse(left.createdAt))
  .slice(0, limit);

export const isValidPlatform = (value: unknown): value is Platform =>
  typeof value === 'string' && validPlatforms.includes(value as Platform);

export const createPostStore = ({
  runWithActiveOwner = async (_ownerId, operation) => operation(),
  monthlyAddonStore
}: { runWithActiveOwner?: RunWithActiveOwner;
  monthlyAddonStore?: Pick<MonthlyAddonStore, 'readCredits'> } = {}): PostStore => {
  const posts: QueuedPost[] = [];
  // Ids of marked posts whose files were confirmed deleted (mediaPurgedAt).
  const purgedMedia = new Set<string>();
  // Files of deleted posts (ReleasedPostMedia), one per owner and file.
  type ReleasedFile = ReleasedPostMedia & { releasedAt: string; claimedAt?: string; purged?: true };
  const releasedFiles = new Map<string, ReleasedFile>();
  const releasedFileKey = (userId: string, storageKey: string) => `${userId}\0${storageKey}`;
  // Monthly units returned by refunds, with when (MonthlyPostUnitReturn).
  // Kept when the post is deleted; removed with the account.
  const monthlyUnitReturns: Array<MonthlyPostUnitReturn & { userId: string }> = [];
  // Posts paid for by the free plan's welcome grant (Post.freeWelcome).
  const freeWelcomePostIds = new Set<string>();
  // Posts that count no unit (Post.unitFree).
  const unitFreePostIds = new Set<string>();
  // Units used in the welcome window when given; else in the UTC month of
  // `now`, without welcome-grant posts and less units older posts returned
  // this month.
  const countUsedUnits = (userId: string, now: string, quotaWindow?: PostQuotaWindow) => {
    const owned = posts.filter((post) => post.userId === userId && !unitFreePostIds.has(post.id));
    return quotaWindow
      ? countAllowancePostUnits(owned, new Date(now), quotaWindow)
      : countAllowancePostUnits(owned.filter((post) => !freeWelcomePostIds.has(post.id)), new Date(now), undefined,
        countCarriedUnitReturns(monthlyUnitReturns.filter((unitReturn) => unitReturn.userId === userId), new Date(now)));
  };
  const isNamedByPost = (userId: string, storageKey: string) => posts.some((post) =>
    post.userId === userId && postFileStorageKeys(post).includes(storageKey));
  const hasDeletedMediaFor = (userId: string, storageKeys: string[]) => posts.some((post) =>
    post.userId === userId && post.mediaDeletedAt !== undefined &&
    postStorageKeys(post).some((storageKey) => storageKeys.includes(storageKey))) ||
    storageKeys.some((storageKey) => releasedFiles.get(releasedFileKey(userId, storageKey))?.claimedAt !== undefined);
  // A finished post's updatedAt is when it reached its final status.
  const finishedAt = (post: QueuedPost) => post.updatedAt ?? post.createdAt;
  const finishedBeforeCutoff = (post: QueuedPost, finishedBefore: string) =>
    finishedPostStatuses.has(post.status) && Date.parse(finishedAt(post)) < Date.parse(finishedBefore);
  const isMediaExpired = (post: QueuedPost, finishedBefore: string) => {
    if (post.mediaDeletedAt !== undefined || !finishedBeforeCutoff(post, finishedBefore)) return false;
    const keys = postStorageKeys(post);
    return !posts.some((other) => other.id !== post.id && other.userId === post.userId &&
      postStorageKeys(other).some((storageKey) => keys.includes(storageKey)) &&
      !finishedBeforeCutoff(other, finishedBefore));
  };
  const createPost = (
    input: CreatePostInput,
    createdAt = new Date().toISOString(),
    id: string = randomUUID(),
    addonPostUnits = 0,
    freeWelcome = false
  ) => {
    const platformVideoS3Keys = normalizePlatformVideoS3Keys(input.platformVideoS3Keys);
    const post: QueuedPost = {
      id,
      ...(addonPostUnits > 0 ? { addonPostUnits } : {}),
      userId: input.userId,
      caption: input.caption,
      videoS3Key: input.videoS3Key,
      ...(platformVideoS3Keys ? { platformVideoS3Keys } : {}),
      ...(input.mediaContentFingerprint ? { mediaContentFingerprint: input.mediaContentFingerprint } : {}),
      ...(input.coverImageS3Key
        ? { coverImageS3Key: input.coverImageS3Key }
        : {}),
      ...(input.coverFrameTimeMs !== undefined
        ? { coverFrameTimeMs: input.coverFrameTimeMs }
        : {}),
      ...(input.thumbnailS3Key ? { thumbnailS3Key: input.thumbnailS3Key } : {}),
      platforms: [...input.platforms],
      ...(input.platformSettings ? { platformSettings: input.platformSettings } : {}),
      ...(input.platformTargets
        ? {
            platformTargets: normalizePersistedPlatformTargets(
              input.platformTargets,
              input.platforms
            )
          }
        : {}),
      ...(input.accountSet !== undefined ? { accountSet: input.accountSet } : {}),
      ...(input.sendGroupId ? { sendGroupId: input.sendGroupId } : {}),
      scheduledAt: input.scheduledAt,
      status: 'QUEUED' as const,
      createdAt,
      updatedAt: createdAt,
      ...(input.publishProvider ? { publishProvider: input.publishProvider } : {})
    };

    posts.push(post);
    if (freeWelcome) freeWelcomePostIds.add(id); else freeWelcomePostIds.delete(id);
    if (input.unitFree === true) unitFreePostIds.add(id); else unitFreePostIds.delete(id);
    return post;
  };

  const findIdempotent = (input: FindIdempotentPostInput) =>
    posts.find((post) => post.id === buildIdempotentPostId(input));
  const readIdempotentReplay = (input: CreatePostWithinMonthlyLimitInput) => {
    if (!input.clientRequestId) return undefined;
    const existing = findIdempotent({ userId: input.userId, clientRequestId: input.clientRequestId });
    if (!existing) return undefined;
    if (!isMatchingIdempotentIntent(existing, input)) throw new PostIdempotencyKeyReusedError();
    return { ok: true as const, post: existing, created: false };
  };

  return {
    listPublishing: async () => posts
      .filter((post) => post.status === 'PUBLISHING' && post.publishProvider !== 'REMINDER')
      .map((post) => ({ id: post.id, platforms: [...post.platforms] })),
    listInterruptedPublishes: async ({ claimedBefore, limit, after }) => {
      const before = Date.parse(claimedBefore);
      const isAfter = (claimedAt: string, id: string) => !after ||
        Date.parse(claimedAt) > Date.parse(after.claimedAt) ||
        (Date.parse(claimedAt) === Date.parse(after.claimedAt) && id > after.id);
      return posts
        .filter((post) => post.status === 'PUBLISHING' && post.publishProvider === undefined)
        .map((post) => ({
          id: post.id, userId: post.userId, platforms: [...post.platforms], claimedAt: post.updatedAt ?? post.createdAt
        }))
        .filter((post) => Date.parse(post.claimedAt) < before && isAfter(post.claimedAt, post.id))
        .sort((left, right) => Date.parse(left.claimedAt) - Date.parse(right.claimedAt) ||
          (left.id < right.id ? -1 : left.id > right.id ? 1 : 0))
        .slice(0, limit);
    },
    finalizeInterruptedPublish: async ({ postId, status, publishedAt }) => {
      const post = posts.find((candidate) => candidate.id === postId && candidate.status === 'PUBLISHING');
      if (!post) return false;
      post.status = status;
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      if (publishedAt) post.publishedAt = publishedAt;
      return true;
    },
    list: async (filter) => {
      const matching = posts
        .filter((post) => (filter?.userId ? post.userId === filter.userId : true))
        .filter((post) => (filter?.scheduledOnly ? post.scheduledAt !== undefined : true));

      if (filter?.limit !== undefined) {
        return matching
          .sort((left, right) => Date.parse(right.createdAt) - Date.parse(left.createdAt))
          .slice(0, filter.limit);
      }

      return matching.sort((left, right) => {
        if (!filter?.scheduledOnly) {
          return 0;
        }

        return (left.scheduledAt ?? '').localeCompare(right.scheduledAt ?? '');
      });
    },
    listPage: async ({ userId, scheduledOnly = false, limit, after, activeSince }) => {
      const afterTime = after ? Date.parse(after.createdAt) : undefined;
      const activeTime = activeSince ? Date.parse(activeSince) : undefined;
      const isActive = (post: QueuedPost) => activeTime === undefined ||
        [post.createdAt, post.scheduledAt, post.publishedAt]
          .some((time) => time !== undefined && Date.parse(time) >= activeTime);
      const ordered = posts
        .filter((post) => post.userId === userId && (!scheduledOnly || post.scheduledAt !== undefined))
        .filter(isActive)
        .sort((left, right) =>
          Date.parse(right.createdAt) - Date.parse(left.createdAt) ||
          (right.id < left.id ? -1 : right.id > left.id ? 1 : 0))
        .filter((post) => {
          if (!after || afterTime === undefined) return true;
          const time = Date.parse(post.createdAt);
          return time < afterTime || (time === afterTime && post.id < after.id);
        });
      const page = ordered.slice(0, limit);
      const last = page.at(-1);
      return {
        posts: page,
        ...(ordered.length > limit && last ? { next: { createdAt: last.createdAt, id: last.id } } : {})
      };
    },
    listUpcoming: async (input) => selectUpcomingPosts(posts, input),
    listWaitingReminders: async (input) => selectWaitingReminders(posts, input),
    findOwned: async ({ postId, userId }) => posts.find((post) => post.id === postId && post.userId === userId),
    // PostProxy holds its own posts' schedule, so they are never a backlog
    // the in-process publisher would send.
    countPublishBacklog: async () =>
      posts.filter(
        (post) => (post.status === 'QUEUED' || post.status === 'PUBLISHING') && post.publishProvider === undefined
      ).length,
    countMonthlyPostUnits: async ({ userId, now, quotaWindow }) => countUsedUnits(userId, now, quotaWindow),
    countAddonPostUnits: async ({ userId }) => posts.filter(post => post.userId === userId)
      .reduce((total, post) => total + (post.addonPostUnits ?? 0), 0),
    create: (input) => runWithActiveOwner(input.userId, async () => createPost(input)),
    findIdempotent: async (input) => findIdempotent(input),
    createWithinMonthlyLimit: (input) => runWithActiveOwner(input.userId, async () => {
      const replay = readIdempotentReplay(input);
      if (replay) return replay;

      let addonPostUnits = 0;
      if (input.includeMonthlyAddons) {
        addonPostUnits = (await monthlyAddonStore?.readCredits({ userId: input.userId, now: input.now }))?.postUnits ?? 0;
        const concurrentReplay = readIdempotentReplay(input);
        if (concurrentReplay) return concurrentReplay;
      }
      if (hasDeletedMediaFor(input.userId, postStorageKeys(input))) {
        return { ok: false, reason: 'UPLOAD_MEDIA_EXPIRED' };
      }
      // There is no await between counting and inserting: concurrent memory
      // reservations share the same combined allowance without overspending it.
      // A unit-free post counts nothing, so it needs no allowance.
      const usedPostUnits = countUsedUnits(input.userId, input.now, input.quotaWindow);
      const unitLimit = input.unitFree === true
        ? null : readWindowedPostUnitLimit(input.monthlyPostUnitLimit, input.now, input.quotaWindow);

      const addonUsed = posts.filter(post => post.userId === input.userId)
        .reduce((total, post) => total + (post.addonPostUnits ?? 0), 0);
      const neededAddonUnits = unitLimit === null ? 0
        : Math.max(0, input.platforms.length - Math.max(0, unitLimit - usedPostUnits));
      if (neededAddonUnits > Math.max(0, addonPostUnits - addonUsed)) {
        return { ok: false };
      }

      return {
        ok: true,
        post: createPost(
          input,
          input.now,
          input.clientRequestId
            ? buildIdempotentPostId({
                userId: input.userId,
                clientRequestId: input.clientRequestId
              })
            : randomUUID(),
          neededAddonUnits,
          input.quotaWindow !== undefined && input.unitFree !== true
        ),
        created: true
      };
    }),
    listDue: async ({ now, limit = maxDuePostsPerPoll, after }) => {
      // Insertion order is this store's stable order.
      const start = after === undefined ? 0 : posts.findIndex((post) => post.id === after.id) + 1;
      return posts
        .slice(start)
        .filter(
          (post) =>
            post.status === 'QUEUED' &&
            // PostProxy holds the schedule of its posts; never send them here.
            post.publishProvider === undefined &&
            (post.scheduledAt === undefined || post.scheduledAt <= now)
        )
        .slice(0, limit);
    },
    listExpiredMedia: async ({ finishedBefore, limit }) => posts
      .filter((post) => isMediaExpired(post, finishedBefore))
      .sort((left, right) => finishedAt(left).localeCompare(finishedAt(right)) || left.id.localeCompare(right.id))
      .slice(0, limit)
      .map((post) => ({ postId: post.id, userId: post.userId, storageKeys: postStorageKeys(post) })),
    claimExpiredMedia: async ({ postId, userId, finishedBefore, deletedAt }) => {
      const post = posts.find((candidate) => candidate.id === postId && candidate.userId === userId);
      if (!post || !isMediaExpired(post, finishedBefore)) return false;
      post.mediaDeletedAt = deletedAt;
      return true;
    },
    listUnpurgedMedia: async ({ claimedBefore, limit, after }) => posts
      .filter((post): post is QueuedPost & { mediaDeletedAt: string } =>
        post.mediaDeletedAt !== undefined && !purgedMedia.has(post.id) &&
        Date.parse(post.mediaDeletedAt) < Date.parse(claimedBefore))
      .sort((left, right) =>
        Date.parse(left.mediaDeletedAt) - Date.parse(right.mediaDeletedAt) ||
        (left.id < right.id ? -1 : left.id > right.id ? 1 : 0))
      .filter((post) => !after ||
        Date.parse(post.mediaDeletedAt) > Date.parse(after.deletedAt) ||
        (Date.parse(post.mediaDeletedAt) === Date.parse(after.deletedAt) && post.id > after.postId))
      .slice(0, limit)
      .map((post) => ({
        postId: post.id, userId: post.userId, storageKeys: postStorageKeys(post), deletedAt: post.mediaDeletedAt
      })),
    markMediaPurged: async ({ postId }) => {
      const post = posts.find((candidate) => candidate.id === postId);
      if (post?.mediaDeletedAt !== undefined) purgedMedia.add(postId);
    },
    listReleasedMedia: async ({ releasedBefore, limit }) => [...releasedFiles.values()]
      .filter((file) => file.claimedAt === undefined && Date.parse(file.releasedAt) < Date.parse(releasedBefore))
      .sort((left, right) => Date.parse(left.releasedAt) - Date.parse(right.releasedAt) ||
        (left.id < right.id ? -1 : left.id > right.id ? 1 : 0))
      .slice(0, limit)
      .map(({ id, userId, storageKey }) => ({ id, userId, storageKey })),
    claimReleasedMedia: async ({ id, userId, releasedBefore, claimedAt }) => {
      const file = [...releasedFiles.values()].find((candidate) => candidate.id === id && candidate.userId === userId);
      if (!file || file.claimedAt !== undefined || Date.parse(file.releasedAt) >= Date.parse(releasedBefore)) {
        return 'SKIPPED';
      }
      if (isNamedByPost(userId, file.storageKey)) {
        // A post names the file again; its own lifecycle owns the file now.
        releasedFiles.delete(releasedFileKey(userId, file.storageKey));
        return 'KEPT';
      }
      file.claimedAt = claimedAt;
      return 'CLAIMED';
    },
    listUnpurgedReleasedMedia: async ({ claimedBefore, limit, after }) => [...releasedFiles.values()]
      .filter((file): file is ReleasedFile & { claimedAt: string } =>
        file.claimedAt !== undefined && !file.purged && Date.parse(file.claimedAt) < Date.parse(claimedBefore))
      .sort((left, right) => Date.parse(left.claimedAt) - Date.parse(right.claimedAt) ||
        (left.id < right.id ? -1 : left.id > right.id ? 1 : 0))
      .filter((file) => !after || Date.parse(file.claimedAt) > Date.parse(after.claimedAt) ||
        (Date.parse(file.claimedAt) === Date.parse(after.claimedAt) && file.id > after.id))
      .slice(0, limit)
      .map(({ id, userId, storageKey, claimedAt }) => ({ id, userId, storageKey, claimedAt })),
    markReleasedMediaPurged: async ({ id }) => {
      const file = [...releasedFiles.values()].find((candidate) => candidate.id === id);
      if (file?.claimedAt !== undefined) file.purged = true;
    },
    hasDeletedMedia: async ({ userId, storageKeys }) => hasDeletedMediaFor(userId, storageKeys),
    claimForPublishWithSchedule: async ({ postId, expectedRunAt }) => {
      const post = posts.find((candidate) => candidate.id === postId);

      if (!post || post.status !== 'QUEUED' || post.publishProvider === 'REMINDER' ||
        (post.scheduledAt !== undefined && post.scheduledAt !== expectedRunAt)) {
        return undefined;
      }

      post.status = 'PUBLISHING';
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return post.scheduledAt === undefined ? 'immediate' : 'scheduled';
    },
    claimForPublish: async ({ postId, expectedRunAt }) => {
      const post = posts.find((candidate) => candidate.id === postId);

      // Nobody posts a reminder post; the reminder runner claims it.
      if (!post || post.status !== 'QUEUED' || post.publishProvider === 'REMINDER') {
        return false;
      }

      if (post.scheduledAt && post.scheduledAt !== expectedRunAt) {
        return false;
      }

      post.status = 'PUBLISHING';
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return true;
    },
    updateStatus: async ({ postId, status, publishedAt }) => {
      const post = posts.find((candidate) => candidate.id === postId);

      if (post) {
        post.status = status;
        post.updatedAt = nextPostUpdatedAt(post.updatedAt);

        if (publishedAt) {
          post.publishedAt = publishedAt;
        }
      }
    },
    reschedule: ({ postId, userId, expectedScheduledAt, scheduledAt }) => runWithActiveOwner(userId, async () => {
      const post = posts.find(
        (candidate) =>
          candidate.id === postId &&
          candidate.userId === userId &&
          candidate.status === 'QUEUED' &&
          (expectedScheduledAt === undefined ||
            (expectedScheduledAt === null
              ? candidate.scheduledAt === undefined
              : candidate.scheduledAt === expectedScheduledAt))
      );

      if (!post) {
        return undefined;
      }

      post.scheduledAt = scheduledAt;
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return post;
    }),
    updateCaption: (input) => runWithActiveOwner(input.userId, async () => {
      const post = posts.find((candidate) => candidate.id === input.postId &&
        candidate.userId === input.userId && candidate.status === 'QUEUED' &&
        candidate.scheduledAt === input.expectedScheduledAt && candidate.updatedAt === input.expectedUpdatedAt);
      if (!post || !isPostCaptionEditWindowOpen(post.scheduledAt, input.now())) return undefined;
      // No await between checking the revision and assigning the complete pair.
      const settings = input.platformSettings ? structuredClone(input.platformSettings) : undefined;
      post.caption = input.caption;
      if (settings) post.platformSettings = settings;
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return post;
    }),
    publishNow: ({ postId, userId, expectedScheduledAt }) => runWithActiveOwner(userId, async () => {
      const post = posts.find(
        (candidate) =>
          candidate.id === postId &&
          candidate.userId === userId &&
          candidate.status === 'QUEUED' &&
          candidate.scheduledAt !== undefined &&
          (expectedScheduledAt === undefined ||
            candidate.scheduledAt === expectedScheduledAt)
      );

      if (!post) {
        return undefined;
      }

      delete post.scheduledAt;
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return post;
    }),
    remove: async ({ postId, userId }) => {
      const index = posts.findIndex(
        (candidate) =>
          candidate.id === postId &&
          candidate.userId === userId &&
          candidate.status === 'QUEUED'
      );

      if (index === -1) {
        return false;
      }

      const [removed] = posts.splice(index, 1);
      freeWelcomePostIds.delete(removed!.id);
      unitFreePostIds.delete(removed!.id);
      const releasedAt = new Date().toISOString();
      for (const storageKey of postFileStorageKeys(removed!)) {
        const fileKey = releasedFileKey(userId, storageKey);
        const existing = releasedFiles.get(fileKey);
        // A file whose deletion already started stays gone.
        if (existing?.claimedAt !== undefined) continue;
        releasedFiles.set(fileKey, { id: existing?.id ?? randomUUID(), userId, storageKey, releasedAt });
      }
      return true;
    },
    removePlatform: async ({ postId, userId, platform }) => {
      const post = posts.find(
        (candidate) =>
          candidate.id === postId &&
          candidate.userId === userId &&
          candidate.status === 'QUEUED'
      );

      if (!post || post.platforms.length < 2 || !post.platforms.includes(platform)) {
        return undefined;
      }

      post.platforms = post.platforms.filter((candidate) => candidate !== platform);
      // platformVideoS3Keys stays as it is: the worker reads only the entries
      // of remaining platforms, and media retention still deletes the file.
      const platformSettings = omitPlatformEntry(post.platformSettings, platform);
      const platformTargets = omitPlatformEntry(post.platformTargets, platform);
      if (platformSettings) post.platformSettings = platformSettings; else delete post.platformSettings;
      if (platformTargets) post.platformTargets = platformTargets; else delete post.platformTargets;
      const alreadyRefunded = post.refundedPlatforms?.includes(platform) ?? false;
      if (post.addonPostUnits !== undefined) {
        post.addonPostUnits = addonUnitsAfterPlatformRemoval(post.addonPostUnits, alreadyRefunded);
      }
      const refundedPlatforms = refundedPlatformsAfterRemoval(post.refundedPlatforms, platform);
      if (refundedPlatforms.length > 0) post.refundedPlatforms = refundedPlatforms; else delete post.refundedPlatforms;
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return { ...post };
    },
    deleteAllForUser: async (userId) => {
      for (let index = posts.length - 1; index >= 0; index -= 1) {
        if (posts[index].userId === userId) {
          freeWelcomePostIds.delete(posts[index].id);
          unitFreePostIds.delete(posts[index].id);
          posts.splice(index, 1);
        }
      }
      for (let index = monthlyUnitReturns.length - 1; index >= 0; index -= 1) {
        if (monthlyUnitReturns[index].userId === userId) monthlyUnitReturns.splice(index, 1);
      }
      for (const [fileKey, file] of releasedFiles) {
        if (file.userId === userId) releasedFiles.delete(fileKey);
      }
    },
    finalizeProviderPublish: async ({ postId, status, publishedAt }) => {
      const post = posts.find((candidate) => candidate.id === postId &&
        (candidate.publishProvider === 'POSTPROXY' || candidate.publishProvider === 'REMINDER') &&
        (candidate.status === 'QUEUED' || candidate.status === 'PUBLISHING'));
      if (!post) return false;
      post.status = status;
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      if (publishedAt) post.publishedAt = publishedAt;
      return true;
    },
    claimReminderPost: (input) => runWithActiveOwner(input.userId, async () => {
      // No await between the check and the write.
      const post = posts.find((candidate) => candidate.id === input.postId && candidate.userId === input.userId &&
        candidate.status === 'QUEUED' && candidate.publishProvider === 'REMINDER' &&
        candidate.scheduledAt === input.expectedScheduledAt &&
        (candidate.scheduledAt === undefined || Date.parse(candidate.scheduledAt) <= Date.parse(input.now)));
      if (!post) return undefined;
      post.status = 'PUBLISHING';
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return [...post.platforms];
    }),
    refundProviderPlatform: async ({ postId, userId, platform }) => {
      const post = posts.find((candidate) => candidate.id === postId && candidate.userId === userId);
      if (!post || !post.platforms.includes(platform) || post.refundedPlatforms?.includes(platform)) return false;
      // A unit-free post used no unit, so nothing goes back.
      if (unitFreePostIds.has(post.id)) return false;
      // No await between the check and the write.
      const monthlyUnit = !post.addonPostUnits && !freeWelcomePostIds.has(post.id);
      post.refundedPlatforms = [...(post.refundedPlatforms ?? []), platform];
      if (post.addonPostUnits) post.addonPostUnits -= 1;
      if (post.addonPostUnits === 0) delete post.addonPostUnits;
      if (monthlyUnit) {
        monthlyUnitReturns.push({ userId, postCreatedAt: post.createdAt, returnedAt: new Date().toISOString() });
      }
      return true;
    },
    findManyOwned: async ({ userId, postIds }) => {
      const wanted = new Set(postIds);
      return posts.filter((post) => post.userId === userId && wanted.has(post.id));
    },
    listForPlatformDailyLimit: async ({ userId, from, to }) => {
      const fromMs = Date.parse(from);
      const toMs = Date.parse(to);
      const within = (time: string | undefined) =>
        time !== undefined && Date.parse(time) >= fromMs && Date.parse(time) <= toMs;
      return posts.filter((post) => post.userId === userId && (
        within(post.scheduledAt) || within(post.publishedAt) || within(post.updatedAt) || within(post.createdAt) ||
        (post.scheduledAt === undefined && (post.status === 'QUEUED' || post.status === 'PUBLISHING'))));
    }
  };
};
