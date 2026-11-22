import { Prisma } from '@prisma/client';
import type {
  CreatePostInput,
  CreatePostWithinMonthlyLimitInput,
  CreatePostWithinMonthlyLimitResult,
  FindIdempotentPostInput,
  Platform,
  PostStatus,
  PostStore,
  QueuedPost,
  ClaimPostForPublishInput,
  UpdatePostStatusInput
} from './postStore.js';
import { countCurrentMonthPostUnits, readUtcMonthBounds } from './postUsage.js';
import {
  PostIdempotencyKeyReusedError,
  buildIdempotentPostId,
  isMatchingIdempotentIntent,
  isPostCaptionEditWindowOpen,
  nextPostUpdatedAt,
  omitPlatformEntry,
  addonUnitsAfterPlatformRemoval,
  maxDuePostsPerPoll
} from './postStore.js';
import { normalizePersistedPlatformSettings } from './platformSettings.js';
import { normalizePersistedPlatformTargets } from './platformTargets.js';
import { lockActiveOwner, runActiveOwnerTransaction, type PrismaOwnerLifecycleTransaction } from '../account/ownerLifecycle.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { readPrismaMonthlyAddonCredits, type PrismaMonthlyAddonReadTransaction } from '../billing/prismaMonthlyAddonRepository.js';

type PrismaPostStatus =
  | 'DRAFT'
  | 'QUEUED'
  | 'PUBLISHING'
  | 'PUBLISHED'
  | 'PARTIAL_PUBLISHED'
  | 'FAILED';

type PrismaPost = {
  id: string;
  userId: string;
  caption: string;
  videoS3Key: string;
  mediaContentFingerprint?: string | null;
  coverImageS3Key?: string | null;
  coverFrameTimeMs?: number | null;
  thumbnailS3Key?: string | null;
  selectedPlatforms: Platform[];
  platformSettings?: unknown | null;
  platformTargets?: unknown | null;
  scheduledAt: Date | null;
  status: PrismaPostStatus;
  publishedAt: Date | null;
  createdAt: Date;
  updatedAt?: Date;
  addonPostUnits?: number;
  mediaDeletedAt?: Date | null;
  publishProvider?: string | null;
};

// Publish fields only: the scheduler never needs the media fingerprint or the
// add-on allocation of a due post.
const duePostSelect = {
  id: true, userId: true, caption: true, videoS3Key: true, coverImageS3Key: true,
  coverFrameTimeMs: true, selectedPlatforms: true, platformSettings: true,
  platformTargets: true, scheduledAt: true, status: true, publishedAt: true, createdAt: true
} as const;

type PostDelegate = {
  aggregate?: (args: { where: { userId: string }; _sum: { addonPostUnits: true } }) =>
    Promise<{ _sum: { addonPostUnits: number | null } }>;
  count: (args: {
    where: { status: { in: PrismaPostStatus[] } };
  }) => Promise<number>;
  findMany: (args: {
    where: {
      id?: { gt: string };
      userId?: string;
      status?: PrismaPostStatus;
      publishProvider?: null;
      scheduledAt?: null | { not: null } | { gte?: Date; lte: Date };
      createdAt?: { gte: Date; lt: Date };
      OR?:
        | Array<{ scheduledAt: null } | { scheduledAt: { lte: Date } }>
        | [{ scheduledAt: { gt: Date } }, { id: { gt: string } }]
        | [{ createdAt: { lt: Date } }, { createdAt: Date; id: { lt: string } }];
      AND?: [{
        OR: [{ createdAt: { gte: Date } }, { scheduledAt: { gte: Date } }, { publishedAt: { gte: Date } }];
      }];
    };
    orderBy?:
      | { createdAt: 'desc' }
      | { scheduledAt: 'asc' }
      | { id: 'asc' }
      | [{ scheduledAt: 'asc' }, { id: 'asc' }]
      | [{ createdAt: 'desc' }, { id: 'desc' }];
    take?: number;
    select?:
      | { createdAt: true; selectedPlatforms: true; addonPostUnits?: true }
      | { id: true; selectedPlatforms: true }
      | typeof duePostSelect;
  }) => Promise<PrismaPost[]>;
  create: (args: {
    data: {
      id?: string;
      userId: string;
      caption: string;
      videoS3Key: string;
      mediaContentFingerprint?: string;
      coverImageS3Key?: string;
      coverFrameTimeMs?: number;
      thumbnailS3Key?: string;
      selectedPlatforms: Platform[];
      platformSettings?: unknown;
      platformTargets?: unknown;
      scheduledAt?: Date;
      status: 'QUEUED';
      addonPostUnits?: number;
      publishProvider?: string;
      // PostProxy posts: one waiting result row per platform, written in the
      // same transaction as the post (the outbox picks them up).
      platformPublishes?: {
        create: Array<{ platform: Platform; status: 'PENDING'; providerNextAttemptAt: Date }>;
      };
    };
  }) => Promise<PrismaPost>;
  update: (args: {
    where: { id: string };
    data: { status: PrismaPostStatus; publishedAt?: Date };
  }) => Promise<PrismaPost>;
  updateMany: (args: {
    where: {
      id: string;
      userId?: string;
      status: PrismaPostStatus;
      OR?: Array<{ scheduledAt: null } | { scheduledAt: Date }>;
      scheduledAt?: Date | null | { not: null };
      updatedAt?: Date;
    };
    data: { scheduledAt?: Date | null; status?: PrismaPostStatus; publishedAt?: Date;
      caption?: string; platformSettings?: unknown; updatedAt?: Date;
      selectedPlatforms?: Platform[]; platformTargets?: unknown; addonPostUnits?: number };
  }) => Promise<{ count: number }>;
  deleteMany: (args: {
    where: { id: string; userId: string; status: PrismaPostStatus };
  }) => Promise<{ count: number }>;
  findFirst: (args: { where: { id: string; userId?: string } }) => Promise<PrismaPost | null>;
};

