import { Prisma } from '@prisma/client';

import {
  sanitizeProviderLastError,
  type ExpectedProviderPostId,
  type InProcessPendingRow,
  type InProcessPublishStore,
  type ProviderPublishRow,
  type ProviderPublishStore,
  type ReadablePlatformPublishStore,
  type RecordPlatformPublishResultsInput,
  type RecordedPlatformPublish,
  type ReminderPublishRow,
  type ReminderPublishStore
} from './platformPublishStore.js';
import { isReminderMemberResult, type ReminderMemberResult } from '../reminders/reminderChannels.js';
import { isFirstCommentState } from './firstCommentCheckStore.js';
import { createPrismaFirstCommentCheckStore } from './prismaFirstCommentCheckStore.js';

type PlatformPublishUpsertArgs = {
  where: {
    postId_platform: {
      postId: string;
      platform: RecordedPlatformPublish['platform'];
    };
  };
  update: {
    status: RecordedPlatformPublish['status'];
    externalPostId: string | null;
    providerPostId: string | null;
    deliveryOutcome: RecordedPlatformPublish['deliveryOutcome'] | null;
    errorMessage: string | null;
    publishedAt: Date | null;
  };
  create: {
    postId: string;
    platform: RecordedPlatformPublish['platform'];
    status: RecordedPlatformPublish['status'];
    externalPostId: string | null;
    providerPostId: string | null;
    deliveryOutcome: RecordedPlatformPublish['deliveryOutcome'] | null;
    errorMessage: string | null;
    publishedAt: Date | null;
    views: 0;
    likes: 0;
  };
};

type PlatformPublishDelegate = {
  upsert: (args: PlatformPublishUpsertArgs) => Promise<unknown>;
  findMany: (args: {
    where: { postId: { in: string[] } };
    orderBy: [{ postId: 'asc' }, { platform: 'asc' }];
  }) => Promise<
    Array<{
      postId: string;
      platform: RecordedPlatformPublish['platform'];
      status: RecordedPlatformPublish['status'];
      externalPostId: string | null;
      providerPostId: string | null;
      deliveryOutcome: RecordedPlatformPublish['deliveryOutcome'] | null;
      errorMessage: string | null;
      publishedAt: Date | null;
      views: number;
      likes: number;
      // Optional so older test doubles still fit.
      deliveryProvider?: string | null;
      memberNotifiedAt?: Date | null;
      memberConfirmedAt?: Date | null;
      memberResult?: string | null;
      firstCommentState?: string | null;
    }>
  >;
};

type ProviderRowSelect = {
  postId: true; platform: true; status: true; providerPostId: true; providerAttempts: true;
  providerNextAttemptAt: true; providerAcceptedAt: true; providerDueAt: true; providerGeneration: true;
  providerRefundable: true; deliveryProvider: true;
  post: { select: { userId: true } };
};

type ProviderRowRecord = {
  postId: string;
  platform: RecordedPlatformPublish['platform'];
  status: RecordedPlatformPublish['status'];
  providerPostId: string | null;
  providerAttempts: number;
  providerNextAttemptAt: Date | null;
  providerAcceptedAt: Date | null;
  providerDueAt: Date | null;
  providerGeneration: number;
  providerRefundable: boolean;
  deliveryProvider?: string | null;
  post: { userId: string };
};

type ProviderRowWhere = {
  postId?: string;
  platform?: RecordedPlatformPublish['platform'];
  status?: 'PENDING';
  providerPostId?: string | null | { not: null };
  providerGeneration?: number;
  providerNextAttemptAt?: { lte: Date };
  providerDueAt?: { lte: Date };
  // Null: the post's provider (PostProxy); 'TIKTOK': the direct TikTok runner.
  deliveryProvider?: string | null;
  OR?: [{ deliveryProvider: null }, { deliveryProvider: { not: 'REMINDER' } }];
  post?: {
    status?: 'QUEUED';
    publishProvider: 'POSTPROXY';
    userId?: string;
  };
};

