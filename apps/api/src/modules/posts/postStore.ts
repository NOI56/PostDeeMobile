import { createHash, randomUUID } from 'node:crypto';
import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { MonthlyAddonStore } from '../billing/monthlyAddonStore.js';

import { countCurrentMonthPostUnits } from './postUsage.js';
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

export type Platform = 'TIKTOK' | 'YOUTUBE_SHORTS' | 'INSTAGRAM_REELS' | 'FACEBOOK_REELS';

const validPlatforms: Platform[] = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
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
};

// A finished post whose files may be deleted, with the files it uses.
export type ExpiredPostMedia = { postId: string; userId: string; storageKeys: string[] };

// A marked post whose file deletion is still owed, and when it was marked.
export type UnpurgedPostMedia = ExpiredPostMedia & { deletedAt: string };

// Resumes listUnpurgedMedia after the last post tried.
export type UnpurgedPostMediaCursor = { deletedAt: string; postId: string };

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
export type DuePost = Omit<QueuedPost, 'mediaContentFingerprint' | 'addonPostUnits' | 'platformVideoS3Keys'>;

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
  scheduledAt?: string;
};

export type CreatePostWithinMonthlyLimitInput = CreatePostInput & {
  clientRequestId?: string;
  monthlyPostUnitLimit: number;
  includeMonthlyAddons?: boolean;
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

export const isPostCaptionEditWindowOpen = (scheduledAt: string | undefined, now: string) =>
  scheduledAt !== undefined && Date.parse(scheduledAt) - Date.parse(now) > 60_000;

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
// monthly allowance, so they are returned first.
export const addonUnitsAfterPlatformRemoval = (addonPostUnits: number | undefined) =>
  Math.max((addonPostUnits ?? 0) - 1, 0);

export type ClaimPostForPublishInput = {
  postId: string;
  expectedRunAt: string;
};

export type PostStore = {
  // Internal startup recovery reads ids and platforms, never private content.
  listPublishing: () => Promise<Array<Pick<QueuedPost, 'id' | 'platforms'>>>;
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
  // Direct owner-scoped reads must not scan or return another owner's history.
  findOwned: (input: { postId: string; userId: string }) => Promise<QueuedPost | undefined>;
  // Global aggregate only: used by the opt-in real-publisher activation guard.
  // It deliberately returns no post, owner, caption, or media details.
  countPublishBacklog: () => Promise<number>;
  countMonthlyPostUnits: (input: { userId: string; now: string }) => Promise<number>;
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
  // True when one of the owner's posts using any of these files had its media deleted.
  hasDeletedMedia?: (input: { userId: string; storageKeys: string[] }) => Promise<boolean>;
  // Atomically moves a still-queued post into PUBLISHING before calling an
  // external publisher. Returns false for missing, already-running, or finished posts.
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
  remove: (input: RemovePostInput) => Promise<boolean>;
  // Drops one platform from a still-queued post that has at least one other
  // platform, keeping its schedule. Returns the updated post, or undefined
  // when the post is missing, not owned, no longer queued, or single-platform.
  removePlatform?: (input: RemovePostPlatformInput) => Promise<QueuedPost | undefined>;
  // Hard-deletes every post owned by userId. Used by account deletion. Optional
  // because the Prisma store relies on the User cascade instead.
  deleteAllForUser?: (userId: string) => Promise<void>;
};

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
  const hasDeletedMediaFor = (userId: string, storageKeys: string[]) => posts.some((post) =>
    post.userId === userId && post.mediaDeletedAt !== undefined &&
    postStorageKeys(post).some((storageKey) => storageKeys.includes(storageKey)));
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
    addonPostUnits = 0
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
      scheduledAt: input.scheduledAt,
      status: 'QUEUED' as const,
      createdAt,
      updatedAt: createdAt
    };

    posts.push(post);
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
      .filter((post) => post.status === 'PUBLISHING')
      .map((post) => ({ id: post.id, platforms: [...post.platforms] })),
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
    findOwned: async ({ postId, userId }) => posts.find((post) => post.id === postId && post.userId === userId),
    countPublishBacklog: async () =>
      posts.filter(
        (post) => post.status === 'QUEUED' || post.status === 'PUBLISHING'
      ).length,
    countMonthlyPostUnits: async ({ userId, now }) =>
      countCurrentMonthPostUnits(
        posts.filter((post) => post.userId === userId),
        new Date(now)
      ),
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
      const usedPostUnits = countCurrentMonthPostUnits(
        posts.filter((post) => post.userId === input.userId),
        new Date(input.now)
      );

      const addonUsed = posts.filter(post => post.userId === input.userId)
        .reduce((total, post) => total + (post.addonPostUnits ?? 0), 0);
      const neededAddonUnits = Math.max(0, input.platforms.length - Math.max(0, input.monthlyPostUnitLimit - usedPostUnits));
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
          neededAddonUnits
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
    hasDeletedMedia: async ({ userId, storageKeys }) => hasDeletedMediaFor(userId, storageKeys),
    claimForPublishWithSchedule: async ({ postId, expectedRunAt }) => {
      const post = posts.find((candidate) => candidate.id === postId);

      if (!post || post.status !== 'QUEUED' ||
        (post.scheduledAt !== undefined && post.scheduledAt !== expectedRunAt)) {
        return undefined;
      }

      post.status = 'PUBLISHING';
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return post.scheduledAt === undefined ? 'immediate' : 'scheduled';
    },
    claimForPublish: async ({ postId, expectedRunAt }) => {
      const post = posts.find((candidate) => candidate.id === postId);

      if (!post || post.status !== 'QUEUED') {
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

      posts.splice(index, 1);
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
      if (post.addonPostUnits !== undefined) post.addonPostUnits = addonUnitsAfterPlatformRemoval(post.addonPostUnits);
      post.updatedAt = nextPostUpdatedAt(post.updatedAt);
      return { ...post };
    },
    deleteAllForUser: async (userId) => {
      for (let index = posts.length - 1; index >= 0; index -= 1) {
        if (posts[index].userId === userId) {
          posts.splice(index, 1);
        }
      }
    }
  };
};
