import { Prisma } from '@prisma/client';

import {
  sanitizeProviderLastError,
  type ExpectedProviderPostId,
  type ProviderPublishRow,
  type ProviderPublishStore,
  type ReadablePlatformPublishStore,
  type RecordPlatformPublishResultsInput,
  type RecordedPlatformPublish
} from './platformPublishStore.js';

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
    }>
  >;
};

type ProviderRowSelect = {
  postId: true; platform: true; status: true; providerPostId: true; providerAttempts: true;
  providerNextAttemptAt: true; providerAcceptedAt: true; providerGeneration: true;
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
  providerGeneration: number;
  post: { userId: string };
};

type ProviderRowWhere = {
  postId?: string;
  platform?: RecordedPlatformPublish['platform'];
  status?: 'PENDING';
  providerPostId?: string | null | { not: null };
  providerGeneration?: number;
  providerNextAttemptAt?: { lte: Date };
  post?: {
    status?: 'QUEUED';
    publishProvider: 'POSTPROXY';
    scheduledAt?: { gt: Date };
    userId?: { gt: string };
  };
};

// PostProxy outbox access (SOCIAL_PUBLISHER=postproxy). Optional so the
// legacy test doubles above still fit.
type ProviderPlatformPublishDelegate = {
  createMany: (args: {
    data: Array<{ postId: string; platform: RecordedPlatformPublish['platform']; status: 'PENDING'; providerNextAttemptAt: Date }>;
    skipDuplicates: true;
  }) => Promise<{ count: number }>;
  findMany: (args: {
    where: ProviderRowWhere;
    orderBy?: { providerNextAttemptAt: 'asc' } | { post: { userId: 'asc' } };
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
      providerLastError?: string | null;
      providerGeneration?: { increment: 1 };
    };
  }) => Promise<{ count: number }>;
  deleteMany: (args: { where: ProviderRowWhere }) => Promise<{ count: number }>;
};

export type PrismaPlatformPublishClient = {
  platformPublish: PlatformPublishDelegate & Partial<ProviderPlatformPublishDelegate>;
  $queryRaw?: <T = unknown>(query: Prisma.Sql) => Promise<T>;
};

const providerRowSelect: ProviderRowSelect = {
  postId: true, platform: true, status: true, providerPostId: true, providerAttempts: true,
  providerNextAttemptAt: true, providerAcceptedAt: true, providerGeneration: true,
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
  providerGeneration: row.providerGeneration
});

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
  const listDue = async ({ now, limit }: { now: string; limit: number }, accepted: boolean) =>
    (await delegate().findMany({
      where: {
        status: 'PENDING',
        providerPostId: accepted ? { not: null } : null,
        providerNextAttemptAt: { lte: new Date(now) },
        // The outbox sends only for posts still waiting to be handed over.
        post: accepted ? { publishProvider: 'POSTPROXY' } : { status: 'QUEUED', publishProvider: 'POSTPROXY' }
      },
      orderBy: { providerNextAttemptAt: 'asc' },
      take: limit,
      select: providerRowSelect
    })).map(toProviderRow);

  return {
    ensurePending: async ({ postId, platforms, nextAttemptAt }) => {
      await delegate().createMany({
        data: [...new Set(platforms)].map((platform) => ({
          postId, platform, status: 'PENDING', providerNextAttemptAt: new Date(nextAttemptAt)
        })),
        skipDuplicates: true
      });
    },
    listOutbox: (input) => listDue(input, false),
    listResultChecks: (input) => listDue(input, true),
    findByProviderPostId: async (providerPostId) => {
      // PostPeer rows keep their own provider ids; never match one of them.
      const row = await delegate().findFirst({
        where: { providerPostId, post: { publishProvider: 'POSTPROXY' } }, select: providerRowSelect
      });
      return row ? toProviderRow(row) : undefined;
    },
    listForPost: async (postId) =>
      (await delegate().findMany({ where: { postId }, select: providerRowSelect })).map(toProviderRow),
    markAccepted: ({ postId, platform, generation, providerPostId, acceptedAt, nextCheckAt }) => updated({
      where: { postId, platform, status: 'PENDING', providerPostId: null, providerGeneration: generation },
      data: {
        providerPostId, providerAcceptedAt: new Date(acceptedAt),
        providerNextAttemptAt: new Date(nextCheckAt), providerLastError: null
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
    scheduleResultCheck: ({ postId, platform, providerPostId, nextCheckAt, lastError }) => {
      const error = sanitizeProviderLastError(lastError);
      return updated({
        where: { postId, platform, status: 'PENDING', providerPostId },
        data: {
          ...(nextCheckAt ? { providerNextAttemptAt: new Date(nextCheckAt) } : {}),
          ...(error ? { providerLastError: error } : {})
        }
      });
    },
    complete: ({ postId, platform, expectedProviderPostId, outcome, lastError }) => {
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
                errorMessage: null
              }
            : { errorMessage: outcome.errorMessage }),
          providerNextAttemptAt: null,
          ...(error ? { providerLastError: error } : {})
        }
      });
    },
    deletePending: async ({ postId, platform, expectedProviderPostId }) =>
      (await delegate().deleteMany({
        where: { postId, platform, status: 'PENDING', ...expectedProviderPostIdWhere({ expectedProviderPostId }) }
      })).count === 1,
    requeue: ({ postId, platform, expectedProviderPostId, nextAttemptAt }) => updated({
      where: { postId, platform, status: 'PENDING', providerPostId: expectedProviderPostId },
      data: {
        providerPostId: null, providerAcceptedAt: null, providerAttempts: 0,
        providerNextAttemptAt: new Date(nextAttemptAt), providerGeneration: { increment: 1 }
      }
    }),
    listScheduledRows: async ({ now, limit, afterUserId }) =>
      (await delegate().findMany({
        where: {
          status: 'PENDING',
          post: {
            status: 'QUEUED', publishProvider: 'POSTPROXY', scheduledAt: { gt: new Date(now) },
            ...(afterUserId !== undefined ? { userId: { gt: afterUserId } } : {})
          }
        },
        orderBy: { post: { userId: 'asc' } },
        take: limit,
        select: providerRowSelect
      })).map(toProviderRow),
    listSettleablePosts: async ({ limit }) => {
      if (!prisma.$queryRaw) throw new Error('PostProxy result recovery requires raw queries');
      // QUEUED PostProxy posts whose every selected platform has a final row.
      // The (status, scheduledAt, id) index bounds the scan to queued posts.
      return prisma.$queryRaw<Array<{ postId: string; userId: string }>>(Prisma.sql`
        SELECT p."id" AS "postId", p."userId"
        FROM "Post" p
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
  likes: row.likes
});

export const createPrismaPlatformPublishRepository = ({
  prisma
}: {
  prisma: PrismaPlatformPublishClient;
}): ReadablePlatformPublishStore => ({
  provider: createPrismaProviderPublishStore(prisma),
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
