import { createHash } from 'node:crypto';

import type { LinkInBioProfile, LinkInBioStore } from './linkInBioStore.js';

// Store pages are public and one seller's link can be opened by many visitors
// at once. These short in-process caches keep a busy page from reading the
// database and object storage for every visitor. The API runs as one instance,
// so a write through the wrapped store clears its cache at once; anything else
// (a plan change, for example) shows within publishedPageCacheMs.
export const publishedPageCacheMs = 10_000;
const maxCachedPages = 1_000;
// Uploaded store images are at most 512 KB, so 64 of them stay under 32 MB.
export const publicImageCacheMs = 10 * 60_000;
const maxCachedImages = 64;

type TimedEntry<T> = { expiresAt: number; value: Promise<T> };

// Concurrent readers of one key share a single read. The oldest entry leaves
// first when the cache is full, and a failed read is never kept.
export const createTimedCache = <T>({ ttlMs, maxEntries, now = Date.now }: {
  ttlMs: number;
  maxEntries: number;
  now?: () => number;
}) => {
  const entries = new Map<string, TimedEntry<T>>();
  return {
    read: (key: string, load: () => Promise<T>): Promise<T> => {
      const currentTime = now();
      const cached = entries.get(key);
      if (cached && cached.expiresAt > currentTime) return cached.value;
      entries.delete(key);
      if (entries.size >= maxEntries) {
        const oldest = entries.keys().next().value;
        if (oldest !== undefined) entries.delete(oldest);
      }
      const value = load();
      const entry = { expiresAt: currentTime + ttlMs, value };
      entries.set(key, entry);
      value.catch(() => { if (entries.get(key) === entry) entries.delete(key); });
      return value;
    },
    clear: () => { entries.clear(); }
  };
};

type PublishedWithOwner = { userId: string; profile: LinkInBioProfile };

/**
 * Caches the two public page lookups by slug. Every write through the store
 * clears the cache before and after it runs: a read that starts during the
 * write may still see the old page, so it cannot stay cached once the write
 * has finished. Callers get their own copy, so no request can change another's.
 */
export const withPublishedPageCache = (store: LinkInBioStore, { ttlMs = publishedPageCacheMs, now }: {
  ttlMs?: number;
  now?: () => number;
} = {}): LinkInBioStore => {
  const pages = createTimedCache<LinkInBioProfile | null>({ ttlMs, maxEntries: maxCachedPages, now });
  const pagesWithOwner = createTimedCache<PublishedWithOwner | null>({ ttlMs, maxEntries: maxCachedPages, now });
  const clear = () => { pages.clear(); pagesWithOwner.clear(); };
  const clearAround = async <R>(write: () => Promise<R>): Promise<R> => {
    clear();
    try { return await write(); } finally { clear(); }
  };
  const cached: LinkInBioStore = {
    getForUser: (userId) => store.getForUser(userId),
    getPublishedBySlug: async (slug) =>
      structuredClone(await pages.read(slug, () => store.getPublishedBySlug(slug))),
    publish: (input, options) => clearAround(() => store.publish(input, options)),
    unpublish: (userId) => clearAround(() => store.unpublish(userId))
  };
  if (store.getPublishedWithOwnerBySlug) {
    cached.getPublishedWithOwnerBySlug = async (slug) =>
      structuredClone(await pagesWithOwner.read(slug, () => store.getPublishedWithOwnerBySlug!(slug)));
  }
  if (store.deleteAllForUser) {
    cached.deleteAllForUser = (userId) => clearAround(() => store.deleteAllForUser!(userId));
  }
  return cached;
};

// The public image route serves an image only while the published page still
// points at its storage key, and keys are never reused, so the bytes for a key
// can be kept. The validator is a hash, so the private key never leaves.
export const createPublicImageCache = (now?: () => number) =>
  createTimedCache<Uint8Array>({ ttlMs: publicImageCacheMs, maxEntries: maxCachedImages, now });

export const publicImageEtag = (storageKey: string) =>
  `"${createHash('sha256').update(storageKey).digest('base64url').slice(0, 27)}"`;
