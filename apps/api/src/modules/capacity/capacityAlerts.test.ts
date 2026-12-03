import { describe, expect, it } from 'vitest';
import {
  buildCapacityChecks, capacityAlertRepeatMs, emptyCapacityMeasures, shouldPushCapacityAlert,
  type CapacityAlertRecord, type CapacityMeasures
} from './capacityAlerts.js';
import { cloneCapacitySettings, defaultCapacitySettings, type CapacitySettings } from './capacitySettings.js';
import { emptySalesPlanCounts } from './planSales.js';

const build = ({ measures = emptyCapacityMeasures(), settings = cloneCapacitySettings(defaultCapacitySettings),
  paying = emptySalesPlanCounts(), records = [] }: {
  measures?: CapacityMeasures; settings?: CapacitySettings; paying?: ReturnType<typeof emptySalesPlanCounts>;
  records?: CapacityAlertRecord[];
} = {}) => buildCapacityChecks({ measures, settings, paying, records });
const byId = (checks: ReturnType<typeof build>, id: string) => {
  const check = checks.find(c => c.id === id);
  if (!check) throw new Error(`missing ${id}`);
  return check;
};
const measuresWith = (edit: (m: CapacityMeasures) => void) => {
  const m = emptyCapacityMeasures();
  edit(m);
  return m;
};

