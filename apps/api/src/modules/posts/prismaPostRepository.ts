import { randomUUID } from 'node:crypto';
import { Prisma } from '@prisma/client';
import type {
  CreatePostInput,
  CreatePostWithinMonthlyLimitInput,
  CreatePostWithinMonthlyLimitResult,
  FindIdempotentPostInput,
  Platform,
  PostPublishProvider,
  PostStatus,
  PostStore,
  QueuedPost,
  ClaimPostForPublishInput,
  UpdatePostStatusInput
} from './postStore.js';
import {
  countAllowancePostUnits,
  readUtcMonthBounds,
  readWindowedPostUnitLimit,
  type PostQuotaWindow
} from './postUsage.js';
import {
  PostIdempotencyKeyReusedError,
  buildIdempotentPostId,
  isMatchingIdempotentIntent,
  isPostCaptionEditWindowOpen,
  nextPostUpdatedAt,
  omitPlatformEntry,
  addonUnitsAfterPlatformRemoval,
  refundedPlatformsAfterRemoval,
  maxDuePostsPerPoll,
  normalizePlatformVideoS3Keys,
  postFileStorageKeys,
  postStorageKeys,
  selectUpcomingPosts,
  selectWaitingReminders
} from './postStore.js';
import { normalizePersistedPlatformSettings } from './platformSettings.js';
import { normalizePersistedPlatformTargets } from './platformTargets.js';
import type { PlatformDailyLimitPost } from './platformDailyPostLimits.js';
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
  platformVideoS3Keys?: unknown | null;
  mediaContentFingerprint?: string | null;
  coverImageS3Key?: string | null;
  coverFrameTimeMs?: number | null;
  thumbnailS3Key?: string | null;
  selectedPlatforms: Platform[];
  platformSettings?: unknown | null;
  platformTargets?: unknown | null;
  accountSet?: number | null;
  sendGroupId?: string | null;
  scheduledAt: Date | null;
  status: PrismaPostStatus;
  publishedAt: Date | null;
  createdAt: Date;
  updatedAt?: Date;
  addonPostUnits?: number;
  mediaDeletedAt?: Date | null;
  publishProvider?: string | null;
  refundedPlatforms?: Platform[] | null;
  freeWelcome?: boolean;
  unitFree?: boolean;
};

// The stored publishProvider values the app knows; anything else reads as a
// legacy post.
const readPublishProvider = (value: string | null | undefined): { publishProvider?: PostPublishProvider } =>
  value === 'POSTPROXY' || value === 'REMINDER' ? { publishProvider: value } : {};

// Publish fields only: the scheduler never needs the media fingerprint or the
// add-on allocation of a due post.
const duePostSelect = {
  id: true, userId: true, caption: true, videoS3Key: true, coverImageS3Key: true,
  coverFrameTimeMs: true, selectedPlatforms: true, platformSettings: true,
  platformTargets: true, scheduledAt: true, status: true, publishedAt: true, createdAt: true
} as const;

// The daily per-platform limit reads only these fields.
const platformDailyLimitSelect = {
  id: true, selectedPlatforms: true, platformSettings: true, platformTargets: true, scheduledAt: true,
  status: true, publishedAt: true, createdAt: true, updatedAt: true, publishProvider: true, refundedPlatforms: true
} as const;

type PlatformDailyLimitRange = { gte: Date; lte: Date };
type PlatformDailyLimitConditions = [
  { scheduledAt: PlatformDailyLimitRange },
  { publishedAt: PlatformDailyLimitRange },
  { updatedAt: PlatformDailyLimitRange },
  { createdAt: PlatformDailyLimitRange },
  { scheduledAt: null; status: { in: PrismaPostStatus[] } }
];

