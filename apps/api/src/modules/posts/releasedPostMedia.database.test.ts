import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';

import { releasedPostMediaCutoff } from './postMediaRetention.js';
import { createPrismaPostRepository, type PrismaPostClient } from './prismaPostRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Released post media DB tests require the dedicated loopback fixture on port 55441');
  }
}

const hourMs = 60 * 60 * 1000;

// Other suites share this database and the candidate read is global, so the
// checks only look at this fixture's owners.
describe.skipIf(!databaseUrl).sequential('files of deleted posts on real PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } } });
  const repository = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const seller = `released-fixture-${randomUUID()}`;
  const other = `released-fixture-other-${randomUUID()}`;
  const deleting = `released-fixture-deleting-${randomUUID()}`;
  const owners = [seller, other, deleting];
  const key = (owner: string, upload: string, file = 'clip.mp4') => `uploads/${owner}/${upload}/${file}`;
  const releasedBefore = () => releasedPostMediaCutoff(new Date()).toISOString();

  const waitingPost = async (owner: string, video: string, extra: {
    cover?: string; thumbnail?: string; platformVideoS3Keys?: Record<string, string>; status?: 'QUEUED' | 'PUBLISHED';
  } = {}) => (await prisma.post.create({
    data: {
      userId: owner, caption: 'Released fixture', videoS3Key: key(owner, video),
      ...(extra.cover ? { coverImageS3Key: key(owner, extra.cover, 'cover.jpg') } : {}),
      ...(extra.thumbnail ? { thumbnailS3Key: key(owner, extra.thumbnail, 'postdee-thumbnail.jpg') } : {}),
      ...(extra.platformVideoS3Keys ? { platformVideoS3Keys: Object.fromEntries(
        Object.entries(extra.platformVideoS3Keys).map(([platform, upload]) => [platform, key(owner, upload)])) } : {}),
      selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'], status: extra.status ?? 'QUEUED'
    }
  })).id;

  const releasedRows = (owner: string) => prisma.releasedPostMedia.findMany({
    where: { userId: owner }, orderBy: { storageKey: 'asc' }
  });
  // Moves every release of the owner back past the day of grace.
  const ageReleases = (owner: string, hours = 25) => prisma.$executeRaw`
    UPDATE "ReleasedPostMedia" SET "releasedAt" = timezone('UTC', ${new Date(Date.now() - hours * hourMs).toISOString()}::timestamptz)
    WHERE "userId" = ${owner}`;
  const listMine = async (owner = seller) => (await repository.listReleasedMedia!({ releasedBefore: releasedBefore(), limit: 500 }))
    .filter((file) => file.userId === owner);
  const rowFor = async (owner: string, storageKey: string) =>
    prisma.releasedPostMedia.findUnique({ where: { userId_storageKey: { userId: owner, storageKey } } });

  beforeAll(async () => {
    for (const owner of owners) {
      await prisma.user.create({ data: { id: owner, firebaseUid: owner, email: `${owner}@example.test` } });
    }
  });

  afterAll(async () => {
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: owners } } });
    await prisma.user.deleteMany({ where: { id: { in: owners } } });
    await prisma.$disconnect();
  });

  it('releases every file a deleted waiting post named in the same step, and nothing of a finished post', async () => {
    const postId = await waitingPost(seller, 'clip', {
      cover: 'cover', thumbnail: 'thumb',
      platformVideoS3Keys: { YOUTUBE_SHORTS: 'portrait', FACEBOOK_REELS: 'portrait' }
    });
    const finished = await waitingPost(seller, 'sent', { status: 'PUBLISHED' });

    await expect(repository.remove({ postId: finished, userId: seller })).resolves.toBe(false);
    // Owner-scoped.
    await expect(repository.remove({ postId, userId: other })).resolves.toBe(false);
    await expect(repository.remove({ postId, userId: seller })).resolves.toBe(true);
    await expect(repository.remove({ postId, userId: seller })).resolves.toBe(false);

    expect(await prisma.post.findUnique({ where: { id: postId } })).toBeNull();
    expect((await releasedRows(seller)).map((row) => row.storageKey)).toEqual([
      key(seller, 'clip'), key(seller, 'cover', 'cover.jpg'), key(seller, 'portrait'),
      key(seller, 'thumb', 'postdee-thumbnail.jpg')
    ].sort());
    // Inside the day of grace nothing is listed.
    expect(await listMine()).toEqual([]);
  });

  it('claims files no post names, keeps files a post still names, and never claims twice', async () => {
    // A waiting post still names the black-bar copy (as a platform copy) and
    // a finished post names the cover; the clip and thumbnail are free.
    await waitingPost(seller, 'other-clip', { platformVideoS3Keys: { FACEBOOK_REELS: 'portrait' } });
    await waitingPost(seller, 'other-sent', { status: 'PUBLISHED', cover: 'cover' });
    await ageReleases(seller);

    const listed = await listMine();
    expect(listed.map((file) => file.storageKey).sort()).toEqual([
      key(seller, 'clip'), key(seller, 'cover', 'cover.jpg'), key(seller, 'portrait'),
      key(seller, 'thumb', 'postdee-thumbnail.jpg')
    ].sort());

    const claims: Record<string, string> = {};
    for (const file of listed) {
      claims[file.storageKey] = await repository.claimReleasedMedia!({
        id: file.id, userId: seller, releasedBefore: releasedBefore(), claimedAt: new Date().toISOString()
      });
    }
    expect(claims).toEqual({
      [key(seller, 'clip')]: 'CLAIMED',
      [key(seller, 'thumb', 'postdee-thumbnail.jpg')]: 'CLAIMED',
      [key(seller, 'portrait')]: 'KEPT',
      [key(seller, 'cover', 'cover.jpg')]: 'KEPT'
    });
    // Kept files leave the table: the naming post's lifecycle owns them now.
    expect((await releasedRows(seller)).map((row) => row.storageKey)).toEqual([
      key(seller, 'clip'), key(seller, 'thumb', 'postdee-thumbnail.jpg')
    ]);
    expect(await listMine()).toEqual([]);
    const clip = listed.find((file) => file.storageKey === key(seller, 'clip'))!;
    await expect(repository.claimReleasedMedia!({ id: clip.id, userId: seller, releasedBefore: releasedBefore(), claimedAt: new Date().toISOString() }))
      .resolves.toBe('SKIPPED');
    // Owner-scoped.
    await expect(repository.claimReleasedMedia!({ id: clip.id, userId: other, releasedBefore: releasedBefore(), claimedAt: new Date().toISOString() }))
      .resolves.toBe('SKIPPED');
  });

  const listOwed = async (after?: { claimedAt: string; id: string }) =>
    (await repository.listUnpurgedReleasedMedia!({ claimedBefore: new Date(Date.now() + 60_000).toISOString(), limit: 500, after }))
      .filter((file) => file.userId === seller);

  it('owes claimed deletions until recorded, page by page, and keeps the rows as tombstones', async () => {
    const owed = await listOwed();
    expect(owed.map((file) => file.storageKey).sort()).toEqual([key(seller, 'clip'), key(seller, 'thumb', 'postdee-thumbnail.jpg')]);
    const [first, second] = owed;
    expect(await listOwed({ claimedAt: first!.claimedAt, id: first!.id })).toEqual([second]);
    // Claimed during this run (not before claimedBefore): left for the next run.
    expect((await repository.listUnpurgedReleasedMedia!({ claimedBefore: new Date(Date.parse(first!.claimedAt) - 60_000).toISOString(), limit: 500 }))
      .filter((file) => file.userId === seller)).toEqual([]);

    for (const file of owed) await repository.markReleasedMediaPurged!({ id: file.id });

    expect(await listOwed()).toEqual([]);
    expect((await rowFor(seller, key(seller, 'clip')))?.purgedAt).toEqual(expect.any(Date));
  });

  it('refuses a new post naming a claimed file inside the locked insert, and keeps a claimed file claimed when released again', async () => {
    const input = (video: string) => ({
      userId: seller, caption: 'Again', videoS3Key: key(seller, video), platforms: ['TIKTOK' as const],
      monthlyPostUnitLimit: 1_000, now: new Date().toISOString()
    });

    await expect(repository.hasDeletedMedia!({ userId: seller, storageKeys: [key(seller, 'clip')] })).resolves.toBe(true);
    await expect(repository.hasDeletedMedia!({ userId: other, storageKeys: [key(seller, 'clip')] })).resolves.toBe(false);
    await expect(repository.createWithinMonthlyLimit(input('clip'))).resolves.toEqual({ ok: false, reason: 'UPLOAD_MEDIA_EXPIRED' });
    // The thumbnail is display-only: the route refuses a deleted one
    // (POST_THUMBNAIL_INVALID) through hasDeletedMedia.
    await expect(repository.hasDeletedMedia!({ userId: seller, storageKeys: [key(seller, 'thumb', 'postdee-thumbnail.jpg')] }))
      .resolves.toBe(true);

    // A post that names a claimed file anyway (written directly) and is then
    // deleted leaves the tombstone claimed.
    const tombstone = await rowFor(seller, key(seller, 'clip'));
    const postId = await waitingPost(seller, 'clip');
    await expect(repository.remove({ postId, userId: seller })).resolves.toBe(true);
    expect(await rowFor(seller, key(seller, 'clip'))).toEqual(tombstone);
  });

  it('starts the day of grace again when an unclaimed file is released again, and never lists owners being deleted', async () => {
    const first = await waitingPost(other, 'again');
    await repository.remove({ postId: first, userId: other });
    await ageReleases(other);
    const before = await rowFor(other, key(other, 'again'));
    expect((await listMine(other)).map((file) => file.storageKey)).toEqual([key(other, 'again')]);

    // Posted again from the saved upload, then deleted again.
    const second = await waitingPost(other, 'again');
    await repository.remove({ postId: second, userId: other });

    const after = await rowFor(other, key(other, 'again'));
    expect(after?.id).toBe(before?.id);
    expect(after!.releasedAt.getTime()).toBeGreaterThan(before!.releasedAt.getTime());
    expect(await listMine(other)).toEqual([]);

    const leaving = await waitingPost(deleting, 'leaving');
    await repository.remove({ postId: leaving, userId: deleting });
    await ageReleases(deleting);
    // remove() took the owner lock, which made the owner row.
    expect(await listMine(deleting)).toHaveLength(1);
    await prisma.managedUploadOwner.update({ where: { ownerId: deleting }, data: { status: 'DELETING' } });
    expect(await listMine(deleting)).toEqual([]);
    const row = await rowFor(deleting, key(deleting, 'leaving'));
    await expect(repository.claimReleasedMedia!({ id: row!.id, userId: deleting, releasedBefore: releasedBefore(), claimedAt: new Date().toISOString() }))
      .resolves.toBe('SKIPPED');
  });

  it('never both claims a file and accepts a new post naming it when the two race', async () => {
    const outcomes = { claimed: 0, created: 0, both: 0 };
    for (let round = 0; round < 20; round += 1) {
      const video = `race-${round}`;
      const postId = await waitingPost(seller, video);
      await repository.remove({ postId, userId: seller });
      await ageReleases(seller);
      const row = await rowFor(seller, key(seller, video));
      const [claim, create] = await Promise.allSettled([
        repository.claimReleasedMedia!({ id: row!.id, userId: seller, releasedBefore: releasedBefore(), claimedAt: new Date().toISOString() }),
        repository.createWithinMonthlyLimit({
          userId: seller, caption: 'Race', videoS3Key: key(seller, video), platforms: ['TIKTOK'],
          monthlyPostUnitLimit: 1_000, now: new Date().toISOString()
        })
      ]);
      const claimed = claim.status === 'fulfilled' && claim.value === 'CLAIMED';
      const created = create.status === 'fulfilled' && create.value.ok;
      if (claimed) outcomes.claimed += 1;
      if (created) outcomes.created += 1;
      if (claimed && created) outcomes.both += 1;
      // One of the two always goes through.
      expect(claimed || created, `round ${round}`).toBe(true);
    }
    expect(outcomes.both).toBe(0);
  });

  it('removes released files with the account', async () => {
    expect((await releasedRows(other)).length).toBeGreaterThan(0);
    await prisma.user.delete({ where: { id: other } });
    expect(await releasedRows(other)).toEqual([]);
  });
});
