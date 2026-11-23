import { describe, expect, it } from 'vitest';

import { createUserStore } from './userStore.js';

describe('createUserStore age confirmation', () => {
  it('reads no confirmation for a missing user without creating one', async () => {
    const store = createUserStore();

    await expect(store.readAgeConfirmation('seller-new')).resolves.toBeUndefined();
    await expect(store.exists('seller-new')).resolves.toBe(false);
  });

  it('keeps the first confirmation time, including under concurrent requests', async () => {
    const store = createUserStore();
    await store.ensure({ id: 'seller-age', provider: 'mock' });

    const [first, second] = await Promise.all([
      store.confirmAge('seller-age', new Date('2026-11-13T05:00:00.000Z')),
      store.confirmAge('seller-age', new Date('2026-11-13T05:00:01.000Z'))
    ]);
    const later = await store.confirmAge('seller-age', new Date('2026-12-01T00:00:00.000Z'));

    expect(first).toBe('2026-11-13T05:00:00.000Z');
    expect(second).toBe(first);
    expect(later).toBe(first);
    await expect(store.readAgeConfirmation('seller-age')).resolves.toBe(first);
  });

  it('refuses to confirm a user without a row', async () => {
    const store = createUserStore();

    await expect(store.confirmAge('seller-missing', new Date())).rejects.toThrow();
    await expect(store.exists('seller-missing')).resolves.toBe(false);
  });

  it('clears the confirmation with the user row', async () => {
    const store = createUserStore();
    await store.ensure({ id: 'seller-gone', provider: 'mock' });
    await store.confirmAge('seller-gone', new Date('2026-11-13T05:00:00.000Z'));

    await store.deleteAllForUser?.('seller-gone');
    await store.ensure({ id: 'seller-gone', provider: 'mock' });

    await expect(store.readAgeConfirmation('seller-gone')).resolves.toBeUndefined();
  });

  it('keeps confirmations scoped to each user', async () => {
    const store = createUserStore();
    await store.ensure({ id: 'seller-a', provider: 'mock' });
    await store.ensure({ id: 'seller-b', provider: 'mock' });
    await store.confirmAge('seller-a', new Date('2026-11-13T05:00:00.000Z'));

    await expect(store.readAgeConfirmation('seller-b')).resolves.toBeUndefined();
  });
});

describe('createUserStore activity', () => {
  it('reads the recorded activity with the row time, and nothing for a missing user', async () => {
    const store = createUserStore({ now: () => '2026-11-22T10:00:00.000Z' });
    await expect(store.readActivity!('seller-missing')).resolves.toBeUndefined();
    await store.ensure({ id: 'seller', provider: 'mock' });
    await expect(store.readActivity!('seller')).resolves.toEqual({ updatedAt: '2026-11-22T10:00:00.000Z' });
    await store.recordActivity!('seller', new Date('2026-11-25T08:00:00.000Z'));
    await expect(store.readActivity!('seller')).resolves.toEqual({
      lastActiveAt: '2026-11-25T08:00:00.000Z', updatedAt: '2026-11-22T10:00:00.000Z'
    });
  });
});
