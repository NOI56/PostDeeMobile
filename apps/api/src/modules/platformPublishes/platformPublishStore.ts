import type { PlatformPublishResult } from '../../workers/publishWorker.js';
import type { Platform } from '../posts/postStore.js';
import type { ReminderMemberResult } from '../reminders/reminderChannels.js';
import type { FirstCommentCheckRow, FirstCommentCheckStore, FirstCommentState } from './firstCommentCheckStore.js';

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
  // Internal, reminder rows only (deliveryProvider REMINDER): when the
  // reminder was pushed, when and how the member answered. Public answers
  // map it to `deliveryMode`, `memberAction`, `memberNotifiedAt` and
  // `memberConfirmedAt` (postRoutes.ts) and never return it as it is.
  reminder?: ReminderRecord;
  // Internal, PostProxy rows with an automatic first comment only
  // (firstCommentCheckStore.ts). Public answers map it to
  // `firstComment: { status }` and never return it as it is.
  firstCommentState?: FirstCommentState;
};

export type ReminderRecord = {
  notifiedAt?: string;
  confirmedAt?: string;
  result?: ReminderMemberResult;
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
  // Platforms the in-process publisher (PostPeer, the free plan) handed over
  // while the provider was still working on them. Optional: without it the
  // in-process scheduler fails an unfinished result as unknown, as before.
  inProcess?: InProcessPublishStore;
  // Reminder rows (modules/reminders). Optional so older test doubles still
  // fit; reminder posts need it.
  reminder?: ReminderPublishStore;
  // Automatic first comment checks of PostProxy rows. Optional so older test
  // doubles still fit; without it nothing is checked.
  firstComment?: FirstCommentCheckStore;
};

/**
 * One platform row of a reminder post (publishProvider REMINDER, row
 * deliveryProvider REMINDER). Nobody posts it: at the post's time PostDee
 * pushes a reminder (`notifiedAt`; `expiresAt` = 7 days later, stored in
 * providerNextAttemptAt), and the member answers POSTED or NOT_POSTED, or it
 * expires. PostProxy's outbox, webhooks, result checks, schedule guard and
 * settle sweep never read these rows: they read only rows of POSTPROXY posts.
 */
export type ReminderPublishRow = {
  postId: string;
  userId: string;
  platform: Platform;
  status: RecordedPlatformPublish['status'];
  notifiedAt?: string;
  confirmedAt?: string;
  result?: ReminderMemberResult;
  expiresAt?: string;
  refundable: boolean;
};

// Moves a reminder post QUEUED -> PUBLISHING while it is still at
// `expectedScheduledAt` (undefined: publish now) and its time has come
// (`now`); the post's platforms when it did, else undefined. The memory
// platform publish store needs it from the memory post store; the Prisma
// store writes the post and its rows in one statement.
export type ClaimReminderPost = (input: {
  postId: string; userId: string; expectedScheduledAt?: string; now: string;
}) => Promise<Platform[] | undefined>;

export type ReminderPublishStore = {
  // Adds a waiting row for every platform without a row (creation writes
  // them with the post; this heals a replayed request and the memory store).
  ensurePending: (input: { postId: string; userId: string; platforms: Platform[]; dueAt: string }) => Promise<void>;
  // Waiting rows not pushed yet, oldest first. The Prisma store also requires
  // a QUEUED reminder post whose time has come; the memory store does not
  // know posts and lists every such row (the runner checks the post).
  listDue: (input: { now: string; limit: number }) => Promise<ReminderPublishRow[]>;
  // Pushed rows still waiting for the member whose 7 days ended at or before
  // `now`, earliest first.
  listExpired: (input: { now: string; limit: number }) => Promise<ReminderPublishRow[]>;
  // The one compare-and-set before the push: the post moves QUEUED ->
  // PUBLISHING (ClaimReminderPost) and, in the same step, its waiting rows of
  // the post's platforms get `notifiedAt` and expire at `expiresAt`. The
  // platforms marked; empty when the post changed meanwhile (rescheduled,
  // cancelled, already claimed), so nothing is pushed.
  markNotified: (input: {
    postId: string; userId: string; expectedScheduledAt?: string; now: string; expiresAt: string;
  }) => Promise<Platform[]>;
  // A row not pushed yet fails (refundable: the unit goes back, the member
  // never got the reminder). Compare-and-set.
  failUnsent: (input: { postId: string; platform: Platform; errorMessage: string; lastError?: string }) => Promise<boolean>;
  // A pushed row gets its final result: POSTED (PUBLISHED at `at`, LIVE),
  // NOT_POSTED or EXPIRED (FAILED with `errorMessage`, not refundable).
  // Compare-and-set from a pushed, still waiting row.
  finish: (input: {
    postId: string; platform: Platform; result: ReminderMemberResult; at: string; errorMessage?: string;
  }) => Promise<boolean>;
  // Removes a waiting row not pushed yet (its post or platform is gone).
  deletePending: (input: { postId: string; platform: Platform }) => Promise<boolean>;
  listForPost: (postId: string) => Promise<ReminderPublishRow[]>;
  // Reminder posts not final yet whose every selected platform has a final
  // row and that have a row finished at or after `finishedSince` (a crash
  // between a row result and the post status). The memory store returns none.
  listSettleablePosts: (input: { finishedSince: string; limit: number }) => Promise<Array<{ postId: string; userId: string }>>;
};