describe('capacity checks', () => {
  it('lists every check in a fixed order with the default levels, all OK when nothing happened', () => {
    const checks = build();
    expect(checks.map(c => c.id)).toEqual([
      'posts:YOUTUBE_SHORTS:PAID', 'posts:YOUTUBE_SHORTS:FREE',
      'posts:TIKTOK', 'posts:INSTAGRAM_REELS', 'posts:FACEBOOK_REELS', 'posts:THREADS',
      'credits:FREE',
      'failures:TIKTOK', 'failures:YOUTUBE_SHORTS', 'failures:INSTAGRAM_REELS', 'failures:FACEBOOK_REELS', 'failures:THREADS',
      'limitFailure:TIKTOK', 'limitFailure:YOUTUBE_SHORTS', 'limitFailure:INSTAGRAM_REELS', 'limitFailure:FACEBOOK_REELS',
      'limitFailure:THREADS'
    ]);
    expect(checks.every(c => c.level === 'OK' && c.value === 0 && c.lastSentLevel === null && c.lastSentAt === null)).toBe(true);
    expect(byId(checks, 'posts:YOUTUBE_SHORTS:PAID')).toEqual({
      id: 'posts:YOUTUBE_SHORTS:PAID', kind: 'POSTS', platform: 'YOUTUBE_SHORTS', provider: 'PAID', plan: null,
      value: 0, attempts: null, watchAt: 300, problemAt: 800, level: 'OK', lastSentLevel: null, lastSentAt: null
    });
    expect(byId(checks, 'posts:YOUTUBE_SHORTS:FREE')).toMatchObject({ provider: 'FREE', watchAt: 4, problemAt: 5 });
    expect(byId(checks, 'posts:TIKTOK')).toMatchObject({ kind: 'POSTS', provider: null, watchAt: 1000, problemAt: 3000 });
    expect(byId(checks, 'credits:FREE')).toMatchObject({ kind: 'FREE_CREDITS', platform: null, provider: 'FREE', watchAt: 16, problemAt: 20 });
    expect(byId(checks, 'failures:THREADS')).toMatchObject({ kind: 'FAILURES', attempts: 0, watchAt: 10, problemAt: 30 });
    expect(byId(checks, 'limitFailure:TIKTOK')).toMatchObject({ kind: 'LIMIT_FAILURE', watchAt: 1, problemAt: null, attempts: null });
  });

  it('counts paid and free YouTube posts apart and every provider for the other channels', () => {
    const checks = build({ measures: measuresWith(m => {
      m.platforms.YOUTUBE_SHORTS = { published: 900, failed: 10, paid: 800, free: 4, limitFailures: 0 };
      m.platforms.TIKTOK = { published: 999, failed: 1, paid: 600, free: 400, limitFailures: 0 };
      m.platforms.THREADS = { published: 2999, failed: 0, paid: 2999, free: 0, limitFailures: 0 };
    }) });
    expect(byId(checks, 'posts:YOUTUBE_SHORTS:PAID')).toMatchObject({ value: 800, level: 'PROBLEM' });
    expect(byId(checks, 'posts:YOUTUBE_SHORTS:FREE')).toMatchObject({ value: 4, level: 'WATCH' });
    expect(byId(checks, 'posts:TIKTOK')).toMatchObject({ value: 1000, level: 'WATCH' });
    expect(byId(checks, 'posts:THREADS')).toMatchObject({ value: 2999, level: 'WATCH' });
    expect(byId(checks, 'posts:INSTAGRAM_REELS').level).toBe('OK');
  });

  it.each([[299, 'OK'], [300, 'WATCH'], [799, 'WATCH'], [800, 'PROBLEM'], [5000, 'PROBLEM']] as const)(
    'puts %i paid YouTube posts at %s', (paid, level) => {
      const checks = build({ measures: measuresWith(m => { m.platforms.YOUTUBE_SHORTS.paid = paid; }) });
      expect(byId(checks, 'posts:YOUTUBE_SHORTS:PAID').level).toBe(level);
    });

  it('rounds the free-plan watch levels up from the percentages the owner typed', () => {
    const settings = cloneCapacitySettings(defaultCapacitySettings);
    settings.alerts.youtubeFree = { dailyCap: 7, watchPercent: 80 };
    settings.alerts.freeCredits = { monthlyCredits: 1000, watchPercent: 100 };
    const checks = build({ settings, measures: measuresWith(m => { m.platforms.YOUTUBE_SHORTS.free = 6; m.freeDeliveriesThisMonth = 1000; }) });
    expect(byId(checks, 'posts:YOUTUBE_SHORTS:FREE')).toMatchObject({ value: 6, watchAt: 6, problemAt: 7, level: 'WATCH' });
    // Watch and problem at the same number: the higher level wins.
    expect(byId(checks, 'credits:FREE')).toMatchObject({ value: 1000, watchAt: 1000, problemAt: 1000, level: 'PROBLEM' });
  });

  it.each([
    [9, 9, 'OK'], [10, 100, 'WATCH'], [10, 101, 'OK'], [29, 30, 'WATCH'], [30, 120, 'PROBLEM'], [30, 121, 'WATCH'], [400, 4000, 'WATCH']
  ] as const)('puts %i failures of %i attempts at %s', (failed, attempts, level) => {
    const checks = build({ measures: measuresWith(m => {
      m.platforms.INSTAGRAM_REELS = { published: attempts - failed, failed, paid: 0, free: 0, limitFailures: 0 };
    }) });
    expect(byId(checks, 'failures:INSTAGRAM_REELS')).toMatchObject({ value: failed, attempts, level });
  });

  it('warns on the first limit failure and never calls it a problem', () => {
    const checks = build({ measures: measuresWith(m => { m.platforms.FACEBOOK_REELS.limitFailures = 1; m.platforms.TIKTOK.limitFailures = 500; }) });
    expect(byId(checks, 'limitFailure:FACEBOOK_REELS')).toMatchObject({ value: 1, level: 'WATCH' });
    expect(byId(checks, 'limitFailure:TIKTOK')).toMatchObject({ value: 500, level: 'WATCH' });
    expect(byId(checks, 'limitFailure:THREADS').level).toBe('OK');
  });

  it('checks capped plans only, watching from the share of the cap and a problem when full', () => {
    const settings = cloneCapacitySettings(defaultCapacitySettings);
    settings.sales.STARTER = { mode: 'CAPPED', cap: 100 };
    settings.sales.PRO = { mode: 'CLOSED', cap: null };
    settings.sales.BUSINESS = { mode: 'CAPPED', cap: 15 };
    let checks = build({ settings, paying: { STARTER: 89, PRO: 999, BUSINESS: 15 } });
    expect(checks.filter(c => c.kind === 'PLAN_CAP').map(c => c.id)).toEqual(['planCap:STARTER', 'planCap:BUSINESS']);
    expect(byId(checks, 'planCap:STARTER')).toEqual({
      id: 'planCap:STARTER', kind: 'PLAN_CAP', platform: null, provider: null, plan: 'STARTER',
      value: 89, attempts: null, watchAt: 90, problemAt: 100, level: 'OK', lastSentLevel: null, lastSentAt: null
    });
    expect(byId(checks, 'planCap:BUSINESS')).toMatchObject({ value: 15, watchAt: 14, problemAt: 15, level: 'PROBLEM' });
    checks = build({ settings, paying: { STARTER: 90, PRO: 0, BUSINESS: 20 } });
    expect(byId(checks, 'planCap:STARTER').level).toBe('WATCH');
    expect(byId(checks, 'planCap:BUSINESS').level).toBe('PROBLEM');
  });

  it('uses the owner\'s saved levels', () => {
    const settings = cloneCapacitySettings(defaultCapacitySettings);
    settings.alerts.otherChannels = { watch: 5, problem: 6 };
    settings.alerts.failures = { watchCount: 1, watchPercent: 1, problemCount: 2, problemPercent: 50 };
    const checks = build({ settings, measures: measuresWith(m => { m.platforms.THREADS = { published: 4, failed: 2, paid: 0, free: 0, limitFailures: 0 }; }) });
    expect(byId(checks, 'posts:THREADS')).toMatchObject({ value: 6, watchAt: 5, problemAt: 6, level: 'PROBLEM' });
    expect(byId(checks, 'failures:THREADS')).toMatchObject({ value: 2, attempts: 6, level: 'WATCH' });
  });

  it('shows the last push of each check', () => {
    const checks = build({ records: [
      { checkId: 'posts:TIKTOK', level: 'PROBLEM', value: 3100, lastSentAt: '2026-12-04T01:00:00.000Z', updatedAt: '2026-12-04T01:00:00.000Z' },
      { checkId: 'planCap:PRO', level: 'WATCH', value: 90, lastSentAt: '2026-12-01T00:00:00.000Z', updatedAt: '2026-12-01T00:00:00.000Z' }
    ] });
    expect(byId(checks, 'posts:TIKTOK')).toMatchObject({ level: 'OK', lastSentLevel: 'PROBLEM', lastSentAt: '2026-12-04T01:00:00.000Z' });
    expect(checks.some(c => c.id === 'planCap:PRO')).toBe(false);
  });
});

