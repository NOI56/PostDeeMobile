import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';

import { createDefaultLinkInBioAppearance } from './linkInBioAppearance.js';
import { linkInBioSlugReservationMs } from './linkInBioSlugPolicy.js';
import { createPrismaLinkInBioRepository, type PrismaLinkInBioClient } from './prismaLinkInBioRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Link in Bio DB tests require the dedicated loopback fixture on port 55441');
  }
}

describe.skipIf(!databaseUrl).sequential('link in bio slug reservation on real PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } } });
  const run = randomUUID().slice(0, 8);
  const userIds: string[] = [];
  const slugs: string[] = [];
  let clock = new Date('2026-10-24T00:00:00.000Z');
  const store = createPrismaLinkInBioRepository({
    prisma: prisma as unknown as PrismaLinkInBioClient, now: () => clock
  });
  const links = [{ id: 'shop', title: 'ร้าน', url: 'https://example.com/shop' }];
  const slug = (name: string) => { const value = `${name}-${run}`; slugs.push(value); return value; };
  const member = async () => {
    const userId = `slug-fixture-${randomUUID()}`; userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    return userId;
  };
  const publish = (userId: string, value: string) => store.publish({ userId, storeName: 'ร้าน', slug: value, links });
  const slugTaken = { statusCode: 409, code: 'LINK_IN_BIO_SLUG_TAKEN' };

  afterAll(async () => {
    await prisma.linkInBioSlugReservation.deleteMany({ where: { slug: { in: slugs } } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.$disconnect();
  });

  it('reserves a renamed slug for its owner and releases it after the period', async () => {
    const [ownerA, ownerB] = [await member(), await member()];
    const original = slug('rename');
    const renamed = slug('renamed');
    await publish(ownerA, original);
    await publish(ownerA, renamed);

    await expect(prisma.linkInBioSlugReservation.findUnique({ where: { slug: original } }))
      .resolves.toMatchObject({ ownerId: ownerA });
    await expect(publish(ownerB, original)).rejects.toMatchObject(slugTaken);

    clock = new Date(clock.getTime() + linkInBioSlugReservationMs);
    await expect(publish(ownerB, original)).resolves.toMatchObject({ slug: original });
    await expect(prisma.linkInBioSlugReservation.findUnique({ where: { slug: original } })).resolves.toBeNull();
  });

  it('lets only one of two devices publish from the same copy of the page', async () => {
    for (let round = 0; round < 10; round += 1) {
      const owner = await member();
      const value = slug(`devices${round}`);
      const { updatedAt } = await publish(owner, value);
      clock = new Date(clock.getTime() + 60_000);
      const expectedUpdatedAt = new Date(updatedAt);
      const from = (storeName: string) =>
        store.publish({ userId: owner, storeName, slug: value, links }, { expectedUpdatedAt });

      const results = await Promise.allSettled([from('phone'), from('website')]);

      expect(results.filter((result) => result.status === 'fulfilled')).toHaveLength(1);
      expect(results.find((result) => result.status === 'rejected')).toMatchObject({
        reason: { statusCode: 409, code: 'LINK_IN_BIO_CHANGED_ELSEWHERE' }
      });
      const winner = results[0]!.status === 'fulfilled' ? 'phone' : 'website';
      await expect(store.getForUser(owner)).resolves.toMatchObject({ storeName: winner });
    }
  });

  it.each(['the same name', 'another name'])('lets only one of two devices make the first page, with %s', async (kind) => {
    for (let round = 0; round < 10; round += 1) {
      const owner = await member();
      const value = slug(`first${round}${kind === 'the same name' ? 's' : 'a'}`);
      const other = kind === 'the same name' ? value : slug(`first${round}b`);
      const from = (storeName: string, name: string) =>
        store.publish({ userId: owner, storeName, slug: name, links }, { expectedUpdatedAt: null });

      const results = await Promise.allSettled([from('phone', value), from('website', other)]);

      expect(results.filter((result) => result.status === 'fulfilled')).toHaveLength(1);
      expect(results.find((result) => result.status === 'rejected')).toMatchObject({
        reason: { statusCode: 409, code: 'LINK_IN_BIO_CHANGED_ELSEWHERE' }
      });
      const winner = results[0]!.status === 'fulfilled' ? 'phone' : 'website';
      await expect(store.getForUser(owner)).resolves.toMatchObject({ storeName: winner });
    }
  });

  it('answers a repeat of a publish whose answer was lost without writing again', async () => {
    const owner = await member();
    const input = {
      userId: owner, storeName: 'ร้าน', slug: slug('repeat'), appearance: createDefaultLinkInBioAppearance('shop'),
      links: [{ id: 'shop', title: 'ร้าน', url: 'https://example.com/shop', category: 'โปร', textColor: '#112233' }]
    };
    const first = await store.publish(input, { expectedUpdatedAt: null });
    clock = new Date(clock.getTime() + 60_000);
    await expect(store.publish(input, { expectedUpdatedAt: null })).resolves.toEqual(first);
    await expect(store.publish(input, { expectedUpdatedAt: new Date(0) })).resolves.toEqual(first);
  });

  it('puts the claimed copy back when the publish is refused later', async () => {
    const [owner, other] = [await member(), await member()];
    const taken = slug('taken');
    await publish(other, taken);
    const { updatedAt } = await publish(owner, slug('claimer'));
    clock = new Date(clock.getTime() + 60_000);
    await expect(store.publish({ userId: owner, storeName: 'ร้าน', slug: taken, links },
      { expectedUpdatedAt: new Date(updatedAt) })).rejects.toMatchObject(slugTaken);
    await expect(store.getForUser(owner)).resolves.toMatchObject({ updatedAt });
  });

  it('keeps a deleted account slug reserved without its owner id', async () => {
    const [ownerA, ownerB] = [await member(), await member()];
    const value = slug('deleted');
    await publish(ownerA, value);
    await store.deleteAllForUser!(ownerA);

    await expect(prisma.linkInBioSlugReservation.findUnique({ where: { slug: value } }))
      .resolves.toMatchObject({ ownerId: null });
    await expect(publish(ownerB, value)).rejects.toMatchObject(slugTaken);
  });

  it('never lets another owner take a slug while its owner renames away from it', async () => {
    for (let round = 0; round < 15; round += 1) {
      const [ownerA, ownerB] = [await member(), await member()];
      const contested = slug(`race${round}`);
      const next = slug(`race${round}-next`);
      await publish(ownerA, contested);

      const [rename, claim] = await Promise.allSettled([publish(ownerA, next), publish(ownerB, contested)]);

      expect(rename.status).toBe('fulfilled');
      expect(claim).toMatchObject({ status: 'rejected', reason: slugTaken });
      await expect(prisma.linkInBioProfile.findUnique({ where: { userId: ownerB } })).resolves.toBeNull();
    }
  });
});
