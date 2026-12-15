import { describe, expect, it, vi } from 'vitest';

vi.mock('../../monitoring/sentryMonitoring.js', () => ({ reportMonitoringError: vi.fn() }));

import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { PostProxyApiError, PostProxyRequestError, type PostProxyPost } from '../postProxy/postProxyClient.js';
import { createFakePostProxyClient } from '../postProxy/fakePostProxyClient.js';
import type { PostProxyStatsRecord } from '../postProxy/postProxyPostStats.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createInMemoryPostStatsStore, type MemoryPostStatsRowSeed } from './postStatsStore.js';
import { createPostStatsSyncSweeper } from './postStatsSync.js';

const hourMs = 60 * 60 * 1000;
const dayMs = 24 * hourMs;
const nowDate = new Date('2026-12-01T12:00:00.000Z');
const ago = (ms: number) => new Date(nowDate.getTime() - ms).toISOString();

const snapshot = (recordedAt: string, impressions: number, extra: Record<string, number> = {}): PostProxyStatsRecord =>
  ({ stats: { impressions, likes: 1, comments: 0, shares: 0, ...extra }, rawStats: null, recordedAt });

const seed = (store: ReturnType<typeof createInMemoryPostStatsStore>, id: string, overrides: Partial<MemoryPostStatsRowSeed> = {}) =>
  store.seedRow({
    id, postId: `post-${id}`, userId: 'paid-owner', platform: 'TIKTOK', providerPostId: `pp-${id}`,
    publishedAt: ago(5 * hourMs), ...overrides
  });

const setup = ({ plans = {}, livePostIds = [], ...options }: {
  plans?: Record<string, SubscriptionPlan>;
  // PostProxy still has these posts (getPost answers); the fake answers
  // not_found for every other id, as for a post deleted at PostProxy.
  livePostIds?: string[];
  batchSize?: number;
  maxCallsPerRun?: number;
} = {}) => {
  const client = createFakePostProxyClient();
  const store = createInMemoryPostStatsStore();
  const log = vi.fn();
  const readOwnerPlan = vi.fn(async (userId: string) => plans[userId] ?? (userId.startsWith('paid') ? 'PRO' : 'BASIC'));
  const sweeperClient = {
    getPostStats: client.getPostStats,
    getPost: async (id: string) => client.getPost(id).catch((error: unknown) => {
      if (livePostIds.includes(id) && error instanceof PostProxyApiError && error.kind === 'not_found') {
        return { id } as PostProxyPost;
      }
      throw error;
    })
  };
  const sweeper = createPostStatsSyncSweeper({
    client: sweeperClient, store, readOwnerPlan, now: () => nowDate, log, ...options
  });
  return { client, store, sweeper, log, readOwnerPlan };
};

const badResponse = () => new PostProxyApiError({ operation: 'getPostStats', kind: 'bad_response' });

