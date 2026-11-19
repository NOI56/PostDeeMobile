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
    finishedDaysAgo: number, video: string, cover?: string, thumbnail?: string, portrait?: string) => {
    const post = await prisma.post.create({
      data: {
        userId: owner, caption: `Media fixture ${name}`, videoS3Key: key(owner, video),
        ...(portrait ? { portraitVideoS3Key: key(owner, portrait) } : {}),
        ...(cover ? { coverImageS3Key: key(owner, cover, 'cover.jpg') } : {}),
        ...(thumbnail ? { thumbnailS3Key: key(owner, thumbnail, 'postdee-thumbnail.jpg') } : {}),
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
    await createPost('oldPublished', seller, 'PUBLISHED', 9, 'old', 'old-cover', 'old-thumb', 'old-portrait');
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
      .toEqual([key(seller, 'old'), key(seller, 'old-portrait'), key(seller, 'old-cover', 'cover.jpg')].sort());
    expect(mine.find((candidate) => candidate.postId === ids.oldFailed)?.storageKeys).toEqual([key(seller, 'failed')]);
    // The thumbnail is never one of the files retention deletes.
    expect(mine.flatMap((candidate) => candidate.storageKeys))
      .not.toContain(key(seller, 'old-thumb', 'postdee-thumbnail.jpg'));
  });

  const listOwed = async (after?: { deletedAt: string; postId: string }) =>
    (await repository.listUnpurgedMedia!({ claimedBefore: new Date(Date.now() + 60_000).toISOString(), limit: 500, after }))
      .filter((owed) => owed.userId === seller);

  it('claims once, marks the post, owes its deletion until recorded, and keeps the finish time', async () => {
    const deletedAt = new Date().toISOString();

    await expect(repository.claimExpiredMedia!({ postId: ids.oldPublished!, userId: seller, finishedBefore, deletedAt })).resolves.toBe(true);
    await expect(repository.claimExpiredMedia!({ postId: ids.oldPublished!, userId: seller, finishedBefore, deletedAt })).resolves.toBe(false);
    expect((await repository.findOwned({ postId: ids.oldPublished!, userId: seller }))?.mediaDeletedAt).toBe(deletedAt);

    // Marked and owed: all publishing files are listed until deletion is recorded.
    expect(await listOwed()).toEqual([{
      postId: ids.oldPublished, userId: seller, deletedAt,
      storageKeys: [key(seller, 'old'), key(seller, 'old-portrait'), key(seller, 'old-cover', 'cover.jpg')]
    }]);
    await expect(repository.hasDeletedMedia!({
      userId: seller, storageKeys: [key(seller, 'old-portrait')]
    })).resolves.toBe(true);
    // Marked during this run (not before claimedBefore): left for the next run.
    expect((await repository.listUnpurgedMedia!({ claimedBefore: deletedAt, limit: 500 }))
      .filter((owed) => owed.userId === seller)).toEqual([]);

    await repository.markMediaPurged!({ postId: ids.oldPublished! });
    expect(await listOwed()).toEqual([]);
    // The mark stays, and updatedAt stays the finish time through both writes.
    expect((await repository.findOwned({ postId: ids.oldPublished!, userId: seller }))?.mediaDeletedAt).toBe(deletedAt);
    const row = await prisma.post.findUniqueOrThrow({ where: { id: ids.oldPublished! } });
    expect(Date.now() - row.updatedAt.getTime()).toBeGreaterThan(8 * dayMs);
    expect(row.mediaPurgedAt).toEqual(expect.any(Date));
    // The thumbnail outlives the deleted video and cover.
    expect(row.thumbnailS3Key).toBe(key(seller, 'old-thumb', 'postdee-thumbnail.jpg'));
    expect((await repository.findOwned({ postId: ids.oldPublished!, userId: seller }))?.thumbnailS3Key)
      .toBe(key(seller, 'old-thumb', 'postdee-thumbnail.jpg'));
  });

  it('pages owed deletions by mark time and id', async () => {
    const first = new Date(Date.now() - 2_000).toISOString();
    const second = new Date(Date.now() - 1_000).toISOString();
    await expect(repository.claimExpiredMedia!({ postId: ids.oldPartial!, userId: seller, finishedBefore, deletedAt: second })).resolves.toBe(true);
    await prisma.$executeRaw`UPDATE "Post" SET "mediaDeletedAt" = timezone('UTC', ${first}::timestamptz), "mediaPurgedAt" = NULL WHERE "id" = ${ids.oldPublished!}`;

    expect((await listOwed()).map((owed) => owed.postId)).toEqual([ids.oldPublished, ids.oldPartial]);
    expect((await listOwed({ deletedAt: first, postId: ids.oldPublished! })).map((owed) => owed.postId)).toEqual([ids.oldPartial]);

    await repository.markMediaPurged!({ postId: ids.oldPublished! });
    await repository.markMediaPurged!({ postId: ids.oldPartial! });
    expect(await listOwed()).toEqual([]);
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

  const newPostInput = (video: string, clientRequestId?: string) => ({
    userId: seller, caption: 'New post', videoS3Key: key(seller, video), platforms: ['TIKTOK' as const],
    monthlyPostUnitLimit: 1_000, now: new Date().toISOString(), ...(clientRequestId ? { clientRequestId } : {})
  });

  it('refuses a new post on a given-up file inside the locked insert, after a replay is answered', async () => {
    // ids.oldFailed was marked by the previous test.
    await expect(repository.createWithinMonthlyLimit(newPostInput('failed')))
      .resolves.toEqual({ ok: false, reason: 'UPLOAD_MEDIA_EXPIRED' });

    const fresh = await repository.createWithinMonthlyLimit(newPostInput('fresh-upload', 'fresh-request'));
    expect(fresh).toMatchObject({ ok: true, created: true });
    // Give up the fresh file too: a replay of the request that made the post
    // is still answered with that post.
    await prisma.$executeRaw`UPDATE "Post" SET "mediaDeletedAt" = timezone('UTC', now()) WHERE "videoS3Key" = ${key(seller, 'fresh-upload')}`;
    await expect(repository.createWithinMonthlyLimit(newPostInput('fresh-upload', 'fresh-request')))
      .resolves.toMatchObject({ ok: true, created: false });
    await expect(repository.createWithinMonthlyLimit(newPostInput('fresh-upload', 'another-request')))
      .resolves.toEqual({ ok: false, reason: 'UPLOAD_MEDIA_EXPIRED' });
  });

  it('stores a thumbnail with a new post and returns it from every read', async () => {
    const thumbnailS3Key = key(seller, 'new-thumb', 'postdee-thumbnail.jpg');
    const created = await repository.createWithinMonthlyLimit({
      ...newPostInput('thumbnail-upload', 'thumbnail-request'), thumbnailS3Key
    });

    expect(created).toMatchObject({ ok: true, created: true, post: { thumbnailS3Key } });
    const postId = created.ok ? created.post.id : '';
    expect((await repository.findOwned({ postId, userId: seller }))?.thumbnailS3Key).toBe(thumbnailS3Key);
    expect((await repository.listPage({ userId: seller, limit: 100 })).posts.find((post) => post.id === postId)?.thumbnailS3Key)
      .toBe(thumbnailS3Key);
    // A retry with another thumbnail is the same intent and replays the post unchanged.
    await expect(repository.createWithinMonthlyLimit({
      ...newPostInput('thumbnail-upload', 'thumbnail-request'), thumbnailS3Key: key(seller, 'other-thumb', 'postdee-thumbnail.jpg')
    })).resolves.toMatchObject({ ok: true, created: false, post: { id: postId, thumbnailS3Key } });
  });

  it('never both marks a file and accepts a new post on it when the two race', async () => {
    const outcomes = { claimed: 0, created: 0, both: 0 };
    for (let round = 0; round < 20; round += 1) {
      const video = `race-${round}`;
      await createPost(`race${round}`, seller, 'PUBLISHED', 9, video);
      const [claim, create] = await Promise.allSettled([
        repository.claimExpiredMedia!({
          postId: ids[`race${round}`]!, userId: seller, finishedBefore, deletedAt: new Date().toISOString()
        }),
        repository.createWithinMonthlyLimit(newPostInput(video))
      ]);
      const claimed = claim.status === 'fulfilled' && claim.value === true;
      const created = create.status === 'fulfilled' && create.value.ok;
      if (claimed) outcomes.claimed += 1;
      if (created) outcomes.created += 1;
      if (claimed && created) outcomes.both += 1;
      // One of the two always goes through.
      expect(claimed || created, `round ${round}`).toBe(true);
    }
    expect(outcomes.both).toBe(0);
  });
});
