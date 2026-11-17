import { describe, expect, it, vi } from 'vitest';

import { createInMemoryLinkInBioStore, type LinkInBioProfile, type LinkInBioStore } from './linkInBioStore.js';
import { createTimedCache, publicImageEtag, withPublishedPageCache } from './publicStoreCache.js';

const owner = 'cache-owner';
const page = { userId: owner, slug: 'cache-shop', storeName: 'Cache Shop', links: [] };

const cachedStore = (inner: LinkInBioStore = createInMemoryLinkInBioStore()) => {
  let clock = 0;
  const store = withPublishedPageCache(inner, { ttlMs: 10_000, now: () => clock });
  return { inner, store, advance: (ms: number) => { clock += ms; } };
};

describe('published page cache', () => {
  it('reads a public page once per cache period', async () => {
    const { inner, store, advance } = cachedStore();
    await inner.publish(page);
    const read = vi.spyOn(inner, 'getPublishedBySlug');

    expect((await store.getPublishedBySlug('cache-shop'))?.storeName).toBe('Cache Shop');
    await store.getPublishedBySlug('cache-shop');
    expect(read).toHaveBeenCalledOnce();

    advance(10_001);
    await store.getPublishedBySlug('cache-shop');
    expect(read).toHaveBeenCalledTimes(2);
  });

  it('shares one read between visitors arriving together', async () => {
    const { inner, store } = cachedStore();
    await inner.publish(page);
    const read = vi.spyOn(inner, 'getPublishedWithOwnerBySlug');

    const results = await Promise.all([1, 2, 3].map(() => store.getPublishedWithOwnerBySlug!('cache-shop')));

    expect(results.map((result) => result?.userId)).toEqual([owner, owner, owner]);
    expect(read).toHaveBeenCalledOnce();
  });

  it.each([
    ['publish', (store: LinkInBioStore) => store.publish({ ...page, storeName: 'Renamed Shop' })],
    ['unpublish', (store: LinkInBioStore) => store.unpublish(owner)],
    ['account deletion', (store: LinkInBioStore) => store.deleteAllForUser!(owner)]
  ])('shows a %s through the store at once', async (_name, write) => {
    const { inner, store } = cachedStore();
    await inner.publish(page);
    await store.getPublishedBySlug('cache-shop');
    await store.getPublishedWithOwnerBySlug!('cache-shop');

    await write(store);

    const after = await inner.getPublishedBySlug('cache-shop');
    expect(await store.getPublishedBySlug('cache-shop')).toEqual(after);
    expect((await store.getPublishedWithOwnerBySlug!('cache-shop'))?.profile ?? null).toEqual(after);
  });

  it('does not keep a page read that started while a write was running', async () => {
    const inner = createInMemoryLinkInBioStore();
    await inner.publish(page);
    let finishWrite!: () => void;
    const writeGate = new Promise<void>((resolve) => { finishWrite = resolve; });
    const slowInner: LinkInBioStore = {
      ...inner,
      getPublishedBySlug: (slug) => inner.getPublishedBySlug(slug),
      unpublish: async (userId) => { await writeGate; return inner.unpublish(userId); }
    };
    const { store } = cachedStore(slowInner);

    const unpublishing = store.unpublish(owner);
    // Read during the write: it still sees the page, as the write has not finished.
    expect(await store.getPublishedBySlug('cache-shop')).not.toBeNull();
    finishWrite();
    await unpublishing;

    expect(await store.getPublishedBySlug('cache-shop')).toBeNull();
  });

  it('gives every caller its own copy', async () => {
    const { inner, store } = cachedStore();
    await inner.publish(page);

    const first = await store.getPublishedBySlug('cache-shop') as LinkInBioProfile;
    first.storeName = 'Changed by one request';

    expect((await store.getPublishedBySlug('cache-shop'))?.storeName).toBe('Cache Shop');
  });

  it('does not keep a failed read', async () => {
    const { inner, store } = cachedStore();
    await inner.publish(page);
    vi.spyOn(inner, 'getPublishedBySlug').mockRejectedValueOnce(new Error('database unavailable'));

    await expect(store.getPublishedBySlug('cache-shop')).rejects.toThrow('database unavailable');
    expect((await store.getPublishedBySlug('cache-shop'))?.storeName).toBe('Cache Shop');
  });

  it('keeps optional store methods optional', () => {
    const minimal: LinkInBioStore = {
      getForUser: async () => null, getPublishedBySlug: async () => null,
      publish: async () => { throw new Error('unused'); }, unpublish: async () => null
    };
    const store = withPublishedPageCache(minimal);

    expect(store.getPublishedWithOwnerBySlug).toBeUndefined();
    expect(store.deleteAllForUser).toBeUndefined();
  });
});

describe('timed cache', () => {
  it('drops the oldest entry when full', async () => {
    const cache = createTimedCache<string>({ ttlMs: 60_000, maxEntries: 2 });
    const load = vi.fn(async () => 'value');

    await cache.read('a', load);
    await cache.read('b', load);
    await cache.read('c', load);
    await cache.read('b', load);
    await cache.read('a', load);

    expect(load).toHaveBeenCalledTimes(4);
  });
});

describe('public image validator', () => {
  it('is stable per storage key and does not reveal it', () => {
    const key = 'uploads/cache-owner/abc/profile-logo.png';

    expect(publicImageEtag(key)).toBe(publicImageEtag(key));
    expect(publicImageEtag(key)).not.toBe(publicImageEtag('uploads/cache-owner/def/profile-logo.png'));
    expect(publicImageEtag(key)).not.toContain('cache-owner');
  });
});
