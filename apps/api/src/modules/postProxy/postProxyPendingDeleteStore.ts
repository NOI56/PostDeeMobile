import { sanitizeProviderLastError } from '../platformPublishes/platformPublishStore.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';

/**
 * PostProxy posts we owe a DELETE (never on the social platform): a create
 * that could not be recorded, or a cancel, edit, transfer or account change
 * whose PostProxy delete failed while the local change went on. Keyed by the
 * PostProxy post id and kept apart from the post rows, so a record survives
 * the local post or platform row being deleted. The PostProxy outbox retries
 * every due record until PostProxy confirms the post is gone (`deleted` or
 * `not_found`), then drops it. Holds no member data.
 */
export type PostProxyPendingDelete = {
  providerPostId: string;
  attempts: number;
  nextAttemptAt: string;
};

export type PostProxyPendingDeleteStore = {
  // Records a delete owed now. An existing record keeps its attempts and is
  // due again at once.
  enqueue: (input: { providerPostId: string; now: string; lastError?: string }) => Promise<void>;
  // Records due at or before `now`, earliest first.
  listDue: (input: { now: string; limit: number }) => Promise<PostProxyPendingDelete[]>;
  scheduleRetry: (input: { providerPostId: string; attempts: number; nextAttemptAt: string; lastError?: string }) => Promise<void>;
  // PostProxy confirmed the post is gone.
  remove: (providerPostId: string) => Promise<void>;
};

// Retries after 1, 2, 5, 10 and 30 minutes, then hourly until confirmed.
export const postProxyPendingDeleteRetryDelaysMs = [60_000, 120_000, 300_000, 600_000, 1_800_000, 3_600_000] as const;

export const readPostProxyPendingDeleteRetryMs = (attempts: number) =>
  postProxyPendingDeleteRetryDelaysMs[Math.min(Math.max(attempts, 1), postProxyPendingDeleteRetryDelaysMs.length) - 1];

// Records a delete owed after a failed PostProxy delete. Never throws: a
// failure to record it is reported (the delete failure already was).
export const owePostProxyDelete = async (
  store: Pick<PostProxyPendingDeleteStore, 'enqueue'> | undefined,
  input: { providerPostId: string; now: string; lastError?: string }
) => {
  if (!store) return;
  try {
    await store.enqueue(input);
  } catch (error) {
    reportMonitoringError(error, { operation: 'postproxy.pendingDelete.enqueue' });
  }
};

export const createInMemoryPostProxyPendingDeleteStore = (): PostProxyPendingDeleteStore & {
  readonly records: ReadonlyMap<string, PostProxyPendingDelete & { lastError?: string }>;
} => {
  const records = new Map<string, PostProxyPendingDelete & { lastError?: string }>();
  return {
    records,
    enqueue: async ({ providerPostId, now, lastError }) => {
      const existing = records.get(providerPostId);
      const error = sanitizeProviderLastError(lastError) ?? existing?.lastError;
      records.set(providerPostId, {
        providerPostId, attempts: existing?.attempts ?? 0, nextAttemptAt: now, ...(error ? { lastError: error } : {})
      });
    },
    listDue: async ({ now, limit }) => [...records.values()]
      .filter((record) => Date.parse(record.nextAttemptAt) <= Date.parse(now))
      .sort((left, right) => Date.parse(left.nextAttemptAt) - Date.parse(right.nextAttemptAt))
      .slice(0, limit)
      .map(({ providerPostId, attempts, nextAttemptAt }) => ({ providerPostId, attempts, nextAttemptAt })),
    scheduleRetry: async ({ providerPostId, attempts, nextAttemptAt, lastError }) => {
      const existing = records.get(providerPostId);
      if (!existing) return;
      const error = sanitizeProviderLastError(lastError) ?? existing.lastError;
      records.set(providerPostId, { providerPostId, attempts, nextAttemptAt, ...(error ? { lastError: error } : {}) });
    },
    remove: async (providerPostId) => {
      records.delete(providerPostId);
    }
  };
};

type PendingDeleteRecord = { providerPostId: string; attempts: number; nextAttemptAt: Date };

export type PrismaPostProxyPendingDeleteClient = {
  postProxyPendingDelete: {
    upsert: (args: {
      where: { providerPostId: string };
      create: { providerPostId: string; nextAttemptAt: Date; lastError?: string };
      update: { nextAttemptAt: Date; lastError?: string };
    }) => Promise<unknown>;
    findMany: (args: {
      where: { nextAttemptAt: { lte: Date } };
      orderBy: { nextAttemptAt: 'asc' };
      take: number;
      select: { providerPostId: true; attempts: true; nextAttemptAt: true };
    }) => Promise<PendingDeleteRecord[]>;
    updateMany: (args: {
      where: { providerPostId: string };
      data: { attempts: number; nextAttemptAt: Date; lastError?: string };
    }) => Promise<{ count: number }>;
    deleteMany: (args: { where: { providerPostId: string } }) => Promise<{ count: number }>;
  };
};

export const createPrismaPostProxyPendingDeleteStore = (
  prisma: PrismaPostProxyPendingDeleteClient
): PostProxyPendingDeleteStore => ({
  enqueue: async ({ providerPostId, now, lastError }) => {
    const error = sanitizeProviderLastError(lastError);
    await prisma.postProxyPendingDelete.upsert({
      where: { providerPostId },
      create: { providerPostId, nextAttemptAt: new Date(now), ...(error ? { lastError: error } : {}) },
      update: { nextAttemptAt: new Date(now), ...(error ? { lastError: error } : {}) }
    });
  },
  // A range of the nextAttemptAt index.
  listDue: async ({ now, limit }) =>
    (await prisma.postProxyPendingDelete.findMany({
      where: { nextAttemptAt: { lte: new Date(now) } },
      orderBy: { nextAttemptAt: 'asc' },
      take: limit,
      select: { providerPostId: true, attempts: true, nextAttemptAt: true }
    })).map((record) => ({
      providerPostId: record.providerPostId,
      attempts: record.attempts,
      nextAttemptAt: record.nextAttemptAt.toISOString()
    })),
  scheduleRetry: async ({ providerPostId, attempts, nextAttemptAt, lastError }) => {
    const error = sanitizeProviderLastError(lastError);
    await prisma.postProxyPendingDelete.updateMany({
      where: { providerPostId },
      data: { attempts, nextAttemptAt: new Date(nextAttemptAt), ...(error ? { lastError: error } : {}) }
    });
  },
  remove: async (providerPostId) => {
    await prisma.postProxyPendingDelete.deleteMany({ where: { providerPostId } });
  }
});