// PostProxy outbox access (SOCIAL_PUBLISHER=postproxy). Optional so the
// legacy test doubles above still fit.
type ProviderPlatformPublishDelegate = {
  createMany: (args: {
    data: Array<{
      postId: string; platform: RecordedPlatformPublish['platform']; status: 'PENDING';
      providerNextAttemptAt: Date; providerDueAt: Date; deliveryProvider?: 'TIKTOK';
    }>;
    skipDuplicates: true;
  }) => Promise<{ count: number }>;
  findMany: (args: {
    where: ProviderRowWhere;
    orderBy?: { providerNextAttemptAt: 'asc' } | { providerDueAt: 'asc' };
    take?: number;
    select: ProviderRowSelect;
  }) => Promise<ProviderRowRecord[]>;
  findFirst: (args: { where: ProviderRowWhere; select: ProviderRowSelect }) => Promise<ProviderRowRecord | null>;
  updateMany: (args: {
    where: ProviderRowWhere;
    data: {
      status?: 'PUBLISHED' | 'FAILED';
      externalPostId?: string | null;
      providerPostId?: string | null;
      deliveryOutcome?: RecordedPlatformPublish['deliveryOutcome'] | null;
      errorMessage?: string | null;
      publishedAt?: Date | null;
      providerAttempts?: number;
      providerNextAttemptAt?: Date | null;
      providerAcceptedAt?: Date | null;
      providerDueAt?: Date;
      providerLastError?: string | null;
      providerGeneration?: { increment: 1 };
      providerRefundable?: true;
      // A published row with an automatic first comment starts its check.
      firstCommentState?: 'CHECKING';
      firstCommentCheckAt?: Date;
      firstCommentChecks?: 0;
      firstCommentUpdatedAt?: Date;
    };
  }) => Promise<{ count: number }>;
  deleteMany: (args: { where: ProviderRowWhere }) => Promise<{ count: number }>;
};

// In-process waiting rows (InProcessPublishStore). Only the shapes used below.
type InProcessRowWhere = {
  postId?: string;
  platform?: RecordedPlatformPublish['platform'];
  status: 'PUBLISHING';
  providerPostId?: string | null | { not: null };
  providerNextAttemptAt?: { lte: Date };
  deliveryProvider?: null;
  post?: { status: 'PUBLISHING'; publishProvider: null };
};

type InProcessPlatformPublishDelegate = {
  createMany: (args: {
    data: Array<{
      postId: string; platform: RecordedPlatformPublish['platform'];
      status: 'PUBLISHING' | 'FAILED';
      providerPostId?: string; providerAcceptedAt?: Date; providerNextAttemptAt?: Date;
      errorMessage?: string; providerLastError?: string;
    }>;
    skipDuplicates: true;
  }) => Promise<{ count: number }>;
  findMany: (args: {
    where: InProcessRowWhere;
    orderBy: { providerNextAttemptAt: 'asc' };
    take: number;
    select: {
      postId: true; platform: true; providerPostId: true; providerAttempts: true;
      providerAcceptedAt: true; providerNextAttemptAt: true; post: { select: { userId: true } };
    };
  }) => Promise<Array<{
    postId: string; platform: RecordedPlatformPublish['platform']; providerPostId: string | null;
    providerAttempts: number; providerAcceptedAt: Date | null; providerNextAttemptAt: Date | null;
    post: { userId: string };
  }>>;
  updateMany: (args: {
    where: InProcessRowWhere;
    data: {
      status?: 'PUBLISHED' | 'FAILED';
      externalPostId?: string | null;
      providerPostId?: string;
      deliveryOutcome?: RecordedPlatformPublish['deliveryOutcome'] | null;
      errorMessage?: string | null;
      publishedAt?: Date | null;
      providerAttempts?: number;
      providerAcceptedAt?: Date;
      providerNextAttemptAt?: Date | null;
      providerLastError?: string;
      providerRefundable?: true;
    };
  }) => Promise<{ count: number }>;
};

export type PrismaPlatformPublishClient = {
  platformPublish: PlatformPublishDelegate & Partial<ProviderPlatformPublishDelegate>;
  $queryRaw?: <T = unknown>(query: Prisma.Sql) => Promise<T>;
};

const providerRowSelect: ProviderRowSelect = {
  postId: true, platform: true, status: true, providerPostId: true, providerAttempts: true,
  providerNextAttemptAt: true, providerAcceptedAt: true, providerDueAt: true, providerGeneration: true,
  providerRefundable: true, deliveryProvider: true,
  post: { select: { userId: true } }
};

const toProviderRow = (row: ProviderRowRecord): ProviderPublishRow => ({
  postId: row.postId,
  userId: row.post.userId,
  platform: row.platform,
  status: row.status,
  ...(row.providerPostId ? { providerPostId: row.providerPostId } : {}),
  providerAttempts: row.providerAttempts,
  ...(row.providerNextAttemptAt ? { providerNextAttemptAt: row.providerNextAttemptAt.toISOString() } : {}),
  ...(row.providerAcceptedAt ? { providerAcceptedAt: row.providerAcceptedAt.toISOString() } : {}),
  ...(row.providerDueAt ? { providerDueAt: row.providerDueAt.toISOString() } : {}),
  providerGeneration: row.providerGeneration,
  refundable: row.providerRefundable === true,
  ...(row.deliveryProvider === 'TIKTOK' || row.deliveryProvider === 'REMINDER'
    ? { deliveryProvider: row.deliveryProvider } : {})
});

// Timestamps are UTC without time zone, like every Prisma DateTime here.
const utc = (iso: string) => Prisma.sql`timezone('UTC', ${iso}::timestamptz)`;

