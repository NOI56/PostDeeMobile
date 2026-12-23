import { describe, expect, it, vi } from 'vitest';

import { createLinkInBioStoreFromConfig } from './linkInBioStoreFactory.js';
import { createPrismaLinkInBioRepository, type PrismaLinkInBioClient } from './prismaLinkInBioRepository.js';
import { createDefaultLinkInBioAppearance } from './linkInBioAppearance.js';
import { LinkInBioError } from './linkInBioStore.js';

const input = {
  userId: 'owner', storeName: 'ร้านของดี', slug: 'my-shop',
  links: [{ id: 'shop', title: 'ซื้อสินค้า', url: 'https://example.com/shop' }]
};
const at = new Date('2026-10-05T10:00:00Z');
const row = { ...input, isPublished: true, publishedAt: at, updatedAt: at };
const fixture = () => {
  const linkInBioProfile = {
    findUnique: vi.fn<PrismaLinkInBioClient['linkInBioProfile']['findUnique']>(async () => row),
    findFirst: vi.fn(async () => row),
    upsert: vi.fn<PrismaLinkInBioClient['linkInBioProfile']['upsert']>(async () => row),
    create: vi.fn<PrismaLinkInBioClient['linkInBioProfile']['create']>(async () => row),
    updateMany: vi.fn(async () => ({ count: 1 })),
    deleteMany: vi.fn(async () => ({ count: 1 }))
  };
  const linkInBioSlugReservation = {
    findUnique: vi.fn(async () => null),
    findMany: vi.fn(async () => []),
    upsert: vi.fn(async () => ({})),
    updateMany: vi.fn(async () => ({ count: 0 })),
    deleteMany: vi.fn(async () => ({ count: 0 }))
  };
  const transaction = { linkInBioProfile, linkInBioSlugReservation } as unknown as Omit<PrismaLinkInBioClient, '$transaction'>;
  const prisma: PrismaLinkInBioClient = { ...transaction, $transaction: async (action) => action(transaction) };
  const store = createPrismaLinkInBioRepository({ prisma, now: () => at });
  return { store, linkInBioProfile };
};

