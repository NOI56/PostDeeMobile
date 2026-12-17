import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';

import {
  createPrismaPlatformPublishRepository,
  type PrismaPlatformPublishClient
} from '../platformPublishes/prismaPlatformPublishRepository.js';
import { createPrismaPostRepository, type PrismaPostClient } from '../posts/prismaPostRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_POSTPROXY_DB_TEST_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55483' ||
      url.pathname !== '/postdee_postproxy_test') {
    throw new Error('First comment check DB tests require the dedicated loopback fixture on port 55483');
  }
}

const minuteMs = 60_000;

// First comment checks (2026-12-18) against real PostgreSQL: the check starts
// in the same write that publishes a PostProxy row, the due list, the lease
// claim and the result write are compare-and-sets, and the state comes back
// with the platform results. Global reads are filtered to this fixture's rows.
describe.skipIf(!databaseUrl).sequential('First comment checks on real PostgreSQL', () => {
  const prisma = new PrismaClient({
    datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55483/postdee_postproxy_test' } }
  });
  const posts = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const platformPublishes = createPrismaPlatformPublishRepository({
    prisma: prisma as unknown as PrismaPlatformPublishClient
  });
  const provider = platformPublishes.provider!;
  const firstComment = platformPublishes.firstComment!;
  const userIds: string[] = [];

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });

  const publishedRow = async () => {
    const userId = `first-comment-fixture-${randomUUID()}`;
    userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    const created = await posts.createWithinMonthlyLimit({
      userId, caption: 'First comment fixture', videoS3Key: `uploads/${userId}/${randomUUID()}/clip.mp4`,
      platforms: ['TIKTOK', 'THREADS'], publishProvider: 'POSTPROXY', monthlyPostUnitLimit: 100,
      now: new Date().toISOString()
    });
    if (!created.ok) throw new Error('Fixture post was refused');
    const postId = created.post.id;
    const providerPostId = `pp-${randomUUID()}`;
    const acceptedAt = new Date(Date.now() - 5 * minuteMs).toISOString();
    await provider.markAccepted({
      postId, platform: 'TIKTOK', generation: 0, providerPostId, acceptedAt,
      nextCheckAt: new Date(Date.now() + minuteMs).toISOString(), dueAt: acceptedAt
    });
    return { userId, postId, providerPostId, acceptedAt };
  };

  it('starts the check with the published result and walks a due row through claim and result', async () => {
    const { userId, postId, providerPostId, acceptedAt } = await publishedRow();
    const publishedAt = new Date(Date.now() - 20 * minuteMs).toISOString();
    const checkAt = new Date(Date.parse(publishedAt) + 15 * minuteMs).toISOString();
    const startedAt = new Date().toISOString();

    expect(await provider.complete({
      postId, platform: 'TIKTOK', expectedProviderPostId: providerPostId,
      outcome: { status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt, firstComment: { checkAt, now: startedAt } }
    })).toBe(true);
    expect(await prisma.platformPublish.findUniqueOrThrow({ where: { postId_platform: { postId, platform: 'TIKTOK' } } }))
      .toMatchObject({
        status: 'PUBLISHED', firstCommentState: 'CHECKING', firstCommentCheckAt: new Date(checkAt),
        firstCommentChecks: 0, firstCommentProviderId: null, firstCommentUpdatedAt: new Date(startedAt)
      });

    const mine = async (now: string) =>
      (await firstComment.listDue({ now, limit: 1000 })).filter((row) => row.postId === postId);
    expect(await mine(new Date(Date.parse(checkAt) - 1).toISOString())).toEqual([]);
    const [due] = await mine(new Date().toISOString());
    expect(due).toEqual({
      postId, userId, platform: 'TIKTOK', status: 'PUBLISHED', providerPostId, providerAcceptedAt: acceptedAt,
      publishedAt, state: 'CHECKING', checkAt, checks: 0
    });

    const leaseUntil = new Date(Date.now() + 10 * minuteMs).toISOString();
    const claim = { postId, platform: 'TIKTOK' as const, expectedCheckAt: checkAt, leaseUntil };
    const claims = await Promise.all([firstComment.claim(claim), firstComment.claim(claim)]);
    expect(claims.filter(Boolean)).toHaveLength(1);
    // Leased: no longer due.
    expect(await mine(new Date().toISOString())).toEqual([]);

    const result = {
      postId, platform: 'TIKTOK' as const, state: 'PIN_REQUESTED' as const, checks: 1, commentId: 'cmt_1',
      checkAt: new Date(Date.now() + 10 * minuteMs + 1).toISOString(), now: new Date().toISOString()
    };
    expect(await firstComment.finish({ ...result, expectedCheckAt: checkAt })).toBe(false);
    expect(await firstComment.finish({ ...result, expectedCheckAt: leaseUntil })).toBe(true);
    expect(await prisma.platformPublish.findUniqueOrThrow({ where: { postId_platform: { postId, platform: 'TIKTOK' } } }))
      .toMatchObject({
        firstCommentState: 'PIN_REQUESTED', firstCommentCheckAt: new Date(result.checkAt), firstCommentChecks: 1,
        firstCommentProviderId: 'cmt_1', firstCommentUpdatedAt: new Date(result.now)
      });

    // A final result clears the check time and keeps the comment id.
    expect(await firstComment.finish({
      postId, platform: 'TIKTOK', expectedCheckAt: result.checkAt, state: 'PINNED', checks: 1, now: new Date().toISOString()
    })).toBe(true);
    const finalRow = await prisma.platformPublish.findUniqueOrThrow({ where: { postId_platform: { postId, platform: 'TIKTOK' } } });
    expect(finalRow).toMatchObject({ firstCommentState: 'PINNED', firstCommentCheckAt: null, firstCommentProviderId: 'cmt_1' });
    expect(await mine('2999-01-01T00:00:00.000Z')).toEqual([]);

    const results = await platformPublishes.listForPostIds([postId]);
    expect(results.find((row) => row.platform === 'TIKTOK')).toMatchObject({ status: 'PUBLISHED', firstCommentState: 'PINNED' });
    expect(results.find((row) => row.platform === 'THREADS')?.firstCommentState).toBeUndefined();
  });

  it('starts nothing for a published row without a first comment, and goes with the account', async () => {
    const { userId, postId, providerPostId } = await publishedRow();
    await provider.complete({
      postId, platform: 'TIKTOK', expectedProviderPostId: providerPostId,
      outcome: { status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: new Date().toISOString() }
    });
    expect(await prisma.platformPublish.findUniqueOrThrow({ where: { postId_platform: { postId, platform: 'TIKTOK' } } }))
      .toMatchObject({ firstCommentState: null, firstCommentCheckAt: null, firstCommentChecks: 0 });

    await prisma.user.delete({ where: { id: userId } });
    expect(await prisma.platformPublish.count({ where: { postId } })).toBe(0);
  });
});