const expectedProviderPostIdWhere = ({ expectedProviderPostId }: ExpectedProviderPostId) =>
  expectedProviderPostId === undefined ? {} : { providerPostId: expectedProviderPostId };

const createPrismaProviderPublishStore = (
  prisma: PrismaPlatformPublishClient
): ProviderPublishStore => {
  const delegate = (): ProviderPlatformPublishDelegate => {
    const { createMany, findMany, findFirst, updateMany, deleteMany } = prisma.platformPublish;
    if (!createMany || !findFirst || !updateMany || !deleteMany) {
      throw new Error('PostProxy publishing requires the full platform publish delegate');
    }
    return {
      createMany, findFirst, updateMany, deleteMany,
      findMany: findMany as unknown as ProviderPlatformPublishDelegate['findMany']
    };
  };
  const updated = async (args: Parameters<ProviderPlatformPublishDelegate['updateMany']>[0]) =>
    (await delegate().updateMany(args)).count === 1;
  // `tikTok`: only the direct TikTok runner's rows; otherwise only
  // PostProxy's (deliveryProvider null).
  const listDue = async ({ now, limit }: { now: string; limit: number }, accepted: boolean, tikTok = false) =>
    (await delegate().findMany({
      where: {
        status: 'PENDING',
        providerPostId: accepted ? { not: null } : null,
        providerNextAttemptAt: { lte: new Date(now) },
        deliveryProvider: tikTok ? 'TIKTOK' : null,
        // The outbox sends only for posts still waiting to be handed over.
        post: accepted ? { publishProvider: 'POSTPROXY' } : { status: 'QUEUED', publishProvider: 'POSTPROXY' }
      },
      orderBy: { providerNextAttemptAt: 'asc' },
      take: limit,
      select: providerRowSelect
    })).map(toProviderRow);

  const rawQuery = <T>(query: Prisma.Sql): Promise<T> => {
    if (!prisma.$queryRaw) throw new Error('PostProxy publishing requires raw queries');
    return prisma.$queryRaw<T>(query);
  };

  return {
    ensurePending: async ({ postId, platforms, nextAttemptAt, dueAt, tikTokDirect }) => {
      const dueAtDate = new Date(dueAt ?? nextAttemptAt);
      await delegate().createMany({
        data: [...new Set(platforms)].map((platform) => tikTokDirect === true && platform === 'TIKTOK'
          // A direct TikTok row waits for its time: nobody else holds it.
          ? { postId, platform, status: 'PENDING' as const, providerNextAttemptAt: dueAtDate, providerDueAt: dueAtDate,
              deliveryProvider: 'TIKTOK' as const }
          : { postId, platform, status: 'PENDING' as const, providerNextAttemptAt: new Date(nextAttemptAt),
              providerDueAt: dueAtDate }),
        skipDuplicates: true
      });
    },
    listOutbox: (input) => listDue(input, false),
    // A range of the (status, providerDueAt) index: only rows past the cap.
    // Reminder rows are left out twice over: they belong to REMINDER posts,
    // and the explicit OR keeps NULL rows (a bare `not` would drop them).
    listOverdueOutbox: async ({ dueBefore, limit }) =>
      (await delegate().findMany({
        where: {
          status: 'PENDING', providerPostId: null, providerDueAt: { lte: new Date(dueBefore) },
          OR: [{ deliveryProvider: null }, { deliveryProvider: { not: 'REMINDER' } }],
          post: { status: 'QUEUED', publishProvider: 'POSTPROXY' }
        },
        orderBy: { providerDueAt: 'asc' },
        take: limit,
        select: providerRowSelect
      })).map(toProviderRow),
    listResultChecks: (input) => listDue(input, true),
    // A range of the (deliveryProvider, status, providerNextAttemptAt) index.
    listTikTokOutbox: (input) => listDue(input, false, true),
    listTikTokResultChecks: (input) => listDue(input, true, true),
    findByProviderPostId: async (providerPostId) => {
      // PostPeer rows keep their own provider ids, and direct TikTok rows
      // hold TikTok's publish ids; never match one of them.
      const row = await delegate().findFirst({
        where: { providerPostId, deliveryProvider: null, post: { publishProvider: 'POSTPROXY' } }, select: providerRowSelect
      });
      return row ? toProviderRow(row) : undefined;
    },
    listForPost: async (postId) =>
      (await delegate().findMany({ where: { postId }, select: providerRowSelect })).map(toProviderRow),
    markAccepted: ({ postId, platform, generation, providerPostId, acceptedAt, nextCheckAt, dueAt }) => updated({
      where: { postId, platform, status: 'PENDING', providerPostId: null, providerGeneration: generation },
      data: {
        providerPostId, providerAcceptedAt: new Date(acceptedAt),
        providerNextAttemptAt: new Date(nextCheckAt), providerDueAt: new Date(dueAt), providerLastError: null
      }
    }),
    scheduleRetry: ({ postId, platform, generation, attempts, nextAttemptAt, lastError }) => {
      const error = sanitizeProviderLastError(lastError);
      return updated({
        where: { postId, platform, status: 'PENDING', providerPostId: null, providerGeneration: generation },
        data: {
          providerAttempts: attempts, providerNextAttemptAt: new Date(nextAttemptAt),
          ...(error ? { providerLastError: error } : {})
        }
      });
    },
    scheduleResultCheck: ({ postId, platform, providerPostId, nextCheckAt, dueAt, lastError }) => {
      const error = sanitizeProviderLastError(lastError);
      return updated({
        where: { postId, platform, status: 'PENDING', providerPostId },
        data: {
          ...(nextCheckAt ? { providerNextAttemptAt: new Date(nextCheckAt) } : {}),
          ...(dueAt ? { providerDueAt: new Date(dueAt) } : {}),
          ...(error ? { providerLastError: error } : {})
        }
      });
    },
    complete: ({ postId, platform, expectedProviderPostId, outcome, lastError, refundable }) => {
      const error = sanitizeProviderLastError(lastError);
      return updated({
        where: { postId, platform, status: 'PENDING', ...expectedProviderPostIdWhere({ expectedProviderPostId }) },
        data: {
          status: outcome.status,
          ...(outcome.status === 'PUBLISHED'
            ? {
                externalPostId: outcome.externalPostId ?? null,
                deliveryOutcome: outcome.deliveryOutcome,
                publishedAt: new Date(outcome.publishedAt),
                errorMessage: null,
                // Same write as the result, so a published row never misses its check.
                ...(outcome.firstComment
                  ? {
                      firstCommentState: 'CHECKING' as const,
                      firstCommentCheckAt: new Date(outcome.firstComment.checkAt),
                      firstCommentChecks: 0 as const,
                      firstCommentUpdatedAt: new Date(outcome.firstComment.now)
                    }
                  : {})
              }
            : { errorMessage: outcome.errorMessage, ...(refundable ? { providerRefundable: true as const } : {}) }),
          providerNextAttemptAt: null,
          ...(error ? { providerLastError: error } : {})
        }
      });
    },
    deletePending: async ({ postId, platform, expectedProviderPostId }) =>
      (await delegate().deleteMany({
        where: { postId, platform, status: 'PENDING', ...expectedProviderPostIdWhere({ expectedProviderPostId }) }
      })).count === 1,
    requeue: ({ postId, platform, expectedProviderPostId, nextAttemptAt, dueAt }) => updated({
      where: { postId, platform, status: 'PENDING', providerPostId: expectedProviderPostId },
      data: {
        providerPostId: null, providerAcceptedAt: null, providerAttempts: 0,
        providerNextAttemptAt: new Date(nextAttemptAt), providerGeneration: { increment: 1 },
        ...(dueAt ? { providerDueAt: new Date(dueAt) } : {})
      }
    }),
    listGuardOwners: async ({ now, dueBefore, limit, afterUserId }) => {
      // A range of the (status, providerDueAt) index: only rows due before
      // the window ends. Accepted rows already due are going out and skipped.
      const after = afterUserId !== undefined ? Prisma.sql`AND p."userId" > ${afterUserId}` : Prisma.empty;
      const rows = await rawQuery<Array<{ userId: string }>>(Prisma.sql`
        SELECT DISTINCT p."userId"
        FROM "PlatformPublish" pp
        JOIN "Post" p ON p."id" = pp."postId"
        WHERE pp."status" = 'PENDING' AND pp."providerDueAt" <= ${utc(dueBefore)}
          AND (pp."providerPostId" IS NULL OR pp."providerDueAt" > ${utc(now)})
          AND pp."deliveryProvider" IS NULL
          AND p."status" = 'QUEUED' AND p."publishProvider" = 'POSTPROXY'
          ${after}
        ORDER BY p."userId"
        LIMIT ${limit}`);
      return rows.map((row) => row.userId);
    },
    // The (userId, status) index on Post bounds this to the owner's waiting posts.
    listOwnerWaitingRows: async ({ userId }) =>
      (await delegate().findMany({
        where: { status: 'PENDING', deliveryProvider: null, post: { userId, status: 'QUEUED', publishProvider: 'POSTPROXY' } },
        select: providerRowSelect
      })).map(toProviderRow),
    listSettleablePosts: async ({ now, finishedSince, limit }) => {
      // QUEUED PostProxy posts whose every selected platform has a final row.
      // Candidates are only posts already due (or set to publish now), read
      // through the (status, scheduledAt, id) index, and posts with a row
      // finished recently, through the PlatformPublish (status, updatedAt)
      // index; never every queued post.
      return rawQuery<Array<{ postId: string; userId: string }>>(Prisma.sql`
        WITH candidates AS (
          SELECT p."id" FROM "Post" p
          WHERE p."status" = 'QUEUED' AND p."scheduledAt" IS NULL AND p."publishProvider" = 'POSTPROXY'
          UNION
          SELECT p."id" FROM "Post" p
          WHERE p."status" = 'QUEUED' AND p."scheduledAt" <= ${utc(now)} AND p."publishProvider" = 'POSTPROXY'
          UNION
          SELECT pp."postId" FROM "PlatformPublish" pp
          WHERE pp."status" IN ('PUBLISHED', 'FAILED') AND pp."updatedAt" >= ${utc(finishedSince)}
        )
        SELECT p."id" AS "postId", p."userId"
        FROM "Post" p
        JOIN candidates c ON c."id" = p."id"
        WHERE p."status" = 'QUEUED' AND p."publishProvider" = 'POSTPROXY'
          AND NOT EXISTS (
            SELECT 1 FROM unnest(p."selectedPlatforms") AS selected(platform)
            WHERE NOT EXISTS (
              SELECT 1 FROM "PlatformPublish" pp
              WHERE pp."postId" = p."id" AND pp."platform" = selected.platform
                AND pp."status" IN ('PUBLISHED', 'FAILED')))
        ORDER BY p."id"
        LIMIT ${limit}`);
    }
  };
};

