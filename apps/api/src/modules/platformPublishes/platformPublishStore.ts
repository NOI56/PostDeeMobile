import type { PlatformPublishResult } from '../../workers/publishWorker.js';
import type { Platform } from '../posts/postStore.js';

export type DeliveryOutcome = 'LIVE' | 'PRIVATE' | 'UNLISTED' | 'DRAFT';

export type RecordedPlatformPublish = {
  postId: string;
  platform: Platform;
  status: 'PENDING' | 'PUBLISHING' | 'PUBLISHED' | 'FAILED';
  externalPostId?: string;
  providerPostId?: string;
  deliveryOutcome?: DeliveryOutcome;
  errorMessage?: string;
  publishedAt?: string;
  views: number;
  likes: number;
};

export type RecordPlatformPublishResultsInput = {
  postId: string;
  results: PlatformPublishResult[];
};

export type PlatformPublishStore = {
  recordResults: (
    input: RecordPlatformPublishResultsInput
  ) => Promise<RecordedPlatformPublish[]>;
  listForPostIds?: (postIds: string[]) => Promise<RecordedPlatformPublish[]>;
  deleteAllForPosts?: (postIds: string[]) => Promise<void>;
  // PostProxy outbox state (SOCIAL_PUBLISHER=postproxy). Optional so older
  // test doubles still fit; PostProxy publishing requires it.
  provider?: ProviderPublishStore;
};

export type ReadablePlatformPublishStore = PlatformPublishStore & {
  listForPostIds: (postIds: string[]) => Promise<RecordedPlatformPublish[]>;
};

/**
 * One platform row of a PostProxy post with its outbox state. Internal only:
 * members read rows through listForPostIds, which never carries these fields.
 * Before acceptance `providerNextAttemptAt` is the next create attempt; after
 * acceptance (providerPostId set) it is the next result check.
 */
export type ProviderPublishRow = {
  postId: string;
  userId: string;
  platform: Platform;
  status: RecordedPlatformPublish['status'];
  providerPostId?: string;
  providerAttempts: number;
  providerNextAttemptAt?: string;
  providerAcceptedAt?: string;
  providerGeneration: number;
};

// The final result of one PostProxy platform row.
export type ProviderPublishOutcome =
  | { status: 'PUBLISHED'; externalPostId?: string; deliveryOutcome: DeliveryOutcome; publishedAt: string }
  | { status: 'FAILED'; errorMessage: string };

export type ProviderRowKey = { postId: string; platform: Platform };

// `expectedProviderPostId`: a string must match the stored PostProxy post id,
// null requires a row PostProxy has not accepted, undefined accepts either.
export type ExpectedProviderPostId = { expectedProviderPostId?: string | null };

/**
 * Every write is a compare-and-set from PENDING and returns whether it
 * changed the row, so duplicate or concurrent webhook deliveries, the outbox
 * and the reconciler never overwrite a final result.
 */
export type ProviderPublishStore = {
  // Adds a PENDING row for every platform that has no row yet (creation
  // writes them with the post; this heals a replayed request).
  ensurePending: (input: { postId: string; userId: string; platforms: Platform[]; nextAttemptAt: string }) => Promise<void>;
  // PENDING rows PostProxy has not accepted whose next create attempt is at
  // or before `now`, earliest first. The Prisma store also requires the post
  // to be a QUEUED PostProxy post.
  listOutbox: (input: { now: string; limit: number }) => Promise<ProviderPublishRow[]>;
  // PENDING accepted rows whose result check is at or before `now`, earliest first.
  listResultChecks: (input: { now: string; limit: number }) => Promise<ProviderPublishRow[]>;
  findByProviderPostId: (providerPostId: string) => Promise<ProviderPublishRow | undefined>;
  listForPost: (postId: string) => Promise<ProviderPublishRow[]>;
  // Not accepted yet, same generation: store PostProxy's post id.
  markAccepted: (input: ProviderRowKey & {
    generation: number; providerPostId: string; acceptedAt: string; nextCheckAt: string;
  }) => Promise<boolean>;
  // Not accepted yet, same generation: count the attempt and wait.
  scheduleRetry: (input: ProviderRowKey & {
    generation: number; attempts: number; nextAttemptAt: string; lastError?: string;
  }) => Promise<boolean>;
  // Accepted row: when to check the result again (unchanged without
  // nextCheckAt) and why, if PostProxy said.
  scheduleResultCheck: (input: ProviderRowKey & {
    providerPostId: string; nextCheckAt?: string; lastError?: string;
  }) => Promise<boolean>;
  complete: (input: ProviderRowKey & ExpectedProviderPostId & {
    outcome: ProviderPublishOutcome; lastError?: string;
  }) => Promise<boolean>;
  // Removes a waiting row (a platform dropped from the post, or a cancel).
  deletePending: (input: ProviderRowKey & ExpectedProviderPostId) => Promise<boolean>;
  // Forgets PostProxy's post after it was deleted there, so the outbox
  // creates it again with the next generation (a new idempotency key). With
  // `expectedProviderPostId: null` it moves a row PostProxy has not accepted
  // to the next generation, so a create already in flight with older values
  // can no longer be recorded (the outbox then deletes it at PostProxy).
  requeue: (input: ProviderRowKey & { expectedProviderPostId: string | null; nextAttemptAt: string }) => Promise<boolean>;
  // PENDING rows of QUEUED PostProxy posts scheduled after `now`, ordered by
  // owner, starting after `afterUserId`. The schedule guard reads owners from
  // it; one owner can fill a whole batch. The memory store does not know
  // post times and lists every PENDING row.
  listScheduledRows: (input: { now: string; limit: number; afterUserId?: string }) => Promise<ProviderPublishRow[]>;
  // QUEUED PostProxy posts whose every selected platform already has a final
  // row (a crash between a row result and the post status). The memory store
  // cannot survive a restart, so it returns none.
  listSettleablePosts: (input: { limit: number }) => Promise<Array<{ postId: string; userId: string }>>;
};