describe('capacity alert repeat rule', () => {
  const now = new Date('2026-12-04T12:00:00.000Z');
  const ago = (ms: number) => new Date(now.getTime() - ms).toISOString();
  it.each([
    ['OK with no push before', 'OK', null, null, false],
    ['OK after a problem', 'OK', 'PROBLEM', ago(capacityAlertRepeatMs * 3), false],
    ['the first watch', 'WATCH', null, null, true],
    ['the first problem', 'PROBLEM', null, null, true],
    ['a rise from watch to problem at once', 'PROBLEM', 'WATCH', ago(60_000), true],
    ['the same watch within 12 hours', 'WATCH', 'WATCH', ago(capacityAlertRepeatMs - 1), false],
    ['the same watch after 12 hours', 'WATCH', 'WATCH', ago(capacityAlertRepeatMs), true],
    ['a fall from problem to watch within 12 hours', 'WATCH', 'PROBLEM', ago(60_000), false],
    ['a watch 12 hours after a problem', 'WATCH', 'PROBLEM', ago(capacityAlertRepeatMs), true],
    ['the same problem within 12 hours', 'PROBLEM', 'PROBLEM', ago(capacityAlertRepeatMs - 1), false],
    ['a push stamped in the future (clock moved back)', 'PROBLEM', 'PROBLEM', new Date(now.getTime() + 60_000).toISOString(), false]
  ] as const)('%s', (_name, level, lastSentLevel, lastSentAt, push) => {
    expect(shouldPushCapacityAlert({ level, lastSentLevel, lastSentAt }, now)).toBe(push);
  });
});