// Reminder rows (deliveryProvider REMINDER) of reminder posts only.
type ReminderRowWhere = {
  postId?: string;
  platform?: RecordedPlatformPublish['platform'];
  status?: 'PENDING';
  deliveryProvider: 'REMINDER';
  memberNotifiedAt?: null | { not: null };
  providerNextAttemptAt?: null | { lte: Date };
  post?: { status: 'QUEUED'; publishProvider: 'REMINDER'; OR: [{ scheduledAt: null }, { scheduledAt: { lte: Date } }] };
};

const reminderRowSelect = {
  postId: true, platform: true, status: true, memberNotifiedAt: true, memberConfirmedAt: true, memberResult: true,
  providerNextAttemptAt: true, providerRefundable: true, post: { select: { userId: true } }
} as const;

type ReminderRowRecord = {
  postId: string;
  platform: RecordedPlatformPublish['platform'];
  status: RecordedPlatformPublish['status'];
  memberNotifiedAt: Date | null;
  memberConfirmedAt: Date | null;
  memberResult: string | null;
  providerNextAttemptAt: Date | null;
  providerRefundable: boolean;
  post: { userId: string };
};

type ReminderPlatformPublishDelegate = {
  createMany: (args: {
    data: Array<{
      postId: string; platform: RecordedPlatformPublish['platform']; status: 'PENDING';
      providerDueAt: Date; deliveryProvider: 'REMINDER';
    }>;
    skipDuplicates: true;
  }) => Promise<{ count: number }>;
  findMany: (args: {
    where: ReminderRowWhere;
    orderBy?: { providerNextAttemptAt: 'asc' } | { createdAt: 'asc' };
    take?: number;
    select: typeof reminderRowSelect;
  }) => Promise<ReminderRowRecord[]>;
  updateMany: (args: {
    where: ReminderRowWhere;
    data: {
      status?: 'PUBLISHED' | 'FAILED';
      deliveryOutcome?: 'LIVE';
      publishedAt?: Date;
      errorMessage?: string | null;
      memberConfirmedAt?: Date;
      memberResult?: ReminderMemberResult;
      providerNextAttemptAt?: null;
      providerRefundable?: true;
      providerLastError?: string;
    };
  }) => Promise<{ count: number }>;
  deleteMany: (args: { where: ReminderRowWhere }) => Promise<{ count: number }>;
};