const maxProviderLastErrorLength = 500;

// Provider text is internal: one line, bounded.
export const sanitizeProviderLastError = (value: string | undefined): string | undefined => {
  const normalized = value?.replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim();
  return normalized ? normalized.slice(0, maxProviderLastErrorLength) : undefined;
};

export const matchesExpectedProviderPostId = (
  stored: string | undefined,
  expected: string | null | undefined
) => expected === undefined || (expected === null ? stored === undefined : stored === expected);

const mapResult = (
  postId: string,
  result: PlatformPublishResult
): RecordedPlatformPublish => {
  if (result.status === 'PUBLISHED') {
    return {
      postId,
      platform: result.platform,
      status: result.status,
      ...(result.externalPostId ? { externalPostId: result.externalPostId } : {}),
      ...(result.providerPostId ? { providerPostId: result.providerPostId } : {}),
      deliveryOutcome: result.deliveryOutcome,
      publishedAt: result.publishedAt,
      views: 0,
      likes: 0
    };
  }

  return {
    postId,
    platform: result.platform,
    status: result.status,
    errorMessage: result.errorMessage,
    views: 0,
    likes: 0
  };
};

type MemoryProviderState = {
  userId: string;
  providerAttempts: number;
  providerNextAttemptAt?: string;
  providerAcceptedAt?: string;
  providerLastError?: string;
  providerGeneration: number;
};