describe('Prisma link in bio repository', () => {
  it('checks a retained appearance against the current transactional row before writing', async () => {
    const { store, linkInBioProfile } = fixture();
    const validateCurrentAppearance = vi.fn((): undefined => {
      throw new LinkInBioError(409, 'LINK_IN_BIO_APPEARANCE_CONFLICT', 'Reload the changed style');
    });
    await expect(store.publish(input, { validateCurrentAppearance })).rejects.toMatchObject({ code: 'LINK_IN_BIO_APPEARANCE_CONFLICT' });
    expect(validateCurrentAppearance).toHaveBeenCalledWith(expect.objectContaining({ slug: input.slug }));
    expect(linkInBioProfile.upsert).not.toHaveBeenCalled();
  });

  it('reads the public owner and profile from one published row without adding owner identity to profile JSON', async () => {
    const { store, linkInBioProfile } = fixture();
    const snapshot = await store.getPublishedWithOwnerBySlug!('my-shop');
    expect(snapshot?.userId).toBe(input.userId);
    expect(snapshot?.profile.storeName).toBe(input.storeName);
    expect(snapshot?.profile).not.toHaveProperty('userId');
    expect(linkInBioProfile.findFirst).toHaveBeenCalledExactlyOnceWith({ where: { slug: 'my-shop', isPublished: true } });
    expect(linkInBioProfile.findUnique).not.toHaveBeenCalled();
  });

  it('uses one user-scoped upsert and returns only the public profile fields', async () => {
    const { store, linkInBioProfile } = fixture();
    expect(await store.publish(input)).toEqual({
      storeName: input.storeName, slug: input.slug, links: input.links,
      appearance: createDefaultLinkInBioAppearance(),
      isPublished: true, publishedAt: at.toISOString(), updatedAt: at.toISOString(),
      publicPath: '/p/my-shop'
    });
    expect(linkInBioProfile.upsert).toHaveBeenCalledWith({
      where: { userId: 'owner' },
      create: { ...input, appearance: createDefaultLinkInBioAppearance(), isPublished: true, publishedAt: at, updatedAt: at },
      update: {
        storeName: input.storeName, slug: input.slug, links: input.links,
        isPublished: true, publishedAt: at, updatedAt: at
      }
    });
    // The owner's current slug decides whether reservation checks are needed.
    expect(linkInBioProfile.findUnique).toHaveBeenCalledExactlyOnceWith({ where: { userId: 'owner' } });
  });

  it('claims the expected copy inside the transaction before it reads or writes the page', async () => {
    const { store, linkInBioProfile } = fixture();
    const expectedUpdatedAt = new Date('2026-10-05T09:00:00.000Z');
    await store.publish(input, { expectedUpdatedAt });
    expect(linkInBioProfile.updateMany).toHaveBeenCalledExactlyOnceWith({
      where: { userId: 'owner', updatedAt: expectedUpdatedAt }, data: { updatedAt: at }
    });
    const order = [linkInBioProfile.updateMany, linkInBioProfile.findUnique, linkInBioProfile.upsert]
      .map((call) => call.mock.invocationCallOrder[0]!);
    expect(order).toEqual([...order].sort((left, right) => left - right));
  });

  it.each([
    ['an older copy', new Date('2026-10-05T09:00:00.000Z')], ['no page seen', null]
  ])('refuses a publish made from %s without writing', async (_label, expectedUpdatedAt) => {
    const { store, linkInBioProfile } = fixture();
    linkInBioProfile.updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(store.publish({ ...input, storeName: 'ร้านอื่น' }, { expectedUpdatedAt })).rejects.toMatchObject({
      statusCode: 409, code: 'LINK_IN_BIO_CHANGED_ELSEWHERE'
    });
    expect(linkInBioProfile.upsert).not.toHaveBeenCalled();
    expect(linkInBioProfile.create).not.toHaveBeenCalled();
  });

  it.each([
    ['an older copy', new Date('2026-10-05T09:00:00.000Z')], ['no page seen', null]
  ])('answers a repeat of the stored page made from %s without writing', async (_label, expectedUpdatedAt) => {
    const { store, linkInBioProfile } = fixture();
    linkInBioProfile.updateMany.mockResolvedValueOnce({ count: 0 });
    // A jsonb column gives an object's keys back in its own order.
    linkInBioProfile.findUnique.mockResolvedValue({
      ...row, links: [{ url: input.links[0]!.url, id: 'shop', title: 'ซื้อสินค้า' }]
    });
    await expect(store.publish(input, { expectedUpdatedAt })).resolves.toMatchObject({
      storeName: input.storeName, updatedAt: at.toISOString()
    });
    expect(linkInBioProfile.upsert).not.toHaveBeenCalled();
    expect(linkInBioProfile.create).not.toHaveBeenCalled();
  });

  it('creates the first page of a device that saw none', async () => {
    const { store, linkInBioProfile } = fixture();
    linkInBioProfile.findUnique.mockResolvedValue(null);
    linkInBioProfile.findFirst.mockResolvedValue(null as never);
    await expect(store.publish(input, { expectedUpdatedAt: null })).resolves.toMatchObject({ slug: 'my-shop' });
    expect(linkInBioProfile.updateMany).not.toHaveBeenCalled();
    // A plain insert: an upsert would replace a page made in the meantime.
    expect(linkInBioProfile.upsert).not.toHaveBeenCalled();
    expect(linkInBioProfile.create).toHaveBeenCalledExactlyOnceWith({
      data: { ...input, appearance: createDefaultLinkInBioAppearance(), isPublished: true, publishedAt: at, updatedAt: at }
    });
  });

  it.each([
    ['another device made the page first', { ...row, storeName: 'ร้านจากเว็บ' }, 'LINK_IN_BIO_CHANGED_ELSEWHERE'],
    ['another owner took the name first', null, 'LINK_IN_BIO_SLUG_TAKEN']
  ])('tells why a first page could not be made: %s', async (_label, madeMeanwhile, code) => {
    const { store, linkInBioProfile } = fixture();
    linkInBioProfile.findFirst.mockResolvedValue(null as never);
    linkInBioProfile.findUnique.mockResolvedValueOnce(null).mockResolvedValue(madeMeanwhile);
    linkInBioProfile.create.mockRejectedValueOnce({ code: 'P2002' });
    await expect(store.publish(input, { expectedUpdatedAt: null })).rejects.toMatchObject({ statusCode: 409, code });
  });

  it('reads a write conflict of two devices as a change made elsewhere', async () => {
    const { store, linkInBioProfile } = fixture();
    linkInBioProfile.updateMany.mockRejectedValueOnce({ code: 'P2034' });
    await expect(store.publish(input, { expectedUpdatedAt: at, validateCurrentAppearance: () => undefined }))
      .rejects.toMatchObject({ code: 'LINK_IN_BIO_CHANGED_ELSEWHERE' });
  });

  it('reads owner data by userId and public data only when published', async () => {
    const { store, linkInBioProfile } = fixture();
    await store.getForUser('owner');
    await store.getPublishedBySlug('my-shop');
    expect(linkInBioProfile.findUnique).toHaveBeenCalledWith({ where: { userId: 'owner' } });
    expect(linkInBioProfile.findFirst).toHaveBeenCalledWith({ where: { slug: 'my-shop', isPublished: true } });
  });

  it('stores explicit appearance and leaves existing appearance untouched when a legacy publish omits it', async () => {
    const { store, linkInBioProfile } = fixture();
    const appearance = createDefaultLinkInBioAppearance('shop');
    await store.publish({ ...input, appearance });
    expect(linkInBioProfile.upsert).toHaveBeenLastCalledWith(expect.objectContaining({
      create: expect.objectContaining({ appearance }), update: expect.objectContaining({ appearance })
    }));
    await store.publish(input);
    expect(linkInBioProfile.upsert.mock.calls[1]![0].update).not.toHaveProperty('appearance');
  });

  it('normalizes a nullable appearance on a migrated legacy row', async () => {
    const { store, linkInBioProfile } = fixture();
    linkInBioProfile.findUnique.mockResolvedValueOnce({ ...row, appearance: null });
    expect((await store.getForUser('owner'))!.appearance).toEqual(createDefaultLinkInBioAppearance());
  });

  it('maps a database unique collision to the slug-taken error', async () => {
    const { store, linkInBioProfile } = fixture();
    linkInBioProfile.upsert.mockRejectedValueOnce({ code: 'P2002', meta: { target: ['slug'] } });
    await expect(store.publish(input)).rejects.toMatchObject({
      statusCode: 409, code: 'LINK_IN_BIO_SLUG_TAKEN'
    });
  });

  it('does not hide a database failure as a slug collision', async () => {
    const { store, linkInBioProfile } = fixture();
    const failure = new Error('Database unavailable');
    linkInBioProfile.upsert.mockRejectedValueOnce(failure);
    await expect(store.publish(input)).rejects.toBe(failure);
  });

  it('unpublishes by owner without deleting or changing the reserved slug', async () => {
    const { store, linkInBioProfile } = fixture();
    linkInBioProfile.findUnique.mockResolvedValueOnce({ ...row, isPublished: false, publishedAt: null });
    const result = await store.unpublish('owner');
    expect(result?.publicPath).toBeNull();
    expect(linkInBioProfile.updateMany).toHaveBeenCalledWith({
      where: { userId: 'owner' }, data: { isPublished: false, publishedAt: null, updatedAt: at }
    });
    expect(linkInBioProfile.deleteMany).not.toHaveBeenCalled();
  });

  it('cleans up the profile by owner on account deletion', async () => {
    const { store, linkInBioProfile } = fixture();
    await store.deleteAllForUser?.('owner');
    expect(linkInBioProfile.deleteMany).toHaveBeenCalledWith({ where: { userId: 'owner' } });
  });
});

describe('link in bio store selection', () => {
  it('uses the configured postStore and never silently falls back to memory for Prisma', async () => {
    const memory = createLinkInBioStoreFromConfig({ config: { postStore: 'memory' } });
    await memory.publish(input);
    expect(await memory.getForUser('owner')).toMatchObject({ slug: 'my-shop' });
    const unavailable = createLinkInBioStoreFromConfig({
      config: { postStore: 'prisma' }, prisma: {} as PrismaLinkInBioClient
    });
    await expect(unavailable.getForUser('owner')).rejects.toMatchObject({
      statusCode: 503, code: 'LINK_IN_BIO_UNAVAILABLE'
    });
  });
});
