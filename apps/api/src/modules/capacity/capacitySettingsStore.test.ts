import { Prisma } from '@prisma/client';
import { describe, expect, it, vi } from 'vitest';
import { defaultCapacitySettings, type CapacitySettings } from './capacitySettings.js';
import { createMemoryCapacitySettingsStore, createPrismaCapacitySettingsStore, readStoredCapacitySettings } from './capacitySettingsStore.js';

const t = (iso: string) => new Date(iso);
const closedPro = (): CapacitySettings => {
  const settings = structuredClone(defaultCapacitySettings);
  settings.sales.PRO = { mode: 'CLOSED', cap: null };
  return settings;
};

describe('stored capacity settings', () => {
  it('reads no row as the defaults, not saved', () => {
    expect(readStoredCapacitySettings(null)).toEqual({ settings: defaultCapacitySettings, saved: false, version: 0, updatedAt: null });
  });
  it('reads a stored row that no longer validates as the defaults but keeps its version', () => {
    expect(readStoredCapacitySettings({ settings: { sales: 'old' }, version: 4, updatedAt: t('2026-12-01T00:00:00.000Z') }))
      .toEqual({ settings: defaultCapacitySettings, saved: false, version: 4, updatedAt: null });
  });
});

describe('memory capacity settings store', () => {
  it('saves with an optimistic version and refuses a stale one', async () => {
    const store = createMemoryCapacitySettingsStore({ now: () => t('2026-12-04T10:00:00.000Z') });
    expect(await store.read()).toMatchObject({ saved: false, version: 0 });
    expect(await store.save({ expectedVersion: 0, settings: closedPro(), actorId: 'owner-a' }))
      .toEqual({ settings: closedPro(), saved: true, version: 1, updatedAt: '2026-12-04T10:00:00.000Z' });
    await expect(store.save({ expectedVersion: 0, settings: closedPro(), actorId: 'owner-b' }))
      .rejects.toMatchObject({ code: 'ADMIN_CAPACITY_CHANGED', status: 409 });
    await expect(store.save({ expectedVersion: 2, settings: closedPro(), actorId: 'owner-b' }))
      .rejects.toMatchObject({ code: 'ADMIN_CAPACITY_CHANGED', status: 409 });
    expect(await store.save({ expectedVersion: 1, settings: defaultCapacitySettings, actorId: 'owner-b' })).toMatchObject({ version: 2, saved: true });
    expect((await store.read()).settings).toEqual(defaultCapacitySettings);
  });
  it('refuses settings that do not validate and stores nothing', async () => {
    const store = createMemoryCapacitySettingsStore();
    await expect(store.save({ expectedVersion: 0, settings: { sales: {} } as unknown as CapacitySettings, actorId: 'owner-a' }))
      .rejects.toMatchObject({ code: 'ADMIN_CAPACITY_INVALID', status: 400 });
    expect(await store.read()).toMatchObject({ saved: false, version: 0 });
  });
  it('never shares objects with the caller', async () => {
    const store = createMemoryCapacitySettingsStore();
    const settings = closedPro();
    await store.save({ expectedVersion: 0, settings, actorId: 'owner-a' });
    settings.sales.PRO = { mode: 'OPEN', cap: null };
    const read = await store.read();
    expect(read.settings.sales.PRO.mode).toBe('CLOSED');
    read.settings.sales.PRO = { mode: 'OPEN', cap: null };
    expect((await store.read()).settings.sales.PRO.mode).toBe('CLOSED');
  });
  it('starts from a given row', async () => {
    const store = createMemoryCapacitySettingsStore({ initial: { settings: closedPro(), version: 3, updatedBy: 'owner-a',
      updatedAt: t('2026-12-03T00:00:00.000Z') } });
    expect(await store.read()).toEqual({ settings: closedPro(), saved: true, version: 3, updatedAt: '2026-12-03T00:00:00.000Z' });
  });
});

describe('Prisma capacity settings store (no database)', () => {
  const p2002 = () => new Prisma.PrismaClientKnownRequestError('duplicate', { code: 'P2002', clientVersion: 'test' });
  const fake = () => {
    const delegate = { findUnique: vi.fn(), create: vi.fn(), updateMany: vi.fn() };
    return { delegate, store: createPrismaCapacitySettingsStore({ adminCapacitySetting: delegate } as never, () => t('2026-12-04T10:00:00.000Z')) };
  };
  it('reads the global row', async () => {
    const { delegate, store } = fake();
    delegate.findUnique.mockResolvedValue({ id: 'global', settings: closedPro(), version: 2, updatedBy: 'owner-a', updatedAt: t('2026-12-04T09:00:00.000Z') });
    expect(await store.read()).toEqual({ settings: closedPro(), saved: true, version: 2, updatedAt: '2026-12-04T09:00:00.000Z' });
    expect(delegate.findUnique).toHaveBeenCalledWith({ where: { id: 'global' } });
  });
  it('creates the first row and answers a lost race with ADMIN_CAPACITY_CHANGED', async () => {
    const { delegate, store } = fake();
    delegate.create.mockResolvedValueOnce({});
    expect(await store.save({ expectedVersion: 0, settings: closedPro(), actorId: 'owner-a' }))
      .toEqual({ settings: closedPro(), saved: true, version: 1, updatedAt: '2026-12-04T10:00:00.000Z' });
    expect(delegate.create).toHaveBeenCalledWith({ data: { id: 'global', settings: closedPro(), version: 1, updatedBy: 'owner-a',
      updatedAt: t('2026-12-04T10:00:00.000Z') } });
    delegate.create.mockRejectedValueOnce(p2002());
    await expect(store.save({ expectedVersion: 0, settings: closedPro(), actorId: 'owner-b' }))
      .rejects.toMatchObject({ code: 'ADMIN_CAPACITY_CHANGED', status: 409 });
    delegate.create.mockRejectedValueOnce(new Error('connection lost'));
    await expect(store.save({ expectedVersion: 0, settings: closedPro(), actorId: 'owner-b' })).rejects.toThrow('connection lost');
  });
  it('updates only the expected version and refuses a stale one', async () => {
    const { delegate, store } = fake();
    delegate.updateMany.mockResolvedValueOnce({ count: 1 });
    expect(await store.save({ expectedVersion: 3, settings: closedPro(), actorId: 'owner-a' })).toMatchObject({ version: 4, saved: true });
    expect(delegate.updateMany).toHaveBeenCalledWith({ where: { id: 'global', version: 3 }, data: { settings: closedPro(), version: 4,
      updatedBy: 'owner-a', updatedAt: t('2026-12-04T10:00:00.000Z') } });
    delegate.updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(store.save({ expectedVersion: 3, settings: closedPro(), actorId: 'owner-b' }))
      .rejects.toMatchObject({ code: 'ADMIN_CAPACITY_CHANGED', status: 409 });
  });
  it('refuses settings that do not validate before writing', async () => {
    const { delegate, store } = fake();
    await expect(store.save({ expectedVersion: 0, settings: { ...closedPro(), extra: 1 } as unknown as CapacitySettings, actorId: 'owner-a' }))
      .rejects.toMatchObject({ code: 'ADMIN_CAPACITY_INVALID', status: 400 });
    expect(delegate.create).not.toHaveBeenCalled();
  });
});
