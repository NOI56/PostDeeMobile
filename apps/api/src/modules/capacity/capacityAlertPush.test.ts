import { describe, expect, it, vi } from 'vitest';
import { allowsCapacityAlertPush, capacityAlertPushModes, createMemoryCapacityAlertPushStore, createPrismaCapacityAlertPushStore,
  defaultCapacityAlertPushMode, readCapacityAlertPushSetting, readStoredCapacityAlertPush } from './capacityAlertPush.js';
import { defaultCapacitySettings } from './capacitySettings.js';
import { createPrismaCapacitySettingsStore } from './capacitySettingsStore.js';

const t = (iso: string) => new Date(iso);

describe('capacity alert push mode', () => {
  it('has three modes and defaults to every level', () => {
    expect(capacityAlertPushModes).toEqual(['ALL', 'PROBLEM_ONLY', 'OFF']);
    expect(defaultCapacityAlertPushMode).toBe('ALL');
  });
  it('lets a level through only when the mode allows it', () => {
    expect([allowsCapacityAlertPush('ALL', 'WATCH'), allowsCapacityAlertPush('ALL', 'PROBLEM')]).toEqual([true, true]);
    expect([allowsCapacityAlertPush('PROBLEM_ONLY', 'WATCH'), allowsCapacityAlertPush('PROBLEM_ONLY', 'PROBLEM')]).toEqual([false, true]);
    expect([allowsCapacityAlertPush('OFF', 'WATCH'), allowsCapacityAlertPush('OFF', 'PROBLEM')]).toEqual([false, false]);
  });
  it('reads exactly { mode } and refuses anything else with ADMIN_CAPACITY_INVALID', () => {
    for (const mode of capacityAlertPushModes) expect(readCapacityAlertPushSetting({ mode })).toEqual({ mode });
    for (const bad of [null, undefined, 'ALL', [], {}, { mode: 'all' }, { mode: 'WATCH_ONLY' }, { mode: null }, { mode: 1 },
      { mode: 'ALL', extra: true }, Object.assign(Object.create({ inherited: 1 }) as object, { mode: 'ALL' })]) {
      expect(() => readCapacityAlertPushSetting(bad), JSON.stringify(bad)).toThrow(expect.objectContaining({ code: 'ADMIN_CAPACITY_INVALID', status: 400 }));
    }
  });
});

describe('stored capacity alert push mode', () => {
  it('reads no row as ALL, not saved', () => {
    expect(readStoredCapacityAlertPush(null)).toEqual({ mode: 'ALL', saved: false, version: 0, updatedAt: null });
  });
  it('reads a stored row that does not validate as ALL but keeps its version', () => {
    for (const settings of [{ mode: 'LOUD' }, { mode: 'OFF', extra: 1 }, 'OFF', null]) {
      expect(readStoredCapacityAlertPush({ settings, version: 4, updatedAt: t('2026-12-06T00:00:00.000Z') }))
        .toEqual({ mode: 'ALL', saved: false, version: 4, updatedAt: null });
    }
  });
});

describe('memory capacity alert push store', () => {
  it('starts at ALL, saves each mode with a new version, last write wins', async () => {
    const store = createMemoryCapacityAlertPushStore({ now: () => t('2026-12-07T10:00:00.000Z') });
    expect(await store.read()).toEqual({ mode: 'ALL', saved: false, version: 0, updatedAt: null });
    expect(await store.save({ mode: 'PROBLEM_ONLY', actorId: 'owner-a' }))
      .toEqual({ mode: 'PROBLEM_ONLY', saved: true, version: 1, updatedAt: '2026-12-07T10:00:00.000Z' });
    expect(await store.save({ mode: 'OFF', actorId: 'owner-b' })).toMatchObject({ mode: 'OFF', version: 2 });
    expect(await store.read()).toEqual({ mode: 'OFF', saved: true, version: 2, updatedAt: '2026-12-07T10:00:00.000Z' });
  });
  it('refuses a mode that does not validate and stores nothing', async () => {
    const store = createMemoryCapacityAlertPushStore();
    await expect(store.save({ mode: 'LOUD' as never, actorId: 'owner-a' })).rejects.toMatchObject({ code: 'ADMIN_CAPACITY_INVALID', status: 400 });
    expect(await store.read()).toMatchObject({ mode: 'ALL', saved: false, version: 0 });
  });
  it('starts from a given row', async () => {
    const store = createMemoryCapacityAlertPushStore({ initial: { settings: { mode: 'OFF' }, version: 3, updatedBy: 'owner-a',
      updatedAt: t('2026-12-05T00:00:00.000Z') } });
    expect(await store.read()).toEqual({ mode: 'OFF', saved: true, version: 3, updatedAt: '2026-12-05T00:00:00.000Z' });
  });
});