const toReminderRow = (row: ReminderRowRecord): ReminderPublishRow => ({
  postId: row.postId,
  userId: row.post.userId,
  platform: row.platform,
  status: row.status,
  ...(row.memberNotifiedAt ? { notifiedAt: row.memberNotifiedAt.toISOString() } : {}),
  ...(row.memberConfirmedAt ? { confirmedAt: row.memberConfirmedAt.toISOString() } : {}),
  ...(isReminderMemberResult(row.memberResult) ? { result: row.memberResult } : {}),
  // A pushed row's expiry; a waiting row has none.
  ...(row.memberNotifiedAt && row.providerNextAttemptAt ? { expiresAt: row.providerNextAttemptAt.toISOString() } : {}),
  refundable: row.providerRefundable === true
});

const createPrismaReminderPublishStore = (prisma: PrismaPlatformPublishClient): ReminderPublishStore => {
  const delegate = (): ReminderPlatformPublishDelegate => {
    const { createMany, findMany, updateMany, deleteMany } =
      prisma.platformPublish as unknown as Partial<ReminderPlatformPublishDelegate>;
    if (!createMany || !findMany || !updateMany || !deleteMany) {
      throw new Error('Reminder posts require the full platform publish delegate');
    }
    return { createMany, findMany, updateMany, deleteMany };
  };
  const rawQuery = <T>(query: Prisma.Sql): Promise<T> => {
    if (!prisma.$queryRaw) throw new Error('Reminder posts require raw queries');
    return prisma.$queryRaw<T>(query);
  };
  const updated = async (args: Parameters<ReminderPlatformPublishDelegate['updateMany']>[0]) =>
    (await delegate().updateMany(args)).count === 1;
  return {
    ensurePending: async ({ postId, platforms, dueAt }) => {
      await delegate().createMany({
        data: [...new Set(platforms)].map((platform) => ({
          postId, platform, status: 'PENDING' as const, providerDueAt: new Date(dueAt), deliveryProvider: 'REMINDER' as const
        })),
        skipDuplicates: true
      });
    },
    // The (deliveryProvider, status, providerNextAttemptAt) index: waiting
    // rows not pushed yet (no expiry), of posts whose time has come.
    listDue: async ({ now, limit }) =>
      (await delegate().findMany({
        where: {
          status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: null, providerNextAttemptAt: null,
          post: { status: 'QUEUED', publishProvider: 'REMINDER', OR: [{ scheduledAt: null }, { scheduledAt: { lte: new Date(now) } }] }
        },
        orderBy: { createdAt: 'asc' },
        take: limit,
        select: reminderRowSelect
      })).map(toReminderRow),
    listExpired: async ({ now, limit }) =>
      (await delegate().findMany({
        where: {
          status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: { not: null },
          providerNextAttemptAt: { lte: new Date(now) }
        },
        orderBy: { providerNextAttemptAt: 'asc' },
        take: limit,
        select: reminderRowSelect
      })).map(toReminderRow),
    // One statement: the post moves QUEUED -> PUBLISHING only while it is
    // still at the expected time, and only then are its waiting rows marked.
    markNotified: async ({ postId, userId, expectedScheduledAt, now, expiresAt }) => {
      const schedule = expectedScheduledAt === undefined
        ? Prisma.sql`"scheduledAt" IS NULL`
        : Prisma.sql`"scheduledAt" = ${utc(expectedScheduledAt)} AND "scheduledAt" <= ${utc(now)}`;
      const rows = await rawQuery<Array<{ platform: RecordedPlatformPublish['platform'] }>>(Prisma.sql`
        WITH claimed AS (
          UPDATE "Post" SET "status" = 'PUBLISHING', "updatedAt" = timezone('UTC', now())
          WHERE "id" = ${postId} AND "userId" = ${userId} AND "status" = 'QUEUED'
            AND "publishProvider" = 'REMINDER' AND ${schedule}
          RETURNING "id", "selectedPlatforms"
        )
        UPDATE "PlatformPublish" pp
        SET "memberNotifiedAt" = ${utc(now)}, "providerNextAttemptAt" = ${utc(expiresAt)},
          "updatedAt" = timezone('UTC', now())
        FROM claimed
        WHERE pp."postId" = claimed."id" AND pp."status" = 'PENDING' AND pp."deliveryProvider" = 'REMINDER'
          AND pp."memberNotifiedAt" IS NULL AND pp."platform" = ANY(claimed."selectedPlatforms")
        RETURNING pp."platform"::text AS "platform"`);
      return rows.map((row) => row.platform);
    },
    failUnsent: ({ postId, platform, errorMessage, lastError }) => {
      const error = sanitizeProviderLastError(lastError);
      return updated({
        where: { postId, platform, status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: null },
        data: { status: 'FAILED', errorMessage, providerRefundable: true, ...(error ? { providerLastError: error } : {}) }
      });
    },
    finish: ({ postId, platform, result, at, errorMessage }) => updated({
      where: { postId, platform, status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: { not: null } },
      data: result === 'POSTED'
        ? {
            status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: new Date(at), errorMessage: null,
            memberConfirmedAt: new Date(at), memberResult: result, providerNextAttemptAt: null
          }
        : {
            status: 'FAILED', errorMessage: errorMessage ?? result, memberResult: result, providerNextAttemptAt: null,
            ...(result === 'EXPIRED' ? {} : { memberConfirmedAt: new Date(at) })
          }
    }),
    deletePending: async ({ postId, platform }) =>
      (await delegate().deleteMany({
        where: { postId, platform, status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: null }
      })).count === 1,
    listForPost: async (postId) =>
      (await delegate().findMany({ where: { postId, deliveryProvider: 'REMINDER' }, select: reminderRowSelect }))
        .map(toReminderRow),
    // Candidates through the PlatformPublish (status, updatedAt) index: rows
    // finished recently; then the post must still wait with every selected
    // platform final.
    listSettleablePosts: async ({ finishedSince, limit }) => rawQuery<Array<{ postId: string; userId: string }>>(Prisma.sql`
      WITH candidates AS (
        SELECT DISTINCT pp."postId" AS "id" FROM "PlatformPublish" pp
        WHERE pp."status" IN ('PUBLISHED', 'FAILED') AND pp."updatedAt" >= ${utc(finishedSince)}
          AND pp."deliveryProvider" = 'REMINDER'
      )
      SELECT p."id" AS "postId", p."userId"
      FROM "Post" p
      JOIN candidates c ON c."id" = p."id"
      WHERE p."status" IN ('QUEUED', 'PUBLISHING') AND p."publishProvider" = 'REMINDER'
        AND NOT EXISTS (
          SELECT 1 FROM unnest(p."selectedPlatforms") AS selected(platform)
          WHERE NOT EXISTS (
            SELECT 1 FROM "PlatformPublish" pp
            WHERE pp."postId" = p."id" AND pp."platform" = selected.platform
              AND pp."status" IN ('PUBLISHED', 'FAILED')))
      ORDER BY p."id"
      LIMIT ${limit}`)
  };
};