/**
 * One platform of a post sent by the in-process publisher that the provider
 * accepted but had not finished: the row is PUBLISHING with the provider's
 * post id, and the background result check (workers/inProcessPublishResults.ts)
 * reads it until it is final. It reuses the PostProxy outbox columns
 * (`providerAttempts` = result checks made, `providerNextAttemptAt` = next
 * check, `providerAcceptedAt`), but never their status: PostProxy's outbox,
 * result checks, webhooks, schedule guard and settle sweep read only PENDING
 * rows of POSTPROXY posts, and these are PUBLISHING rows of posts without a
 * publishProvider.
 */
export type InProcessPendingRow = {
  postId: string;
  userId: string;
  platform: Platform;
  providerPostId: string;
  providerAttempts: number;
  providerAcceptedAt?: string;
  providerNextAttemptAt?: string;
};

export type InProcessPublishStore = {
  // Saves one platform as waiting (PUBLISHING with the provider's post id).
  // Adds the row, or takes over a row that is PUBLISHING without a provider
  // id. False when the platform already has another row (a final result).
  markAccepted: (input: {
    postId: string; userId: string; platform: Platform; providerPostId: string;
    acceptedAt: string; nextCheckAt: string;
  }) => Promise<boolean>;
  // Waiting rows whose next check is at or before `now`, earliest first. The
  // Prisma store also requires the post to be PUBLISHING without a
  // publishProvider; the memory store does not know posts.
  listDueChecks: (input: { now: string; limit: number }) => Promise<InProcessPendingRow[]>;
  // Still waiting with this provider id: count the check and wait.
  scheduleCheck: (input: ProviderRowKey & {
    providerPostId: string; attempts: number; nextCheckAt: string; lastError?: string;
  }) => Promise<boolean>;
  // Still waiting with this provider id: the final result. Compare-and-set,
  // so only one caller finishes a row. `refundable` (FAILED only): the post
  // never reached the platform and its unit is returned.
  complete: (input: ProviderRowKey & {
    providerPostId: string; outcome: ProviderPublishOutcome; lastError?: string; refundable?: boolean;
  }) => Promise<boolean>;
  // A platform with no provider id and no final result (the publish was
  // interrupted): FAILED with `errorMessage`. Adds the row when there is
  // none, or finishes one that is PUBLISHING without a provider id. False
  // when the platform has a final result or a provider id.
  failUnconfirmed: (input: ProviderRowKey & { errorMessage: string; lastError?: string }) => Promise<boolean>;
};

export type ReadablePlatformPublishStore = PlatformPublishStore & {
  listForPostIds: (postIds: string[]) => Promise<RecordedPlatformPublish[]>;
};

/**
 * One platform row of a PostProxy post with its outbox state. Internal only:
 * members read rows through listForPostIds, which never carries these fields.
 * Before acceptance `providerNextAttemptAt` is the next create attempt; after
 * acceptance (providerPostId set) it is the next result check.
 * `providerDueAt` is when the platform is due: the post's time (or when it
 * was created, or set to publish now), moved with a reschedule or publish
 * now, and the time PostProxy publishes once accepted. The 24-hour create
 * give-up and the 72-hour result give-up count from it.
 * `refundable` is set with FAILED when the platform never reached the social
 * platform; the post settler then returns its post unit once.
 * `deliveryProvider` 'TIKTOK' (TIKTOK_PUBLISHER=direct): PostDee's own TikTok
 * app delivers the row (modules/tikTok/tikTokPublishing.ts) and
 * `providerPostId` is TikTok's publish_id. PostProxy's outbox, result checks,
 * webhook lookups and schedule guard never read such rows; its 24-hour
 * give-up (listOverdueOutbox) still does, so they fail with a refund after a
 * rollback. Before acceptance it waits until its due time
 * (`providerNextAttemptAt` = `providerDueAt`), because nobody else holds the
 * schedule.
 * `deliveryProvider` 'REMINDER' (reminder channels): a reminder row
 * (ReminderPublishStore). Only rows of reminder posts carry it, and every
 * PostProxy read requires a POSTPROXY post, so the outbox never sees one.
 */