describe('Prisma capacity alert push store (no database)', () => {
  const fake = () => {
    const delegate = { findUnique: vi.fn(), upsert: vi.fn(), create: vi.fn(), updateMany: vi.fn() };
    return { delegate, store: createPrismaCapacityAlertPushStore({ adminCapacitySetting: delegate } as never, () => t('2026-12-07T10:00:00.000Z')) };
  };
  it('reads the alertPush row', async () => {
    const { delegate, store } = fake();
    delegate.findUnique.mockResolvedValueOnce(null);
    expect(await store.read()).toEqual({ mode: 'ALL', saved: false, version: 0, updatedAt: null });
    delegate.findUnique.mockResolvedValueOnce({ id: 'alertPush', settings: { mode: 'PROBLEM_ONLY' }, version: 2, updatedBy: 'owner-a',
      updatedAt: t('2026-12-07T09:00:00.000Z') });
    expect(await store.read()).toEqual({ mode: 'PROBLEM_ONLY', saved: true, version: 2, updatedAt: '2026-12-07T09:00:00.000Z' });
    expect(delegate.findUnique).toHaveBeenCalledWith({ where: { id: 'alertPush' } });
  });
  it('upserts the alertPush row with the version one higher', async () => {
    const { delegate, store } = fake();
    delegate.upsert.mockResolvedValueOnce({ id: 'alertPush', settings: { mode: 'OFF' }, version: 5, updatedBy: 'owner-a', updatedAt: t('2026-12-07T10:00:00.000Z') });
    expect(await store.save({ mode: 'OFF', actorId: 'owner-a' })).toEqual({ mode: 'OFF', saved: true, version: 5, updatedAt: '2026-12-07T10:00:00.000Z' });
    expect(delegate.upsert).toHaveBeenCalledWith({ where: { id: 'alertPush' },
      create: { id: 'alertPush', settings: { mode: 'OFF' }, version: 1, updatedBy: 'owner-a', updatedAt: t('2026-12-07T10:00:00.000Z') },
      update: { settings: { mode: 'OFF' }, version: { increment: 1 }, updatedBy: 'owner-a', updatedAt: t('2026-12-07T10:00:00.000Z') } });
    expect(delegate.create).not.toHaveBeenCalled(); expect(delegate.updateMany).not.toHaveBeenCalled();
  });
  it('refuses a mode that does not validate before writing', async () => {
    const { delegate, store } = fake();
    await expect(store.save({ mode: 'LOUD' as never, actorId: 'owner-a' })).rejects.toMatchObject({ code: 'ADMIN_CAPACITY_INVALID', status: 400 });
    expect(delegate.upsert).not.toHaveBeenCalled();
  });
  it('never touches the global settings row, which keeps exactly its own keys', async () => {
    const { delegate, store } = fake();
    delegate.upsert.mockResolvedValue({ id: 'alertPush', settings: { mode: 'OFF' }, version: 1, updatedBy: 'owner-a', updatedAt: t('2026-12-07T10:00:00.000Z') });
    await store.save({ mode: 'OFF', actorId: 'owner-a' }); await store.read();
    for (const call of [...delegate.upsert.mock.calls, ...delegate.findUnique.mock.calls]) expect(call[0].where).toEqual({ id: 'alertPush' });
    // The global row (plan sales and alert levels) is written by its own store with exactly today's keys.
    const global = { findUnique: vi.fn(), create: vi.fn().mockResolvedValue({}), updateMany: vi.fn() };
    await createPrismaCapacitySettingsStore({ adminCapacitySetting: global } as never).save({ expectedVersion: 0, settings: defaultCapacitySettings, actorId: 'owner-a' });
    expect(Object.keys(global.create.mock.calls[0][0].data.settings)).toEqual(['sales', 'alerts']);
    expect(Object.keys(global.create.mock.calls[0][0].data.settings.alerts)).toEqual(['youtubePaid', 'youtubeFree', 'freeCredits', 'otherChannels',
      'failures', 'planCapWatchPercent']);
  });
});