// Rows of posts sent by the in-process publisher (no publishProvider) only;
// PostProxy rows are PENDING rows of POSTPROXY posts and never match.
const createPrismaInProcessPublishStore = (prisma: PrismaPlatformPublishClient): InProcessPublishStore => {
  const delegate = (): InProcessPlatformPublishDelegate => {
    const { createMany, findMany, updateMany } = prisma.platformPublish as unknown as Partial<InProcessPlatformPublishDelegate>;
    if (!createMany || !findMany || !updateMany) {
      throw new Error('In-process result checks require the full platform publish delegate');
    }
    return { createMany, findMany, updateMany };
  };
  const updated = async (args: Parameters<InProcessPlatformPublishDelegate['updateMany']>[0]) =>
    (await delegate().updateMany(args)).count === 1;
  // A row only this store writes: PUBLISHING, never PostProxy's PENDING.
  const waiting = (postId: string, platform: RecordedPlatformPublish['platform'], providerPostId: string | null) =>
    ({ postId, platform, status: 'PUBLISHING' as const, providerPostId, deliveryProvider: null });
  return {
    markAccepted: async ({ postId, platform, providerPostId, acceptedAt, nextCheckAt }) => {
      const created = await delegate().createMany({
        data: [{
          postId, platform, status: 'PUBLISHING', providerPostId,
          providerAcceptedAt: new Date(acceptedAt), providerNextAttemptAt: new Date(nextCheckAt)
        }],
        skipDuplicates: true
      });
      if (created.count === 1) return true;
      return updated({
        where: waiting(postId, platform, null),
        data: {
          providerPostId, providerAcceptedAt: new Date(acceptedAt),
          providerNextAttemptAt: new Date(nextCheckAt), providerAttempts: 0
        }
      });
    },
    // A range of the (status, providerNextAttemptAt) index.
    listDueChecks: async ({ now, limit }) =>
      (await delegate().findMany({
        where: {
          status: 'PUBLISHING', providerPostId: { not: null }, providerNextAttemptAt: { lte: new Date(now) },
          deliveryProvider: null, post: { status: 'PUBLISHING', publishProvider: null }
        },
        orderBy: { providerNextAttemptAt: 'asc' },
        take: limit,
        select: {
          postId: true, platform: true, providerPostId: true, providerAttempts: true,
          providerAcceptedAt: true, providerNextAttemptAt: true, post: { select: { userId: true } }
        }
      })).flatMap((row): InProcessPendingRow[] => row.providerPostId
        ? [{
            postId: row.postId, userId: row.post.userId, platform: row.platform,
            providerPostId: row.providerPostId, providerAttempts: row.providerAttempts,
            ...(row.providerAcceptedAt ? { providerAcceptedAt: row.providerAcceptedAt.toISOString() } : {}),
            ...(row.providerNextAttemptAt ? { providerNextAttemptAt: row.providerNextAttemptAt.toISOString() } : {})
          }]
        : []),
    scheduleCheck: ({ postId, platform, providerPostId, attempts, nextCheckAt, lastError }) => {
      const error = sanitizeProviderLastError(lastError);
      return updated({
        where: waiting(postId, platform, providerPostId),
        data: {
          providerAttempts: attempts, providerNextAttemptAt: new Date(nextCheckAt),
          ...(error ? { providerLastError: error } : {})
        }
      });
    },
    complete: ({ postId, platform, providerPostId, outcome, lastError, refundable }) => {
      const error = sanitizeProviderLastError(lastError);
      return updated({
        where: waiting(postId, platform, providerPostId),
        data: {
          status: outcome.status,
          ...(outcome.status === 'PUBLISHED'
            ? {
                externalPostId: outcome.externalPostId ?? null,
                deliveryOutcome: outcome.deliveryOutcome,
                publishedAt: new Date(outcome.publishedAt),
                errorMessage: null
              }
            : { errorMessage: outcome.errorMessage, ...(refundable ? { providerRefundable: true as const } : {}) }),
          providerNextAttemptAt: null,
          ...(error ? { providerLastError: error } : {})
        }
      });
    },
    failUnconfirmed: async ({ postId, platform, errorMessage, lastError }) => {
      const error = sanitizeProviderLastError(lastError);
      const created = await delegate().createMany({
        data: [{ postId, platform, status: 'FAILED', errorMessage, ...(error ? { providerLastError: error } : {}) }],
        skipDuplicates: true
      });
      if (created.count === 1) return true;
      return updated({
        where: waiting(postId, platform, null),
        data: { status: 'FAILED', errorMessage, providerNextAttemptAt: null, ...(error ? { providerLastError: error } : {}) }
      });
    }
  };
};