export type ProviderDeliveryProvider = 'TIKTOK' | 'REMINDER';

export type ProviderPublishRow = {
  postId: string;
  userId: string;
  platform: Platform;
  status: RecordedPlatformPublish['status'];
  providerPostId?: string;
  providerAttempts: number;
  providerNextAttemptAt?: string;
  providerAcceptedAt?: string;
  providerDueAt?: string;
  providerGeneration: number;
  refundable: boolean;
  deliveryProvider?: ProviderDeliveryProvider;
};

// The final result of one PostProxy platform row. `firstComment`: the row
// carries an automatic first comment, so the same write starts its check
// (state CHECKING, first check at `checkAt`; firstCommentCheckStore.ts).
export type ProviderPublishOutcome =
  | {
      status: 'PUBLISHED'; externalPostId?: string; deliveryOutcome: DeliveryOutcome; publishedAt: string;
      firstComment?: { checkAt: string; now: string };
    }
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
  // writes them with the post; this heals a replayed request). `dueAt`
  // defaults to `nextAttemptAt`. `tikTokDirect`: the TIKTOK row is marked
  // for PostDee's own TikTok app and waits until `dueAt`.
  ensurePending: (input: {
    postId: string; userId: string; platforms: Platform[]; nextAttemptAt: string; dueAt?: string;
    tikTokDirect?: boolean;
  }) => Promise<void>;
  // PENDING rows PostProxy has not accepted whose next create attempt is at
  // or before `now`, earliest first. Never 'TIKTOK' rows. The Prisma store
  // also requires the post to be a QUEUED PostProxy post.
  listOutbox: (input: { now: string; limit: number }) => Promise<ProviderPublishRow[]>;
  // PENDING rows PostProxy has not accepted that were due at or before
  // `dueBefore` (the 24-hour give-up), earliest due first. Read even while
  // PostProxy calls are paused. 'TIKTOK' rows TikTok has not accepted are
  // included (rollback safety). The Prisma store also requires a QUEUED
  // PostProxy post.
  listOverdueOutbox: (input: { dueBefore: string; limit: number }) => Promise<ProviderPublishRow[]>;
  // PENDING accepted rows whose result check is at or before `now`, earliest
  // first. Never 'TIKTOK' rows.
  listResultChecks: (input: { now: string; limit: number }) => Promise<ProviderPublishRow[]>;
  // The direct TikTok runner's two reads, like listOutbox and
  // listResultChecks but only 'TIKTOK' rows (the Prisma store also requires a
  // QUEUED PostProxy post for the send list).
  listTikTokOutbox: (input: { now: string; limit: number }) => Promise<ProviderPublishRow[]>;
  listTikTokResultChecks: (input: { now: string; limit: number }) => Promise<ProviderPublishRow[]>;
  // PostProxy webhooks: never a 'TIKTOK' row.
  findByProviderPostId: (providerPostId: string) => Promise<ProviderPublishRow | undefined>;
  listForPost: (postId: string) => Promise<ProviderPublishRow[]>;
  // Not accepted yet, same generation: store PostProxy's post id and when
  // PostProxy publishes it.
  markAccepted: (input: ProviderRowKey & {
    generation: number; providerPostId: string; acceptedAt: string; nextCheckAt: string; dueAt: string;
  }) => Promise<boolean>;
  // Not accepted yet, same generation: count the attempt and wait.
  scheduleRetry: (input: ProviderRowKey & {
    generation: number; attempts: number; nextAttemptAt: string; lastError?: string;
  }) => Promise<boolean>;
  // Accepted row: when to check the result again (unchanged without
  // nextCheckAt), its new due time after a reschedule, and why, if PostProxy
  // said.
  scheduleResultCheck: (input: ProviderRowKey & {
    providerPostId: string; nextCheckAt?: string; dueAt?: string; lastError?: string;
  }) => Promise<boolean>;
  // `refundable` (FAILED only): the platform never reached the social
  // platform, so its post unit is returned (see ProviderPublishRow).
  complete: (input: ProviderRowKey & ExpectedProviderPostId & {
    outcome: ProviderPublishOutcome; lastError?: string; refundable?: boolean;
  }) => Promise<boolean>;
  // Removes a waiting row (a platform dropped from the post, or a cancel).
  deletePending: (input: ProviderRowKey & ExpectedProviderPostId) => Promise<boolean>;
  // Forgets PostProxy's post after it was deleted there, so the outbox
  // creates it again with the next generation (a new idempotency key). With
  // `expectedProviderPostId: null` it moves a row PostProxy has not accepted
  // to the next generation, so a create already in flight with older values
  // can no longer be recorded (the outbox then deletes it at PostProxy).
  // `dueAt` moves the row's due time (publish now, a new time); without it
  // the due time stays.
  requeue: (input: ProviderRowKey & {
    expectedProviderPostId: string | null; nextAttemptAt: string; dueAt?: string;
  }) => Promise<boolean>;
  // Owners the schedule guard sweeps, ascending after `afterUserId`: owners
  // with a PENDING row (never a 'TIKTOK' one, which the TikTok runner checks
  // right before sending) of a QUEUED PostProxy post due at or before
  // `dueBefore` that is either still only in the outbox (overdue ones
  // included) or accepted and due after `now`. The memory store does not
  // know post times and lists every owner with a PENDING row.
  listGuardOwners: (input: { now: string; dueBefore: string; limit: number; afterUserId?: string }) => Promise<string[]>;
  // PENDING rows of one owner's QUEUED PostProxy posts (the schedule
  // guard), without 'TIKTOK' rows.
  listOwnerWaitingRows: (input: { userId: string }) => Promise<ProviderPublishRow[]>;
  // QUEUED PostProxy posts whose every selected platform already has a final
  // row (a crash between a row result and the post status). Only posts that
  // are due at or before `now` (or set to publish now), or that have a row
  // finished at or after `finishedSince`, are read. The memory store cannot
  // survive a restart, so it returns none.
  listSettleablePosts: (input: {
    now: string; finishedSince: string; limit: number;
  }) => Promise<Array<{ postId: string; userId: string }>>;
};

