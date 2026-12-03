import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';

import { releasedPostMediaCutoff } from '../posts/postMediaRetention.js';
import { createPrismaPostRepository, type PrismaPostClient } from '../posts/prismaPostRepository.js';
import { createPrismaUnusedUploadRelease } from './unusedUploadRelease.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Unused upload release DB tests require the dedicated loopback fixture on port 55441');
  }
}

const hourMs = 60 * 60 * 1000;

// Other suites share this database. The fixture's uploads completed in 2001
// and the cutoff is in 2002, so only this fixture's sessions qualify, and the
// cursor row has a name of its own.
describe.skipIf(!databaseUrl).sequential('releasing unused completed uploads on real PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } } });
  const jobName = `unused-upload-release-test-${randomUUID()}`;
  const release = createPrismaUnusedUploadRelease(prisma as unknown as Parameters<typeof createPrismaUnusedUploadRelease>[0], { jobName });
  const posts = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const seller = `unused-upload-${randomUUID()}`;
  const deleting = `unused-upload-deleting-${randomUUID()}`;
  const owners = [seller, deleting];
  const completedBefore = '2002-01-01T00:00:00.000Z';
  const key = (owner: string, upload: string, file = 'clip.mp4') => `uploads/${owner}/${upload}/${file}`;
  let minute = 0;

  // A finished upload of `owner`, completed in 2001 unless `completedAt`.
  const completedUpload = async (owner: string, upload: string, file = 'clip.mp4', completedAt?: Date) => {
    minute += 1;
    const id = randomUUID();
    await prisma.managedUploadSession.create({
      data: {
        id, ownerId: owner, storageUploadId: `r2-${id}`, videoS3Key: key(owner, upload, file), fileName: file,
        contentType: file.endsWith('.jpg') ? 'image/jpeg' : 'video/mp4', sizeBytes: 10, partSizeBytes: 10, partCount: 1,
        status: 'COMPLETED', expiresAt: new Date('2001-06-02T00:00:00.000Z'),
        completedAt: completedAt ?? new Date(Date.parse('2001-06-01T00:00:00.000Z') + minute * 60_000)
      }
    });
    return key(owner, upload, file);
  };
  const releasedKeys = async (owner: string) => (await prisma.releasedPostMedia.findMany({
    where: { userId: owner }, orderBy: { storageKey: 'asc' }
  })).map((row) => row.storageKey);

  beforeAll(async () => {
    for (const owner of owners) {
      await prisma.user.create({ data: { id: owner, firebaseUid: owner, email: `${owner}@example.test` } });
    }
    await prisma.managedUploadOwner.create({ data: { ownerId: seller, status: 'ACTIVE' } });
    await prisma.managedUploadOwner.create({ data: { ownerId: deleting, status: 'DELETING' } });
  });

  afterAll(async () => {
    await prisma.backgroundJobCursor.deleteMany({ where: { name: jobName } });
    await prisma.managedUploadSession.deleteMany({ where: { ownerId: { in: owners } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: owners } } });
    await prisma.user.deleteMany({ where: { id: { in: owners } } });
    await prisma.$disconnect();
  });

  it('releases only files no post, store-link image or earlier record names, once, and resumes after the cursor', async () => {
    const unused = await completedUpload(seller, 'unused');
    const unusedFrame = await completedUpload(seller, 'frame', 'frame.jpg');
    const video = await completedUpload(seller, 'video');
    const platformCopy = await completedUpload(seller, 'copy');
    const cover = await completedUpload(seller, 'cover', 'cover.jpg');
    const thumbnail = await completedUpload(seller, 'thumb', 'postdee-thumbnail.jpg');
    const finishedPostVideo = await completedUpload(seller, 'sent');
    const storeImage = await completedUpload(seller, 'store', 'store.png');
    const alreadyReleased = await completedUpload(seller, 'released');
    const ofDeletingOwner = await completedUpload(deleting, 'gone');
    const recent = await completedUpload(seller, 'recent', 'clip.mp4', new Date('2026-12-01T00:00:00.000Z'));

    await prisma.post.create({ data: {
      userId: seller, caption: 'Waiting', videoS3Key: video, coverImageS3Key: cover, thumbnailS3Key: thumbnail,
      platformVideoS3Keys: { FACEBOOK_REELS: platformCopy }, selectedPlatforms: ['TIKTOK', 'FACEBOOK_REELS'], status: 'QUEUED'
    } });
    await prisma.post.create({ data: {
      userId: seller, caption: 'Sent', videoS3Key: finishedPostVideo, selectedPlatforms: ['TIKTOK'], status: 'PUBLISHED'
    } });
    await prisma.linkInBioImage.create({ data: { id: randomUUID(), userId: seller, slot: 'logo', storageKey: storeImage, sizeBytes: 10 } });
    const earlier = new Date(Date.now() - 3 * hourMs);
    await prisma.releasedPostMedia.create({ data: { id: randomUUID(), userId: seller, storageKey: alreadyReleased, releasedAt: earlier } });

    await expect(release({ completedBefore, limit: 4 })).resolves.toEqual({ checked: 10, released: 2 });
    expect(await releasedKeys(seller)).toEqual([alreadyReleased, unusedFrame, unused].sort());
    // An earlier release keeps its time.
    expect((await prisma.releasedPostMedia.findFirst({ where: { userId: seller, storageKey: alreadyReleased } }))?.releasedAt)
      .toEqual(earlier);
    expect(await releasedKeys(deleting)).toEqual([]);
    expect(recent).toBeDefined();
    expect(ofDeletingOwner).toBeDefined();

    // Each session is looked at once: a second run finds nothing new.
    await expect(release({ completedBefore, limit: 4 })).resolves.toEqual({ checked: 0, released: 0 });
    // A new old-enough upload is picked up after the cursor.
    const later = await completedUpload(seller, 'later');
    await expect(release({ completedBefore, limit: 4 })).resolves.toEqual({ checked: 1, released: 1 });
    expect(await releasedKeys(seller)).toContain(later);
  });

  it('hands the file to the released-file cleanup, which keeps it for a post made in the meantime', async () => {
    const reused = key(seller, 'later');
    await prisma.post.create({ data: {
      userId: seller, caption: 'Posted after all', videoS3Key: reused, selectedPlatforms: ['TIKTOK'], status: 'QUEUED'
    } });
    await prisma.$executeRaw`
      UPDATE "ReleasedPostMedia" SET "releasedAt" = timezone('UTC', ${new Date(Date.now() - 25 * hourMs).toISOString()}::timestamptz)
      WHERE "userId" = ${seller}`;
    const listed = (await posts.listReleasedMedia!({ releasedBefore: releasedPostMediaCutoff(new Date()).toISOString(), limit: 500 }))
      .filter((file) => file.userId === seller);
    const claims: Record<string, string> = {};
    for (const file of listed) {
      claims[file.storageKey] = await posts.claimReleasedMedia!({
        id: file.id, userId: seller, releasedBefore: releasedPostMediaCutoff(new Date()).toISOString(), claimedAt: new Date().toISOString()
      });
    }
    expect(claims).toEqual({
      [key(seller, 'unused')]: 'CLAIMED',
      [key(seller, 'frame', 'frame.jpg')]: 'CLAIMED',
      [key(seller, 'released')]: 'CLAIMED',
      [reused]: 'KEPT'
    });
    // A claimed file is a tombstone: a new post naming it is refused.
    await expect(posts.hasDeletedMedia!({ userId: seller, storageKeys: [key(seller, 'unused')] })).resolves.toBe(true);
    await expect(posts.hasDeletedMedia!({ userId: seller, storageKeys: [reused] })).resolves.toBe(false);
  });
});