const toRecordedResult = (
  input: RecordPlatformPublishResultsInput
): RecordedPlatformPublish[] =>
  input.results.map((result) => {
    if (result.status === 'PUBLISHED') {
      return {
        postId: input.postId,
        platform: result.platform,
        status: result.status,
        ...(result.externalPostId ? { externalPostId: result.externalPostId } : {}),
        ...(result.providerPostId ? { providerPostId: result.providerPostId } : {}),
        deliveryOutcome: result.deliveryOutcome,
        publishedAt: result.publishedAt,
        views: 0,
        likes: 0
      };
    }

    return {
      postId: input.postId,
      platform: result.platform,
      status: result.status,
      errorMessage: result.errorMessage,
      views: 0,
      likes: 0
    };
  });

const toUpsertArgs = (result: RecordedPlatformPublish): PlatformPublishUpsertArgs => {
  const publishedAt = result.publishedAt ? new Date(result.publishedAt) : null;
  const externalPostId = result.externalPostId ?? null;
  const providerPostId = result.providerPostId ?? null;
  const deliveryOutcome = result.deliveryOutcome ?? null;
  const errorMessage = result.errorMessage ?? null;

  return {
    where: {
      postId_platform: {
        postId: result.postId,
        platform: result.platform
      }
    },
    update: {
      status: result.status,
      externalPostId,
      providerPostId,
      deliveryOutcome,
      errorMessage,
      publishedAt
    },
    create: {
      postId: result.postId,
      platform: result.platform,
      status: result.status,
      externalPostId,
      providerPostId,
      deliveryOutcome,
      errorMessage,
      publishedAt,
      views: 0,
      likes: 0
    }
  };
};

