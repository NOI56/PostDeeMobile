import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { ReadOwnerPlan } from '../../workers/scheduledPublishPlan.js';
import {
  PostProxyApiError,
  PostProxyRequestError,
  type PostProxyClient
} from '../postProxy/postProxyClient.js';
import { postProxyPlatformByPlatform } from '../postProxy/postProxyPostMapping.js';
import { maxPostProxyStatsPostIds, type PostProxyPostStats } from '../postProxy/postProxyPostStats.js';
import { canViewPostStats } from '../subscriptions/subscriptionEntitlements.js';
import { postStatsMaxAgeMs, toUtcDay } from './postStatsMath.js';
import { readPostStatsTotals } from './postStatsMetrics.js';
import type { PostStatsDayTotals, PostStatsDueRow, PostStatsStore } from './postStatsStore.js';

/**
 * Post stats sync (POST_STATS_SYNC=on, PostProxy only). Hourly and
 * in-process: reads the stats of the published PostProxy posts that are due
 * by PostProxy's own refresh rhythm (postStatsMath.readPostStatsIntervalMs)
 * and whose owner's plan includes stats (paid plans and trials), 50 post ids
 * per PostProxy call and at most `maxCallsPerRun` calls per run.
 *
 * Every snapshot PostProxy returns is kept as the last one of its UTC day
 * (from the day of the numbers stored last on), and the newest one becomes
 * the row's totals and `statsUpdatedAt`. A row asked without new numbers (no
 * snapshot yet, a free member, a skipped batch) only records the check, so it
 * waits its turn in the rhythm and never blocks the rows behind it; that is
 * also why no stored cursor is needed (the due order is the check time).
 *
 * PostProxy being down, refusing the key or rate limiting stops the run. Any
 * other PostProxy error fails the whole call, so the batch is halved until
 * the post behind it stands alone (about 6 levels for 50 ids, every call
 * within `maxCallsPerRun`; what the bound leaves is skipped until its next
 * turn) and the other posts still get their numbers. A post that fails on
 * its own is checked with GET /api/posts/:id: PostProxy no longer having it
 * (deleted there, for example in its dashboard) means its numbers can never
 * change, so it is checked as of the end of its 30-day window and never
 * asked again, without a report; one PostProxy still has is skipped and
 * reported (operation names and counts only, never member data) and the run
 * goes on. Direct TikTok rows are never listed (postStatsStore.ts).
 */

export const postStatsSyncIntervalMs = 60 * 60_000;
export const postStatsSyncFirstRunDelayMs = 7 * 60_000;
export const postStatsSyncMaxCallsPerRun = 20;

export type PostStatsSyncSweeper = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<PostStatsSyncRunResult>;
};

export type PostStatsSyncRunResult = {
  calls: number;
  updated: number;
  checked: number;
  skippedBatches: number;
  // Rows whose post PostProxy no longer has (never asked again).
  gone: number;
  stopped: boolean;
};

const isProviderWideFailure = (error: unknown) =>
  error instanceof PostProxyRequestError ||
  (error instanceof PostProxyApiError &&
    (error.kind === 'unauthorized' || error.kind === 'unavailable' || error.kind === 'rate_limited'));

const chunk = <T>(values: T[], size: number): T[][] => {
  const chunks: T[][] = [];
  for (let index = 0; index < values.length; index += size) chunks.push(values.slice(index, index + size));
  return chunks;
};

// The snapshots of one platform row: the entry for its platform (a
// PostProxy post made by PostDee holds only that one).
const findRecords = (stats: Map<string, PostProxyPostStats>, row: PostStatsDueRow) => {
  const post = stats.get(row.providerPostId);
  if (!post) return [];
  const platform = postProxyPlatformByPlatform[row.platform];
  const entry = post.platforms.find((candidate) => candidate.platform.toLowerCase() === platform) ??
    (post.platforms.length === 1 ? post.platforms[0] : undefined);
  return entry?.records ?? [];
};