type PrismaPostTransaction = PrismaOwnerLifecycleTransaction & Partial<PrismaMonthlyAddonReadTransaction> & {
  post: PostDelegate;
  // Atomic publish claim and caption edits both require SQL row locking.
  $queryRaw?: <T = unknown>(query: Prisma.Sql) => Promise<T>;
};
export type PrismaPostClient = PrismaPostTransaction & {
  $transaction: <Result>(
    operation: (client: PrismaPostTransaction) => Promise<Result>,
    options: { isolationLevel: 'Serializable'; maxWait?: number; timeout?: number }
  ) => Promise<Result>;
};

const toPostStatus = (status: PrismaPostStatus): PostStatus =>
  status === 'DRAFT' ? 'QUEUED' : status;

const mapPost = (post: PrismaPost): QueuedPost => {
  const platformTargets = normalizePersistedPlatformTargets(
    post.platformTargets,
    post.selectedPlatforms
  );

  return {
    id: post.id,
    userId: post.userId,
    caption: post.caption,
    videoS3Key: post.videoS3Key,
    ...(post.mediaContentFingerprint ? { mediaContentFingerprint: post.mediaContentFingerprint } : {}),
    ...(post.coverImageS3Key
      ? { coverImageS3Key: post.coverImageS3Key }
      : {}),
    ...(post.coverFrameTimeMs !== null && post.coverFrameTimeMs !== undefined
      ? { coverFrameTimeMs: post.coverFrameTimeMs }
      : {}),
    ...(post.thumbnailS3Key ? { thumbnailS3Key: post.thumbnailS3Key } : {}),
    platforms: [...post.selectedPlatforms],
    ...(post.platformSettings != null
      ? {
          platformSettings: normalizePersistedPlatformSettings(
            post.platformSettings,
            post.selectedPlatforms
          )
        }
      : {}),
    ...(platformTargets ? { platformTargets } : {}),
    scheduledAt: post.scheduledAt?.toISOString(),
    status: toPostStatus(post.status),
    publishedAt: post.publishedAt?.toISOString(),
    createdAt: post.createdAt.toISOString(),
    ...(post.updatedAt ? { updatedAt: post.updatedAt.toISOString() } : {}),
    ...(post.addonPostUnits ? { addonPostUnits: post.addonPostUnits } : {}),
    ...(post.mediaDeletedAt ? { mediaDeletedAt: post.mediaDeletedAt.toISOString() } : {}),
    ...(post.publishProvider === 'POSTPROXY' ? { publishProvider: 'POSTPROXY' as const } : {})
  };
};

