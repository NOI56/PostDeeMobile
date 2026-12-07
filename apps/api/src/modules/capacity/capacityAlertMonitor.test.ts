import { afterEach, describe, expect, it, vi } from 'vitest';

vi.mock('../../monitoring/sentryMonitoring.js', () => ({ reportMonitoringError: vi.fn() }));

import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { CapacityAlertPush } from '../notifications/supportTeamNotifier.js';
import { createCapacityAlertMonitor } from './capacityAlertMonitor.js';
import { createMemoryCapacityAlertPushStore, type CapacityAlertPushMode } from './capacityAlertPush.js';
import { createMemoryCapacityAlertSource, createMemoryCapacityAlertStore, type CapacityAlertStore } from './capacityAlertSource.js';
import { capacityAlertRepeatMs, emptyCapacityMeasures, type CapacityMeasures } from './capacityAlerts.js';
import { createCapacityReportReader } from './capacityReportReader.js';
import { createMemoryCapacitySettingsStore } from './capacitySettingsStore.js';
import { createPlanSalesService, emptySalesPlanCounts } from './planSales.js';

const start = new Date('2026-12-04T12:00:00.000Z');
const setup = ({ alertStore = createMemoryCapacityAlertStore(), readPushMode }:
  { alertStore?: CapacityAlertStore; readPushMode?: () => Promise<CapacityAlertPushMode> } = {}) => {
  let current = start;
  let measures: CapacityMeasures = emptyCapacityMeasures();
  const planSales = createPlanSalesService({ settings: createMemoryCapacitySettingsStore(),
    readCounts: async () => ({ paying: emptySalesPlanCounts(), trials: emptySalesPlanCounts() }) });
  const readReport = createCapacityReportReader({ planSales, source: createMemoryCapacityAlertSource(() => measures), alertStore });
  const pushes: CapacityAlertPush[] = [];
  const notify = vi.fn(async (alert: CapacityAlertPush) => { pushes.push(alert); });
  const monitor = createCapacityAlertMonitor({ readReport, alertStore, notify, now: () => current, ...(readPushMode ? { readPushMode } : {}) });
  return {
    monitor, notify, pushes, alertStore,
    set: (edit: (m: CapacityMeasures) => void) => { measures = emptyCapacityMeasures(); edit(measures); },
    advance: (ms: number) => { current = new Date(current.getTime() + ms); }
  };
};

afterEach(() => {
  vi.useRealTimers();
  vi.mocked(reportMonitoringError).mockClear();
});

