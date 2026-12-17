import type { Platform } from '../posts/postStore.js';
import {
  isFirstCommentState,
  type FirstCommentCheckRow,
  type FirstCommentCheckStore,
  type FirstCommentState
} from './firstCommentCheckStore.js';
import type { RecordedPlatformPublish } from './platformPublishStore.js';

// First comment checks (firstCommentCheckStore.ts) on PlatformPublish. Only
// the shapes used below.
const firstCommentRowSelect = {
  postId: true, platform: true, status: true, providerPostId: true, providerAcceptedAt: true, publishedAt: true,
  deliveryProvider: true, firstCommentState: true, firstCommentCheckAt: true, firstCommentChecks: true,
  firstCommentProviderId: true, post: { select: { userId: true } }
} as const;

type FirstCommentRowRecord = {
  postId: string;
  platform: Platform;
  status: RecordedPlatformPublish['status'];
  providerPostId: string | null;
  providerAcceptedAt: Date | null;
  publishedAt: Date | null;
  deliveryProvider: string | null;
  firstCommentState: string | null;
  firstCommentCheckAt: Date | null;
  firstCommentChecks: number;
  firstCommentProviderId: string | null;
  post: { userId: string };
};

type FirstCommentRowWhere = {
  postId?: string;
  platform?: Platform;
  firstCommentCheckAt: Date | { lte: Date };
};

export type FirstCommentPlatformPublishDelegate = {
  findMany: (args: {
    where: FirstCommentRowWhere;
    orderBy: { firstCommentCheckAt: 'asc' };
    take: number;
    select: typeof firstCommentRowSelect;
  }) => Promise<FirstCommentRowRecord[]>;
  updateMany: (args: {
    where: FirstCommentRowWhere;
    data: {
      firstCommentState?: FirstCommentState;
      firstCommentCheckAt: Date | null;
      firstCommentChecks?: number;
      firstCommentProviderId?: string;
      firstCommentUpdatedAt?: Date;
    };
  }) => Promise<{ count: number }>;
};

const toFirstCommentRow = (row: FirstCommentRowRecord): FirstCommentCheckRow | undefined => {
  if (!row.firstCommentCheckAt) return undefined;
  return {
    postId: row.postId,
    userId: row.post.userId,
    platform: row.platform,
    status: row.status,
    ...(row.providerPostId ? { providerPostId: row.providerPostId } : {}),
    ...(row.providerAcceptedAt ? { providerAcceptedAt: row.providerAcceptedAt.toISOString() } : {}),
    ...(row.publishedAt ? { publishedAt: row.publishedAt.toISOString() } : {}),
    ...(row.deliveryProvider ? { deliveryProvider: row.deliveryProvider } : {}),
    // An unknown stored state is stopped by the checker.
    state: isFirstCommentState(row.firstCommentState) ? row.firstCommentState : 'UNCHECKED',
    checkAt: row.firstCommentCheckAt.toISOString(),
    checks: row.firstCommentChecks,
    ...(row.firstCommentProviderId ? { commentId: row.firstCommentProviderId } : {})
  };
};

export const createPrismaFirstCommentCheckStore = (
  platformPublish: unknown
): FirstCommentCheckStore => {
  const delegate = (): FirstCommentPlatformPublishDelegate => {
    const { findMany, updateMany } = platformPublish as Partial<FirstCommentPlatformPublishDelegate>;
    if (!findMany || !updateMany) throw new Error('First comment checks require the full platform publish delegate');
    return { findMany, updateMany };
  };
  const updated = async (args: Parameters<FirstCommentPlatformPublishDelegate['updateMany']>[0]) =>
    (await delegate().updateMany(args)).count === 1;
  return {
    // A range of the (firstCommentCheckAt) index.
    listDue: async ({ now, limit }) =>
      (await delegate().findMany({
        where: { firstCommentCheckAt: { lte: new Date(now) } },
        orderBy: { firstCommentCheckAt: 'asc' },
        take: limit,
        select: firstCommentRowSelect
      })).flatMap((row) => toFirstCommentRow(row) ?? []),
    claim: ({ postId, platform, expectedCheckAt, leaseUntil }) => updated({
      where: { postId, platform, firstCommentCheckAt: new Date(expectedCheckAt) },
      data: { firstCommentCheckAt: new Date(leaseUntil) }
    }),
    finish: ({ postId, platform, expectedCheckAt, state, checkAt, checks, commentId, now }) => updated({
      where: { postId, platform, firstCommentCheckAt: new Date(expectedCheckAt) },
      data: {
        firstCommentState: state,
        firstCommentCheckAt: checkAt ? new Date(checkAt) : null,
        firstCommentChecks: checks,
        ...(commentId ? { firstCommentProviderId: commentId } : {}),
        firstCommentUpdatedAt: new Date(now)
      }
    })
  };
};