const createPost = async (
  postDelegate: PostDelegate,
  input: CreatePostInput,
  id?: string,
  addonPostUnits = 0,
  now = new Date().toISOString()
) => {
  const post = await postDelegate.create({
    data: {
      ...(id ? { id } : {}),
      userId: input.userId,
      caption: input.caption,
      videoS3Key: input.videoS3Key,
      ...(input.mediaContentFingerprint ? { mediaContentFingerprint: input.mediaContentFingerprint } : {}),
      ...(input.coverImageS3Key
        ? { coverImageS3Key: input.coverImageS3Key }
        : {}),
      ...(input.coverFrameTimeMs !== undefined
        ? { coverFrameTimeMs: input.coverFrameTimeMs }
        : {}),
      ...(input.thumbnailS3Key ? { thumbnailS3Key: input.thumbnailS3Key } : {}),
      selectedPlatforms: [...input.platforms],
      ...(input.platformSettings
        ? {
            platformSettings: normalizePersistedPlatformSettings(
              input.platformSettings,
              input.platforms
            )
          }
        : {}),
      ...(input.platformTargets
        ? {
            platformTargets: normalizePersistedPlatformTargets(
              input.platformTargets,
              input.platforms
            )
          }
        : {}),
      scheduledAt: input.scheduledAt ? new Date(input.scheduledAt) : undefined,
      status: 'QUEUED' as const,
      ...(addonPostUnits > 0 ? { addonPostUnits } : {}),
      ...(input.publishProvider === 'POSTPROXY'
        ? {
            publishProvider: input.publishProvider,
            platformPublishes: {
              create: [...new Set(input.platforms)].map((platform) => ({
                platform, status: 'PENDING' as const, providerNextAttemptAt: new Date(now)
              }))
            }
          }
        : {})
    }
  });

  return mapPost(post);
};

const isRetryableTransactionConflict = (
  error: unknown,
  hasIdempotencyKey: boolean
) =>
  typeof error === 'object' &&
  error !== null &&
  'code' in error &&
  (error.code === 'P2034' || (hasIdempotencyKey && error.code === 'P2002'));

const countMonthlyUnits = async (
  postDelegate: PostDelegate,
  { userId, now }: { userId: string; now: string }
) => {
  const { start, end } = readUtcMonthBounds(new Date(now));
  const posts = await postDelegate.findMany({
    where: { userId, createdAt: { gte: start, lt: end } },
    select: { createdAt: true, selectedPlatforms: true, addonPostUnits: true }
  });
  return countCurrentMonthPostUnits(
    posts.map((post) => ({
      createdAt: post.createdAt.toISOString(),
      platforms: post.selectedPlatforms,
      addonPostUnits: post.addonPostUnits ?? 0
    })),
    new Date(now)
  );
};

const countAddonUnits = async (post: PostDelegate, userId: string) => {
  if (!post.aggregate) throw new Error('Post addon allocation aggregate is required');
  return (await post.aggregate({ where: { userId }, _sum: { addonPostUnits: true } }))._sum.addonPostUnits ?? 0;
};

// True when one of the owner's posts using any of these files had its media
// given up by retention. Without raw queries (test doubles) no retention
// claim can have marked a post, so nothing is given up.
const hasDeletedMediaIn = async (
  client: Pick<PrismaPostTransaction, '$queryRaw'>,
  userId: string,
  storageKeys: string[]
) => {
  if (storageKeys.length === 0 || !client.$queryRaw) return false;
  const rows = await client.$queryRaw<Array<{ deleted: boolean }>>(Prisma.sql`
    SELECT EXISTS (
      SELECT 1 FROM "Post"
      WHERE "userId" = ${userId} AND "mediaDeletedAt" IS NOT NULL
        AND ("videoS3Key" IN (${Prisma.join(storageKeys)})
          OR "coverImageS3Key" IN (${Prisma.join(storageKeys)}))
    ) AS "deleted"`);
  return rows[0]?.deleted === true;
};