describe('capacity alert monitor', () => {
  it('pushes a check once per level, at once on a rise, and again after 12 hours', async () => {
    const t = setup();
    await t.monitor.runOnce();
    expect(t.notify).not.toHaveBeenCalled();

    t.set(m => { m.platforms.TIKTOK.published = 1000; });
    await t.monitor.runOnce();
    expect(t.pushes).toEqual([{ id: 'posts:TIKTOK', kind: 'POSTS', platform: 'TIKTOK', provider: null, plan: null,
      value: 1000, attempts: null, watchAt: 1000, problemAt: 3000, level: 'WATCH' }]);
    expect(await t.alertStore.list()).toEqual([{ checkId: 'posts:TIKTOK', level: 'WATCH', value: 1000,
      lastSentAt: start.toISOString(), updatedAt: expect.any(String) }]);

    t.advance(15 * 60_000);
    await t.monitor.runOnce();
    expect(t.notify).toHaveBeenCalledTimes(1);

    t.set(m => { m.platforms.TIKTOK.published = 3000; });
    t.advance(15 * 60_000);
    await t.monitor.runOnce();
    expect(t.pushes.map(p => p.level)).toEqual(['WATCH', 'PROBLEM']);

    // Back to OK and up to WATCH again within 12 hours: no push, the row stays.
    t.set(() => {});
    await t.monitor.runOnce();
    t.set(m => { m.platforms.TIKTOK.published = 1500; });
    await t.monitor.runOnce();
    expect(t.notify).toHaveBeenCalledTimes(2);
    expect((await t.alertStore.list())[0]).toMatchObject({ level: 'PROBLEM', value: 3000 });

    t.advance(capacityAlertRepeatMs);
    await t.monitor.runOnce();
    expect(t.pushes.map(p => p.level)).toEqual(['WATCH', 'PROBLEM', 'WATCH']);
    expect((await t.alertStore.list())[0]).toMatchObject({ level: 'WATCH', value: 1500 });
  });

  it('pushes each check that crossed a level on its own', async () => {
    const t = setup();
    t.set(m => {
      m.platforms.YOUTUBE_SHORTS = { published: 5, failed: 0, paid: 0, free: 5, limitFailures: 0 };
      m.platforms.THREADS = { published: 0, failed: 40, paid: 40, free: 0, limitFailures: 2 };
    });
    await t.monitor.runOnce();
    expect(t.pushes.map(p => [p.id, p.level])).toEqual([
      ['posts:YOUTUBE_SHORTS:FREE', 'PROBLEM'], ['failures:THREADS', 'PROBLEM'], ['limitFailure:THREADS', 'WATCH']
    ]);
  });

  it('does not push a check another instance already claimed', async () => {
    const alertStore = createMemoryCapacityAlertStore();
    const first = setup({ alertStore });
    const second = setup({ alertStore });
    first.set(m => { m.freeDeliveriesThisMonth = 20; });
    second.set(m => { m.freeDeliveriesThisMonth = 20; });
    // Both read "never pushed" before either claims.
    const claim = alertStore.claim;
    let release: () => void = () => {};
    const gate = new Promise<void>(resolve => { release = resolve; });
    alertStore.claim = async input => { await gate; return claim(input); };
    const runs = Promise.all([first.monitor.runOnce(), second.monitor.runOnce()]);
    await new Promise(resolve => setTimeout(resolve, 0));
    release();
    await runs;
    expect(first.notify.mock.calls.length + second.notify.mock.calls.length).toBe(1);
  });

  it('never throws: a failed read or claim is reported and the other checks still push', async () => {
    const failing = setup();
    const broken = createMonitorWithBrokenReport();
    await expect(broken.runOnce()).resolves.toBeUndefined();
    expect(reportMonitoringError).toHaveBeenCalledWith(expect.any(Error), { operation: 'capacityAlerts.read' });

    failing.set(m => { m.platforms.TIKTOK.limitFailures = 1; m.platforms.THREADS.limitFailures = 1; });
    const claim = failing.alertStore.claim;
    failing.alertStore.claim = async input => {
      if (input.checkId === 'limitFailure:TIKTOK') throw new Error('database down');
      return claim(input);
    };
    await expect(failing.monitor.runOnce()).resolves.toBeUndefined();
    expect(failing.pushes.map(p => p.id)).toEqual(['limitFailure:THREADS']);
    expect(reportMonitoringError).toHaveBeenCalledWith(expect.any(Error), { operation: 'capacityAlerts.push' });

    failing.notify.mockRejectedValueOnce(new Error('push down'));
    failing.set(m => { m.platforms.INSTAGRAM_REELS.limitFailures = 1; });
    await expect(failing.monitor.runOnce()).resolves.toBeUndefined();
  });

  it('pushes and claims nothing while the push mode is OFF, and pushes on the next run once it is back on', async () => {
    const pushStore = createMemoryCapacityAlertPushStore();
    await pushStore.save({ mode: 'OFF', actorId: 'owner' });
    const readPushMode = vi.fn(async () => (await pushStore.read()).mode);
    const t = setup({ readPushMode });
    t.set(m => { m.platforms.TIKTOK.published = 3000; m.platforms.THREADS.limitFailures = 1; });
    await t.monitor.runOnce();
    expect(t.notify).not.toHaveBeenCalled();
    expect(await t.alertStore.list()).toEqual([]);
    // Read once per run, not once per check.
    expect(readPushMode).toHaveBeenCalledTimes(1);

    await pushStore.save({ mode: 'ALL', actorId: 'owner' });
    t.advance(15 * 60_000);
    await t.monitor.runOnce();
    expect(t.pushes.map(p => [p.id, p.level])).toEqual([['posts:TIKTOK', 'PROBLEM'], ['limitFailure:THREADS', 'WATCH']]);
  });

  it('skips WATCH checks without claiming them under PROBLEM_ONLY, still pushes PROBLEM and a later rise', async () => {
    const pushStore = createMemoryCapacityAlertPushStore();
    await pushStore.save({ mode: 'PROBLEM_ONLY', actorId: 'owner' });
    const t = setup({ readPushMode: async () => (await pushStore.read()).mode });
    t.set(m => { m.platforms.TIKTOK.published = 1000; m.platforms.INSTAGRAM_REELS.published = 3000; });
    await t.monitor.runOnce();
    expect(t.pushes.map(p => [p.id, p.level])).toEqual([['posts:INSTAGRAM_REELS', 'PROBLEM']]);
    expect((await t.alertStore.list()).map(row => row.checkId)).toEqual(['posts:INSTAGRAM_REELS']);

    // The skipped WATCH rises to PROBLEM: pushed at once.
    t.set(m => { m.platforms.TIKTOK.published = 3000; m.platforms.INSTAGRAM_REELS.published = 3000; });
    t.advance(15 * 60_000);
    await t.monitor.runOnce();
    expect(t.pushes.map(p => [p.id, p.level])).toEqual([['posts:INSTAGRAM_REELS', 'PROBLEM'], ['posts:TIKTOK', 'PROBLEM']]);

    // A WATCH skipped under PROBLEM_ONLY is pushed on the next run after switching back to ALL.
    t.set(m => { m.platforms.FACEBOOK_REELS.published = 1000; m.platforms.TIKTOK.published = 3000; m.platforms.INSTAGRAM_REELS.published = 3000; });
    t.advance(15 * 60_000);
    await t.monitor.runOnce();
    expect(t.notify).toHaveBeenCalledTimes(2);
    await pushStore.save({ mode: 'ALL', actorId: 'owner' });
    t.advance(15 * 60_000);
    await t.monitor.runOnce();
    expect(t.pushes.map(p => [p.id, p.level]).slice(2)).toEqual([['posts:FACEBOOK_REELS', 'WATCH']]);
  });

  it('sends nothing and never throws when the push mode cannot be read', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const t = setup({ readPushMode: async () => { throw new Error('database down'); } });
    t.set(m => { m.platforms.TIKTOK.published = 3000; });
    await expect(t.monitor.runOnce()).resolves.toBeUndefined();
    expect(t.notify).not.toHaveBeenCalled();
    expect(await t.alertStore.list()).toEqual([]);
    expect(reportMonitoringError).toHaveBeenCalledWith(expect.any(Error), { operation: 'capacityAlerts.pushMode' });
    expect(warn).toHaveBeenCalledWith('Capacity alert check could not read the push mode', 'Error');
    warn.mockRestore();
  });

  it('pushes every level as before when no push mode reader is given', async () => {
    const t = setup();
    t.set(m => { m.platforms.TIKTOK.published = 1000; m.platforms.INSTAGRAM_REELS.published = 3000; });
    await t.monitor.runOnce();
    expect(t.pushes.map(p => [p.id, p.level])).toEqual([['posts:TIKTOK', 'WATCH'], ['posts:INSTAGRAM_REELS', 'PROBLEM']]);
  });

  it('runs about a minute after start, then every 15 minutes, never overlapping', async () => {
    vi.useFakeTimers();
    let finish: () => void = () => {};
    const readReport = vi.fn(() => new Promise<never>((_resolve, reject) => { finish = () => reject(new Error('slow')); }));
    const monitor = createCapacityAlertMonitor({ readReport, alertStore: createMemoryCapacityAlertStore(), notify: async () => {} });
    monitor.start();
    monitor.start();
    await vi.advanceTimersByTimeAsync(59_999);
    expect(readReport).toHaveBeenCalledTimes(0);
    await vi.advanceTimersByTimeAsync(1);
    expect(readReport).toHaveBeenCalledTimes(1);
    // Still running at the first interval: no second run starts.
    await vi.advanceTimersByTimeAsync(15 * 60_000);
    expect(readReport).toHaveBeenCalledTimes(1);
    finish();
    await vi.advanceTimersByTimeAsync(15 * 60_000);
    expect(readReport).toHaveBeenCalledTimes(2);
    finish();
    await monitor.drain();
    await vi.advanceTimersByTimeAsync(60 * 60_000);
    expect(readReport).toHaveBeenCalledTimes(2);
  });
});

const createMonitorWithBrokenReport = () => createCapacityAlertMonitor({
  readReport: async () => { throw new Error('database down'); },
  alertStore: createMemoryCapacityAlertStore(), notify: async () => {}
});