describe('post stats sync', () => {
  it('writes the newest totals, statsUpdatedAt and one row per UTC day (the last snapshot of each day)', async () => {
    const { client, store, sweeper } = setup();
    seed(store, 'a', { publishedAt: ago(2 * dayMs) });
    client.setPostStats('pp-a', [{ platform: 'tiktok', records: [
      snapshot('2026-11-29T13:00:00.000Z', 100),
      snapshot('2026-11-29T23:59:00.000Z', 150),
      snapshot('2026-11-30T02:00:00.000Z', 300),
      snapshot('2026-12-01T10:00:00.000Z', 420, { likes: 9, comments: 3, shares: 2 })
    ] }]);

    const result = await sweeper.runOnce();

    expect(result).toMatchObject({ calls: 1, updated: 1, checked: 0, stopped: false });
    expect(store.readRow('a')).toMatchObject({
      totals: { views: 420, likes: 9, comments: 3, shares: 2 },
      statsUpdatedAt: '2026-12-01T10:00:00.000Z',
      statsCheckedAt: nowDate.toISOString(),
      days: [
        { day: '2026-11-29', totals: { views: 150, likes: 1, comments: 0, shares: 0 } },
        { day: '2026-11-30', totals: { views: 300, likes: 1, comments: 0, shares: 0 } },
        { day: '2026-12-01', totals: { views: 420, likes: 9, comments: 3, shares: 2 } }
      ]
    });
  });

  it('rewrites only days from the last stored day on, and only when PostProxy has newer numbers', async () => {
    const { client, store, sweeper } = setup();
    seed(store, 'a', {
      publishedAt: ago(3 * dayMs), statsUpdatedAt: '2026-11-30T20:00:00.000Z', statsCheckedAt: ago(7 * hourMs),
      totals: { views: 200, likes: 1, comments: 0, shares: 0 },
      days: [{ day: '2026-11-29', totals: { views: 999, likes: 0, comments: 0, shares: 0 } }]
    });
    client.setPostStats('pp-a', [{ platform: 'tiktok', records: [
      snapshot('2026-11-29T10:00:00.000Z', 50),
      snapshot('2026-11-30T20:00:00.000Z', 200),
      snapshot('2026-12-01T08:00:00.000Z', 260)
    ] }]);
    await sweeper.runOnce();
    expect(store.readRow('a')!.days).toEqual([
      { day: '2026-11-29', totals: { views: 999, likes: 0, comments: 0, shares: 0 } },
      { day: '2026-11-30', totals: { views: 200, likes: 1, comments: 0, shares: 0 } },
      { day: '2026-12-01', totals: { views: 260, likes: 1, comments: 0, shares: 0 } }
    ]);

    // Nothing newer: only the check time moves.
    const unchanged = setup();
    seed(unchanged.store, 'b', { statsUpdatedAt: '2026-12-01T08:00:00.000Z', statsCheckedAt: ago(3 * hourMs),
      totals: { views: 260, likes: 1, comments: 0, shares: 0 } });
    unchanged.client.setPostStats('pp-b', [{ platform: 'tiktok', records: [snapshot('2026-12-01T08:00:00.000Z', 1)] }]);
    expect(await unchanged.sweeper.runOnce()).toMatchObject({ updated: 0, checked: 1 });
    expect(unchanged.store.readRow('b')).toMatchObject({
      totals: { views: 260 }, statsCheckedAt: nowDate.toISOString()
    });
  });

  it('reads only due rows by PostProxy rhythm and never posts older than 30 days or younger than an hour', async () => {
    const { client, store, sweeper } = setup();
    seed(store, 'fresh', { publishedAt: ago(30 * 60_000) });
    seed(store, 'young-checked', { publishedAt: ago(10 * hourMs), statsCheckedAt: ago(hourMs) });
    seed(store, 'young-due', { publishedAt: ago(10 * hourMs), statsCheckedAt: ago(2 * hourMs) });
    seed(store, 'week-checked', { publishedAt: ago(3 * dayMs), statsCheckedAt: ago(5 * hourMs) });
    seed(store, 'week-due', { publishedAt: ago(3 * dayMs), statsCheckedAt: ago(6 * hourMs) });
    seed(store, 'month-checked', { publishedAt: ago(20 * dayMs), statsCheckedAt: ago(20 * hourMs) });
    seed(store, 'month-due', { publishedAt: ago(20 * dayMs), statsCheckedAt: ago(dayMs) });
    seed(store, 'old', { publishedAt: ago(31 * dayMs) });
    seed(store, 'never', { publishedAt: ago(4 * hourMs) });

    await sweeper.runOnce();

    // Never checked first, then the longest unchecked.
    expect(client.statsRequests).toEqual([['pp-never', 'pp-month-due', 'pp-week-due', 'pp-young-due']]);
  });

  it('skips direct TikTok, PostPeer, unpublished and id-less rows', async () => {
    const { client, store, sweeper } = setup();
    seed(store, 'direct', { deliveryProvider: 'TIKTOK' });
    seed(store, 'postpeer', { publishProvider: 'POSTPEER' });
    seed(store, 'pending', { status: 'PENDING' });
    seed(store, 'failed', { status: 'FAILED' });
    seed(store, 'no-id', { providerPostId: undefined });
    seed(store, 'counted');
    await sweeper.runOnce();
    expect(client.statsRequests).toEqual([['pp-counted']]);
  });

  it('reads only owners whose plan includes stats; free members wait their turn', async () => {
    const { client, store, sweeper, readOwnerPlan } = setup({ plans: { trial: 'STARTER', business: 'BUSINESS' } });
    seed(store, 'free', { userId: 'free-owner' });
    seed(store, 'free-2', { userId: 'free-owner' });
    seed(store, 'trial', { userId: 'trial' });
    seed(store, 'business', { userId: 'business' });
    const result = await sweeper.runOnce();
    expect(client.statsRequests[0]!.sort()).toEqual(['pp-business', 'pp-trial']);
    expect(result.checked).toBe(4);
    expect(store.readRow('free')!.statsCheckedAt).toBe(nowDate.toISOString());
    // One plan read per owner per run.
    expect(readOwnerPlan).toHaveBeenCalledTimes(3);
  });

  it('leaves an owner whose plan could not be read for the next run', async () => {
    const { client, store, sweeper, readOwnerPlan } = setup();
    readOwnerPlan.mockRejectedValueOnce(new Error('database down'));
    seed(store, 'a');
    await sweeper.runOnce();
    expect(client.statsRequests).toEqual([]);
    expect(store.readRow('a')!.statsCheckedAt).toBeUndefined();
  });

  it('asks 50 post ids per call and stops at the calls-per-run bound', async () => {
    const { client, store, sweeper } = setup({ maxCallsPerRun: 2 });
    for (let index = 0; index < 130; index += 1) seed(store, `r${String(index).padStart(3, '0')}`);
    const result = await sweeper.runOnce();
    expect(client.statsRequests.map((ids) => ids.length)).toEqual([50, 50]);
    expect(result.calls).toBe(2);
    // The ones asked are checked (no snapshots yet); the rest are first next run.
    expect(result.checked).toBe(100);
    client.statsRequests.length = 0;
    await sweeper.runOnce();
    expect(client.statsRequests.map((ids) => ids.length)).toEqual([30]);
  });

  it.each([
    ['unavailable', new PostProxyApiError({ operation: 'getPostStats', status: 503, kind: 'unavailable' })],
    ['unauthorized', new PostProxyApiError({ operation: 'getPostStats', status: 401, kind: 'unauthorized' })],
    ['rate limited', new PostProxyApiError({ operation: 'getPostStats', status: 429, kind: 'rate_limited' })],
    ['network', new PostProxyRequestError({ operation: 'getPostStats', kind: 'network' })]
  ])('stops the whole run when PostProxy is %s, without marking anything', async (_name, error) => {
    const { client, store, sweeper } = setup({ batchSize: 1 });
    seed(store, 'a');
    seed(store, 'b');
    client.failNext(error);
    const result = await sweeper.runOnce();
    expect(result).toMatchObject({ stopped: true, calls: 1 });
    expect(client.statsRequests).toEqual([]);
    expect(store.readRow('a')!.statsCheckedAt).toBeUndefined();
    expect(store.readRow('b')!.statsCheckedAt).toBeUndefined();
    expect(reportMonitoringError).toHaveBeenCalled();
  });

  it('skips a post PostProxy still has but cannot answer for, reports it and goes on with the next batch', async () => {
    const { client, store, sweeper } = setup({ batchSize: 1, livePostIds: ['pp-a'] });
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    vi.mocked(reportMonitoringError).mockClear();
    seed(store, 'a', { publishedAt: ago(5 * hourMs) });
    seed(store, 'b', { publishedAt: ago(6 * hourMs) });
    client.setPostStats('pp-b', [{ platform: 'tiktok', records: [snapshot('2026-12-01T11:00:00.000Z', 5)] }]);
    client.failNext(badResponse());
    const result = await sweeper.runOnce();
    // The stats call for a, the check that PostProxy still has a, then b.
    expect(client.calls).toEqual(['getPostStats', 'getPost', 'getPostStats']);
    expect(result).toMatchObject({ calls: 3, updated: 1, skippedBatches: 1, gone: 0, stopped: false });
    expect(store.readRow('a')!.statsCheckedAt).toBe(nowDate.toISOString());
    expect(store.readRow('b')!.totals.views).toBe(5);
    expect(reportMonitoringError).toHaveBeenCalledTimes(1);
    expect(reportMonitoringError).toHaveBeenCalledWith(expect.any(PostProxyApiError), { operation: 'postStats.sync.getPostStats' });
    expect(JSON.stringify(warn.mock.calls)).not.toContain('pp-a');
    warn.mockRestore();
  });

  it('finds a post deleted at PostProxy inside a batch, keeps the others\' numbers and never asks for it again', async () => {
    const { client, store, sweeper, log } = setup();
    vi.mocked(reportMonitoringError).mockClear();
    seed(store, 'a');
    seed(store, 'b');
    seed(store, 'c');
    client.setPostStats('pp-a', [{ platform: 'tiktok', records: [snapshot('2026-12-01T11:00:00.000Z', 10)] }]);
    client.setPostStats('pp-c', [{ platform: 'tiktok', records: [snapshot('2026-12-01T11:00:00.000Z', 30)] }]);
    client.failStatsFor('pp-b', badResponse());

    const result = await sweeper.runOnce();

    // The batch is halved until b stands alone; PostProxy no longer has b.
    expect(client.statsRequests).toEqual([['pp-a', 'pp-b', 'pp-c'], ['pp-a', 'pp-b'], ['pp-a'], ['pp-b'], ['pp-c']]);
    expect(client.calls.filter((call) => call === 'getPost')).toHaveLength(1);
    expect(result).toMatchObject({ calls: 6, updated: 2, skippedBatches: 0, gone: 1, stopped: false });
    expect(store.readRow('a')!.totals.views).toBe(10);
    expect(store.readRow('c')!.totals.views).toBe(30);
    expect(reportMonitoringError).not.toHaveBeenCalled();
    // b's numbers can no longer change: it is done for its whole 30-day window.
    expect(store.readRow('b')!.statsCheckedAt).toBe(new Date(Date.parse(ago(5 * hourMs)) + 30 * dayMs).toISOString());
    for (const laterMs of [3 * hourMs, 3 * dayMs, 20 * dayMs]) {
      const due = await store.listDueRows({ now: new Date(nowDate.getTime() + laterMs).toISOString(), limit: 50 });
      expect(due.map((row) => row.id)).not.toContain('b');
    }
    expect(log).toHaveBeenCalledWith('Post stats sync', { calls: 6, updated: 2, checked: 0, skippedBatches: 0, gone: 1 });
    expect(JSON.stringify(log.mock.calls)).not.toContain('pp-b');
  });

  it('gives up the rest of a batch it could not split within the calls-per-run bound, without reporting', async () => {
    const { client, store, sweeper } = setup({ maxCallsPerRun: 2 });
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    vi.mocked(reportMonitoringError).mockClear();
    seed(store, 'a');
    seed(store, 'b');
    seed(store, 'c');
    client.failStatsFor('pp-b', badResponse());
    const result = await sweeper.runOnce();
    expect(client.statsRequests).toEqual([['pp-a', 'pp-b', 'pp-c'], ['pp-a', 'pp-b']]);
    expect(result).toMatchObject({ calls: 2, updated: 0, checked: 3, gone: 0, stopped: false });
    // Every row waits its next turn.
    for (const id of ['a', 'b', 'c']) expect(store.readRow(id)!.statsCheckedAt).toBe(nowDate.toISOString());
    expect(reportMonitoringError).not.toHaveBeenCalled();
    warn.mockRestore();
  });

  it('stops the run, without marking anything, when PostProxy goes down while it checks the post behind a failure', async () => {
    const { client, store, sweeper } = setup({ batchSize: 1 });
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    seed(store, 'a', { publishedAt: ago(5 * hourMs) });
    seed(store, 'b', { publishedAt: ago(6 * hourMs) });
    client.failStatsFor('pp-a', badResponse());
    client.getPost = async () => {
      throw new PostProxyApiError({ operation: 'getPost', status: 503, kind: 'unavailable' });
    };
    const result = await sweeper.runOnce();
    expect(result).toMatchObject({ stopped: true, calls: 2 });
    expect(client.statsRequests).toEqual([['pp-a']]);
    expect(store.readRow('a')!.statsCheckedAt).toBeUndefined();
    expect(store.readRow('b')!.statsCheckedAt).toBeUndefined();
    error.mockRestore();
  });

  it('does nothing while PostProxy calls are paused and runs one sweep at a time', async () => {
    const paused = createPostStatsSyncSweeper({
      client: createFakePostProxyClient(), store: createInMemoryPostStatsStore(), isPaused: () => true
    });
    expect(await paused.runOnce()).toMatchObject({ stopped: true, calls: 0 });

    const { store, sweeper } = setup();
    seed(store, 'a');
    const [first, second] = [sweeper.runOnce(), sweeper.runOnce()];
    expect(first).toBe(second);
    await first;
  });

  it('logs counts only', async () => {
    const { client, store, sweeper, log } = setup();
    seed(store, 'a', { userId: 'paid-secret-owner' });
    client.setPostStats('pp-a', [{ platform: 'tiktok', records: [snapshot('2026-12-01T11:00:00.000Z', 77)] }]);
    await sweeper.runOnce();
    expect(log).toHaveBeenCalledWith('Post stats sync', { calls: 1, updated: 1, checked: 0, skippedBatches: 0, gone: 0 });
    expect(JSON.stringify(log.mock.calls)).not.toMatch(/secret|pp-a|77/);
  });
});