const maxProviderLastErrorLength = 500;

// Provider text is internal: one line, bounded.
export const sanitizeProviderLastError = (value: string | undefined): string | undefined => {
  // eslint-disable-next-line no-control-regex -- strips control characters from provider errors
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
  providerDueAt?: string;
  providerLastError?: string;
  providerGeneration: number;
  refundable?: true;
  deliveryProvider?: ProviderDeliveryProvider;
};

type MemoryInProcessState = {
  userId: string;
  providerAttempts: number;
  providerAcceptedAt: string;
  providerNextAttemptAt?: string;
  providerLastError?: string;
  refundable?: true;
};

type MemoryReminderState = {
  userId: string;
  expiresAt?: string;
  refundable?: true;
};

// A first comment check; its state is on the record (firstCommentState).
type MemoryFirstCommentState = {
  checkAt?: string;
  checks: number;
  commentId?: string;
  updatedAt: string;
};

// `claimReminderPost`: the memory post store's claim (PostStore.claimReminderPost),
// needed only for reminder posts.
export const createInMemoryPlatformPublishStore = ({
  claimReminderPost
}: { claimReminderPost?: ClaimReminderPost } = {}): ReadablePlatformPublishStore & {
  provider: ProviderPublishStore;
  inProcess: InProcessPublishStore;
  reminder: ReminderPublishStore;
  firstComment: FirstCommentCheckStore;
} => {
  const records = new Map<string, RecordedPlatformPublish>();
  // Kept apart from the records, which listForPostIds returns as they are.
  const providerStates = new Map<string, MemoryProviderState>();
  // Reminder rows; never in providerStates or inProcessStates, so PostProxy's
  // and the in-process publisher's reads and writes cannot see them.
  const reminderStates = new Map<string, MemoryReminderState>();
  // In-process waiting rows; never in providerStates, so PostProxy's reads
  // and writes cannot see them.
  const inProcessStates = new Map<string, MemoryInProcessState>();
  // First comment checks of PostProxy rows, by row.
  const firstCommentStates = new Map<string, MemoryFirstCommentState>();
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
      ...(state.providerDueAt ? { providerDueAt: state.providerDueAt } : {}),
      providerGeneration: state.providerGeneration,
      refundable: state.refundable === true,
      ...(state.deliveryProvider ? { deliveryProvider: state.deliveryProvider } : {})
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

  const isTikTokRow = (row: ProviderPublishRow) => row.deliveryProvider === 'TIKTOK';
  const listDueRows = (now: string, limit: number, accepted: boolean, tikTok = false) => [...providerStates.keys()]
    .map(readRow)
    .filter((row): row is ProviderPublishRow => Boolean(row &&
      row.status === 'PENDING' && Boolean(row.providerPostId) === accepted && isTikTokRow(row) === tikTok &&
      row.providerNextAttemptAt && Date.parse(row.providerNextAttemptAt) <= Date.parse(now)))
    .sort((left, right) => Date.parse(left.providerNextAttemptAt!) - Date.parse(right.providerNextAttemptAt!))
    .slice(0, limit);

  const pendingRows = () => [...providerStates.keys()]
    .map(readRow)
    .filter((row): row is ProviderPublishRow => row?.status === 'PENDING');

  const provider: ProviderPublishStore = {
    ensurePending: async ({ postId, userId, platforms, nextAttemptAt, dueAt, tikTokDirect }) => {
      for (const platform of new Set(platforms)) {
        const key = keyOf({ postId, platform });
        if (records.has(key)) continue;
        const direct = tikTokDirect === true && platform === 'TIKTOK';
        records.set(key, { postId, platform, status: 'PENDING', views: 0, likes: 0 });
        providerStates.set(key, {
          userId, providerAttempts: 0,
          // A direct TikTok row waits for its time: nobody else holds it.
          providerNextAttemptAt: direct ? dueAt ?? nextAttemptAt : nextAttemptAt,
          providerDueAt: dueAt ?? nextAttemptAt, providerGeneration: 0,
          ...(direct ? { deliveryProvider: 'TIKTOK' as const } : {})
        });
      }
    },
    listOutbox: async ({ now, limit }) => listDueRows(now, limit, false),
    listOverdueOutbox: async ({ dueBefore, limit }) => pendingRows()
      .filter((row) => !row.providerPostId && row.providerDueAt !== undefined &&
        Date.parse(row.providerDueAt) <= Date.parse(dueBefore))
      .sort((left, right) => Date.parse(left.providerDueAt!) - Date.parse(right.providerDueAt!))
      .slice(0, limit),
    listResultChecks: async ({ now, limit }) => listDueRows(now, limit, true),
    listTikTokOutbox: async ({ now, limit }) => listDueRows(now, limit, false, true),
    listTikTokResultChecks: async ({ now, limit }) => listDueRows(now, limit, true, true),
    findByProviderPostId: async (providerPostId) => {
      for (const key of providerStates.keys()) {
        const row = readRow(key);
        if (row?.providerPostId === providerPostId && !isTikTokRow(row)) return row;
      }
      return undefined;
    },
    listForPost: async (postId) => [...providerStates.keys()]
      .map(readRow)
      .filter((row): row is ProviderPublishRow => row?.postId === postId),
    markAccepted: async ({ postId, platform, generation, providerPostId, acceptedAt, nextCheckAt, dueAt }) => {
      const entry = pendingEntry({ postId, platform, expectedProviderPostId: null });
      if (!entry || entry.state.providerGeneration !== generation) return false;
      records.set(entry.key, { ...entry.record, providerPostId });
      providerStates.set(entry.key, {
        ...entry.state, providerAcceptedAt: acceptedAt, providerNextAttemptAt: nextCheckAt,
        providerDueAt: dueAt, providerLastError: undefined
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
    scheduleResultCheck: async ({ postId, platform, providerPostId, nextCheckAt, dueAt, lastError }) => {
      const entry = pendingEntry({ postId, platform, expectedProviderPostId: providerPostId });
      if (!entry) return false;
      providerStates.set(entry.key, {
        ...entry.state, providerNextAttemptAt: nextCheckAt ?? entry.state.providerNextAttemptAt,
        providerDueAt: dueAt ?? entry.state.providerDueAt,
        providerLastError: sanitizeProviderLastError(lastError) ?? entry.state.providerLastError
      });
      return true;
    },
    complete: async ({ outcome, lastError, refundable, ...input }) => {
      const entry = pendingEntry(input);
      if (!entry) return false;
      const { record } = entry;
      const firstComment = outcome.status === 'PUBLISHED' ? outcome.firstComment : undefined;
      records.set(entry.key, outcome.status === 'PUBLISHED'
        ? {
            postId: record.postId, platform: record.platform, status: 'PUBLISHED',
            ...(outcome.externalPostId ? { externalPostId: outcome.externalPostId } : {}),
            ...(record.providerPostId ? { providerPostId: record.providerPostId } : {}),
            deliveryOutcome: outcome.deliveryOutcome, publishedAt: outcome.publishedAt, views: 0, likes: 0,
            ...(firstComment ? { firstCommentState: 'CHECKING' as const } : {})
          }
        : {
            postId: record.postId, platform: record.platform, status: 'FAILED',
            ...(record.providerPostId ? { providerPostId: record.providerPostId } : {}),
            errorMessage: outcome.errorMessage, views: 0, likes: 0
          });
      providerStates.set(entry.key, {
        ...entry.state, providerNextAttemptAt: undefined,
        providerLastError: sanitizeProviderLastError(lastError) ?? entry.state.providerLastError,
        ...(outcome.status === 'FAILED' && refundable ? { refundable: true as const } : {})
      });
      if (firstComment) {
        firstCommentStates.set(entry.key, { checkAt: firstComment.checkAt, checks: 0, updatedAt: firstComment.now });
      }
      return true;
    },
    deletePending: async (input) => {
      const entry = pendingEntry(input);
      if (!entry) return false;
      records.delete(entry.key);
      providerStates.delete(entry.key);
      return true;
    },
    requeue: async ({ postId, platform, expectedProviderPostId, nextAttemptAt, dueAt }) => {
      const entry = pendingEntry({ postId, platform, expectedProviderPostId });
      if (!entry) return false;
      const { providerPostId: _removed, ...record } = entry.record;
      records.set(entry.key, record);
      providerStates.set(entry.key, {
        userId: entry.state.userId, providerAttempts: 0, providerNextAttemptAt: nextAttemptAt,
        ...(dueAt ?? entry.state.providerDueAt ? { providerDueAt: dueAt ?? entry.state.providerDueAt } : {}),
        providerGeneration: entry.state.providerGeneration + 1,
        ...(entry.state.deliveryProvider ? { deliveryProvider: entry.state.deliveryProvider } : {})
      });
      return true;
    },
    listGuardOwners: async ({ limit, afterUserId }) => [...new Set(pendingRows()
      .filter((row) => !isTikTokRow(row))
      .map((row) => row.userId)
      .filter((userId) => afterUserId === undefined || userId > afterUserId))]
      .sort()
      .slice(0, limit),
    listOwnerWaitingRows: async ({ userId }) =>
      pendingRows().filter((row) => row.userId === userId && !isTikTokRow(row)),
    listSettleablePosts: async () => []
  };

  // A waiting in-process row with this provider id.
  const waitingEntry = (input: ProviderRowKey & { providerPostId: string }) => {
    const key = keyOf(input);
    const record = records.get(key);
    const state = inProcessStates.get(key);
    if (!record || !state || record.status !== 'PUBLISHING' || record.providerPostId !== input.providerPostId ||
        providerStates.has(key)) {
      return undefined;
    }
    return { key, record, state };
  };

  const inProcess: InProcessPublishStore = {
    markAccepted: async ({ postId, userId, platform, providerPostId, acceptedAt, nextCheckAt }) => {
      const key = keyOf({ postId, platform });
      const existing = records.get(key);
      if (providerStates.has(key) ||
          (existing && (existing.status !== 'PUBLISHING' || existing.providerPostId))) {
        return false;
      }
      records.set(key, { postId, platform, status: 'PUBLISHING', providerPostId, views: 0, likes: 0 });
      inProcessStates.set(key, {
        userId, providerAttempts: 0, providerAcceptedAt: acceptedAt, providerNextAttemptAt: nextCheckAt
      });
      return true;
    },
    listDueChecks: async ({ now, limit }) => [...inProcessStates.entries()]
      .flatMap(([key, state]) => {
        const record = records.get(key);
        if (!record || record.status !== 'PUBLISHING' || !record.providerPostId || !state.providerNextAttemptAt ||
            Date.parse(state.providerNextAttemptAt) > Date.parse(now)) {
          return [];
        }
        return [{
          postId: record.postId, userId: state.userId, platform: record.platform,
          providerPostId: record.providerPostId, providerAttempts: state.providerAttempts,
          providerAcceptedAt: state.providerAcceptedAt, providerNextAttemptAt: state.providerNextAttemptAt
        }];
      })
      .sort((left, right) => Date.parse(left.providerNextAttemptAt) - Date.parse(right.providerNextAttemptAt))
      .slice(0, limit),
    scheduleCheck: async ({ attempts, nextCheckAt, lastError, ...input }) => {
      const entry = waitingEntry(input);
      if (!entry) return false;
      inProcessStates.set(entry.key, {
        ...entry.state, providerAttempts: attempts, providerNextAttemptAt: nextCheckAt,
        providerLastError: sanitizeProviderLastError(lastError) ?? entry.state.providerLastError
      });
      return true;
    },
    complete: async ({ outcome, lastError, refundable, ...input }) => {
      const entry = waitingEntry(input);
      if (!entry) return false;
      const { record } = entry;
      records.set(entry.key, outcome.status === 'PUBLISHED'
        ? {
            postId: record.postId, platform: record.platform, status: 'PUBLISHED',
            ...(outcome.externalPostId ? { externalPostId: outcome.externalPostId } : {}),
            providerPostId: input.providerPostId,
            deliveryOutcome: outcome.deliveryOutcome, publishedAt: outcome.publishedAt, views: 0, likes: 0
          }
        : {
            postId: record.postId, platform: record.platform, status: 'FAILED',
            providerPostId: input.providerPostId, errorMessage: outcome.errorMessage, views: 0, likes: 0
          });
      inProcessStates.set(entry.key, {
        ...entry.state, providerNextAttemptAt: undefined,
        providerLastError: sanitizeProviderLastError(lastError) ?? entry.state.providerLastError,
        ...(outcome.status === 'FAILED' && refundable ? { refundable: true as const } : {})
      });
      return true;
    },
    failUnconfirmed: async ({ postId, platform, errorMessage, lastError }) => {
      const key = keyOf({ postId, platform });
      const existing = records.get(key);
      if (providerStates.has(key) ||
          (existing && (existing.status !== 'PUBLISHING' || existing.providerPostId))) {
        return false;
      }
      records.set(key, { postId, platform, status: 'FAILED', errorMessage, views: 0, likes: 0 });
      const state = inProcessStates.get(key);
      const error = sanitizeProviderLastError(lastError);
      if (state) {
        inProcessStates.set(key, { ...state, providerNextAttemptAt: undefined, providerLastError: error ?? state.providerLastError });
      }
      return true;
    }
  };

  const readReminderRow = (key: string): ReminderPublishRow | undefined => {
    const record = records.get(key);
    const state = reminderStates.get(key);
    if (!record || !state) return undefined;
    return {
      postId: record.postId, userId: state.userId, platform: record.platform, status: record.status,
      ...(record.reminder?.notifiedAt ? { notifiedAt: record.reminder.notifiedAt } : {}),
      ...(record.reminder?.confirmedAt ? { confirmedAt: record.reminder.confirmedAt } : {}),
      ...(record.reminder?.result ? { result: record.reminder.result } : {}),
      ...(state.expiresAt ? { expiresAt: state.expiresAt } : {}),
      refundable: state.refundable === true
    };
  };
  const reminderRows = () => [...reminderStates.keys()]
    .map(readReminderRow)
    .filter((row): row is ReminderPublishRow => Boolean(row));

  const reminder: ReminderPublishStore = {
    ensurePending: async ({ postId, userId, platforms }) => {
      for (const platform of new Set(platforms)) {
        const key = keyOf({ postId, platform });
        if (records.has(key)) continue;
        records.set(key, { postId, platform, status: 'PENDING', views: 0, likes: 0, reminder: {} });
        reminderStates.set(key, { userId });
      }
    },
    listDue: async ({ limit }) => reminderRows()
      .filter((row) => row.status === 'PENDING' && !row.notifiedAt)
      .slice(0, limit),
    listExpired: async ({ now, limit }) => reminderRows()
      .filter((row) => row.status === 'PENDING' && row.notifiedAt && row.expiresAt &&
        Date.parse(row.expiresAt) <= Date.parse(now))
      .sort((left, right) => Date.parse(left.expiresAt!) - Date.parse(right.expiresAt!))
      .slice(0, limit),
    markNotified: async ({ postId, userId, expectedScheduledAt, now, expiresAt }) => {
      if (!claimReminderPost) throw new Error('Reminder posts need the memory post store claim');
      const platforms = await claimReminderPost({
        postId, userId, now, ...(expectedScheduledAt !== undefined ? { expectedScheduledAt } : {})
      });
      if (!platforms) return [];
      // No await from here on: the rows change together with the claim.
      const marked: Platform[] = [];
      for (const platform of platforms) {
        const key = keyOf({ postId, platform });
        const record = records.get(key);
        const state = reminderStates.get(key);
        if (!record || !state || record.status !== 'PENDING' || record.reminder?.notifiedAt) continue;
        records.set(key, { ...record, reminder: { ...record.reminder, notifiedAt: now } });
        reminderStates.set(key, { ...state, expiresAt });
        marked.push(platform);
      }
      return marked;
    },
    failUnsent: async ({ postId, platform, errorMessage }) => {
      const key = keyOf({ postId, platform });
      const record = records.get(key);
      const state = reminderStates.get(key);
      if (!record || !state || record.status !== 'PENDING' || record.reminder?.notifiedAt) return false;
      records.set(key, {
        postId, platform, status: 'FAILED', errorMessage, views: 0, likes: 0, reminder: { ...record.reminder }
      });
      reminderStates.set(key, { userId: state.userId, refundable: true });
      return true;
    },
    finish: async ({ postId, platform, result, at, errorMessage }) => {
      const key = keyOf({ postId, platform });
      const record = records.get(key);
      const state = reminderStates.get(key);
      if (!record || !state || record.status !== 'PENDING' || !record.reminder?.notifiedAt) return false;
      const reminderRecord = {
        notifiedAt: record.reminder.notifiedAt, result, ...(result === 'EXPIRED' ? {} : { confirmedAt: at })
      };
      records.set(key, result === 'POSTED'
        ? { postId, platform, status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: at, views: 0, likes: 0,
            reminder: reminderRecord }
        : { postId, platform, status: 'FAILED', errorMessage: errorMessage ?? result, views: 0, likes: 0,
            reminder: reminderRecord });
      reminderStates.set(key, { userId: state.userId });
      return true;
    },
    deletePending: async ({ postId, platform }) => {
      const key = keyOf({ postId, platform });
      const record = records.get(key);
      if (!record || !reminderStates.has(key) || record.status !== 'PENDING' || record.reminder?.notifiedAt) return false;
      records.delete(key);
      reminderStates.delete(key);
      return true;
    },
    listForPost: async (postId) => reminderRows().filter((row) => row.postId === postId),
    listSettleablePosts: async () => []
  };

  const sameTime = (left: string | undefined, right: string) =>
    left !== undefined && Date.parse(left) === Date.parse(right);

  const firstComment: FirstCommentCheckStore = {
    listDue: async ({ now, limit }) => [...firstCommentStates.entries()]
      .flatMap(([key, state]): FirstCommentCheckRow[] => {
        const record = records.get(key);
        const provider = providerStates.get(key);
        if (!record || !provider || !state.checkAt || Date.parse(state.checkAt) > Date.parse(now)) return [];
        return [{
          postId: record.postId, userId: provider.userId, platform: record.platform, status: record.status,
          ...(record.providerPostId ? { providerPostId: record.providerPostId } : {}),
          ...(provider.providerAcceptedAt ? { providerAcceptedAt: provider.providerAcceptedAt } : {}),
          ...(record.publishedAt ? { publishedAt: record.publishedAt } : {}),
          ...(provider.deliveryProvider ? { deliveryProvider: provider.deliveryProvider } : {}),
          state: record.firstCommentState ?? 'UNCHECKED', checkAt: state.checkAt, checks: state.checks,
          ...(state.commentId ? { commentId: state.commentId } : {})
        }];
      })
      .sort((left, right) => Date.parse(left.checkAt) - Date.parse(right.checkAt))
      .slice(0, limit),
    claim: async ({ postId, platform, expectedCheckAt, leaseUntil }) => {
      const key = keyOf({ postId, platform });
      const state = firstCommentStates.get(key);
      if (!state || !records.has(key) || !sameTime(state.checkAt, expectedCheckAt)) return false;
      firstCommentStates.set(key, { ...state, checkAt: leaseUntil });
      return true;
    },
    finish: async ({ postId, platform, expectedCheckAt, state, checkAt, checks, commentId, now }) => {
      const key = keyOf({ postId, platform });
      const current = firstCommentStates.get(key);
      const record = records.get(key);
      if (!current || !record || !sameTime(current.checkAt, expectedCheckAt)) return false;
      records.set(key, { ...record, firstCommentState: state });
      firstCommentStates.set(key, {
        checks, updatedAt: now,
        ...(checkAt ? { checkAt } : {}),
        ...(commentId ?? current.commentId ? { commentId: commentId ?? current.commentId } : {})
      });
      return true;
    }
  };

  return {
    provider,
    inProcess,
    reminder,
    firstComment,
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
          inProcessStates.delete(key);
          reminderStates.delete(key);
          firstCommentStates.delete(key);
        }
      }
    }
  };
};