export const createPostStatsSyncSweeper = ({
  client,
  store,
  readOwnerPlan,
  isPaused = () => false,
  now = () => new Date(),
  batchSize = maxPostProxyStatsPostIds,
  maxCallsPerRun = postStatsSyncMaxCallsPerRun,
  firstRunDelayMs = postStatsSyncFirstRunDelayMs,
  intervalMs = postStatsSyncIntervalMs,
  log = console.log
}: {
  client: Pick<PostProxyClient, 'getPostStats' | 'getPost'>;
  store: PostStatsStore;
  // Missing (local mock plans from a request header): every owner counts.
  readOwnerPlan?: ReadOwnerPlan;
  // PostProxy refused calls for a while (see PostProxyPublishing.isPaused).
  isPaused?: () => boolean;
  now?: () => Date;
  batchSize?: number;
  maxCallsPerRun?: number;
  firstRunDelayMs?: number;
  intervalMs?: number;
  log?: (message: string, fields: Record<string, unknown>) => void;
}): PostStatsSyncSweeper => {
  const idsPerCall = Math.min(maxPostProxyStatsPostIds, Math.max(1, Math.floor(batchSize)));
  const callsPerRun = Math.max(1, Math.floor(maxCallsPerRun));
  let firstRun: ReturnType<typeof setTimeout> | undefined;
  let interval: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<PostStatsSyncRunResult> | undefined;
  let stopped = false;

  // undefined: the plan could not be read; the owner's rows are left as
  // they are and tried again next run.
  const includesStats = async (userId: string, cache: Map<string, boolean | undefined>) => {
    if (!readOwnerPlan) return true;
    if (cache.has(userId)) return cache.get(userId);
    let included: boolean | undefined;
    try {
      included = canViewPostStats(await readOwnerPlan(userId));
    } catch (error) {
      reportMonitoringError(error, { operation: 'postStats.sync.plan' });
    }
    cache.set(userId, included);
    return included;
  };

  const recordBatch = async (rows: PostStatsDueRow[], stats: PostProxyPostStats[], checkedAt: string) => {
    const byPostId = new Map(stats.map((post) => [post.postId, post]));
    let updated = 0;
    const unchanged: string[] = [];
    for (const row of rows) {
      const records = findRecords(byPostId, row);
      const latest = records.at(-1);
      if (!latest || (row.statsUpdatedAt && Date.parse(latest.recordedAt) <= Date.parse(row.statsUpdatedAt))) {
        unchanged.push(row.id);
        continue;
      }
      // Last snapshot of each UTC day, from the day of the numbers stored last.
      const fromDay = row.statsUpdatedAt ? toUtcDay(row.statsUpdatedAt) : undefined;
      const days = new Map<string, PostStatsDayTotals>();
      for (const record of records) {
        const day = toUtcDay(record.recordedAt);
        if (fromDay && day < fromDay) continue;
        days.set(day, { day, totals: readPostStatsTotals(row.platform, record) });
      }
      try {
        const written = await store.recordStats({
          id: row.id, checkedAt,
          latest: { totals: readPostStatsTotals(row.platform, latest), recordedAt: latest.recordedAt },
          days: [...days.values()]
        });
        if (written) updated += 1;
      } catch (error) {
        // One row (deleted meanwhile, a database hiccup): the others go on.
        reportMonitoringError(error, { operation: 'postStats.sync.record' });
        unchanged.push(row.id);
      }
    }
    await store.markChecked({ ids: unchanged, checkedAt });
    return { updated, checked: unchanged.length };
  };

  const sweepOnce = async (): Promise<PostStatsSyncRunResult> => {
    const result: PostStatsSyncRunResult = {
      calls: 0, updated: 0, checked: 0, skippedBatches: 0, gone: 0, stopped: false
    };
    if (isPaused() || stopped) return { ...result, stopped: true };
    const runAt = now().toISOString();
    const due = await store.listDueRows({ now: runAt, limit: idsPerCall * callsPerRun });
    const plans = new Map<string, boolean | undefined>();
    const readable: PostStatsDueRow[] = [];
    const notIncluded: string[] = [];
    for (const row of due) {
      const included = await includesStats(row.userId, plans);
      if (included === true) readable.push(row);
      else if (included === false) notIncluded.push(row.id);
    }
    // Free members' rows wait their turn (read again after an upgrade).
    await store.markChecked({ ids: notIncluded, checkedAt: runAt });
    result.checked += notIncluded.length;

    // Rows sharing a PostProxy post id go in the same batch.
    const rowsByPostId = new Map<string, PostStatsDueRow[]>();
    for (const row of readable) rowsByPostId.set(row.providerPostId, [...(rowsByPostId.get(row.providerPostId) ?? []), row]);
    const hasCallLeft = () => result.calls < callsPerRun;
    // Asked without an answer: waits its next turn, like a row without new numbers.
    const skip = async (rows: PostStatsDueRow[], checkedAt: string, error?: unknown) => {
      console.warn('Post stats sync skipped a batch', {
        code: 'POST_STATS_SYNC_BATCH_SKIPPED',
        ...(error instanceof PostProxyApiError ? { kind: error.kind } : {}),
        rows: rows.length
      });
      await store.markChecked({ ids: rows.map((row) => row.id), checkedAt });
      result.checked += rows.length;
      result.skippedBatches += 1;
    };
    // Each step below answers false when the run must stop.
    const stopRun = (error: unknown, operation: string) => {
      reportMonitoringError(error, { operation });
      console.error('Post stats sync stopped', { code: 'POST_STATS_SYNC_PROVIDER_UNAVAILABLE' });
      return false;
    };

    // A post whose stats call failed on its own.
    const settleLonePost = async (
      postId: string, rows: PostStatsDueRow[], error: unknown, checkedAt: string
    ): Promise<boolean> => {
      if (!hasCallLeft()) {
        await skip(rows, checkedAt, error);
        return true;
      }
      result.calls += 1;
      try {
        await client.getPost(postId);
      } catch (checkError) {
        if (checkError instanceof PostProxyApiError && checkError.kind === 'not_found') {
          // Gone from PostProxy: done for its whole read window (postStatsMath.ts).
          for (const row of rows) {
            const windowEnd = new Date(Date.parse(row.publishedAt) + postStatsMaxAgeMs).toISOString();
            await store.markChecked({ ids: [row.id], checkedAt: windowEnd });
          }
          result.gone += rows.length;
          log('Post stats sync gave up a post PostProxy no longer has', {
            code: 'POST_STATS_SYNC_POST_GONE', rows: rows.length
          });
          return true;
        }
        if (isProviderWideFailure(checkError)) return stopRun(checkError, 'postStats.sync.getPost');
        // Any other answer: whether PostProxy still has it is unknown.
      }
      reportMonitoringError(error, { operation: 'postStats.sync.getPostStats' });
      await skip(rows, checkedAt, error);
      return true;
    };

    // One call for these post ids; halved on a failure that is not PostProxy-wide.
    const readGroup = async (postIds: string[]): Promise<boolean> => {
      if (isPaused() || stopped) return false;
      const rows = postIds.flatMap((postId) => rowsByPostId.get(postId) ?? []);
      const checkedAt = now().toISOString();
      if (!hasCallLeft()) {
        await skip(rows, checkedAt);
        return true;
      }
      let stats: PostProxyPostStats[];
      result.calls += 1;
      try {
        stats = await client.getPostStats({ postIds });
      } catch (error) {
        if (isProviderWideFailure(error)) return stopRun(error, 'postStats.sync.getPostStats');
        if (postIds.length === 1) return settleLonePost(postIds[0]!, rows, error, checkedAt);
        if (!hasCallLeft()) {
          await skip(rows, checkedAt, error);
          return true;
        }
        const middle = Math.ceil(postIds.length / 2);
        return await readGroup(postIds.slice(0, middle)) && await readGroup(postIds.slice(middle));
      }
      const written = await recordBatch(rows, stats, checkedAt);
      result.updated += written.updated;
      result.checked += written.checked;
      return true;
    };

    for (const postIds of chunk([...rowsByPostId.keys()], idsPerCall)) {
      // Batches past the bound are untouched: first in line next run.
      if (!hasCallLeft()) break;
      if (!(await readGroup(postIds))) return { ...result, stopped: true };
    }
    return result;
  };

  const runOnce = (): Promise<PostStatsSyncRunResult> => {
    if (activeRun) return activeRun;
    activeRun = (async () => {
      let result: PostStatsSyncRunResult = {
        calls: 0, updated: 0, checked: 0, skippedBatches: 0, gone: 0, stopped: true
      };
      try {
        result = await sweepOnce();
      } catch (error) {
        reportMonitoringError(error, { operation: 'postStats.sync' });
      }
      // Counts only: never owners, posts or numbers.
      if (result.calls > 0 || result.checked > 0) {
        log('Post stats sync', {
          calls: result.calls, updated: result.updated, checked: result.checked,
          skippedBatches: result.skippedBatches, gone: result.gone
        });
      }
      return result;
    })().finally(() => { activeRun = undefined; });
    return activeRun;
  };

  const stop = () => {
    stopped = true;
    if (firstRun) {
      clearTimeout(firstRun);
      firstRun = undefined;
    }
    if (interval) {
      clearInterval(interval);
      interval = undefined;
    }
  };

  return {
    start: () => {
      if (interval) return;
      stopped = false;
      // Unreferenced, so these timers never keep the process alive on their own.
      firstRun = setTimeout(() => {
        firstRun = undefined;
        void runOnce();
      }, firstRunDelayMs);
      firstRun.unref();
      interval = setInterval(() => { void runOnce(); }, intervalMs);
      interval.unref();
    },
    stop,
    drain: async () => {
      stop();
      await activeRun;
    },
    runOnce
  };
};