const createWithinMonthlyLimit = async (
  prisma: PrismaPostClient,
  input: CreatePostWithinMonthlyLimitInput
): Promise<CreatePostWithinMonthlyLimitResult> => {
  if (!prisma.$transaction) {
    throw new Error('Prisma post store requires transaction support');
  }

  const maxAttempts = 3;

  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    try {
      return await prisma.$transaction(
        async (transaction) => {
          await lockActiveOwner(transaction, input.userId);
          if (input.clientRequestId) {
            const idempotencyKey = {
              userId: input.userId,
              clientRequestId: input.clientRequestId
            };
            const persisted = await transaction.post.findFirst({
              where: {
                id: buildIdempotentPostId(idempotencyKey),
                userId: input.userId
              }
            });

            if (persisted) {
              const post = mapPost(persisted);
              if (!isMatchingIdempotentIntent(post, input)) {
                throw new PostIdempotencyKeyReusedError();
              }
              return { ok: true as const, post, created: false };
            }
          }

          // Under the owner lock, like the retention claim: either the claim
          // ran first and this sees its mark, or this post is inserted first
          // and the claim sees a waiting post that still uses the file.
          if (await hasDeletedMediaIn(transaction, input.userId, [
            input.videoS3Key,
            ...(input.coverImageS3Key ? [input.coverImageS3Key] : [])
          ])) {
            return { ok: false as const, reason: 'UPLOAD_MEDIA_EXPIRED' as const };
          }

          let addonPostUnits = 0;
          if (input.includeMonthlyAddons) {
            if (!transaction.monthlyAddonPurchase) throw new Error('Monthly addon transaction delegate is required');
            addonPostUnits = (await readPrismaMonthlyAddonCredits(
              { monthlyAddonPurchase: transaction.monthlyAddonPurchase }, input.userId, input.now
            )).postUnits;
          }
          const usedPostUnits = await countMonthlyUnits(transaction.post, input);
          const usedAddonUnits = input.includeMonthlyAddons ? await countAddonUnits(transaction.post, input.userId) : 0;
          const neededAddonUnits = Math.max(0, input.platforms.length - Math.max(0, input.monthlyPostUnitLimit - usedPostUnits));
          if (neededAddonUnits > Math.max(0, addonPostUnits - usedAddonUnits)) {
            return { ok: false as const };
          }

          return {
            ok: true as const,
            post: await createPost(
              transaction.post,
              input,
              input.clientRequestId
                ? buildIdempotentPostId({
                    userId: input.userId,
                    clientRequestId: input.clientRequestId
                  })
                : undefined,
              neededAddonUnits,
              input.now
            ),
            created: true
          };
        },
        { isolationLevel: 'Serializable' }
      );
    } catch (error) {
      if (
        !isRetryableTransactionConflict(error, Boolean(input.clientRequestId)) ||
        attempt === maxAttempts
      ) {
        throw error;
      }
    }
  }

  throw new Error('Prisma post quota transaction retry exhausted');
};

// Post media retention: `p` is expired when it finished (published, partly
// published or failed) before the cutoff, its files are still kept, its owner
// is not being deleted (account deletion removes those files), and no other
// post of the owner that is still waiting, sending, or finished at/after the
// cutoff uses one of its files. A finished post's updatedAt is when it reached
// its final status. Timestamps are UTC without time zone.
const expiredMediaCondition = (finishedBefore: string) => Prisma.sql`
  p."mediaDeletedAt" IS NULL
  AND p."status" IN ('PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED')
  AND p."updatedAt" < timezone('UTC', ${finishedBefore}::timestamptz)
  AND NOT EXISTS (
    SELECT 1 FROM "ManagedUploadOwner" uploadOwner
    WHERE uploadOwner."ownerId" = p."userId" AND uploadOwner."status" <> 'ACTIVE')
  AND NOT EXISTS (
    SELECT 1 FROM "Post" other
    WHERE other."userId" = p."userId" AND other."id" <> p."id"
      AND (other."videoS3Key" IN (p."videoS3Key", p."coverImageS3Key")
        OR other."coverImageS3Key" IN (p."videoS3Key", p."coverImageS3Key"))
      AND (other."status" NOT IN ('PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED')
        OR other."updatedAt" >= timezone('UTC', ${finishedBefore}::timestamptz)))`;