const toRecordedRow = (
  row: Awaited<ReturnType<PlatformPublishDelegate['findMany']>>[number]
): RecordedPlatformPublish => ({
  postId: row.postId,
  platform: row.platform,
  status: row.status,
  ...(row.externalPostId ? { externalPostId: row.externalPostId } : {}),
  ...(row.providerPostId ? { providerPostId: row.providerPostId } : {}),
  ...(row.deliveryOutcome ? { deliveryOutcome: row.deliveryOutcome } : {}),
  ...(row.errorMessage ? { errorMessage: row.errorMessage } : {}),
  ...(row.publishedAt ? { publishedAt: row.publishedAt.toISOString() } : {}),
  views: row.views,
  likes: row.likes,
  ...(row.deliveryProvider === 'REMINDER'
    ? {
        reminder: {
          ...(row.memberNotifiedAt ? { notifiedAt: row.memberNotifiedAt.toISOString() } : {}),
          ...(row.memberConfirmedAt ? { confirmedAt: row.memberConfirmedAt.toISOString() } : {}),
          ...(isReminderMemberResult(row.memberResult) ? { result: row.memberResult } : {})
        }
      }
    : {}),
  ...(isFirstCommentState(row.firstCommentState) ? { firstCommentState: row.firstCommentState } : {})
});

export const createPrismaPlatformPublishRepository = ({
  prisma
}: {
  prisma: PrismaPlatformPublishClient;
}): ReadablePlatformPublishStore => ({
  provider: createPrismaProviderPublishStore(prisma),
  inProcess: createPrismaInProcessPublishStore(prisma),
  reminder: createPrismaReminderPublishStore(prisma),
  firstComment: createPrismaFirstCommentCheckStore(prisma.platformPublish),
  recordResults: async (input) => {
    const records = toRecordedResult(input);

    await Promise.all(records.map((record) => prisma.platformPublish.upsert(toUpsertArgs(record))));

    return records;
  },
  listForPostIds: async (postIds) => {
    if (postIds.length === 0) {
      return [];
    }

    const rows = await prisma.platformPublish.findMany({
      where: { postId: { in: postIds } },
      orderBy: [{ postId: 'asc' }, { platform: 'asc' }]
    });

    return rows.map(toRecordedRow);
  }
});
