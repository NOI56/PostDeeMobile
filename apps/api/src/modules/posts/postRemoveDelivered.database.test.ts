import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';

import { createPrismaPostRepository, type PrismaPostClient } from './prismaPostRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Delivered post removal DB tests require the dedicated loopback fixture on port 55441');
  }
}

// A platform that received the post (PUBLISHED, or FAILED with its unit kept)
// keeps the post and that platform on it: its result and used unit stay.
describe.skipIf(!databaseUrl).sequential('removing delivered posts on real PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } } });
  const repository = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const userId = `delivered-fixture-${randomUUID()}`;
  const runAt = new Date('2026-12-03T09:00:00.000Z');

  const createPost = async (rows: Array<{
    platform: 'TIKTOK' | 'INSTAGRAM_REELS'; status: 'PENDING' | 'PUBLISHED' | 'FAILED'; providerRefundable?: boolean;
  }>) => prisma.post.create({
    data: {
      userId, caption: 'Delivered fixture', videoS3Key: `uploads/${userId}/${randomUUID()}.mp4`,
      selectedPlatforms: ['TIKTOK', 'INSTAGRAM_REELS'], status: 'QUEUED', scheduledAt: runAt, publishProvider: 'POSTPROXY',
      platformPublishes: { create: rows.map((row) => ({ ...row, providerDueAt: runAt })) }
    }
  });

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: userId } });
    await prisma.$disconnect();
  });

  it('keeps a waiting post one platform already published, and its platform on it', async () => {
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    const post = await createPost([{ platform: 'TIKTOK', status: 'PUBLISHED' }, { platform: 'INSTAGRAM_REELS', status: 'PENDING' }]);

    await expect(repository.remove({ postId: post.id, userId })).resolves.toBe(false);
    await expect(repository.removePlatform!({ postId: post.id, userId, platform: 'TIKTOK' })).resolves.toBeUndefined();
    const stored = await prisma.post.findUniqueOrThrow({ where: { id: post.id } });
    expect(stored.selectedPlatforms).toEqual(['TIKTOK', 'INSTAGRAM_REELS']);

    // The platform still waiting may leave.
    await expect(repository.removePlatform!({ postId: post.id, userId, platform: 'INSTAGRAM_REELS' }))
      .resolves.toMatchObject({ platforms: ['TIKTOK'] });
  });

  it('keeps a post whose failed platform kept its unit, and removes one whose failure was refunded', async () => {
    const charged = await createPost([
      { platform: 'TIKTOK', status: 'FAILED', providerRefundable: false }, { platform: 'INSTAGRAM_REELS', status: 'PENDING' }
    ]);
    await expect(repository.remove({ postId: charged.id, userId })).resolves.toBe(false);

    const refunded = await createPost([
      { platform: 'TIKTOK', status: 'FAILED', providerRefundable: true }, { platform: 'INSTAGRAM_REELS', status: 'PENDING' }
    ]);
    await expect(repository.remove({ postId: refunded.id, userId })).resolves.toBe(true);

    const waiting = await createPost([{ platform: 'TIKTOK', status: 'PENDING' }, { platform: 'INSTAGRAM_REELS', status: 'PENDING' }]);
    await expect(repository.remove({ postId: waiting.id, userId })).resolves.toBe(true);
  });
});