export const createPrismaPostRepository = ({
  prisma
}: {
  prisma: PrismaPostClient;
}): PostStore => ({
  listPublishing: async () => {
    const posts = await prisma.post.findMany({
      where: { status: 'PUBLISHING' },
      select: { id: true, selectedPlatforms: true },
      orderBy: { createdAt: 'desc' }
    });
    return posts.map((post) => ({ id: post.id, platforms: [...post.selectedPlatforms] }));
  },
  finalizeInterruptedPublish: async ({ postId, status, publishedAt }) => {
    const result = await prisma.post.updateMany({
      where: { id: postId, status: 'PUBLISHING' },
      data: { status, ...(publishedAt ? { publishedAt: new Date(publishedAt) } : {}) }
    });
    return result.count === 1;
  },
  countPublishBacklog: async () =>
    prisma.post.count({
      where: {
        status: { in: ['QUEUED', 'PUBLISHING'] }
      }
    }),
  countMonthlyPostUnits: async (input) => countMonthlyUnits(prisma.post, input),
  countAddonPostUnits: async ({ userId }) => countAddonUnits(prisma.post, userId),
  list: async (filter) => {
    // An unscoped list would read every owner's history in the shared process.
    if (!filter?.userId) throw new Error('PostStore.list requires userId');
    const scheduledOnly = filter.scheduledOnly ?? false;
    const limited = filter.limit !== undefined;
    const posts = await prisma.post.findMany({
      where: {
        userId: filter.userId,
        ...(scheduledOnly
          ? {
              scheduledAt: {
                not: null
              }
            }
          : {})
      },
      orderBy: scheduledOnly && !limited ? { scheduledAt: 'asc' } : { createdAt: 'desc' },
      ...(limited ? { take: filter.limit } : {})
    });

    return posts.map(mapPost);
  },
  listPage: async ({ userId, scheduledOnly = false, limit, after, activeSince }) => {
    const afterTime = after ? new Date(after.createdAt) : undefined;
    const activeTime = activeSince ? new Date(activeSince) : undefined;
    // One extra row tells whether another page exists; (userId, createdAt) is indexed.
    const rows = await prisma.post.findMany({
      where: {
        userId,
        ...(scheduledOnly ? { scheduledAt: { not: null } } : {}),
        ...(after && afterTime
          ? { OR: [{ createdAt: { lt: afterTime } }, { createdAt: afterTime, id: { lt: after.id } }] }
          : {}),
        // A post can be rescheduled any number of times, so its Calendar time
        // is not bounded by its creation time.
        ...(activeTime
          ? {
              AND: [{
                OR: [
                  { createdAt: { gte: activeTime } },
                  { scheduledAt: { gte: activeTime } },
                  { publishedAt: { gte: activeTime } }
                ]
              }]
            }
          : {})
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: limit + 1
    });
    const posts = rows.slice(0, limit).map(mapPost);
    const last = posts.at(-1);
    return {
      posts,
      ...(rows.length > limit && last ? { next: { createdAt: last.createdAt, id: last.id } } : {})
    };
  },
  findOwned: async ({ postId, userId }) => {
    const persisted = await prisma.post.findFirst({ where: { id: postId, userId } });
    return persisted ? mapPost(persisted) : undefined;
  },
  create: (input: CreatePostInput) => runActiveOwnerTransaction(prisma, input.userId,
    (transaction) => createPost(transaction.post, input)),
  findIdempotent: async (input: FindIdempotentPostInput) => {
    const persisted = await prisma.post.findFirst({
      where: {
        id: buildIdempotentPostId(input),
        userId: input.userId
      }
    });
    return persisted ? mapPost(persisted) : undefined;
  },
  createWithinMonthlyLimit: async (input) => createWithinMonthlyLimit(prisma, input),
  listDue: async ({ now, limit = maxDuePostsPerPoll, after }) => {
    // A global read across owners, one bounded batch per call. Order: post-now
    // posts (no scheduledAt) by id, then due scheduled posts by (scheduledAt,
    // id). Each read is a range of the (status, scheduledAt, id) index, so a
    // poll touches only due rows. The former single read ordered by id walked
    // every finished post: 8.3 s per poll at 1,000,000 posts on a 0.1-CPU
    // database (2026-11-16 load test).
    const nowDate = new Date(now);
    const posts: PrismaPost[] = [];
    const afterScheduledAt = after?.scheduledAt ? new Date(after.scheduledAt) : undefined;

    if (!afterScheduledAt) {
      posts.push(...await prisma.post.findMany({
        // PostProxy holds the schedule of its posts; never send them here.
        where: { status: 'QUEUED', publishProvider: null, scheduledAt: null, ...(after ? { id: { gt: after.id } } : {}) },
        // Every row here has no scheduledAt, so this is id order. Ordering by
        // id alone made PostgreSQL walk the primary key over every post: it
        // does not treat IS NULL as fixing the index's middle column.
        orderBy: [{ scheduledAt: 'asc' }, { id: 'asc' }],
        take: limit,
        select: duePostSelect
      }));
    }

    if (posts.length < limit) {
      posts.push(...await prisma.post.findMany({
        where: afterScheduledAt
          ? {
              status: 'QUEUED',
              publishProvider: null,
              // gte keeps the read on the index range; the OR then skips rows
              // at the cursor time that were already tried (id at or below).
              scheduledAt: { gte: afterScheduledAt, lte: nowDate },
              OR: [{ scheduledAt: { gt: afterScheduledAt } }, { id: { gt: after!.id } }]
            }
          : { status: 'QUEUED', publishProvider: null, scheduledAt: { lte: nowDate } },
        orderBy: [{ scheduledAt: 'asc' }, { id: 'asc' }],
        take: limit - posts.length,
        select: duePostSelect
      }));
    }

    return posts.map(mapPost);
  },
  listExpiredMedia: async ({ finishedBefore, limit }) => {
    if (!prisma.$queryRaw) throw new Error('Post media retention requires raw queries');
    // Ordered as the (mediaDeletedAt, updatedAt) index, so the read stops
    // after `limit` rows: every candidate has a null mediaDeletedAt.
    const rows = await prisma.$queryRaw<Array<{
      id: string; userId: string; videoS3Key: string; coverImageS3Key: string | null;
    }>>(Prisma.sql`
      SELECT p."id", p."userId", p."videoS3Key", p."coverImageS3Key"
      FROM "Post" p
      WHERE ${expiredMediaCondition(finishedBefore)}
      ORDER BY p."mediaDeletedAt", p."updatedAt", p."id"
      LIMIT ${limit}`);
    return rows.map((row) => ({
      postId: row.id,
      userId: row.userId,
      storageKeys: [row.videoS3Key, ...(row.coverImageS3Key ? [row.coverImageS3Key] : [])]
    }));
  },
  claimExpiredMedia: async ({ postId, userId, finishedBefore, deletedAt }) => {
    try {
      // Under the owner lock, like post creation, so a new post of the owner
      // cannot pick up a file between this check and the mark.
      return await runActiveOwnerTransaction(prisma, userId, async (transaction) => {
        if (!transaction.$queryRaw) throw new Error('Post media retention requires raw queries');
        const rows = await transaction.$queryRaw<Array<{ id: string }>>(Prisma.sql`
          UPDATE "Post" p
          SET "mediaDeletedAt" = timezone('UTC', ${deletedAt}::timestamptz)
          WHERE p."id" = ${postId} AND p."userId" = ${userId}
            AND ${expiredMediaCondition(finishedBefore)}
          RETURNING p."id"`);
        return rows.length === 1;
      });
    } catch (error) {
      // The owner is being deleted; account deletion removes the files.
      if (error instanceof UploadSessionConflictError) return false;
      throw error;
    }
  },
  listUnpurgedMedia: async ({ claimedBefore, limit, after }) => {
    if (!prisma.$queryRaw) throw new Error('Post media retention requires raw queries');
    // Ordered as the (mediaPurgedAt, mediaDeletedAt, id) index: the read
    // stays inside the few marked posts that still owe a deletion.
    const afterCondition = after
      ? Prisma.sql`AND ("mediaDeletedAt", "id") > (timezone('UTC', ${after.deletedAt}::timestamptz), ${after.postId})`
      : Prisma.empty;
    const rows = await prisma.$queryRaw<Array<{
      id: string; userId: string; videoS3Key: string; coverImageS3Key: string | null; mediaDeletedAt: Date;
    }>>(Prisma.sql`
      SELECT "id", "userId", "videoS3Key", "coverImageS3Key", "mediaDeletedAt"
      FROM "Post"
      WHERE "mediaPurgedAt" IS NULL AND "mediaDeletedAt" IS NOT NULL
        AND "mediaDeletedAt" < timezone('UTC', ${claimedBefore}::timestamptz)
        ${afterCondition}
      ORDER BY "mediaPurgedAt", "mediaDeletedAt", "id"
      LIMIT ${limit}`);
    return rows.map((row) => ({
      postId: row.id,
      userId: row.userId,
      storageKeys: [row.videoS3Key, ...(row.coverImageS3Key ? [row.coverImageS3Key] : [])],
      deletedAt: row.mediaDeletedAt.toISOString()
    }));
  },
  markMediaPurged: async ({ postId }) => {
    if (!prisma.$queryRaw) throw new Error('Post media retention requires raw queries');
    // Raw SQL, so Prisma's @updatedAt does not move the finish time.
    await prisma.$queryRaw(Prisma.sql`
      UPDATE "Post" SET "mediaPurgedAt" = timezone('UTC', now())
      WHERE "id" = ${postId} AND "mediaDeletedAt" IS NOT NULL AND "mediaPurgedAt" IS NULL
      RETURNING "id"`);
  },
  hasDeletedMedia: async ({ userId, storageKeys }) => hasDeletedMediaIn(prisma, userId, storageKeys),
  claimForPublishWithSchedule: async ({ postId, expectedRunAt }: ClaimPostForPublishInput) => {
    if (!prisma.$queryRaw) throw new Error('Atomic publish claim requires raw queries');
    // One statement claims either a row still scheduled at its run time or a
    // row switched to Publish now, and returns which. scheduledAt and
    // updatedAt are UTC timestamps without time zone.
    const rows = await prisma.$queryRaw<Array<{ scheduledAt: Date | null }>>(Prisma.sql`
      UPDATE "Post"
      SET "status" = 'PUBLISHING', "updatedAt" = timezone('UTC', now())
      WHERE "id" = ${postId}
        AND "status" = 'QUEUED'
        AND ("scheduledAt" IS NULL OR "scheduledAt" = timezone('UTC', ${expectedRunAt}::timestamptz))
      RETURNING "scheduledAt"`);
    const row = rows[0];
    if (!row) return undefined;
    return row.scheduledAt === null ? 'immediate' : 'scheduled';
  },
  claimForPublish: async ({ postId, expectedRunAt }: ClaimPostForPublishInput) => {
    const result = await prisma.post.updateMany({
      where: {
        id: postId,
        status: 'QUEUED',
        OR: [{ scheduledAt: null }, { scheduledAt: new Date(expectedRunAt) }]
      },
      data: { status: 'PUBLISHING' }
    });

    return result.count > 0;
  },
  updateStatus: async ({ postId, status, publishedAt }: UpdatePostStatusInput) => {
    await prisma.post.update({
      where: { id: postId },
      data: {
        status,
        ...(publishedAt ? { publishedAt: new Date(publishedAt) } : {})
      }
    });
  },
  reschedule: ({ postId, userId, expectedScheduledAt, scheduledAt }) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
    const result = await transaction.post.updateMany({
      where: {
        id: postId,
        userId,
        status: 'QUEUED',
        ...(expectedScheduledAt !== undefined
          ? {
              scheduledAt:
                expectedScheduledAt === null ? null : new Date(expectedScheduledAt)
            }
          : {})
      },
      data: { scheduledAt: new Date(scheduledAt) }
    });

    if (result.count === 0) {
      return undefined;
    }

    const post = await transaction.post.findFirst({ where: { id: postId } });
    return post ? mapPost(post) : undefined;
  }),
  updateCaption: (input) => runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
    if (!transaction.$queryRaw) throw new Error('Atomic caption edit requires raw queries');
    // A concurrent row lock can outlive the edit window. Wait for it first,
    // then check the clock while this transaction holds the post lock.
    const rows = await transaction.$queryRaw<Array<{ id: string }>>(Prisma.sql`
      SELECT "id" FROM "Post"
      WHERE "id" = ${input.postId} AND "userId" = ${input.userId} AND "status" = 'QUEUED'
      FOR UPDATE`);
    if (rows.length !== 1) return undefined;
    if (!isPostCaptionEditWindowOpen(input.expectedScheduledAt, input.now())) return undefined;
    const result = await transaction.post.updateMany({
      where: { id: input.postId, userId: input.userId, status: 'QUEUED',
        scheduledAt: new Date(input.expectedScheduledAt), updatedAt: new Date(input.expectedUpdatedAt) },
      data: { caption: input.caption,
        ...(input.platformSettings ? { platformSettings: normalizePersistedPlatformSettings(input.platformSettings, Object.keys(input.platformSettings) as Platform[]) } : {}),
        updatedAt: new Date(nextPostUpdatedAt(input.expectedUpdatedAt)) }
    });
    if (result.count !== 1) return undefined;
    const post = await transaction.post.findFirst({ where: { id: input.postId, userId: input.userId } });
    return post ? mapPost(post) : undefined;
  }).catch((error: unknown) => {
    // Raw SELECT ... FOR UPDATE reports PostgreSQL's serialization/deadlock
    // code through P2010; ORM writes use P2034. Both lost the attempted CAS.
    if (typeof error === 'object' && error !== null && 'code' in error) {
      if (error.code === 'P2034') return undefined;
      if (error.code === 'P2010' && 'meta' in error && typeof error.meta === 'object' && error.meta !== null &&
        'code' in error.meta && (error.meta.code === '40001' || error.meta.code === '40P01')) return undefined;
    }
    throw error;
  }),
  publishNow: ({ postId, userId, expectedScheduledAt }) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
    const result = await transaction.post.updateMany({
      where: {
        id: postId,
        userId,
        status: 'QUEUED',
        scheduledAt: expectedScheduledAt
          ? new Date(expectedScheduledAt)
          : { not: null }
      },
      data: { scheduledAt: null }
    });

    if (result.count === 0) {
      return undefined;
    }

    const post = await transaction.post.findFirst({ where: { id: postId, userId } });
    return post ? mapPost(post) : undefined;
  }),
  removePlatform: ({ postId, userId, platform }) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
    const post = await transaction.post.findFirst({ where: { id: postId, userId } });
    if (!post || post.status !== 'QUEUED' || !post.updatedAt ||
        post.selectedPlatforms.length < 2 || !post.selectedPlatforms.includes(platform)) {
      return undefined;
    }
    const selectedPlatforms = post.selectedPlatforms.filter((candidate) => candidate !== platform);
    const settings = post.platformSettings && typeof post.platformSettings === 'object'
      ? omitPlatformEntry(post.platformSettings as Partial<Record<Platform, unknown>>, platform) : undefined;
    const targets = post.platformTargets && typeof post.platformTargets === 'object'
      ? omitPlatformEntry(post.platformTargets as Partial<Record<Platform, unknown>>, platform) : undefined;
    // The updatedAt match makes this a compare-and-set against concurrent edits.
    const result = await transaction.post.updateMany({
      where: { id: postId, userId, status: 'QUEUED', updatedAt: post.updatedAt },
      data: {
        selectedPlatforms,
        ...(settings ? { platformSettings: settings } : {}),
        ...(targets ? { platformTargets: targets } : {}),
        addonPostUnits: addonUnitsAfterPlatformRemoval(post.addonPostUnits),
        updatedAt: new Date(nextPostUpdatedAt(post.updatedAt.toISOString()))
      }
    });
    if (result.count !== 1) return undefined;
    const updated = await transaction.post.findFirst({ where: { id: postId, userId } });
    return updated ? mapPost(updated) : undefined;
  }),
  remove: async ({ postId, userId }) => {
    const result = await prisma.post.deleteMany({
      where: { id: postId, userId, status: 'QUEUED' }
    });

    return result.count > 0;
  },
  finalizeProviderPublish: async ({ postId, status, publishedAt }) => {
    if (!prisma.$queryRaw) throw new Error('PostProxy result finalization requires raw queries');
    // One compare-and-set, so only the first final result sends the push.
    // updatedAt (UTC without time zone) becomes the finish time media
    // retention counts from.
    const setPublishedAt = publishedAt
      ? Prisma.sql`, "publishedAt" = timezone('UTC', ${publishedAt}::timestamptz)`
      : Prisma.empty;
    const rows = await prisma.$queryRaw<Array<{ id: string }>>(Prisma.sql`
      UPDATE "Post"
      SET "status" = ${status}::"PostStatus", "updatedAt" = timezone('UTC', now())${setPublishedAt}
      WHERE "id" = ${postId} AND "publishProvider" = 'POSTPROXY'
        AND "status" IN ('QUEUED', 'PUBLISHING')
      RETURNING "id"`);
    return rows.length === 1;
  }
});