type PostDelegate = {
  aggregate?: (args: { where: { userId: string }; _sum: { addonPostUnits: true } }) =>
    Promise<{ _sum: { addonPostUnits: number | null } }>;
  count: (args: {
    where: { status: { in: PrismaPostStatus[] }; publishProvider?: null };
  }) => Promise<number>;
  findMany: (args: {
    where: {
      id?: { gt: string } | { in: string[] };
      userId?: string;
      status?: PrismaPostStatus;
      publishProvider?: null | 'REMINDER';
      scheduledAt?: null | { not: null } | { gte?: Date; lte: Date } | { gte: Date };
      createdAt?: { gte: Date; lt: Date };
      freeWelcome?: false;
      unitFree?: false;
      OR?:
        | Array<{ scheduledAt: null } | { scheduledAt: { lte: Date } }>
        // Reminder posts never count as publishing work of the in-process
        // publisher (listPublishing). An explicit OR keeps NULL providers.
        | [{ publishProvider: null }, { publishProvider: { not: 'REMINDER' } }]
        | [{ scheduledAt: { gt: Date } }, { id: { gt: string } }]
        | [{ createdAt: { lt: Date } }, { createdAt: Date; id: { lt: string } }];
      AND?: [{
        OR: [{ createdAt: { gte: Date } }, { scheduledAt: { gte: Date } }, { publishedAt: { gte: Date } }]
          | PlatformDailyLimitConditions;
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
      | { createdAt: true; selectedPlatforms: true; addonPostUnits?: true; refundedPlatforms?: true }
      | { id: true; selectedPlatforms: true }
      | typeof duePostSelect
      | typeof platformDailyLimitSelect;
  }) => Promise<PrismaPost[]>;
  create: (args: {
    data: {
      id?: string;
      userId: string;
      caption: string;
      videoS3Key: string;
      platformVideoS3Keys?: unknown;
      mediaContentFingerprint?: string;
      coverImageS3Key?: string;
      coverFrameTimeMs?: number;
      thumbnailS3Key?: string;
      selectedPlatforms: Platform[];
      platformSettings?: unknown;
      platformTargets?: unknown;
      accountSet?: number;
      sendGroupId?: string;
      scheduledAt?: Date;
      status: 'QUEUED';
      addonPostUnits?: number;
      publishProvider?: string;
      freeWelcome?: true;
      unitFree?: true;
      // PostProxy posts: one waiting result row per platform, written in the
      // same transaction as the post (the outbox picks them up). Reminder
      // posts: one waiting reminder row per platform, without a next attempt
      // (the reminder runner reads the post's time).
      platformPublishes?: {
        create: Array<{
          platform: Platform; status: 'PENDING'; providerNextAttemptAt?: Date; providerDueAt: Date;
          deliveryProvider?: 'TIKTOK' | 'REMINDER';
        }>;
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
      // The publish claim never takes a reminder post (an explicit OR keeps
      // legacy posts, whose publishProvider is NULL).
      AND?: [{ OR: [{ publishProvider: null }, { publishProvider: { not: 'REMINDER' } }] }];
      scheduledAt?: Date | null | { not: null };
      updatedAt?: Date;
      platformPublishes?: { none: DeliveredPlatformPublishFilter };
    };
    data: { scheduledAt?: Date | null; status?: PrismaPostStatus; publishedAt?: Date;
      caption?: string; platformSettings?: unknown; updatedAt?: Date;
      selectedPlatforms?: Platform[]; platformTargets?: unknown; addonPostUnits?: number;
      refundedPlatforms?: Platform[] };
  }) => Promise<{ count: number }>;
  deleteMany: (args: {
    where: { id: string; userId: string; status: PrismaPostStatus; platformPublishes?: { none: DeliveredPlatformPublishFilter } };
  }) => Promise<{ count: number }>;
  findFirst: (args: { where: { id: string; userId?: string } }) => Promise<PrismaPost | null>;
};

// A platform that received the post, or failed with its unit kept (its
// failure may have reached the social platform). Removing such a post, or
// that platform from it, would hide its result and return a used unit, so
// remove and removePlatform require none (same rule as isDeliveredRow in
// postProxyPostSync, checked again here inside the transaction).
type DeliveredPlatformPublishFilter = {
  platform?: Platform;
  OR: Array<{ status: 'PUBLISHED' } | { status: 'FAILED'; providerRefundable: false }>;
};
const deliveredPlatformPublish = (platform?: Platform): DeliveredPlatformPublishFilter => ({
  ...(platform ? { platform } : {}),
  OR: [{ status: 'PUBLISHED' }, { status: 'FAILED', providerRefundable: false }]
} satisfies Prisma.PlatformPublishWhereInput);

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
  const platformVideoS3Keys = normalizePlatformVideoS3Keys(post.platformVideoS3Keys);

  return {
    id: post.id,
    userId: post.userId,
    caption: post.caption,
    videoS3Key: post.videoS3Key,
    ...(platformVideoS3Keys ? { platformVideoS3Keys } : {}),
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
    ...(post.accountSet !== null && post.accountSet !== undefined ? { accountSet: post.accountSet } : {}),
    ...(post.sendGroupId ? { sendGroupId: post.sendGroupId } : {}),
    scheduledAt: post.scheduledAt?.toISOString(),
    status: toPostStatus(post.status),
    publishedAt: post.publishedAt?.toISOString(),
    createdAt: post.createdAt.toISOString(),
    ...(post.updatedAt ? { updatedAt: post.updatedAt.toISOString() } : {}),
    ...(post.addonPostUnits ? { addonPostUnits: post.addonPostUnits } : {}),
    ...(post.mediaDeletedAt ? { mediaDeletedAt: post.mediaDeletedAt.toISOString() } : {}),
    ...readPublishProvider(post.publishProvider),
    ...(post.refundedPlatforms?.length ? { refundedPlatforms: [...post.refundedPlatforms] } : {})
  };
};

// A stored value the check cannot read leaves it out: the post then counts
// for the platform without an account snapshot, or as a published post.
const readOptionalPersisted = <T>(read: () => T): T | undefined => {
  try {
    return read();
  } catch {
    return undefined;
  }
};

const mapPlatformDailyLimitPost = (post: PrismaPost): PlatformDailyLimitPost => {
  const platformTargets = readOptionalPersisted(() =>
    normalizePersistedPlatformTargets(post.platformTargets, post.selectedPlatforms));
  const platformSettings = post.platformSettings != null
    ? readOptionalPersisted(() => normalizePersistedPlatformSettings(post.platformSettings, post.selectedPlatforms))
    : undefined;
  return {
    id: post.id,
    platforms: [...post.selectedPlatforms],
    status: toPostStatus(post.status),
    createdAt: post.createdAt.toISOString(),
    ...(platformSettings ? { platformSettings } : {}),
    ...(platformTargets ? { platformTargets } : {}),
    ...(post.scheduledAt ? { scheduledAt: post.scheduledAt.toISOString() } : {}),
    ...(post.publishedAt ? { publishedAt: post.publishedAt.toISOString() } : {}),
    ...(post.updatedAt ? { updatedAt: post.updatedAt.toISOString() } : {}),
    ...readPublishProvider(post.publishProvider),
    ...(post.refundedPlatforms?.length ? { refundedPlatforms: [...post.refundedPlatforms] } : {})
  };
};

const createPost = async (
  postDelegate: PostDelegate,
  input: CreatePostInput,
  id?: string,
  addonPostUnits = 0,
  now = new Date().toISOString(),
  // Paid for by the free plan's welcome grant (Post.freeWelcome).
  freeWelcome = false
) => {
  const platformVideoS3Keys = normalizePlatformVideoS3Keys(input.platformVideoS3Keys);
  const post = await postDelegate.create({
    data: {
      ...(id ? { id } : {}),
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
      ...(input.accountSet !== undefined ? { accountSet: input.accountSet } : {}),
      ...(input.sendGroupId ? { sendGroupId: input.sendGroupId } : {}),
      scheduledAt: input.scheduledAt ? new Date(input.scheduledAt) : undefined,
      status: 'QUEUED' as const,
      ...(addonPostUnits > 0 ? { addonPostUnits } : {}),
      ...(freeWelcome ? { freeWelcome: true as const } : {}),
      ...(input.unitFree === true ? { unitFree: true as const } : {}),
      ...(input.publishProvider === 'REMINDER'
        ? {
            publishProvider: input.publishProvider,
            platformPublishes: {
              create: [...new Set(input.platforms)].map((platform) => ({
                platform, status: 'PENDING' as const, providerDueAt: new Date(input.scheduledAt ?? now),
                deliveryProvider: 'REMINDER' as const
              }))
            }
          }
        : {}),
      ...(input.publishProvider === 'POSTPROXY'
        ? {
            publishProvider: input.publishProvider,
            platformPublishes: {
              create: [...new Set(input.platforms)].map((platform) =>
                input.tikTokDirectDelivery === true && platform === 'TIKTOK'
                  // PostDee's own TikTok app sends it, and nobody else holds
                  // its time: it waits until it is due.
                  ? {
                      platform, status: 'PENDING' as const, providerNextAttemptAt: new Date(input.scheduledAt ?? now),
                      providerDueAt: new Date(input.scheduledAt ?? now), deliveryProvider: 'TIKTOK' as const
                    }
                  : {
                      platform, status: 'PENDING' as const, providerNextAttemptAt: new Date(now),
                      // Due at the post's time, or now for publish now.
                      providerDueAt: new Date(input.scheduledAt ?? now)
                    })
            }
          }
        : {})
    }
  });

  return mapPost(post);
};

// PostgreSQL's serialization failure or deadlock reported through a raw
// query (P2010); ORM writes report the same conflict as P2034.
const isRawQuerySerializationConflict = (error: object) =>
  'code' in error && error.code === 'P2010' && 'meta' in error &&
  typeof error.meta === 'object' && error.meta !== null && 'code' in error.meta &&
  (error.meta.code === '40001' || error.meta.code === '40P01');

const isRetryableTransactionConflict = (
  error: unknown,
  hasIdempotencyKey: boolean
) =>
  typeof error === 'object' &&
  error !== null &&
  'code' in error &&
  (error.code === 'P2034' || isRawQuerySerializationConflict(error) ||
    (hasIdempotencyKey && error.code === 'P2002'));

// Monthly units returned within [start, end) by posts created before start
// (MonthlyPostUnitReturn), through the (userId, returnedAt) index. Without
// raw queries (test doubles) no return can have been recorded: refunds are
// raw SQL.
const countCarriedUnitReturnRows = async (
  client: Pick<PrismaPostTransaction, '$queryRaw'>,
  userId: string,
  { start, end }: { start: Date; end: Date }
) => {
  if (!client.$queryRaw) return 0;
  const rows = await client.$queryRaw<Array<{ returned: number }>>(Prisma.sql`
    SELECT count(*)::int AS "returned" FROM "MonthlyPostUnitReturn"
    WHERE "userId" = ${userId}
      AND "returnedAt" >= timezone('UTC', ${start.toISOString()}::timestamptz)
      AND "returnedAt" < timezone('UTC', ${end.toISOString()}::timestamptz)
      AND "postCreatedAt" < timezone('UTC', ${start.toISOString()}::timestamptz)`);
  return Number(rows[0]?.returned ?? 0);
};

// The welcome grant's window when given: every post created in it. Else the
// current UTC month: posts created in it except welcome-grant posts, less
// the monthly units older posts returned in it.
const countMonthlyUnits = async (
  client: Pick<PrismaPostTransaction, 'post' | '$queryRaw'>,
  { userId, now, quotaWindow }: { userId: string; now: string; quotaWindow?: PostQuotaWindow }
) => {
  const month = readUtcMonthBounds(new Date(now));
  const { start, end } = quotaWindow
    ? { start: new Date(quotaWindow.start), end: new Date(quotaWindow.end) }
    : month;
  // A unit-free post (Post.unitFree) counts in neither.
  const posts = await client.post.findMany({
    where: {
      userId, createdAt: { gte: start, lt: end }, unitFree: false as const,
      ...(quotaWindow ? {} : { freeWelcome: false as const })
    },
    select: { createdAt: true, selectedPlatforms: true, addonPostUnits: true, refundedPlatforms: true }
  });
  return countAllowancePostUnits(
    posts.map((post) => ({
      createdAt: post.createdAt.toISOString(),
      platforms: post.selectedPlatforms,
      addonPostUnits: post.addonPostUnits ?? 0,
      refundedPlatforms: post.refundedPlatforms ?? []
    })),
    new Date(now),
    quotaWindow,
    quotaWindow ? 0 : await countCarriedUnitReturnRows(client, userId, month)
  );
};

const countAddonUnits = async (post: PostDelegate, userId: string) => {
  if (!post.aggregate) throw new Error('Post addon allocation aggregate is required');
  return (await post.aggregate({ where: { userId }, _sum: { addonPostUnits: true } }))._sum.addonPostUnits ?? 0;
};

// Every file of post `alias` that media retention deletes, as a text[]: the
// video, the cover (NULL elements never match) and each value of the
// platform video map. A missing or malformed map adds nothing.
const postMediaKeysText = (alias: string) => `(ARRAY[${alias}."videoS3Key", ${alias}."coverImageS3Key"]
    || ARRAY(SELECT platformVideo.value FROM jsonb_each_text(
      CASE WHEN jsonb_typeof(${alias}."platformVideoS3Keys") = 'object'
        THEN ${alias}."platformVideoS3Keys" ELSE '{}'::jsonb END) AS platformVideo))`;
const postMediaKeysSql = (alias: string) => Prisma.raw(postMediaKeysText(alias));
// The same with the thumbnail: every file post `alias` names.
const postFileKeysSql = (alias: string) =>
  Prisma.raw(`(${postMediaKeysText(alias)} || ARRAY[${alias}."thumbnailS3Key"])`);

// True when one of the owner's posts using any of these files had its media
// given up by retention, or the deletion of one of these files released by a
// deleted post started. Without raw queries (test doubles) no claim can have
// marked anything, so nothing is given up.
const hasDeletedMediaIn = async (
  client: Pick<PrismaPostTransaction, '$queryRaw'>,
  userId: string,
  storageKeys: string[]
) => {
  if (storageKeys.length === 0 || !client.$queryRaw) return false;
  const rows = await client.$queryRaw<Array<{ deleted: boolean }>>(Prisma.sql`
    SELECT (EXISTS (
      SELECT 1 FROM "Post" deletedPost
      WHERE deletedPost."userId" = ${userId} AND deletedPost."mediaDeletedAt" IS NOT NULL
        AND ${postMediaKeysSql('deletedPost')} && ARRAY[${Prisma.join(storageKeys)}]::text[]
    ) OR EXISTS (
      SELECT 1 FROM "ReleasedPostMedia" released
      WHERE released."userId" = ${userId} AND released."claimedAt" IS NOT NULL
        AND released."storageKey" IN (${Prisma.join(storageKeys)})
    )) AS "deleted"`);
  return rows[0]?.deleted === true;
};

// Records every file of a deleted post as released. A file released again
// before the sweep starts its day of grace again; one whose deletion already
// started stays claimed.
const releasePostFiles = async (
  client: Pick<PrismaPostTransaction, '$queryRaw'>,
  userId: string,
  storageKeys: string[]
) => {
  if (storageKeys.length === 0) return;
  if (!client.$queryRaw) throw new Error('Releasing post media requires raw queries');
  await client.$queryRaw(Prisma.sql`
    INSERT INTO "ReleasedPostMedia" ("id", "userId", "storageKey", "releasedAt")
    VALUES ${Prisma.join(storageKeys.map((storageKey) =>
      Prisma.sql`(${randomUUID()}, ${userId}, ${storageKey}, timezone('UTC', now()))`))}
    ON CONFLICT ("userId", "storageKey") DO UPDATE SET "releasedAt" = EXCLUDED."releasedAt"
      WHERE "ReleasedPostMedia"."claimedAt" IS NULL
    RETURNING "id"`);
};

// Released file `r` may be claimed: released before the cutoff, deletion not
// started, and its owner is not being deleted (account deletion removes those
// files). Timestamps are UTC without time zone.
const releasedMediaCondition = (releasedBefore: string) => Prisma.sql`
  r."claimedAt" IS NULL
  AND r."releasedAt" < timezone('UTC', ${releasedBefore}::timestamptz)
  AND NOT EXISTS (
    SELECT 1 FROM "ManagedUploadOwner" uploadOwner
    WHERE uploadOwner."ownerId" = r."userId" AND uploadOwner."status" <> 'ACTIVE')`;

// A post of the owner still names released file `r`.
const releasedMediaNamedSql = Prisma.sql`EXISTS (
  SELECT 1 FROM "Post" namingPost
  WHERE namingPost."userId" = r."userId" AND r."storageKey" = ANY(${postFileKeysSql('namingPost')}))`;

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
          if (await hasDeletedMediaIn(transaction, input.userId, postStorageKeys(input))) {
            return { ok: false as const, reason: 'UPLOAD_MEDIA_EXPIRED' as const };
          }

          let addonPostUnits = 0;
          if (input.includeMonthlyAddons) {
            if (!transaction.monthlyAddonPurchase) throw new Error('Monthly addon transaction delegate is required');
            addonPostUnits = (await readPrismaMonthlyAddonCredits(
              { monthlyAddonPurchase: transaction.monthlyAddonPurchase }, input.userId, input.now
            )).postUnits;
          }
          // Unlimited: nothing to count, and no add-on unit is taken. A
          // unit-free post (a reminder post on Pro or Business) is the same.
          // A welcome-grant window gives nothing once `now` is outside it.
          const monthlyLimit = input.unitFree === true
            ? null : readWindowedPostUnitLimit(input.monthlyPostUnitLimit, input.now, input.quotaWindow);
          const usedPostUnits = monthlyLimit === null ? 0 : await countMonthlyUnits(transaction, input);
          const usedAddonUnits = input.includeMonthlyAddons ? await countAddonUnits(transaction.post, input.userId) : 0;
          const neededAddonUnits = monthlyLimit === null ? 0
            : Math.max(0, input.platforms.length - Math.max(0, monthlyLimit - usedPostUnits));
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
              input.now,
              input.quotaWindow !== undefined && input.unitFree !== true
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
      AND ${postMediaKeysSql('other')} && ${postMediaKeysSql('p')}
      AND (other."status" NOT IN ('PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED')
        OR other."updatedAt" >= timezone('UTC', ${finishedBefore}::timestamptz)))`;

export const createPrismaPostRepository = ({
  prisma
}: {
  prisma: PrismaPostClient;
}): PostStore => ({
  listPublishing: async () => {
    const posts = await prisma.post.findMany({
      where: { status: 'PUBLISHING', OR: [{ publishProvider: null }, { publishProvider: { not: 'REMINDER' } }] },
      select: { id: true, selectedPlatforms: true },
      orderBy: { createdAt: 'desc' }
    });
    return posts.map((post) => ({ id: post.id, platforms: [...post.selectedPlatforms] }));
  },
  // updatedAt is the claim time: claimForPublish moves it, and nothing else
  // writes a PUBLISHING post's row until its final status (refunds use raw SQL
  // that leaves it). Read through the (status, scheduledAt, id) index prefix;
  // few posts are PUBLISHING at a time.
  listInterruptedPublishes: async ({ claimedBefore, limit, after }) => {
    if (!prisma.$queryRaw) throw new Error('Interrupted publish recovery requires raw queries');
    const afterCursor = after
      ? Prisma.sql`AND (p."updatedAt", p."id") > (timezone('UTC', ${after.claimedAt}::timestamptz), ${after.id})`
      : Prisma.empty;
    const rows = await prisma.$queryRaw<Array<{ id: string; userId: string; platforms: Platform[]; claimedAt: Date }>>(Prisma.sql`
      SELECT p."id", p."userId", p."selectedPlatforms"::text[] AS "platforms", p."updatedAt" AS "claimedAt"
      FROM "Post" p
      WHERE p."status" = 'PUBLISHING' AND p."publishProvider" IS NULL
        AND p."updatedAt" < timezone('UTC', ${claimedBefore}::timestamptz)
        ${afterCursor}
      ORDER BY p."updatedAt", p."id"
      LIMIT ${limit}`);
    return rows.map((row) => ({
      id: row.id, userId: row.userId, platforms: [...row.platforms], claimedAt: row.claimedAt.toISOString()
    }));
  },
  finalizeInterruptedPublish: async ({ postId, status, publishedAt }) => {
    const result = await prisma.post.updateMany({
      where: { id: postId, status: 'PUBLISHING' },
      data: { status, ...(publishedAt ? { publishedAt: new Date(publishedAt) } : {}) }
    });
    return result.count === 1;
  },
  // PostProxy holds its own posts' schedule (a rollback keeps serving them),
  // so they are never a backlog the in-process publisher would send.
  countPublishBacklog: async () =>
    prisma.post.count({
      where: {
        status: { in: ['QUEUED', 'PUBLISHING'] },
        publishProvider: null
      }
    }),
  countMonthlyPostUnits: async (input) => countMonthlyUnits(prisma, input),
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
  listUpcoming: async ({ userId, scheduledFrom, limit }) => {
    // No orderBy/take in SQL on purpose: with ORDER BY scheduledAt + LIMIT,
    // PostgreSQL may walk the global (status, scheduledAt, id) index across
    // every owner, which is slow for an owner with few upcoming posts. This
    // filter reads only this owner's waiting future rows; sort and cut here.
    const rows = await prisma.post.findMany({
      where: { userId, status: 'QUEUED', scheduledAt: { gte: new Date(scheduledFrom) } }
    });
    return selectUpcomingPosts(rows.map(mapPost), { userId, scheduledFrom, limit });
  },
  // Sorted and cut here for the same reason; an owner has few sending posts.
  listWaitingReminders: async ({ userId, limit }) => {
    const rows = await prisma.post.findMany({
      where: { userId, status: 'PUBLISHING', publishProvider: 'REMINDER' }
    });
    return selectWaitingReminders(rows.map(mapPost), { userId, limit });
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
      platformVideoS3Keys: unknown;
    }>>(Prisma.sql`
      SELECT p."id", p."userId", p."videoS3Key", p."coverImageS3Key", p."platformVideoS3Keys"
      FROM "Post" p
      WHERE ${expiredMediaCondition(finishedBefore)}
      ORDER BY p."mediaDeletedAt", p."updatedAt", p."id"
      LIMIT ${limit}`);
    return rows.map((row) => ({
      postId: row.id,
      userId: row.userId,
      storageKeys: postStorageKeys({
        ...row, platformVideoS3Keys: normalizePlatformVideoS3Keys(row.platformVideoS3Keys)
      })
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
      platformVideoS3Keys: unknown;
    }>>(Prisma.sql`
      SELECT "id", "userId", "videoS3Key", "coverImageS3Key", "platformVideoS3Keys", "mediaDeletedAt"
      FROM "Post"
      WHERE "mediaPurgedAt" IS NULL AND "mediaDeletedAt" IS NOT NULL
        AND "mediaDeletedAt" < timezone('UTC', ${claimedBefore}::timestamptz)
        ${afterCondition}
      ORDER BY "mediaPurgedAt", "mediaDeletedAt", "id"
      LIMIT ${limit}`);
    return rows.map((row) => ({
      postId: row.id,
      userId: row.userId,
      storageKeys: postStorageKeys({
        ...row, platformVideoS3Keys: normalizePlatformVideoS3Keys(row.platformVideoS3Keys)
      }),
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
  listReleasedMedia: async ({ releasedBefore, limit }) => {
    if (!prisma.$queryRaw) throw new Error('Post media retention requires raw queries');
    // Ordered as the (claimedAt, releasedAt, id) index: every candidate has a
    // null claimedAt, so the read stops after `limit` rows.
    const rows = await prisma.$queryRaw<Array<{ id: string; userId: string; storageKey: string }>>(Prisma.sql`
      SELECT r."id", r."userId", r."storageKey"
      FROM "ReleasedPostMedia" r
      WHERE ${releasedMediaCondition(releasedBefore)}
      ORDER BY r."claimedAt", r."releasedAt", r."id"
      LIMIT ${limit}`);
    return rows.map((row) => ({ id: row.id, userId: row.userId, storageKey: row.storageKey }));
  },
  claimReleasedMedia: async ({ id, userId, releasedBefore, claimedAt }) => {
    try {
      // Under the owner lock, like post creation, so a new post of the owner
      // cannot name the file between this check and the claim.
      return await runActiveOwnerTransaction(prisma, userId, async (transaction) => {
        if (!transaction.$queryRaw) throw new Error('Post media retention requires raw queries');
        const kept = await transaction.$queryRaw<Array<{ id: string }>>(Prisma.sql`
          DELETE FROM "ReleasedPostMedia" r
          WHERE r."id" = ${id} AND r."userId" = ${userId}
            AND ${releasedMediaCondition(releasedBefore)} AND ${releasedMediaNamedSql}
          RETURNING r."id"`);
        if (kept.length === 1) return 'KEPT' as const;
        const claimed = await transaction.$queryRaw<Array<{ id: string }>>(Prisma.sql`
          UPDATE "ReleasedPostMedia" r
          SET "claimedAt" = timezone('UTC', ${claimedAt}::timestamptz)
          WHERE r."id" = ${id} AND r."userId" = ${userId}
            AND ${releasedMediaCondition(releasedBefore)} AND NOT ${releasedMediaNamedSql}
          RETURNING r."id"`);
        return claimed.length === 1 ? 'CLAIMED' as const : 'SKIPPED' as const;
      });
    } catch (error) {
      // The owner is being deleted; account deletion removes the files.
      if (error instanceof UploadSessionConflictError) return 'SKIPPED';
      throw error;
    }
  },
  listUnpurgedReleasedMedia: async ({ claimedBefore, limit, after }) => {
    if (!prisma.$queryRaw) throw new Error('Post media retention requires raw queries');
    // Ordered as the (purgedAt, claimedAt, id) index: the read stays inside
    // the few claimed files that still owe a deletion.
    const afterCondition = after
      ? Prisma.sql`AND ("claimedAt", "id") > (timezone('UTC', ${after.claimedAt}::timestamptz), ${after.id})`
      : Prisma.empty;
    const rows = await prisma.$queryRaw<Array<{ id: string; userId: string; storageKey: string; claimedAt: Date }>>(Prisma.sql`
      SELECT "id", "userId", "storageKey", "claimedAt"
      FROM "ReleasedPostMedia"
      WHERE "purgedAt" IS NULL AND "claimedAt" IS NOT NULL
        AND "claimedAt" < timezone('UTC', ${claimedBefore}::timestamptz)
        ${afterCondition}
      ORDER BY "purgedAt", "claimedAt", "id"
      LIMIT ${limit}`);
    return rows.map((row) => ({
      id: row.id, userId: row.userId, storageKey: row.storageKey, claimedAt: row.claimedAt.toISOString()
    }));
  },
  markReleasedMediaPurged: async ({ id }) => {
    if (!prisma.$queryRaw) throw new Error('Post media retention requires raw queries');
    await prisma.$queryRaw(Prisma.sql`
      UPDATE "ReleasedPostMedia" SET "purgedAt" = timezone('UTC', now())
      WHERE "id" = ${id} AND "claimedAt" IS NOT NULL AND "purgedAt" IS NULL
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
        AND "publishProvider" IS DISTINCT FROM 'REMINDER'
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
        OR: [{ scheduledAt: null }, { scheduledAt: new Date(expectedRunAt) }],
        AND: [{ OR: [{ publishProvider: null }, { publishProvider: { not: 'REMINDER' } }] }]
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
      if (error.code === 'P2034' || isRawQuerySerializationConflict(error)) return undefined;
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
    // platformVideoS3Keys stays as it is: the worker reads only the entries
    // of remaining platforms, and media retention still deletes the file.
    const settings = post.platformSettings && typeof post.platformSettings === 'object'
      ? omitPlatformEntry(post.platformSettings as Partial<Record<Platform, unknown>>, platform) : undefined;
    const targets = post.platformTargets && typeof post.platformTargets === 'object'
      ? omitPlatformEntry(post.platformTargets as Partial<Record<Platform, unknown>>, platform) : undefined;
    // A platform whose unit a refund already returned returns nothing again.
    const alreadyRefunded = post.refundedPlatforms?.includes(platform) ?? false;
    // The updatedAt match makes this a compare-and-set against concurrent edits.
    const result = await transaction.post.updateMany({
      where: {
        id: postId, userId, status: 'QUEUED', updatedAt: post.updatedAt,
        platformPublishes: { none: deliveredPlatformPublish(platform) }
      },
      data: {
        selectedPlatforms,
        ...(settings ? { platformSettings: settings } : {}),
        ...(targets ? { platformTargets: targets } : {}),
        addonPostUnits: addonUnitsAfterPlatformRemoval(post.addonPostUnits, alreadyRefunded),
        ...(alreadyRefunded
          ? { refundedPlatforms: refundedPlatformsAfterRemoval(post.refundedPlatforms ?? undefined, platform) }
          : {}),
        updatedAt: new Date(nextPostUpdatedAt(post.updatedAt.toISOString()))
      }
    });
    if (result.count !== 1) return undefined;
    const updated = await transaction.post.findFirst({ where: { id: postId, userId } });
    return updated ? mapPost(updated) : undefined;
  }),
  // Under the owner lock, so the release and a claim of the same file never
  // interleave.
  remove: ({ postId, userId }) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
    const post = await transaction.post.findFirst({ where: { id: postId, userId } });
    if (!post || post.status !== 'QUEUED') return false;
    const result = await transaction.post.deleteMany({
      where: { id: postId, userId, status: 'QUEUED', platformPublishes: { none: deliveredPlatformPublish() } }
    });
    if (result.count === 0) return false;
    await releasePostFiles(transaction, userId, postFileStorageKeys({
      ...post, platformVideoS3Keys: normalizePlatformVideoS3Keys(post.platformVideoS3Keys)
    }));
    return true;
  }),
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
      WHERE "id" = ${postId} AND "publishProvider" IN ('POSTPROXY', 'REMINDER')
        AND "status" IN ('QUEUED', 'PUBLISHING')
      RETURNING "id"`);
    return rows.length === 1;
  },
  refundProviderPlatform: async ({ postId, userId, platform }) => {
    try {
      // Under the owner lock, like creation and platform removal, so a
      // removal's read-modify-write never overwrites this. One statement:
      // the platform joins refundedPlatforms only if it is not there yet, and
      // an add-on unit goes back first (the addonPostUnits check stays within
      // 0..cardinality(selectedPlatforms)). When the post had no add-on unit
      // left and is not a welcome-grant post, the unit was a monthly one: it
      // is recorded with the time it was returned (MonthlyPostUnitReturn), so
      // it counts in this month even for a post created in an earlier one.
      // Raw SQL, so updatedAt stays.
      return await runActiveOwnerTransaction(prisma, userId, async (transaction) => {
        if (!transaction.$queryRaw) throw new Error('Post unit refunds require raw queries');
        const refunded = Prisma.sql`COALESCE("refundedPlatforms", ARRAY[]::"Platform"[])`;
        const rows = await transaction.$queryRaw<Array<{ id: string }>>(Prisma.sql`
          WITH "postBefore" AS (
            SELECT "id" AS "postId", "createdAt" AS "postCreatedAt", "addonPostUnits" AS "addonUnitsBefore",
              "freeWelcome" AS "freeWelcomeBefore"
            FROM "Post" WHERE "id" = ${postId} AND "userId" = ${userId}
              -- A unit-free post used no unit: nothing goes back.
              AND NOT "unitFree"
          ), "refunded" AS (
            UPDATE "Post"
            SET "refundedPlatforms" = array_append(${refunded}, ${platform}::"Platform"),
              "addonPostUnits" = GREATEST("addonPostUnits" - 1, 0)
            FROM "postBefore"
            WHERE "id" = "postBefore"."postId" AND "userId" = ${userId}
              AND ${platform}::"Platform" = ANY("selectedPlatforms")
              AND NOT (${platform}::"Platform" = ANY(${refunded}))
            RETURNING "id", "postBefore"."postCreatedAt", "postBefore"."addonUnitsBefore", "postBefore"."freeWelcomeBefore"
          ), "returned" AS (
            INSERT INTO "MonthlyPostUnitReturn" ("id", "userId", "postId", "platform", "postCreatedAt", "returnedAt")
            SELECT ${randomUUID()}, ${userId}, "id", ${platform}::"Platform", "postCreatedAt", timezone('UTC', now())
            FROM "refunded" WHERE "addonUnitsBefore" = 0 AND NOT "freeWelcomeBefore"
          )
          SELECT "id" FROM "refunded"`);
        return rows.length === 1;
      });
    } catch (error) {
      // The owner is being deleted; its posts go with the account.
      if (error instanceof UploadSessionConflictError) return false;
      throw error;
    }
  },
  findManyOwned: async ({ userId, postIds }) => {
    if (postIds.length === 0) return [];
    const posts = await prisma.post.findMany({ where: { userId, id: { in: [...new Set(postIds)] } } });
    return posts.map(mapPost);
  },
  // One owner's rows through the (userId, createdAt) index prefix, filtered
  // on the time columns: a post can be rescheduled any number of times, so
  // its time is not bounded by its creation time. No new index.
  listForPlatformDailyLimit: async ({ userId, from, to }) => {
    const range = { gte: new Date(from), lte: new Date(to) };
    const rows = await prisma.post.findMany({
      where: {
        userId,
        AND: [{
          OR: [
            { scheduledAt: range },
            { publishedAt: range },
            { updatedAt: range },
            { createdAt: range },
            { scheduledAt: null, status: { in: ['DRAFT', 'QUEUED', 'PUBLISHING'] } }
          ]
        }]
      },
      select: platformDailyLimitSelect
    });
    return rows.map(mapPlatformDailyLimitPost);
  }
});
