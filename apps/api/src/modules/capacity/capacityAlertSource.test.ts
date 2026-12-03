import { describe, expect, it } from 'vitest';
import { createMemoryCapacityAlertSource, createMemoryCapacityAlertStore, startOfUtcMonth } from './capacityAlertSource.js';
import { emptyCapacityMeasures } from './capacityAlerts.js';

const now = new Date('2026-12-04T12:00:00.000Z');

describe('memory capacity alert source', () => {
  it('reads zeros without numbers, and copies of the numbers it was given', async () => {
    expect(await createMemoryCapacityAlertSource().read(now)).toEqual(emptyCapacityMeasures());
    const given = emptyCapacityMeasures();
    given.platforms.TIKTOK.published = 3;
    const source = createMemoryCapacityAlertSource(asOf => ({ ...given, freeDeliveriesThisMonth: asOf.getUTCDate() }));
    const read = await source.read(now);
    expect(read.platforms.TIKTOK.published).toBe(3);
    expect(read.freeDeliveriesThisMonth).toBe(4);
    read.platforms.TIKTOK.published = 99;
    expect((await source.read(now)).platforms.TIKTOK.published).toBe(3);
  });

  it('starts the month at midnight UTC on the first', () => {
    expect(startOfUtcMonth(now).toISOString()).toBe('2026-12-01T00:00:00.000Z');
    expect(startOfUtcMonth(new Date('2027-01-01T00:00:00.000Z')).toISOString()).toBe('2027-01-01T00:00:00.000Z');
    expect(startOfUtcMonth(new Date('2026-12-31T23:59:59.999Z')).toISOString()).toBe('2026-12-01T00:00:00.000Z');
  });
});

describe('memory capacity alert store', () => {
  it('claims a first push once, and later pushes only from the state that was read', async () => {
    const store = createMemoryCapacityAlertStore({ now: () => now });
    expect(await store.list()).toEqual([]);
    expect(await store.claim({ checkId: 'posts:TIKTOK', level: 'WATCH', value: 1000, sentAt: now, previous: null })).toBe(true);
    // A second process that also read "never pushed" loses.
    expect(await store.claim({ checkId: 'posts:TIKTOK', level: 'WATCH', value: 1001, sentAt: now, previous: null })).toBe(false);
    const first = { level: 'WATCH' as const, lastSentAt: now.toISOString() };
    expect(await store.list()).toEqual([{ checkId: 'posts:TIKTOK', level: 'WATCH', value: 1000,
      lastSentAt: now.toISOString(), updatedAt: now.toISOString() }]);

    const later = new Date('2026-12-04T13:00:00.000Z');
    expect(await store.claim({ checkId: 'posts:TIKTOK', level: 'PROBLEM', value: 3000, sentAt: later, previous: first })).toBe(true);
    // The same stale state cannot win twice.
    expect(await store.claim({ checkId: 'posts:TIKTOK', level: 'PROBLEM', value: 3001, sentAt: later, previous: first })).toBe(false);
    const [row] = await store.list();
    expect(row).toMatchObject({ level: 'PROBLEM', value: 3000, lastSentAt: later.toISOString() });
    row.value = 1;
    expect((await store.list())[0].value).toBe(3000);
  });

  it('keeps values a database integer can hold', async () => {
    const store = createMemoryCapacityAlertStore({ now: () => now });
    await store.claim({ checkId: 'credits:FREE', level: 'PROBLEM', value: 5_000_000_000, sentAt: now, previous: null });
    expect((await store.list())[0].value).toBe(2_147_483_647);
  });
});
