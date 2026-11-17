import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';

import { postMediaCutoff } from './postMediaRetention.js';
import { createPrismaPostRepository, type PrismaPostClient } from './prismaPostRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Post media retention DB tests require the dedicated loopback fixture on port 55441');
  }
}

const dayMs = 24 * 60 * 60 * 1000;

// Other suites share this database and the candidate read is global, so the
// checks only look at this fixture's owners.
describe.skipIf(!databaseUrl).sequential('post media retention on real PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } } });
  const repository = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const seller = `media-fixture-${randomUUID()}`;
  const deleting = `media-fixture-deleting-${randomUUID()}`;
  const finishedBefore = postMediaCutoff(new Date()).toISOString();
  const ids: Record<string, string> = {};
  const key = (owner: string, upload: string, file = 'clip.mp4') => `uploads/${owner}/${upload}/${file}`;

  const createPost = async (name: string, owner: string, status: 'QUEUED' | 'PUBLISHING' | 'PUBLISHED' | 'PARTIAL_PUBLISHED' | 'FAILED',
    finishedDaysAgo: number, video: string, cover?: string) => {
    const post = await prisma.post.create({
      data: {
        userId: owner, caption: `Media fixture ${name}`, videoS3Key: key(owner, video),
        ...(cover ? { coverImageS3Key: key(owner, cover, 'cover.jpg') } : {}),
        selectedPlatforms: ['TIKTOK'], status
      }
    });
    // updatedAt is when the post reached its status; Prisma always sets it to now.
    await prisma.$executeRaw`UPDATE "Post" SET "updatedAt" = ${new Date(Date.now() - finishedDaysAgo * dayMs)} WHERE "id" = ${post.id}`;
    ids[name] = post.id;
  };

  const listMine = async () => (await repository.listExpiredMedia!({ finishedBefore, limit: 500 }))
    .filter((candidate) => candidate.userId === seller || candidate.userId === deleting);

  beforeAll(async () => {
    for (const owner of [seller, deleting]) {
      await prisma.user.create({ data: { id: owner, firebaseUid: owner, email: `${owner}@example.test` } });
    }
    await prisma.managedUploadOwner.create({ data: { ownerId: deleting, status: 'DELETING' } });
    await createPost('oldPublished', seller, 'PUBLISHED', 9, 'old', 'old-cover');
    await createPost('oldFailed', seller, 'FAILED', 8, 'failed');
    await createPost('oldPartial', seller, 'PARTIAL_PUBLISHED', 8, 'partial');
    await createPost('recent', seller, 'PUBLISHED', 6, 'recent');
    await createPost('queuedLongAgo', seller, 'QUEUED', 20, 'queued');
    await createPost('publishing', seller, 'PUBLISHING', 20, 'sending');
    // One upload, one post per channel: TikTok sent long ago, YouTube still scheduled.
    await createPost('sharedSent', seller, 'PUBLISHED', 10, 'shared');
    await createPost('sharedScheduled', seller, 'QUEUED', 10, 'shared');
    // A cover used as another finished post's cover keeps that post's timing too.
    await createPost('coverOld', seller, 'PUBLISHED', 10, 'cover-old-video', 'shared-cover');
    await createPost('coverRecent', seller, 'PUBLISHED', 2, 'cover-recent-video', 'shared-cover');
    await createPost('deletingOwner', deleting, 'PUBLISHED', 30, 'deleting');
  });

  afterAll(async () => {
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: [seller, deleting] } } });
    await prisma.user.deleteMany({ where: { id: { in: [seller, deleting] } } });
    await prisma.$disconnect();
  });

  it('lists only finished posts past the cutoff whose files no waiting or recent post still uses', async () => {
    const mine = await listMine();

    expect(mine.map((candidate) => candidate.postId).sort()).toEqual(
      [ids.oldPublished, ids.oldFailed, ids.oldPartial].sort()
    );
    expect(mine.find((candidate) => candidate.postId === ids.oldPublished)?.storageKeys.sort())
      .toEqual([key(seller, 'old'), key(seller, 'old-cover', 'cover.jpg')].sort());
    expect(mine.find((candidate) => candidate.postId === ids.oldFailed)?.storageKeys).toEqual([key(seller, 'failed')]);
  });

  it('claims once, marks the post, and a release undoes only its own claim', async () => {
    const deletedAt = new Date().toISOString();

    await expect(repository.claimExpiredMedia!({ postId: ids.oldPublished!, userId: seller, finishedBefore, deletedAt })).resolves.toBe(true);
    await expect(repository.claimExpiredMedia!({ postId: ids.oldPublished!, userId: seller, finishedBefore, deletedAt })).resolves.toBe(false);
    expect((await repository.findOwned({ postId: ids.oldPublished!, userId: seller }))?.mediaDeletedAt).toBe(deletedAt);
    // updatedAt stays the finish time.
    const row = await prisma.post.findUniqueOrThrow({ where: { id: ids.oldPublished! } });
    expect(Date.now() - row.updatedAt.getTime()).toBeGreaterThan(8 * dayMs);

    await repository.releaseExpiredMediaClaim!({ postId: ids.oldPublished!, deletedAt: new Date(Date.now() - 1).toISOString() });
    expect((await repository.findOwned({ postId: ids.oldPublished!, userId: seller }))?.mediaDeletedAt).toBe(deletedAt);
    await repository.releaseExpiredMediaClaim!({ postId: ids.oldPublished!, deletedAt });
    expect((await repository.findOwned({ postId: ids.oldPublished!, userId: seller }))?.mediaDeletedAt).toBeUndefined();
  });

  it('refuses claims for posts whose files are still needed, waiting posts and owners being deleted', async () => {
    const deletedAt = new Date().toISOString();
    for (const name of ['recent', 'queuedLongAgo', 'publishing', 'sharedSent', 'coverOld']) {
      await expect(repository.claimExpiredMedia!({ postId: ids[name]!, userId: seller, finishedBefore, deletedAt }), name).resolves.toBe(false);
    }
    await expect(repository.claimExpiredMedia!({ postId: ids.deletingOwner!, userId: deleting, finishedBefore, deletedAt })).resolves.toBe(false);
    // The claim is owner-scoped.
    await expect(repository.claimExpiredMedia!({ postId: ids.oldFailed!, userId: deleting, finishedBefore, deletedAt })).resolves.toBe(false);
  });

  it('frees a shared file once every post using it has finished before the cutoff', async () => {
    await prisma.post.update({ where: { id: ids.sharedScheduled! }, data: { status: 'PUBLISHED' } });
    await prisma.$executeRaw`UPDATE "Post" SET "updatedAt" = ${new Date(Date.now() - 8 * dayMs)} WHERE "id" = ${ids.sharedScheduled!}`;

    const mine = await listMine();

    expect(mine.map((candidate) => candidate.postId)).toEqual(expect.arrayContaining([ids.sharedSent, ids.sharedScheduled]));
    expect(mine.map((candidate) => candidate.postId)).not.toContain(ids.coverOld);
  });

  it('reports a deleted file for a new post of the same owner only', async () => {
    const deletedAt = new Date().toISOString();
    await expect(repository.claimExpiredMedia!({ postId: ids.oldFailed!, userId: seller, finishedBefore, deletedAt })).resolves.toBe(true);

    await expect(repository.hasDeletedMedia!({ userId: seller, storageKeys: [key(seller, 'failed')] })).resolves.toBe(true);
    await expect(repository.hasDeletedMedia!({ userId: seller, storageKeys: [key(seller, 'other'), key(seller, 'failed')] })).resolves.toBe(true);
    await expect(repository.hasDeletedMedia!({ userId: seller, storageKeys: [key(seller, 'recent')] })).resolves.toBe(false);
    await expect(repository.hasDeletedMedia!({ userId: deleting, storageKeys: [key(seller, 'failed')] })).resolves.toBe(false);
    expect((await listMine()).map((candidate) => candidate.postId)).not.toContain(ids.oldFailed);
  });
});