export const createInMemoryPlatformPublishStore = (): ReadablePlatformPublishStore & {
  provider: ProviderPublishStore;
} => {
  const records = new Map<string, RecordedPlatformPublish>();
  // Kept apart from the records, which listForPostIds returns as they are.
  const providerStates = new Map<string, MemoryProviderState>();
  const keyOf = ({ postId, platform }: ProviderRowKey) => `${postId}:${platform}`;

  const readRow = (key: string): ProviderPublishRow | undefined => {
    const record = records.get(key);
    const state = providerStates.get(key);
    if (!record || !state) return undefined;
    return {
      postId: record.postId,
      userId: state.userId,
      platform: record.platform,
      status: record.status,
      ...(record.providerPostId ? { providerPostId: record.providerPostId } : {}),
      providerAttempts: state.providerAttempts,
      ...(state.providerNextAttemptAt ? { providerNextAttemptAt: state.providerNextAttemptAt } : {}),
      ...(state.providerAcceptedAt ? { providerAcceptedAt: state.providerAcceptedAt } : {}),
      providerGeneration: state.providerGeneration
    };
  };

  const pendingEntry = (input: ProviderRowKey & ExpectedProviderPostId) => {
    const key = keyOf(input);
    const record = records.get(key);
    const state = providerStates.get(key);
    if (!record || !state || record.status !== 'PENDING' ||
        !matchesExpectedProviderPostId(record.providerPostId, input.expectedProviderPostId)) {
      return undefined;
    }
    return { key, record, state };
  };

  const listDueRows = (now: string, limit: number, accepted: boolean) => [...providerStates.keys()]
    .map(readRow)
    .filter((row): row is ProviderPublishRow => Boolean(row &&
      row.status === 'PENDING' && Boolean(row.providerPostId) === accepted &&
      row.providerNextAttemptAt && Date.parse(row.providerNextAttemptAt) <= Date.parse(now)))
    .sort((left, right) => Date.parse(left.providerNextAttemptAt!) - Date.parse(right.providerNextAttemptAt!))
    .slice(0, limit);

  const provider: ProviderPublishStore = {
    ensurePending: async ({ postId, userId, platforms, nextAttemptAt }) => {
      for (const platform of new Set(platforms)) {
        const key = keyOf({ postId, platform });
        if (records.has(key)) continue;
        records.set(key, { postId, platform, status: 'PENDING', views: 0, likes: 0 });
        providerStates.set(key, { userId, providerAttempts: 0, providerNextAttemptAt: nextAttemptAt, providerGeneration: 0 });
      }
    },
    listOutbox: async ({ now, limit }) => listDueRows(now, limit, false),
    listResultChecks: async ({ now, limit }) => listDueRows(now, limit, true),
    findByProviderPostId: async (providerPostId) => {
      for (const key of providerStates.keys()) {
        const row = readRow(key);
        if (row?.providerPostId === providerPostId) return row;
      }
      return undefined;
    },
    listForPost: async (postId) => [...providerStates.keys()]
      .map(readRow)
      .filter((row): row is ProviderPublishRow => row?.postId === postId),
    markAccepted: async ({ postId, platform, generation, providerPostId, acceptedAt, nextCheckAt }) => {
      const entry = pendingEntry({ postId, platform, expectedProviderPostId: null });
      if (!entry || entry.state.providerGeneration !== generation) return false;
      records.set(entry.key, { ...entry.record, providerPostId });
      providerStates.set(entry.key, {
        ...entry.state, providerAcceptedAt: acceptedAt, providerNextAttemptAt: nextCheckAt, providerLastError: undefined
      });
      return true;
    },
    scheduleRetry: async ({ postId, platform, generation, attempts, nextAttemptAt, lastError }) => {
      const entry = pendingEntry({ postId, platform, expectedProviderPostId: null });
      if (!entry || entry.state.providerGeneration !== generation) return false;
      providerStates.set(entry.key, {
        ...entry.state, providerAttempts: attempts, providerNextAttemptAt: nextAttemptAt,
        providerLastError: sanitizeProviderLastError(lastError) ?? entry.state.providerLastError
      });
      return true;
    },
    scheduleResultCheck: async ({ postId, platform, providerPostId, nextCheckAt, lastError }) => {
      const entry = pendingEntry({ postId, platform, expectedProviderPostId: providerPostId });
      if (!entry) return false;
      providerStates.set(entry.key, {
        ...entry.state, providerNextAttemptAt: nextCheckAt ?? entry.state.providerNextAttemptAt,
        providerLastError: sanitizeProviderLastError(lastError) ?? entry.state.providerLastError
      });
      return true;
    },
    complete: async ({ outcome, lastError, ...input }) => {
      const entry = pendingEntry(input);
      if (!entry) return false;
      const { record } = entry;
      records.set(entry.key, outcome.status === 'PUBLISHED'
        ? {
            postId: record.postId, platform: record.platform, status: 'PUBLISHED',
            ...(outcome.externalPostId ? { externalPostId: outcome.externalPostId } : {}),
            ...(record.providerPostId ? { providerPostId: record.providerPostId } : {}),
            deliveryOutcome: outcome.deliveryOutcome, publishedAt: outcome.publishedAt, views: 0, likes: 0
          }
        : {
            postId: record.postId, platform: record.platform, status: 'FAILED',
            ...(record.providerPostId ? { providerPostId: record.providerPostId } : {}),
            errorMessage: outcome.errorMessage, views: 0, likes: 0
          });
      providerStates.set(entry.key, {
        ...entry.state, providerNextAttemptAt: undefined,
        providerLastError: sanitizeProviderLastError(lastError) ?? entry.state.providerLastError
      });
      return true;
    },
    deletePending: async (input) => {
      const entry = pendingEntry(input);
      if (!entry) return false;
      records.delete(entry.key);
      providerStates.delete(entry.key);
      return true;
    },
    requeue: async ({ postId, platform, expectedProviderPostId, nextAttemptAt }) => {
      const entry = pendingEntry({ postId, platform, expectedProviderPostId });
      if (!entry) return false;
      const { providerPostId: _removed, ...record } = entry.record;
      records.set(entry.key, record);
      providerStates.set(entry.key, {
        userId: entry.state.userId, providerAttempts: 0, providerNextAttemptAt: nextAttemptAt,
        providerGeneration: entry.state.providerGeneration + 1
      });
      return true;
    },
    listScheduledRows: async ({ limit, afterUserId }) => [...providerStates.keys()]
      .map(readRow)
      .filter((row): row is ProviderPublishRow => Boolean(row && row.status === 'PENDING' &&
        (afterUserId === undefined || row.userId > afterUserId)))
      .sort((left, right) => (left.userId < right.userId ? -1 : left.userId > right.userId ? 1 : 0))
      .slice(0, limit),
    listSettleablePosts: async () => []
  };

  return {
    provider,
    recordResults: async ({ postId, results }) => {
      const recordedResults = results.map((result) => mapResult(postId, result));

      for (const result of recordedResults) {
        records.set(`${result.postId}:${result.platform}`, result);
      }

      return recordedResults;
    },
    listForPostIds: async (postIds) => {
      if (postIds.length === 0) {
        return [];
      }

      const requestedPostIds = new Set(postIds);
      return [...records.values()].filter((record) => requestedPostIds.has(record.postId));
    },
    deleteAllForPosts: async (postIds) => {
      const ownedPostIds = new Set(postIds);

      for (const [key, record] of records) {
        if (ownedPostIds.has(record.postId)) {
          records.delete(key);
          providerStates.delete(key);
        }
      }
    }
  };
};
